import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/core/board.dart';
import 'package:mine_app/multiplayer/firebase_match_service.dart';
import 'package:mine_app/multiplayer/multiplayer.dart';

/// 매칭 시스템 검증 — 인메모리 Firestore(fake) 하나를 두 서비스가 공유해
/// 호스트↔게스트 매칭을 실제로 재현한다. 같은 시드/난이도를 양쪽이 받는지가 핵심
/// (같은 시드 → SeededGenerator로 양쪽 동일 보드 → 크로스플레이 성립).
void main() {
  FirebaseMatchService host(FakeFirebaseFirestore fs) => FirebaseMatchService(
        deviceIdOverride: 'host-id',
        firestore: fs,
        myName: '호스트',
        myTitle: '스피드러너',
        signIn: () async {},
      );
  FirebaseMatchService guest(FakeFirebaseFirestore fs) => FirebaseMatchService(
        deviceIdOverride: 'guest-id',
        firestore: fs,
        myName: '게스트',
        myTitle: '',
        signIn: () async {},
      );

  test('방 코드 매칭 — 호스트/게스트가 같은 시드·난이도를 받는다', () async {
    final fs = FakeFirebaseFirestore();
    final h = host(fs);
    final g = guest(fs);

    String? code;
    h.onRoomCode = (c) => code = c;

    final hostFuture = h.createRoom(Difficulty.expert, RaceRule.score);
    // 방 생성 + 코드 발급이 끝날 때까지 잠깐 양보
    await Future.delayed(const Duration(milliseconds: 50));
    expect(code, isNotNull, reason: '코드가 발급돼야 한다');

    final guestInfo = await g.joinRoom(code!);
    final hostInfo = await hostFuture;

    // 같은 판(시드/난이도/규칙/안전칸) — 크로스플레이의 핵심
    expect(hostInfo.seed, guestInfo.seed);
    expect(hostInfo.difficulty, Difficulty.expert);
    expect(guestInfo.difficulty, Difficulty.expert);
    expect(hostInfo.rule, RaceRule.score);
    expect(guestInfo.rule, RaceRule.score);
    expect(guestInfo.safeR, hostInfo.safeR);
    expect(guestInfo.safeC, hostInfo.safeC);

    // 역할 + 상대 정보(닉네임/칭호)가 서로에게 보인다
    expect(hostInfo.isHost, true);
    expect(guestInfo.isHost, false);
    expect(hostInfo.opponentName, '게스트');
    expect(guestInfo.opponentName, '호스트');
    expect(guestInfo.opponentTitle, '스피드러너');

    h.leave();
    g.leave();
  });

  test('자동 대기열 매칭 — find()끼리 같은 판으로 붙는다', () async {
    final fs = FakeFirebaseFirestore();
    final h = host(fs);
    final g = guest(fs);

    final hostFuture = h.find(Difficulty.beginner, RaceRule.speed);
    await Future.delayed(const Duration(milliseconds: 50)); // 호스트 대기방 생성

    final guestInfo = await g.find(Difficulty.beginner, RaceRule.speed);
    final hostInfo = await hostFuture;

    expect(hostInfo.seed, guestInfo.seed);
    expect(hostInfo.isHost, true);
    expect(guestInfo.isHost, false);
    expect(guestInfo.opponentName, '호스트');

    // 매칭 후 문서는 active 상태여야 한다
    final docs = await fs.collection('matches').get();
    expect(docs.docs.single.data()['status'], 'active');

    h.leave();
    g.leave();
  });

  test('없는 코드로 참가하면 roomNotFound', () async {
    final fs = FakeFirebaseFirestore();
    final g = guest(fs);
    await expectLater(
      g.joinRoom('ZZZZZZ'),
      throwsA(MatchError.roomNotFound),
    );
  });

  test('다른 난이도끼리는 매칭되지 않는다(각자 호스트로 대기)', () async {
    final fs = FakeFirebaseFirestore();
    final h = host(fs);
    final g = guest(fs);

    // 호스트는 초급 대기방을 만든다(타임아웃 전까지 대기)
    unawaited(h.find(Difficulty.beginner, RaceRule.speed));
    await Future.delayed(const Duration(milliseconds: 50));

    // 게스트가 고급으로 찾으면 초급 방을 점유하지 못하고 자기 방을 만든다 → 대기방 2개
    unawaited(g.find(Difficulty.expert, RaceRule.speed));
    await Future.delayed(const Duration(milliseconds: 50));

    final waiting = await fs
        .collection('matches')
        .where('status', isEqualTo: 'waiting')
        .get();
    expect(waiting.docs.length, 2, reason: '난이도가 다르면 서로 점유하지 못한다');

    h.leave();
    g.leave();
  });

  test('검색을 취소하면 남의 방을 점유하지 않고 빈 방도 남기지 않는다', () async {
    final fs = FakeFirebaseFirestore();
    final g = guest(fs);

    // 방을 만들고 기다리다 취소 — 대기는 cancelled로 끝난다.
    final waiting = g.find(Difficulty.beginner, RaceRule.speed);
    final cancelled = expectLater(waiting, throwsA(MatchError.cancelled));
    await Future.delayed(const Duration(milliseconds: 50));
    g.leave();
    await cancelled;

    // 큐 재훑기(1초 간격)가 살아 있었다면 이 방을 점유했을 시간.
    final h = host(fs);
    unawaited(h.find(Difficulty.beginner, RaceRule.speed));
    await Future.delayed(const Duration(milliseconds: 1300));
    final docs = (await fs.collection('matches').get()).docs;
    expect(docs.single.data()['status'], 'waiting');
    expect(docs.single.data()['hostId'], 'host-id');
    h.leave();
  });

  test('로그인·점유가 끝나기 전에 나가면 방을 만들지 않는다', () async {
    final fs = FakeFirebaseFirestore();
    final g = guest(fs);
    final f = expectLater(g.createRoom(Difficulty.beginner, RaceRule.speed),
        throwsA(MatchError.cancelled));
    g.leave();
    await f;
    expect((await fs.collection('matches').get()).docs, isEmpty);
  });

  group('끊기거나 끝내고 나간 상대', () {
    late FakeFirebaseFirestore fs;
    late _FakeRtdb db;
    late FirebaseMatchService h, g;
    late List<String> seen; // 게스트가 받은 신호

    Future<void> settle() => Future.delayed(const Duration(milliseconds: 60));

    setUp(() async {
      fs = FakeFirebaseFirestore();
      db = _FakeRtdb();
      FirebaseMatchService make(String id) => FirebaseMatchService(
            deviceIdOverride: id,
            firestore: fs,
            database: db,
            myName: id,
            myTitle: '',
            signIn: () async {},
            disconnectGrace: const Duration(milliseconds: 30),
          );
      h = make('h');
      g = make('g');
      final hosted = h.find(Difficulty.beginner, RaceRule.speed);
      await settle();
      await g.find(Difficulty.beginner, RaceRule.speed);
      await hosted;
      seen = [];
      g.onOpponent = (s) => seen.add(s.phase.key);
      g.onOpponentLeft = () => seen.add('left');
      h.beginRace();
      await settle();
    });
    tearDown(() {
      h.leave();
      g.leave();
    });

    test('이기고 나간 상대는 나감보다 승리가 먼저 온다', () async {
      h.report(progress: 1, phase: RacerPhase.won, elapsed: 9, score: 0);
      h.leave();
      await settle();
      g.beginRace(); // 그동안 신호를 못 받았다
      await settle();
      expect(seen, ['won', 'left']);
    });

    test('겨루다 나간 상대는 나감만 온다', () async {
      g.beginRace();
      await settle();
      seen.clear();
      h.leave();
      await settle();
      expect(seen, ['left']);
    });

    test('내가 오래 끊겨 상대가 이기고 방을 지웠으면 승리로 온다', () async {
      g.beginRace();
      await settle();
      seen.clear();
      db.drop('g');
      await settle();
      h.leave();
      await settle();
      expect(seen, ['won', 'left']);
    });

    test('스피드: 지뢰를 밟고 지켜보는 상대가 있으면 나가도 방을 지우지 않는다', () async {
      g.beginRace();
      await settle();
      g.report(progress: .3, phase: RacerPhase.lost, elapsed: 5, score: 0);
      await settle();
      seen.clear();
      h.leave();
      await settle();
      expect(seen, ['left'], reason: '진 것(won)으로 오면 안 된다');
      g.leave(); // 마지막 사람이 치운다
      await settle();
      expect((await fs.collection('matches').get()).docs, isEmpty);
    });

    test('스피드: 밟고 지켜보는 동안 상대가 끊긴 것도 안다', () async {
      g.beginRace();
      await settle();
      g.report(progress: .3, phase: RacerPhase.lost, elapsed: 5, score: 0);
      await settle();
      seen.clear();
      db.drop('h');
      await settle();
      expect(seen, ['left']);
    });

    test('스피드: 결과를 알리고 바로 나가도 지켜보던 상대가 그 결과를 받는다', () async {
      h.report(progress: .3, phase: RacerPhase.lost, elapsed: 5, score: 0);
      await settle();
      g.beginRace();
      await settle();
      final got = <(String, double)>[];
      h.onOpponent = (s) => got.add((s.phase.key, s.progress));
      g.report(progress: .25, phase: RacerPhase.lost, elapsed: 9, score: 0);
      g.leave();
      await settle();
      expect(got.last, ('lost', .25));
    });

    for (final waitFirst in [true, false]) {
      test('앱이 꺼진 상대와는 다시 하기를 기다리지 않는다(기다리는 중=$waitFirst)', () async {
        g.beginRace();
        await settle();
        if (!waitFirst) {
          db.drop('g');
          await settle();
        }
        final again = expectLater(
            h.rematch().timeout(const Duration(seconds: 1)),
            throwsA(MatchError.opponentLeft));
        if (waitFirst) {
          await settle();
          db.drop('g');
        }
        await again;
      });
    }

    test('터진 지뢰는 누가 터뜨렸는지 함께 간다(예전 앱의 true는 상대 것)', () async {
      g.leave();
      h.leave();
      final code = Completer<String>();
      h.onRoomCode = code.complete;
      final hosted = h.createRoom(Difficulty.beginner, RaceRule.score);
      await g.joinRoom(await code.future);
      await hosted;
      SharedBoardState? hb, gb;
      h.onRemoteBoard = (b) => hb = b;
      g.onRemoteBoard = (b) => gb = b;
      h.beginRace();
      g.beginRace();
      await settle();
      h.pushReveal([], [3]);
      g.pushReveal([], [4]);
      await settle();
      expect([hb!.exploded, hb!.myExploded], [[3, 4], [3]]);
      expect([gb!.exploded, gb!.myExploded], [[3, 4], [4]]);
      // 깃발 빼기: 깃발과 점수 기록이 한 번에 간다.
      final path = db.values.keys.firstWhere(RegExp(r'/r\d+$').hasMatch);
      db.put(path, {'flags': {'9': 'g'}});
      await settle();
      expect([hb!.oppFlags, gb!.myFlags], [[9], [9]]);
      h.pushFlagRemoval(9);
      h.pushFlagRemoval(9);
      await settle();
      expect([hb!.oppFlags, hb!.myRemoved, hb!.oppRemoved], [isEmpty, [9, 9], isEmpty]);
      expect([gb!.myFlags, gb!.myRemoved, gb!.oppRemoved], [isEmpty, isEmpty, [9, 9]]);
      db.put(path, {'exploded': {'5': true}});
      await settle();
      expect([hb!.exploded, hb!.myExploded], [[5], isEmpty]);
    });

    test('접속해 있는 상대와는 다시 하기가 된다', () async {
      g.beginRace();
      await settle();
      final a = h.rematch();
      await settle();
      final b = g.rematch();
      expect((await a).seed, (await b).seed);
    });
  });
}

