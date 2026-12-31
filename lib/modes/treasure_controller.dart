import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/board.dart';
import '../core/haptics.dart';
import '../core/local_store.dart';
import '../core/types.dart';
import '../multiplayer/multiplayer.dart';
import 'treasure_model.dart';

enum TreasureFlow { searching, racing, finished }

/// 보물찾기 "같은 보드 레이스" 진행 — Swift TreasureRaceViewModel 이식.
/// 로컬 TreasureModel(51×51) + MatchService: 매칭→레이스→결과.
/// 양쪽이 같은 시드·반대 꼭짓점(호스트=좌상단, 게스트=우하단)에서 출발해 중앙 💎를 먼저 열면 승.
class TreasureController extends ChangeNotifier {
  TreasureController(this.service) : game = TreasureModel(size: 51) {
    game.addListener(_onChange);
    service.onRoomCode = (c) {
      roomCode = c;
      notifyListeners();
    };
    service.onOpponent = _handleOpponent;
    service.onOpponentLeft = _handleOpponentLeft;
    // 공유 보드: 내가 연 칸/터뜨린 지뢰를 상대에게, 상대 동작을 내 보드에.
    game.onPushReveal = (safe, exp) => service.pushReveal(safe, exp);
    service.onRemoteBoard = (b) => game.applyRemote(b);
    final store = LocalStore.maybeShared;
    if (store != null) {
      game.autoFlagSupplier = () => store.ownedFlags;
      game.onConsumeAutoFlag = () => store.consumeFlag();
      game.onGoldenMineFound = () {
        store.awardGoldenMine();
        Haptics.success();
      };
    }
  }

  final TreasureModel game;
  final MatchService service;

  TreasureFlow flow = TreasureFlow.searching;

  /// 상대가 직접 알려 준 값 — 공유 보드로는 둘 다 연 칸을 누가 열었는지 알 수 없다.
  double opponentProgress = 0;
  RaceResult? result;

  /// 이번 판에 받은 보상 코인(결과 카드 표시용).
  int earnedCoins = 0;
  String? roomCode;
  MatchError? failure;
  bool rematching = false;
  String opponentName = '상대';
  String opponentTitle = '';
  bool opponentLeft = false;

  RaceMode _mode = RaceMode.quick(Difficulty.beginner, RaceRule.speed);
  GameState _lastState = GameState.ready;
  Timer? _reportTimer;
  double _sentProgress = -1;
  bool _disposed = false;
  bool _left = false;

  void start(RaceMode mode) {
    _mode = mode;
    flow = TreasureFlow.searching;
    result = null;
    roomCode = null;
    failure = null;
    opponentLeft = false;
    notifyListeners();
    _matchInfo(mode).then(_begin).catchError((Object e) {
      if (_disposed || e == MatchError.cancelled) return;
      failure = MatchError.from(e, mode.kind);
      notifyListeners();
    });
  }

  // 보물찾기는 보드가 고정(size 51)이라 difficulty/rule은 placeholder — 시드만 사용한다.
  Future<MatchInfo> _matchInfo(RaceMode mode) {
    switch (mode.kind) {
      case RaceModeKind.host:
        return service.createRoom(Difficulty.beginner, RaceRule.speed);
      case RaceModeKind.join:
        return service.joinRoom(mode.code!);
      case RaceModeKind.quick:
      case RaceModeKind.bot:
        return service.find(Difficulty.beginner, RaceRule.speed);
    }
  }

  void _begin(MatchInfo info) {
    if (_disposed) return;
    opponentName = info.opponentName;
    opponentTitle = info.opponentTitle;
    rematching = false;
    // 같은 시드 + 반대 꼭짓점으로 공유 보드 시작
    game.startShared(seed: info.seed, asHost: info.isHost);
    _lastState = game.state;
    flow = TreasureFlow.racing;
    opponentProgress = 0;
    _sentProgress = -1;
    service.beginRace();
    _reportProgress(); // 출발 구석에서 연 만큼
    notifyListeners();
  }

