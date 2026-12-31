import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';

import '../core/auth_service.dart';
import '../core/board.dart';
import '../core/local_store.dart';
import 'multiplayer.dart';

/// 점유한 남의 대기방.
typedef _Claim = ({
  MatchInfo info,
  DocumentReference<Map<String, dynamic>> ref,
  String hostId,
});

/// Firestore(named DB `mineappdatabase`) 매치메이킹 + RTDB 공유보드 동기화.
/// Swift `FirebaseMatchService`를 그대로 이식 — **같은 컬렉션/노드 스키마**라 iOS와 크로스플레이된다.
/// (Swift의 Firestore 보드 폴백 #else 경로는 RTDB가 항상 있는 Dart에선 죽은 코드라 생략)
class FirebaseMatchService extends MatchService {
  /// 실사용은 인자 없이 생성(LocalStore/Firebase 기본값). 테스트는 firestore/signIn/이름을
  /// 주입해 인메모리 Firestore로 매칭을 재현한다(RTDB는 지연 생성이라 매칭 테스트에선 안 건드림).
  FirebaseMatchService({
    this.kind = 'mine',
    String? deviceIdOverride,
    FirebaseFirestore? firestore,
    FirebaseDatabase? database,
    String? myName,
    String? myTitle,
    Future<void> Function()? signIn,
    this._disconnectGrace = const Duration(seconds: 30),
  })  : myId = deviceIdOverride ?? LocalStore.shared.deviceId,
        _db = firestore ??
            FirebaseFirestore.instanceFor(
                app: Firebase.app(), databaseId: 'mineappdatabase'),
        _databaseOverride = database,
        _myName = myName ?? LocalStore.shared.nickname,
        _myTitle = myTitle ?? LocalStore.shared.equippedTitleName,
        _signIn = signIn ?? AuthService.ensureSignedIn;

  /// 같은 종류끼리만 매칭("mine"=미니스위퍼, "treasure"=보물찾기).
  final String kind;
  final String myId;

  final FirebaseFirestore _db;
  final String _myName;
  final String _myTitle;
  final Future<void> Function() _signIn;

  // RTDB는 공유 보드 동기화에서만 쓴다 → 매칭만 하는 테스트가 Firebase init 없이 돌게 지연 생성.
  FirebaseDatabase? _databaseOverride;
  FirebaseDatabase get _rtdb => _databaseOverride ??= FirebaseDatabase.instanceFor(
        app: Firebase.app(),
        databaseURL: 'https://mineapp-aabc8-default-rtdb.firebaseio.com',
      );

  CollectionReference<Map<String, dynamic>> get _matches =>
      _db.collection('matches');

  DocumentReference<Map<String, dynamic>>? _matchRef;
  String? _opponentId;
  bool _isHost = false;
  int _round = 0;
  bool _opponentDone = false;
  bool _speed = false; // 지뢰찾기 스피드 — 지뢰를 밟아도 바로 끝나지 않는다
  StreamSubscription? _listener;
  Completer<MatchInfo>? _rematchCont;
  int _lastAdvancedRound = 0;

  // 검색 취소 감지 — leave()마다 올라간다. 취소 뒤에 끝난 비동기 작업이 남의 방을 점유하거나
  // 빈 방을 만들어 상대를 혼자 기다리게 하지 않도록, 각 단계에서 값이 그대로인지 확인한다.
  int _session = 0;
  Completer<MatchInfo>? _waitCont;

  void _checkAlive(int session) {
    if (session != _session) throw MatchError.cancelled;
  }

  // RTDB 공유 보드 노드: boards/<id>/r<round>, 이벤트: .../events
  DatabaseReference? _boardRef;
  StreamSubscription? _boardSub;
  StreamSubscription? _eventsSub;

