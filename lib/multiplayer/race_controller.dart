import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/game_model.dart';
import '../core/haptics.dart';
import '../core/local_store.dart';
import '../core/types.dart';
import 'multiplayer.dart';

enum RaceFlow { searching, starting, racing, finished }

/// 레이스 한 판 진행 — 로컬 GameModel + MatchService를 묶어 매칭→카운트다운→레이스→결과를
/// 담당한다. Swift RaceViewModel 이식(자리비움 항복·전적 기록 포함).
class RaceController extends ChangeNotifier {
  RaceController(this.service) {
    service.onRoomCode = (code) {
      roomCode = code;
      notifyListeners();
    };
    game.addListener(_onGameChanged);
    service.onOpponent = _handleOpponent;
    service.onOpponentLeft = _handleOpponentLeft;
    // 지뢰 대결/합동(공유 보드) 동기화
    game.onPushReveal = (safe, exploded) => service.pushReveal(safe, exploded);
    game.onPushFlag = (index, set) => service.pushFlag(index, set: set);
    game.onPushFlagRemoval = service.pushFlagRemoval;
    service.onRemoteBoard = (board) {
      if (result == null) game.applySharedState(board); // 끝난 판은 그대로 둔다
    };
    // 내 조작이 있으면 자리비움 타이머 리셋
    game.onLocalAction = _registerActivity;
    final store = LocalStore.maybeShared;
    if (store != null) {
      // 자동깃발·레이더: 보유 인벤토리에서 채우고 쓸 때마다 영구 차감(봇은 미연결=0).
      game.autoFlagSupplier = () => store.ownedFlags;
      game.onConsumeAutoFlag = () => store.consumeFlag();
      game.radarSupplier = () => store.ownedRadars;
      game.onConsumeRadar = () => store.consumeRadar();
      // 황금지뢰를 깃발로 발견하면 개당 코인 보상
      game.onGoldenMineFound = () {
        store.awardGoldenMine();
        Haptics.success();
      };
    }
  }

  final GameModel game = GameModel();
  final MatchService service;

  RaceFlow flow = RaceFlow.searching;
  int startCountdown = 3;
  OpponentStatus opponent = OpponentStatus();
  RaceResult? result;

  /// 이번 판에 받은 보상 코인(결과 카드 표시용).
  int earnedCoins = 0;
  bool opponentLeft = false;
  MatchInfo? match;
  String? roomCode;
  MatchError? failure;
  bool rematching = false;
  bool afkWarning = false; // 자리비움 경고 배너
  int afkRemaining = 0; // 항복까지 남은 초
  bool shouldExit = false; // 자리비움 항복 등으로 화면을 닫아야 할 때

  /// 스피드: 한 사람이 지뢰를 밟은 뒤 남은 초. 그런 때가 아니면 null.
  int? get suddenLeft => _suddenTimer == null ? null : max(_suddenLeft, 0);

  /// 스피드: 내가 먼저 지뢰를 밟아 상대를 지켜보는 중인지.
  bool get watching => suddenLeft != null && game.state == GameState.lost;

  RaceMode _mode = RaceMode.quick(Difficulty.beginner, RaceRule.speed);
  GameState _lastState = GameState.ready;
  DateTime _lastReport = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _countdown;
  Timer? _scoreTimer;

  // ── 진행률/점수 (Swift RaceViewModel 이식) ──
  double get myProgress {
    final total = game.rows * game.cols - game.difficulty.mineCount;
    if (total <= 0) return 0;
    var opened = 0;
    for (final row in game.grid) {
      for (final c in row) {
        if (c.isRevealed && !c.isMine) opened++;
      }
    }
    return (opened / total).clamp(0, 1);
  }

  int get myScore => game.rule == RaceRule.score ? game.myDuelScore : game.score;
  int get opponentScore =>
      game.rule == RaceRule.score ? game.oppDuelScore : opponent.score;