  /// "다시하기". 코드로 만난 상대(host/join)는 같은 상대와 재대결, 랜덤은 새 상대를 찾는다.
  void rematch() {
    if (_mode.kind == RaceModeKind.host || _mode.kind == RaceModeKind.join) {
      flow = TreasureFlow.searching;
      rematching = true;
      result = null;
      roomCode = null;
      failure = null;
      opponentLeft = false;
      notifyListeners();
      service.rematch().then(_begin).catchError((Object e) {
        if (_disposed) return;
        rematching = false;
        if (e != MatchError.cancelled) {
          failure = e is MatchError ? e : MatchError.opponentLeft;
        }
        notifyListeners();
      });
    } else {
      service.leave();
      start(_mode);
    }
  }

  /// 화면을 닫을 때 — 그 뒤에 온 소식으로는 결과도 코인도 생기지 않는다.
  void leave() {
    _left = true;
    _reportTimer?.cancel();
    service.leave();
  }

  void _onChange() {
    if (_disposed) return;
    notifyListeners();
    _reportProgress();
    if (game.state != _lastState) {
      _lastState = game.state;
      _handleLocal(game.state);
    }
  }

  void _handleLocal(GameState state) {
    if (flow != TreasureFlow.racing || result != null) return;
    if (state == GameState.won) {
      service.report(
          progress: 1, phase: RacerPhase.won, elapsed: game.elapsed, score: 0);
      _finish(RaceResult.win); // 보물을 먼저 열면 승
    } else if (state == GameState.lost && game.failedByMines) {
      // 지뢰를 너무 많이 밟아 자멸 → 상대에게 알리고 패배.
      service.report(
          progress: game.progress,
          phase: RacerPhase.lost,
          elapsed: game.elapsed,
          score: 0);
      _finish(RaceResult.lose);
    }
  }

  /// 바뀐 진행도를 0.5초에 한 번까지 보낸다. 그사이 바뀐 마지막 값도 빠뜨리지 않는다.
  void _reportProgress() {
    if (flow != TreasureFlow.racing || result != null) return;
    if (_reportTimer?.isActive ?? false) return;
    if (_sendProgress()) {
      _reportTimer = Timer(const Duration(milliseconds: 500), _reportProgress);
    }
  }

  bool _sendProgress() {
    final p = game.progress;
    if (p == _sentProgress) return false;
    _sentProgress = p;
    service.report(
        progress: p,
        phase: RacerPhase.playing,
        elapsed: game.elapsed,
        score: 0);
    return true;
  }

  void _handleOpponent(OpponentStatus status) {
    // 줄어드는 일이 없는 값이다(0으로 오는 건 방이 사라졌거나 상대가 다시하기를 누른 것).
    opponentProgress = max(opponentProgress, status.progress);
    notifyListeners();
    if (flow != TreasureFlow.racing || result != null) return;
    // 판이 끝난다 — 아직 안 보낸 내 마지막 진행도를 먼저 알린다.
    if (status.phase != RacerPhase.playing) _sendProgress();
    if (status.phase == RacerPhase.won) {
      _finish(RaceResult.lose); // 상대가 먼저 보물 발견 → 패
    } else if (status.phase == RacerPhase.lost) {
      _finish(RaceResult.win); // 상대가 지뢰 5번 밟고 자멸 → 승
    }
  }

  void _handleOpponentLeft() {
    if (flow != TreasureFlow.racing || result != null) return;
    opponentLeft = true;
    // 끊겼던 상대가 돌아오면 졌다는 걸 알 수 있게 알려 둔다.
    service.report(
        progress: game.progress,
        phase: RacerPhase.won,
        elapsed: game.elapsed,
        score: 0);
    _finish(RaceResult.win); // 상대 이탈 → 부전승
  }

  void _finish(RaceResult r) {
    if (_left) return;
    _reportTimer?.cancel();
    result = r;
    flow = TreasureFlow.finished;
    earnedCoins = LocalStore.maybeShared?.awardMultiReward(r) ?? 0;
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

  @override
  void dispose() {
    _disposed = true;
    _reportTimer?.cancel();
    game.removeListener(_onChange);
    game.dispose();
    super.dispose();
  }
}