  // 연결 끊김 감지(RTDB presence): boards/<id>/presence/<uid> = true, 끊기면 서버가 false로.
  DatabaseReference? _presenceRef;
  StreamSubscription? _connectedSub;
  StreamSubscription? _oppPresenceSub;
  Timer? _oppGoneTimer;
  final Duration _disconnectGrace;

  /// 이번 판에 내가 마지막으로 알린 상태.
  RacerPhase _myPhase = RacerPhase.playing;

  /// 공유 보드에 마지막으로 쓴 동작(RTDB는 쓴 순서대로 닿는다).
  Future<void> _lastBoardWrite = Future.value();

  static int _randomSeed() {
    // 0..<2^62 비음수 (Swift Int64.random(0...Int64.max) 대응, 비트패턴 동일 해석).
    final r = Random();
    return (r.nextInt(1 << 31) << 31) | r.nextInt(1 << 31);
  }

  // MARK: - 인증

  Future<void> _ensureSignedIn() => _signIn();

  // MARK: - 매칭

  @override
  Future<MatchInfo> find(Difficulty difficulty, RaceRule rule) async {
    final session = _session;
    await _ensureSignedIn();
    final claimed =
        await _scanAndClaim(difficulty, rule, session, hostRoom: null);
    if (claimed != null) return _joinAsGuest(claimed);
    return _hostAndWait(session,
        difficulty: difficulty,
        roomCode: null,
        rule: rule,
        rescan: true,
        waitTimeout: 90);
  }

  /// 대기열에서 같은 난이도·규칙 방을 찾아 점유. hostRoom이 있으면 그보다 '큰' id만(타이브레이커).
  Future<_Claim?> _scanAndClaim(
      Difficulty difficulty, RaceRule rule, int session,
      {DocumentReference<Map<String, dynamic>>? hostRoom}) async {
    _checkAlive(session);
    final waiting = await _matches
        .where('status', isEqualTo: 'waiting')
        .where('difficulty', isEqualTo: difficulty.label)
        .limit(8)
        .get();
    for (final doc in waiting.docs) {
      if (hostRoom != null && doc.id.compareTo(hostRoom.id) <= 0) continue;
      if (_isStale(doc)) continue;
      try {
        final claimed = await _claim(doc, session, desiredRule: rule);
        if (claimed != null) return claimed;
      } on FirebaseException {
        continue; // 그새 지워진 방 등 — 다음 방을 본다
      }
    }
    return null;
  }

  /// 오래 방치된(호스트 사라진) 유령 대기방인지. 180초 초과면 유령. createdAt 미기록이면 최신 취급.
  bool _isStale(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final ts = doc.data()['createdAt'];
    if (ts is! Timestamp) return false;
    return DateTime.now().difference(ts.toDate()) > const Duration(seconds: 180);
  }

  // MARK: - 방 코드(친구 초대)

  @override
  Future<MatchInfo> createRoom(Difficulty difficulty, RaceRule rule) async {
    final session = _session;
    await _ensureSignedIn();
    _checkAlive(session);
    final code = RoomCode.generate();
    onRoomCode?.call(code);
    return _hostAndWait(session,
        difficulty: difficulty,
        roomCode: code,
        rule: rule,
        rescan: false,
        waitTimeout: null);
  }

  @override
  Future<MatchInfo> joinRoom(String code) async {
    final normalized = RoomCode.normalize(code);
    final session = _session;
    return _firstResult(const Duration(seconds: 10), () async {
      await _ensureSignedIn();
      return _lookupRoom(normalized, session);
    });
  }

  Future<MatchInfo> _lookupRoom(String normalized, int session) async {
    var sawRoom = false;
    for (var attempt = 0; attempt < 4; attempt++) {
      _checkAlive(session);
      final found = await _matches
          .where('roomCode', isEqualTo: normalized)
          .limit(8)
          .get();
      if (found.docs.isNotEmpty) sawRoom = true;
      for (final doc in found.docs) {
        final claimed = await _claim(doc, session);
        if (claimed != null) return _joinAsGuest(claimed);
      }
      if (attempt < 3) {
        await Future.delayed(const Duration(milliseconds: 700));
      }
    }
    throw sawRoom ? MatchError.roomFull : MatchError.roomNotFound;
  }