  double _mineRatio(int mines) {
    final total = game.difficulty.mineCount;
    if (total <= 0) return 0;
    return (mines / total).clamp(0, 1);
  }

  /// 지뢰 대결에서 화면에 보이는 수 — 하는 동안은 꽂은 깃발 수에 이미 드러난 점수
  /// (상대가 터뜨린 지뢰, 깃발 빼기)를 더한 값, 끝나면 진짜 점수.
  /// (하는 동안 점수를 보이면 꽂았다 빼 보는 것만으로 지뢰인지 알 수 있다)
  int get myShownScore => result == null
      ? game.myFlagCount + game.myBonus + game.myRemovalScore
      : myScore;
  int get opponentShownScore => result == null
      ? game.oppFlagCount + game.oppBonus + game.oppRemovalScore
      : opponentScore;

  double get myBarProgress =>
      game.rule == RaceRule.score ? _mineRatio(myShownScore) : myProgress;
  double get opponentBarProgress => game.rule == RaceRule.score
      ? _mineRatio(opponentShownScore)
      : opponent.progress;

  // ── 시작 ──
  void start(RaceMode mode) {
    _mode = mode;
    flow = RaceFlow.searching;
    result = null;
    opponentLeft = false;
    afkWarning = false;
    shouldExit = false;
    roomCode = null;
    failure = null;
    opponent = OpponentStatus();
    notifyListeners();
    _matchInfo(mode).then((info) {
      if (_disposed) return;
      match = info;
      game.difficulty = info.difficulty;
      _beginStartCountdown(info);
    }).catchError((Object e) {
      if (_disposed || e == MatchError.cancelled) return;
      failure = MatchError.from(e, mode.kind);
      notifyListeners();
    });
  }

  Future<MatchInfo> _matchInfo(RaceMode mode) {
    switch (mode.kind) {
      case RaceModeKind.quick:
      case RaceModeKind.bot:
        return service.find(mode.difficulty!, mode.rule);
      case RaceModeKind.host:
        return service.createRoom(mode.difficulty!, mode.rule);
      case RaceModeKind.join:
        return service.joinRoom(mode.code!);
    }
  }

  void _beginStartCountdown(MatchInfo info) {
    _countdown?.cancel();
    flow = RaceFlow.starting;
    startCountdown = 3;
    Haptics.tap();
    notifyListeners();
    _countdown = Timer.periodic(const Duration(milliseconds: 800), (t) {
      startCountdown -= 1;
      if (startCountdown <= 0) {
        t.cancel();
        _beginRace(info);
      } else {
        Haptics.tap();
      }
      notifyListeners();
    });
  }

  void _beginRace(MatchInfo info) {
    if (flow != RaceFlow.starting) return;
    game.startSeededGame(
      info.seed,
      safeR: info.safeR,
      safeC: info.safeC,
      rule: info.rule,
      shared: info.rule.sharesBoard,
    );
    _lastState = game.state;
    flow = RaceFlow.racing;
    service.beginRace();
    _startAfkTimer();
    notifyListeners();
  }

  // ── 재대결 ──
  /// "다시하기". 코드로 만난 상대(host/join)는 같은 상대와 자동 재대결하고,
  /// 랜덤/봇은 새 상대를 찾는다.
  void rematch() {
    if (_mode.kind == RaceModeKind.host || _mode.kind == RaceModeKind.join) {
      _startRematch();
    } else {
      service.leave();
      start(_mode);
    }
  }

  void _startRematch() {
    flow = RaceFlow.searching;
    rematching = true;
    result = null;
    opponentLeft = false;
    afkWarning = false;
    shouldExit = false;
    roomCode = null;
    failure = null;
    opponent = OpponentStatus();
    notifyListeners();
    service.rematch().then((info) {
      if (_disposed) return;
      match = info;
      rematching = false;
      game.difficulty = info.difficulty;
      _beginStartCountdown(info);
    }).catchError((Object e) {
      if (_disposed) return;
      rematching = false;
      if (e != MatchError.cancelled) {
        failure = e is MatchError ? e : MatchError.opponentLeft;
      }
      notifyListeners();
    });
  }