/// 접속 표시(presence)와 보드 묶음 쓰기만 흉내 내는 RTDB — 값은 경로별로 하나씩.
class _FakeRtdb extends Fake implements FirebaseDatabase {
  final values = <String, Object?>{'.info/connected': true};
  final changes = StreamController<String>.broadcast(sync: true);
  int pushes = 0;

  void put(String path, Object? v) {
    values[path] = v;
    changes.add(path);
  }

  /// [id]의 앱이 꺼졌다 — 서버가 onDisconnect 값을 쓴다.
  void drop(String id) =>
      put(values.keys.firstWhere((k) => k.endsWith('presence/$id')), false);

  @override
  DatabaseReference ref([String? path]) => _FakeRef(this, path!);
}

class _FakeRef extends Fake implements DatabaseReference {
  _FakeRef(this.db, this.path);
  final _FakeRtdb db;
  @override
  final String path;

  @override
  DatabaseReference child(String p) => _FakeRef(db, '$path/$p');
  @override
  DatabaseReference push() => child('k${db.pushes++}');
  @override
  String get key => path.split('/').last;
  @override
  Stream<DatabaseEvent> get onValue async* {
    yield _FakeEvent(db.values[path]);
    yield* db.changes.stream
        .where((p) => p == path)
        .map((p) => _FakeEvent(db.values[p]));
  }

  @override
  Stream<DatabaseEvent> get onChildAdded => const Stream.empty();
  @override
  OnDisconnect onDisconnect() => _FakeOnDisconnect();
  @override
  Future<void> set(Object? value) async => db.put(path, value);
  @override
  Future<void> update(Map<String, Object?> value) async {
    final root = {...?db.values[path] as Map?};
    for (final e in value.entries) {
      final [node, idx] = e.key.split('/');
      root[node] = {...?root[node] as Map?, idx: e.value};
    }
    db.put(path, root);
  }

  @override
  Future<void> remove() async => db.put(path, null);
}

class _FakeOnDisconnect extends Fake implements OnDisconnect {
  @override
  Future<void> set(Object? value) async {}
  @override
  Future<void> cancel() async {}
}

class _FakeEvent extends Fake implements DatabaseEvent {
  _FakeEvent(this.value);
  final Object? value;
  @override
  DataSnapshot get snapshot => _FakeSnapshot(value);
}

class _FakeSnapshot extends Fake implements DataSnapshot {
  _FakeSnapshot(this.value);
  @override
  final Object? value;
}

// 나가기로 끝나는 대기(MatchError.cancelled)는 무시한다.
void unawaited(Future<void> f) => f.ignore();