  /// work를 실행하되 timeout 안에 안 끝나면 roomNotFound를 던진다(멈춘 읽기 대비).
  Future<MatchInfo> _firstResult(
      Duration timeout, Future<MatchInfo> Function() work) {
    final completer = Completer<MatchInfo>();
    work().then((info) {
      if (!completer.isCompleted) completer.complete(info);
    }).catchError((Object e) {
      if (!completer.isCompleted) completer.completeError(e);
    });
    Future.delayed(timeout, () {
      if (completer.isCompleted) return;
      _session++; // 늦게 끝난 조회가 방을 점유하지 못하게 한다
      completer.completeError(MatchError.roomNotFound);
    });
    return completer.future;
  }

  /// 대기 매치를 점유한다. 쿼리 스냅샷 데이터를 그대로 쓰고 update로만 점유(named DB 안정 경로).
  /// 내 상태(_matchRef 등)는 건드리지 않는다 — 점유가 확정된 뒤 [_joinAsGuest]가 옮긴다.
  Future<_Claim?> _claim(
      QueryDocumentSnapshot<Map<String, dynamic>> doc, int session,
      {RaceRule? desiredRule}) async {
    _checkAlive(session);
    final d = doc.data();
    final status = d['status'] as String?;
    final rule = RaceRuleX.fromKey(d['rule'] as String?);
    final docKind = d['kind'] as String? ?? 'mine';
    final hostId = d['hostId'] as String?;
    final seedNum = d['seed'];
    final diffRaw = d['difficulty'] as String?;
    final difficulty =
        diffRaw == null ? null : Difficulty.fromLabel(diffRaw);
    final safeR = (d['safeR'] as num?)?.toInt();
    final safeC = (d['safeC'] as num?)?.toInt();

    if (docKind != kind ||
        status != 'waiting' ||
        (desiredRule != null && desiredRule != rule) ||
        hostId == null ||
        hostId == myId ||
        seedNum is! num ||
        difficulty == null ||
        safeR == null ||
        safeC == null) {
      return null;
    }

    final ref = _matches.doc(doc.id);
    await ref.update({
      'status': 'active',
      'guestId': myId,
      'players.$myId': {
        'name': _myName,
        'title': _myTitle,
        'progress': 0,
        'phase': 'playing',
        'elapsed': 0,
        'score': 0,
      },
    });

    if (session != _session) {
      _abandon(ref); // 점유하는 사이 내가 나갔다
      throw MatchError.cancelled;
    }

    final players = d['players'] as Map?;
    final host = players?[hostId] as Map?;
    return (
      ref: ref,
      hostId: hostId,
      info: MatchInfo(
        seed: seedNum.toInt(),
        difficulty: difficulty,
        safeR: safeR,
        safeC: safeC,
        opponentName: (host?['name'] as String?) ?? '상대',
        rule: rule,
        opponentTitle: (host?['title'] as String?) ?? '',
      ),
    );
  }

  MatchInfo _joinAsGuest(_Claim c) {
    _matchRef = c.ref;
    _opponentId = c.hostId;
    _isHost = false;
    _round = 0;
    return c.info;
  }

  /// 점유했지만 쓰지 않을 방 — '나감'으로 남겨 호스트가 없는 상대를 기다리지 않게 한다.
  /// (대기로 되돌리면 이미 매칭을 본 호스트는 상대 없는 판에 갇힌다)
  void _abandon(DocumentReference<Map<String, dynamic>> ref) =>
      ref.update({'players.$myId.phase': 'left'}).ignore();