  void leave() {
    _countdown?.cancel();
    _scoreTimer?.cancel();
    _stopSudden();
    _stopAfkTimer();
    service.leave();
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _countdown?.cancel();
    _scoreTimer?.cancel();
    _suddenTimer?.cancel();
    _afkTimer?.cancel();
    game.removeListener(_onGameChanged);
    game.dispose();
    super.dispose();
  }

  // ── 로컬 게임 변화 ──
  void _onGameChanged() {
    notifyListeners();
    _reportProgress();
    if (game.state != _lastState) {
      _lastState = game.state;
      _handleLocal(game.state);
    }
    if (suddenLeft != null) _winIfAhead();
  }

  void _handleLocal(GameState state) {
    if (!isRacing) return;
    if (state == GameState.won) {
      if (game.rule == RaceRule.score) {
        _settleScore();
      } else {
        _reportWon();
        _finish(RaceResult.win);
      }
    } else if (state == GameState.lost) {
      service.report(
          progress: myProgress,
          phase: RacerPhase.lost,
          elapsed: game.elapsed,
          score: myScore);
      if (game.rule != RaceRule.speed) {
        _finish(RaceResult.lose);
      } else if (opponent.phase == RacerPhase.lost) {
        _finish(_compare(myProgress, opponent.progress));
      } else {
        _startSudden(); // 상대가 내 진행도를 넘는지 지켜본다
      }
    }
  }

  // ── 스피드: 한 사람이 지뢰를 밟은 뒤 [suddenSeconds]초 ──
  // 결과는 남은 사람이 정한다: 상대 진행도를 넘으면 won, 시간이 다 되거나 자기도 밟으면 lost를
  // 마지막 진행도와 함께 알리고, 먼저 밟은 사람은 그 알림으로 같은 결과를 낸다.
  Timer? _suddenTimer;
  int _suddenLeft = 0;
  DateTime _suddenStart = DateTime.now();

  /// 남은 사람의 알림이 끝내 안 올 때 먼저 밟은 사람이 더 기다려 주는 시간(초).
  static const _suddenGrace = 10;

  @visibleForTesting
  static DateTime Function() now = DateTime.now;