  /// 새 매치(status=waiting)를 만들고 상대 입장을 기다린다. 세 경로(입장/재훑기/타임아웃)를 경쟁.
  Future<MatchInfo> _hostAndWait(
    int session, {
    required Difficulty difficulty,
    required String? roomCode,
    required RaceRule rule,
    required bool rescan,
    required int? waitTimeout,
  }) async {
    _checkAlive(session);
    final seed = _randomSeed();
    final safeR = difficulty.rows ~/ 2;
    final safeC = difficulty.cols ~/ 2;
    final ref = _matches.doc();
    _matchRef = ref;

    final data = <String, dynamic>{
      'status': 'waiting',
      'kind': kind,
      'difficulty': difficulty.label,
      'seed': seed,
      'safeR': safeR,
      'safeC': safeC,
      'rule': rule.ruleKey,
      'hostId': myId,
      'createdAt': FieldValue.serverTimestamp(),
      'players': {
        myId: {
          'name': _myName,
          'title': _myTitle,
          'progress': 0,
          'phase': 'playing',
          'elapsed': 0,
          'score': 0,
        }
      },
    };
    if (roomCode != null) data['roomCode'] = roomCode;
    // 오프라인이면 쓰기가 끝나지 않으므로 제한 시간을 둔다(무한 로딩 방지).
    try {
      await ref.set(data).timeout(const Duration(seconds: 15));
    } on TimeoutException {
      ref.delete().ignore(); // 뒤늦게 연결돼도 빈 방이 남지 않게
      rethrow;
    }
    if (session != _session) {
      ref.delete().ignore();
      throw MatchError.cancelled;
    }

    final completer = _waitCont = Completer<MatchInfo>();

    // (A) 내 방에 상대가 입장(status=active)하면 내가 호스트.
    final sub = ref.snapshots().listen((snap) {
      if (completer.isCompleted) return;
      final d = snap.data();
      if (!snap.exists || d == null) return;
      if (d['status'] != 'active') return;
      final gid = d['guestId'] as String?;
      if (gid == null) return;
      final players = d['players'] as Map?;
      final guest = players?[gid] as Map?;
      _listener?.cancel();
      _listener = null;
      _matchRef = ref;
      _opponentId = gid;
      _isHost = true;
      _round = 0;
      completer.complete(MatchInfo(
        seed: seed,
        difficulty: difficulty,
        safeR: safeR,
        safeC: safeC,
        opponentName: (guest?['name'] as String?) ?? '상대',
        rule: rule,
        isHost: true,
        opponentTitle: (guest?['title'] as String?) ?? '',
      ));
    }, onError: (Object e) {
      if (!completer.isCompleted) {
        _listener?.cancel();
        _listener = null;
        completer.completeError(e);
      }
    });
    _listener = sub;

    // (B) 큐 재훑기 — 동시에 방을 만든 다른 호스트를 점유(작은 id만 점유자).
    if (rescan) {
      Future(() async {
        while (!completer.isCompleted) {
          await Future.delayed(const Duration(seconds: 1));
          if (completer.isCompleted) return;
          _Claim? claimed;
          try {
            claimed = await _scanAndClaim(difficulty, rule, session,
                hostRoom: ref);
          } catch (_) {
            continue;
          }
          if (claimed == null) continue;
          if (completer.isCompleted) {
            _abandon(claimed.ref); // 호스트 리스너가 이미 이김
          } else {
            // 내가 게스트로 매칭됨. 내 대기방 정리.
            _listener?.cancel();
            _listener = null;
            completer.complete(_joinAsGuest(claimed));
            ref.delete().ignore();
          }
          return;
        }
      });
    }

    // (C) 타임아웃 → 무한 로딩 대신 noOpponent.
    if (waitTimeout != null) {
      Future.delayed(Duration(seconds: waitTimeout), () {
        if (completer.isCompleted) return;
        _listener?.cancel();
        _listener = null;
        _matchRef = null;
        completer.completeError(MatchError.noOpponent);
        ref.delete().ignore();
      });
    }

    return completer.future;
  }

  // MARK: - 재대결

  @override
  Future<MatchInfo> rematch() async {
    final ref = _matchRef;
    final oppId = _opponentId;
    if (ref == null || oppId == null) throw MatchError.opponentLeft;

    _listener?.cancel();
    _listener = null;
    _boardSub?.cancel();
    _boardSub = null;
    _eventsSub?.cancel();
    _eventsSub = null;
    _boardRef = null; // 다음 라운드 노드(r<round>)로 다시 만든다

    _myPhase = RacerPhase.playing;
    final targetRound = _round + 1;
    await ref.update({
      'players.$myId.rematch': targetRound,
      'players.$myId.progress': 0,
      'players.$myId.phase': 'playing',
      'players.$myId.elapsed': 0,
      'players.$myId.score': 0,
    });

    final completer = Completer<MatchInfo>();
    _rematchCont = completer;
    // 앱이 꺼진 상대는 '나감'을 남기지 못한다 — 이미 오래 끊겨 있으면 기다리지 않는다.
    if (_oppGoneTimer?.isActive == false) {
      _resolveRematchError(MatchError.opponentLeft);
      return completer.future;
    }
    _listener = ref.snapshots().listen((snap) {
      if (!snap.exists) {
        _resolveRematchError(MatchError.opponentLeft);
        return;
      }
      final d = snap.data();
      final players = d?['players'] as Map?;
      final opp = players?[oppId] as Map?;
      if ((opp?['phase'] as String?) == 'left') {
        _resolveRematchError(MatchError.opponentLeft);
        return;
      }
      final curRound = (d?['round'] as num?)?.toInt() ?? 0;
      if (curRound >= targetRound) {
        final info = _matchInfo(d, oppId);
        if (info != null) _resolveRematch(info);
        return;
      }
      final mine = (players?[myId] as Map?)?['rematch'] as num?;
      final theirs = opp?['rematch'] as num?;
      if (_isHost &&
          _lastAdvancedRound < targetRound &&
          mine?.toInt() == targetRound &&
          theirs?.toInt() == targetRound) {
        _lastAdvancedRound = targetRound;
        _advanceRound(ref, oppId, targetRound);
      }
    }, onError: (Object e) => _resolveRematchError(e));

    final info = await completer.future;
    _round = targetRound;
    _opponentDone = false;
    return info;
  }

  void _resolveRematch(MatchInfo info) {
    final c = _rematchCont;
    if (c == null || c.isCompleted) return;
    _rematchCont = null;
    _listener?.cancel();
    _listener = null;
    c.complete(info);
  }

  void _resolveRematchError(Object error) {
    final c = _rematchCont;
    if (c == null || c.isCompleted) return;
    _rematchCont = null;
    _listener?.cancel();
    _listener = null;
    c.completeError(error);
  }

  void _advanceRound(DocumentReference<Map<String, dynamic>> ref, String oppId,
      int round) {
    final seed = _randomSeed();
    ref.update({
      'round': round,
      'seed': seed,
      'players.$myId.rematch': FieldValue.delete(),
      'players.$oppId.rematch': FieldValue.delete(),
      'players.$myId.progress': 0,
      'players.$myId.phase': 'playing',
      'players.$myId.elapsed': 0,
      'players.$myId.score': 0,
      'players.$oppId.progress': 0,
      'players.$oppId.phase': 'playing',
      'players.$oppId.elapsed': 0,
      'players.$oppId.score': 0,
    }).ignore();
  }