  void _startSudden() {
    if (_suddenTimer != null || !isRacing) return;
    _stopAfkTimer();
    _suddenLeft = suddenSeconds;
    _suddenStart = now();
    _suddenTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _suddenLeft--;
      _checkSudden();
    });
    notifyListeners();
  }

  void _stopSudden() {
    _suddenTimer?.cancel();
    _suddenTimer = null;
  }

  /// 앱이 멈춰 있던 동안에도 15초는 흐른다. 먼저 밟은 사람은 밀린 알림을 받을 틈을 더 둔다.
  void _resyncSudden() {
    final left = suddenSeconds - now().difference(_suddenStart).inSeconds;
    _suddenLeft = max(left, 0);
    _checkSudden();
  }

  void _checkSudden() {
    if (watching) {
      if (_suddenLeft > -_suddenGrace) return notifyListeners();
      // 상대가 답이 없다 — 마지막으로 들은 진행도로 정하고, 돌아온 상대도 알 수 있게 알려 둔다.
      if (opponent.progress > myProgress) return _finish(RaceResult.lose);
      _reportWon(progress: myProgress);
      return _finish(RaceResult.win);
    }
    if (_suddenLeft > 0) return notifyListeners();
    service.report(
        progress: myProgress,
        phase: RacerPhase.lost,
        elapsed: game.elapsed,
        score: myScore);
    _finish(_compare(myProgress, opponent.progress));
  }

  /// 상대가 지뢰를 밟고 멈춘 진행도를 넘었으면 바로 이긴다.
  void _winIfAhead() {
    if (!isRacing || watching || myProgress <= opponent.progress) return;
    _reportWon(progress: myProgress);
    _finish(RaceResult.win);
  }

  void _reportWon({double progress = 1}) => service.report(
      progress: progress,
      phase: RacerPhase.won,
      elapsed: game.elapsed,
      score: myScore);

  /// 지뢰 대결: 다 찾은 보드가 양쪽에서 같아진 뒤에 점수를 센다. 상대의 마지막 깃발이
  /// 늦게 오거나 같은 칸에 함께 꽂았을 수 있어, 내 동작이 서버에 닿고 1초 더 기다린다.
  Future<void> _settleScore() async {
    await service.boardSynced();
    if (_disposed) return;
    _scoreTimer?.cancel();
    _scoreTimer = Timer(const Duration(seconds: 1), () {
      if (_isSettling) _finishByScore();
    });
  }

  /// 지뢰를 다 찾고 점수를 확정하기 직전인지.
  bool get _isSettling =>
      isRacing &&
      game.rule == RaceRule.score &&
      game.state == GameState.won;

  void _finishByScore({bool leaving = false}) {
    _reportWon();
    _finish(_compare(myScore, opponentScore), leaving: leaving);
  }

  RaceResult _compare(num mine, num opp) {
    if (mine > opp) return RaceResult.win;
    if (mine < opp) return RaceResult.lose;
    return RaceResult.draw;
  }

  void _reportProgress() {
    if (flow != RaceFlow.racing || result != null) return;
    if (game.state == GameState.lost) return; // 밟은 결과를 '하는 중'으로 덮지 않는다
    final now = DateTime.now();
    // 남은 15초 동안은 마지막 진행도까지 상대가 알 수 있게 줄이지 않고 보낸다.
    if (suddenLeft == null &&
        now.difference(_lastReport) < const Duration(milliseconds: 500)) {
      return;
    }
    _lastReport = now;
    service.report(
        progress: myProgress,
        phase: RacerPhase.playing,
        elapsed: game.elapsed,
        score: myScore);
  }

  void _handleOpponent(OpponentStatus status) {
    opponent = status;
    notifyListeners();
    if (!isRacing) return;
    if (game.rule == RaceRule.coop) return; // 합동은 공유 보드로 판정
    if (game.rule == RaceRule.speed && status.phase == RacerPhase.lost) {
      if (game.state == GameState.lost) {
        _finish(_compare(myProgress, status.progress));
      } else {
        _startSudden();
        _winIfAhead();
      }
      return;
    }
    if (status.phase != RacerPhase.won) return;
    // 보드를 다 풀지 않고 이겼다 = 내가 오래 끊긴 사이 부전승(_handleOpponentLeft).
    if (game.rule == RaceRule.speed || status.progress < 1) {
      _finish(RaceResult.lose);
      return;
    }
    // 지뢰 대결은 공유 보드로 정한다. 보드가 끝내 안 오면 상대가 알린 점수로 끝낸다.
    if (_isSettling) return;
    _scoreTimer?.cancel();
    _scoreTimer = Timer(const Duration(seconds: 10), () {
      if (isRacing) _finish(_compare(myScore, status.score));
    });
  }

  void _handleOpponentLeft() {
    if (!isRacing) return;
    if (opponent.phase == RacerPhase.won) {
      // 끝내고 나간 상대 — 합동은 함께 성공, 지뢰 대결은 보드가 도착하면 점수로 정한다.
      if (game.rule == RaceRule.coop) _finish(RaceResult.win);
      return;
    }
    opponentLeft = true;
    if (game.rule == RaceRule.coop) {
      _finish(RaceResult.lose);
    } else {
      // 끊겼던 상대가 돌아오면 졌다는 걸 알 수 있게 알려 둔다.
      _reportWon(progress: 0);
      _finish(RaceResult.win);
    }
  }

  // ── 자리비움(AFK) 항복 ──
  // 1분 동안 화면을 만지지 않으면 안내가 뜨고, 그로부터 10초가 지나면 항복(패배) 후 나간다.
  Timer? _afkTimer;
  DateTime _lastActivity = DateTime.now();
  static const _afkWarnSeconds = 60;
  static const _afkForfeitSeconds = 70;

  void _startAfkTimer() {
    _lastActivity = now();
    afkWarning = false;
    _afkTimer?.cancel();
    _afkTimer = Timer.periodic(const Duration(seconds: 1), (_) => _checkAfk());
  }

  void _stopAfkTimer() {
    _afkTimer?.cancel();
    _afkTimer = null;
    afkWarning = false;
  }

  void _registerActivity() {
    _lastActivity = now();
    if (afkWarning) {
      afkWarning = false;
      notifyListeners();
    }
  }

  /// 화면을 만졌다(판을 밀거나 확대한 것도) — 자리비움 시계를 처음부터 다시 센다.
  void stayActive() => _registerActivity();

  /// 앱이 백그라운드↔포그라운드로 전환될 때 — 백그라운드에 있던 시간은 자리비움으로 세지 않는다.
  void setSceneActive(bool active) {
    if (flow != RaceFlow.racing || result != null) return;
    if (suddenLeft != null) {
      if (active) _resyncSudden();
      return;
    }
    if (active) {
      _startAfkTimer();
    } else {
      _stopAfkTimer();
    }
    notifyListeners();
  }

  void _checkAfk() {
    if (flow != RaceFlow.racing || result != null) {
      _stopAfkTimer();
      return;
    }
    final idle = now().difference(_lastActivity).inMilliseconds / 1000;
    if (idle >= _afkForfeitSeconds) {
      forfeit();
    } else if (idle >= _afkWarnSeconds) {
      afkRemaining = (_afkForfeitSeconds - idle).ceil().clamp(0, 999);
      afkWarning = true;
      notifyListeners();
    }
  }

  /// 겨루는 중인지 — 이때 나가면 [forfeit]로 패배가 남는다.
  bool get isRacing =>
      flow == RaceFlow.racing && result == null && !shouldExit;

  /// 자리비움·나가기: 패배로 기록하고 매치에서 나간 뒤(상대 부전승) 화면을 닫는다.
  void forfeit() {
    if (!isRacing) return;
    _stopAfkTimer();
    _stopSudden();
    if (_isSettling) {
      _finishByScore(leaving: true); // 이미 다 찾은 판은 나가도 점수대로
    } else {
      _record(RaceResult.lose);
    }
    service.leave();
    shouldExit = true;
    notifyListeners();
  }

  /// 대전 전적(승/패/무) 누적 — 합동은 함께 푸는 판이라 세지 않는다.
  void _record(RaceResult r) {
    if (game.rule != RaceRule.coop) LocalStore.maybeShared?.recordRace(r);
  }

  void _finish(RaceResult r, {bool leaving = false}) {
    _stopAfkTimer();
    _stopSudden();
    _scoreTimer?.cancel();
    result = r;
    flow = RaceFlow.finished;
    _record(r);
    // 협동 실패와, 결과 창을 보지 않고 나가며 진 판은 코인이 없다.
    final unpaid =
        r == RaceResult.lose && (leaving || game.rule == RaceRule.coop);
    earnedCoins = unpaid
        ? 0
        : LocalStore.maybeShared?.awardMultiReward(r,
                bot: _mode.kind == RaceModeKind.bot) ??
            0;
    switch (r) {
      case RaceResult.win:
        Haptics.success();
      case RaceResult.lose:
        Haptics.error();
      case RaceResult.draw:
        Haptics.warning();
    }
    notifyListeners();
  }
}