  MatchInfo? _matchInfo(Map<String, dynamic>? d, String oppId) {
    if (d == null) return null;
    final seedNum = d['seed'];
    final diffRaw = d['difficulty'] as String?;
    final difficulty =
        diffRaw == null ? null : Difficulty.fromLabel(diffRaw);
    final safeR = (d['safeR'] as num?)?.toInt();
    final safeC = (d['safeC'] as num?)?.toInt();
    if (seedNum is! num ||
        difficulty == null ||
        safeR == null ||
        safeC == null) {
      return null;
    }
    final rule = RaceRuleX.fromKey(d['rule'] as String?);
    final players = d['players'] as Map?;
    final opp = players?[oppId] as Map?;
    return MatchInfo(
      seed: seedNum.toInt(),
      difficulty: difficulty,
      safeR: safeR,
      safeC: safeC,
      opponentName: (opp?['name'] as String?) ?? '상대',
      rule: rule,
      isHost: _isHost,
      opponentTitle: (opp?['title'] as String?) ?? '',
    );
  }

  // MARK: - 레이스 동기화

  @override
  void beginRace() {
    final ref = _matchRef;
    if (ref == null) return;
    _myPhase = RacerPhase.playing;
    var coop = true;
    _listener?.cancel();
    _listener = ref.snapshots().listen((snap) {
      if (!snap.exists) {
        // 방이 서버에서 사라졌다 = 상대가 이미 정리하고 나갔다.
        if (!snap.metadata.isFromCache && !_opponentDone) {
          _opponentDone = true;
          // 겨루는 중에 방을 지우는 건 내가 오래 끊겨 상대가 부전승했을 때뿐이다.
          // (스피드에서 지뢰를 밟고 지켜보던 중이면 남은 상대가 그냥 나간 것)
          if (!coop && _myPhase != RacerPhase.lost) {
            onOpponent?.call(OpponentStatus(phase: RacerPhase.won));
          }
          onOpponentLeft?.call();
        }
        return;
      }
      final d = snap.data();
      coop = d?['rule'] == RaceRule.coop.ruleKey;
      _speed = kind == 'mine' && d?['rule'] == RaceRule.speed.ruleKey;
      final oppId = _opponentId;
      final players = d?['players'] as Map?;
      final opp = oppId == null ? null : players?[oppId] as Map?;
      if (opp != null) {
        final left = opp['phase'] == 'left';
        final last = opp[left ? 'lastPhase' : 'phase'] as String?;
        final status = OpponentStatus(
          progress: (opp['progress'] as num?)?.toDouble() ?? 0,
          phase: RacerPhase.fromKey(last),
          elapsed: (opp['elapsed'] as num?)?.toInt() ?? 0,
          score: (opp['score'] as num?)?.toInt() ?? 0,
        );
        // 스피드에서 지뢰를 밟은 상대는 내 결과를 기다린다 — 방을 지우면 안 된다.
        if (left ||
            status.phase == RacerPhase.won ||
            status.phase == RacerPhase.lost && !_speed) {
          _opponentDone = true;
        }
        // 끝내고 바로 나간 상대 — 내가 못 받은 결과부터 알린다.
        if (!left || status.phase != RacerPhase.playing) {
          onOpponent?.call(status);
        }
        if (left) onOpponentLeft?.call();
      }
    });
    _observeBoardRtdb();
    _observeEventsRtdb();
    _startPresence(ref.id);
  }

  /// 앱 강제 종료·크래시·네트워크 끊김 감지. '나가기'는 Firestore phase=left로 따로 처리된다.
  /// 내 presence는 연결될 때마다 true + onDisconnect(false)를 다시 건다(재연결 후에도 유지).
  /// 상대가 false가 된 채 [_disconnectGrace] 동안 돌아오지 않으면 나간 것으로 본다
  /// (앱 전환·잠깐 끊김은 봐준다). 값이 없으면(presence를 안 쓰는 구버전 앱) 무시.
  void _startPresence(String matchId) {
    if (_presenceRef != null) return; // 재대결 라운드에도 같은 매치면 그대로 유지
    final node = _rtdb.ref('boards').child(matchId).child('presence');
    final me = node.child(myId);
    _presenceRef = me;
    _connectedSub = _rtdb.ref('.info/connected').onValue.listen((e) async {
      if (e.snapshot.value != true) return;
      await me.onDisconnect().set(false);
      await me.set(true);
    });
    final oppId = _opponentId;
    if (oppId == null) return;
    _oppPresenceSub = node.child(oppId).onValue.listen((e) {
      if (e.snapshot.value == false) {
        _oppGoneTimer ??= Timer(_disconnectGrace, () {
          _resolveRematchError(MatchError.opponentLeft);
          // 내가 이미 끝냈으면 방을 남겨 두어, 돌아온 상대가 결과를 볼 수 있게 한다.
          // (스피드에서 지뢰를 밟고 지켜보는 중이면 아직 끝난 게 아니다)
          if (_opponentDone ||
              _myPhase == RacerPhase.won ||
              _myPhase == RacerPhase.lost && !_speed) {
            return;
          }
          _opponentDone = true;
          onOpponentLeft?.call();
        });
      } else {
        _oppGoneTimer?.cancel();
        _oppGoneTimer = null;
      }
    });
  }

  void _stopPresence() {
    _connectedSub?.cancel();
    _connectedSub = null;
    _oppPresenceSub?.cancel();
    _oppPresenceSub = null;
    _oppGoneTimer?.cancel();
    _oppGoneTimer = null;
    final me = _presenceRef;
    _presenceRef = null;
    if (me != null) {
      me.onDisconnect().cancel();
      me.remove();
    }
  }

  DatabaseReference? get _boardNode {
    final id = _matchRef?.id;
    if (id == null) return null;
    return _boardRef ??=
        _rtdb.ref('boards').child(id).child('r$_round');
  }

  void _observeBoardRtdb() {
    final node = _boardNode;
    if (node == null) return;
    _boardSub?.cancel();
    _boardSub = node.onValue.listen((event) {
      final onBoard = onRemoteBoard;
      if (onBoard == null) return;
      final root = event.snapshot.value;
      final board = SharedBoardState();
      if (root is Map) {
        _rtdbEntries(root['reveal'], (idx, _) => board.revealed.add(idx));
        // 값 = 터뜨린 사람 id. 예전 앱은 true만 쓰는데, 나는 늘 id를 쓰니 상대 것이다.
        _rtdbEntries(root['exploded'], (idx, v) {
          board.exploded.add(idx);
          if (v == myId) board.myExploded.add(idx);
        });
        _rtdbEntries(root['flags'], (idx, v) {
          (v == myId ? board.myFlags : board.oppFlags).add(idx);
        });
        final removed = root['removed'];
        if (removed is Map) {
          // 키는 시간순이라 정렬하면 뺀 순서가 된다.
          for (final k in removed.keys.toList()..sort()) {
            final e = removed[k];
            final idx = e is Map ? (e['idx'] as num?)?.toInt() : null;
            if (idx == null) continue;
            (e['by'] == myId ? board.myRemoved : board.oppRemoved).add(idx);
          }
        }
      }
      onBoard(board);
    });
  }

  /// RTDB는 키가 작은 정수면 노드를 배열(List, 빈 자리는 null)로 돌려준다.
  /// FlutterFire의 `DataSnapshot.children`은 이 배열 변환에서 RangeError로 터지므로
  /// (보드 동기화가 통째로 멈춤) 원시 값을 직접 Map/List 둘 다 처리한다.
  static void _rtdbEntries(Object? node, void Function(int idx, Object v) f) {
    if (node is Map) {
      node.forEach((k, v) {
        final idx = int.tryParse('$k');
        if (idx != null && v != null) f(idx, v);
      });
    } else if (node is List) {
      for (var i = 0; i < node.length; i++) {
        final v = node[i];
        if (v != null) f(i, v);
      }
    }
  }

  void _observeEventsRtdb() {
    final node = _boardNode?.child('events');
    if (node == null) return;
    _eventsSub?.cancel();
    _eventsSub = node.onChildAdded.listen((event) {
      final dict = event.snapshot.value;
      if (dict is! Map) return;
      final from = dict['from'] as String?;
      if (from == null || from == myId) return;
      final type = dict['type'] as String?;
      switch (type) {
        case 'ping':
          final idx = (dict['idx'] as num?)?.toInt();
          if (idx != null) onPing?.call(idx);
        case 'penalty':
          onFlagPenalty?.call();
      }
    });
  }

  @override
  void report(
      {required double progress,
      required RacerPhase phase,
      required int elapsed,
      required int score}) {
    final ref = _matchRef;
    if (ref == null) return;
    _myPhase = phase;
    ref.update({
      'players.$myId.progress': progress,
      'players.$myId.phase': phase.key,
      'players.$myId.elapsed': elapsed,
      'players.$myId.score': score,
    }).ignore();
  }

  // MARK: - 지뢰 대결(공유 보드) 동기화 — RTDB

  @override
  void pushReveal(List<int> safe, List<int> exploded) {
    if (safe.isEmpty && exploded.isEmpty) return;
    final node = _boardNode;
    if (node == null) return;
    final updates = <String, Object?>{};
    for (final idx in safe) {
      updates['reveal/$idx'] = true;
    }
    for (final idx in exploded) {
      updates['exploded/$idx'] = myId;
    }
    _lastBoardWrite = node.update(updates);
  }

  @override
  void pushFlag(int index, {required bool set}) {
    final node = _boardNode;
    if (node == null) return;
    _lastBoardWrite =
        node.child('flags').child('$index').set(set ? myId : null);
  }

  @override
  void pushFlagRemoval(int index) {
    final node = _boardNode;
    if (node == null) return;
    // 한 번에 써서, 깃발만 빠지고 점수가 안 가거나 그 반대가 되지 않게 한다.
    _lastBoardWrite = node.update({
      'flags/$index': null,
      'removed/${node.child('removed').push().key}': {
        'by': myId,
        'idx': index,
      },
    });
  }

  @override
  Future<void> boardSynced() => _lastBoardWrite
      .timeout(const Duration(seconds: 10))
      .catchError((Object _) {}); // 끊겨 있으면 내 화면의 보드로 정한다

  @override
  void pushPing(int index) {
    final node = _boardNode?.child('events');
    if (node == null) return;
    node.push().set({'from': myId, 'type': 'ping', 'idx': index});
  }

  @override
  void pushFlagPenalty() {
    final node = _boardNode?.child('events');
    if (node == null) return;
    node.push().set({'from': myId, 'type': 'penalty'});
  }

  @override
  void leave() {
    _session++;
    final waiting = _waitCont;
    _waitCont = null;
    if (waiting != null && !waiting.isCompleted) {
      waiting.completeError(MatchError.cancelled); // 큐 재훑기·타임아웃도 여기서 멈춘다
    }
    _resolveRematchError(MatchError.cancelled);
    _listener?.cancel();
    _listener = null;
    final ref = _matchRef;
    final isLast = _opponentId == null || _opponentDone;

    _boardSub?.cancel();
    _boardSub = null;
    _eventsSub?.cancel();
    _eventsSub = null;
    _stopPresence();
    // RTDB를 실제로 쓴 적이 있을 때만(=보드 노드가 생겼을 때만) 정리한다.
    // 매칭만 하고 레이스를 시작하지 않았으면 보드 노드가 없어 지울 것도 없다.
    if (isLast && ref != null && _databaseOverride != null) {
      _databaseOverride!.ref('boards').child(ref.id).remove();
    }
    _boardRef = null;

    if (ref != null) {
      if (isLast) {
        ref.delete().ignore();
      } else {
        ref.update({
          'players.$myId.phase': 'left',
          'players.$myId.lastPhase': _myPhase.key,
        }).ignore();
      }
    }
    _myPhase = RacerPhase.playing;
    _matchRef = null;
    _opponentId = null;
    _opponentDone = false;
  }
}
