import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/core/game_model.dart';
import 'package:mine_app/core/local_store.dart';
import 'package:mine_app/core/types.dart';
import 'package:mine_app/modes/coop_controller.dart';
import 'package:mine_app/modes/treasure_controller.dart';
import 'package:mine_app/modes/treasure_model.dart';
import 'package:mine_app/multiplayer/bot_match_service.dart';
import 'package:mine_app/multiplayer/multiplayer.dart';
import 'package:mine_app/multiplayer/race_controller.dart';
import 'package:mine_app/multiplayer/versus_screen.dart';

import 'prefs_helper.dart';

/// 두 사람이 한 방에 있는 것처럼 컨트롤러 둘을 메모리에서 잇는 가짜 서비스.
/// FirebaseMatchService와 같은 계약: report→상대 onOpponent, 공유 보드(RTDB)는
/// 방 하나의 상태를 양쪽에 통째로 다시 보내고(myFlags/oppFlags는 받는 쪽 기준), leave→상대 onOpponentLeft.
class _Room {
  _Room(this.seed);
  final int seed;
  Difficulty difficulty = Difficulty.beginner;
  RaceRule rule = RaceRule.speed;
  final reveal = <int>{};
  final exploded = <int, String>{}, flags = <int, String>{}; // 칸 → 한 사람
  final removed = <(String, int)>[]; // (뺀 사람, 칸)

  /// 공유 보드(RTDB)가 상태 보고(Firestore)보다 늦게 도착하는 만큼.
  Duration boardDelay = Duration.zero;
  late _Link a, b;
}

class _Link extends MatchService {
  _Link(this.room, this.id, this.isHost);
  final _Room room;
  final String id;
  final bool isHost;
  bool left = false;
  _Link get other => identical(room.a, this) ? room.b : room.a;

  MatchInfo _info() => MatchInfo(
        seed: room.seed,
        difficulty: room.difficulty,
        safeR: room.difficulty.rows ~/ 2,
        safeC: room.difficulty.cols ~/ 2,
        opponentName: other.id,
        rule: room.rule,
        isHost: isHost,
      );

  @override
  Future<MatchInfo> find(Difficulty d, RaceRule r) => createRoom(d, r);
  @override
  Future<MatchInfo> createRoom(Difficulty d, RaceRule r) {
    room
      ..difficulty = d
      ..rule = r;
    return Future.value(_info());
  }

  @override
  Future<MatchInfo> joinRoom(String code) => Future.value(_info());
  @override
  Future<MatchInfo> rematch() => Future.value(_info());
  @override
  void beginRace() {}

  @override
  void report(
      {required double progress,
      required RacerPhase phase,
      required int elapsed,
      required int score}) {
    if (left) return;
    final s = OpponentStatus(
        progress: progress, phase: phase, elapsed: elapsed, score: score);
    Future.microtask(() => other.onOpponent?.call(s));
  }

  void _emit() {
    for (final l in [room.a, room.b]) {
      final s = SharedBoardState(
        revealed: room.reveal.toList(),
        exploded: room.exploded.keys.toList(),
        myExploded: [
          for (final e in room.exploded.entries)
            if (e.value == l.id) e.key
        ],
        myFlags: [
          for (final e in room.flags.entries)
            if (e.value == l.id) e.key
        ],
        oppFlags: [
          for (final e in room.flags.entries)
            if (e.value != l.id) e.key
        ],
        myRemoved: [
          for (final (by, i) in room.removed)
            if (by == l.id) i
        ],
        oppRemoved: [
          for (final (by, i) in room.removed)
            if (by != l.id) i
        ],
      );
      Future.delayed(room.boardDelay, () => l.onRemoteBoard?.call(s));
    }
  }

  @override
  void pushReveal(List<int> safe, List<int> exp) {
    room.reveal.addAll(safe);
    for (final i in exp) {
      room.exploded[i] = id;
    }
    _emit();
  }

  @override
  void pushFlag(int index, {required bool set}) {
    set ? room.flags[index] = id : room.flags.remove(index);
    _emit();
  }

  @override
  void pushFlagRemoval(int index) {
    room.flags.remove(index);
    room.removed.add((id, index));
    _emit();
  }

  @override
  void pushPing(int index) => Future.microtask(() => other.onPing?.call(index));
  @override
  void pushFlagPenalty() => Future.microtask(() => other.onFlagPenalty?.call());

  @override
  void leave() {
    if (left) return;
    left = true;
    Future.microtask(() => other.onOpponentLeft?.call());
  }
}

/// 테스트 끝에 정리할 컨트롤러(남은 타이머가 있으면 testWidgets가 실패한다).
final _live = <ChangeNotifier>[];

void _mpTest(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    await body(tester);
    for (final c in _live) {
      switch (c) {
        case RaceController x:
          x.leave();
        case TreasureController x:
          x.leave();
        case CoopController x:
          x.leave();
      }
    }
    await tester.pump(const Duration(seconds: 6)); // 기절·핑·폭발 연출 타이머
    for (final c in _live) {
      c.dispose();
    }
    _live.clear();
    await tester.pump(const Duration(seconds: 2));
  });
}

(_Link, _Link) _pair(int seed) {
  final room = _Room(seed);
  room.a = _Link(room, 'A', true);
  room.b = _Link(room, 'B', false);
  return (room.a, room.b);
}

/// 지뢰찾기 대전 두 명을 같은 방에서 시작해 레이스 상태까지 진행.
Future<(RaceController, RaceController)> _race(
    WidgetTester tester, Difficulty d, RaceRule rule) async {
  final (la, lb) = _pair(4242);
  final a = RaceController(la), b = RaceController(lb);
  _live.addAll([a, b]);
  a.start(RaceMode.host(d, rule));
  await tester.pump();
  b.start(RaceMode.join('ROOM'));
  await tester.pump(const Duration(seconds: 3)); // 카운트다운
  expect(a.flow, RaceFlow.racing);
  expect(b.flow, RaceFlow.racing);
  return (a, b);
}

Iterable<(int, int)> _cells(GameModel g, bool Function(Cell) f) sync* {
  for (var r = 0; r < g.rows; r++) {
    for (var c = 0; c < g.cols; c++) {
      if (f(g.grid[r][c])) yield (r, c);
    }
  }
}

Future<void> _clearAll(WidgetTester tester, GameModel g) async {
  for (final (r, c) in _cells(g, (c) => !c.isMine).toList()) {
    if (g.state != GameState.playing) break;
    if (!g.grid[r][c].isRevealed) g.reveal(r, c);
  }
  await tester.pump(const Duration(milliseconds: 100));
}

/// 번지지 않는 숫자 칸을 [n]개 연다.
void _open(GameModel g, int n) {
  for (final (r, c)
      in _cells(g, (c) => !c.isMine && !c.isRevealed && c.adjacent > 0)
          .take(n)
          .toList()) {
    g.reveal(r, c);
  }
}

/// 지뢰를 밟는다.
void _step(GameModel g) {
  final (r, c) = _cells(g, (c) => c.isMine).first;
  g.reveal(r, c);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    mockSavedPrefs({});
    await LocalStore.init();
  });

  group('지뢰찾기 · 스피드', () {
    _mpTest('먼저 다 열면 승, 상대는 패', (tester) async {
      final (a, b) = await _race(tester, Difficulty.beginner, RaceRule.speed);
      await _clearAll(tester, a.game);
      expect(a.result, RaceResult.win);
      expect(b.result, RaceResult.lose);
    });

    // ── 한 사람이 지뢰를 밟은 뒤: 남은 사람에게 15초, 그 진행도를 넘으면 승 ──

    Future<(RaceController, RaceController)> speed(WidgetTester t) =>
        _race(t, Difficulty.beginner, RaceRule.speed);
    const tick = Duration(milliseconds: 100);

    _mpTest('밟아도 바로 지지 않고, 상대가 15초 안에 넘으면 패·승', (tester) async {
      final (w, l) = (LocalStore.shared.raceWins, LocalStore.shared.raceLosses);
      final (a, b) = await speed(tester);
      _open(a.game, 3);
      _step(a.game);
      await tester.pump(tick);
      expect((a.result, b.result), (null, null));
      expect((a.watching, b.watching), (true, false));
      expect((a.suddenLeft, b.suddenLeft), (15, 15));
      _open(b.game, 3); // 똑같은 만큼 — 아직 넘지 않았다
      await tester.pump(const Duration(seconds: 13));
      expect((a.result, b.result), (null, null));
      expect(b.suddenLeft, 2);
      _open(b.game, 1);
      await tester.pump(tick);
      expect((a.result, b.result), (RaceResult.lose, RaceResult.win));
      expect(a.opponent.progress, b.myProgress, reason: '마지막 진행도까지 간다');
      await tester.pump(const Duration(seconds: 40)); // 뒤늦게 또 세지 않는다
      expect((LocalStore.shared.raceWins, LocalStore.shared.raceLosses),
          (w + 1, l + 1));
    });

    _mpTest('밟는 순간 상대가 이미 더 앞섰으면 바로 끝난다', (tester) async {
      final (a, b) = await speed(tester);
      _open(b.game, 2);
      _step(a.game);
      await tester.pump(tick);
      expect((a.result, b.result), (RaceResult.lose, RaceResult.win));
    });

    _mpTest('뒤처진 채 시간이 끝나거나 밟으면 먼저 밟은 쪽이 승', (tester) async {
      for (final steps in [false, true]) {
        final (a, b) = await speed(tester);
        _open(a.game, 3);
        _step(a.game);
        await tester.pump(tick);
        _open(b.game, 2);
        if (steps) {
          _step(b.game);
        } else {
          await tester.pump(const Duration(seconds: 15));
        }
        await tester.pump(tick);
        expect((a.result, b.result), (RaceResult.win, RaceResult.lose));
      }
    });

    _mpTest('진행도가 똑같이 끝나면 무승부', (tester) async {
      for (final steps in [false, true]) {
        final (a, b) = await speed(tester);
        _step(a.game);
        await tester.pump(tick);
        steps ? _step(b.game) : await tester.pump(const Duration(seconds: 15));
        await tester.pump(tick);
        expect((a.result, b.result), (RaceResult.draw, RaceResult.draw));
      }
    });

    _mpTest('서로 모른 채 동시에 밟아도 결과가 맞는다', (tester) async {
      for (final (na, nb, ra, rb) in [
        (3, 1, RaceResult.win, RaceResult.lose),
        (1, 3, RaceResult.lose, RaceResult.win),
        (2, 2, RaceResult.draw, RaceResult.draw),
      ]) {
        final (a, b) = await speed(tester);
        _open(a.game, na);
        _open(b.game, nb);
        _step(a.game);
        _step(b.game);
        await tester.pump(tick);
        expect((a.result, b.result), (ra, rb));
      }
    });

    _mpTest('15초 사이 나가면 남은 쪽이 승', (tester) async {
      for (final stepperLeaves in [true, false]) {
        final (a, b) = await speed(tester);
        _open(a.game, 1);
        _step(a.game);
        await tester.pump(tick);
        (stepperLeaves ? a : b).forfeit();
        await tester.pump(tick);
        expect((stepperLeaves ? b : a).result, RaceResult.win);
        expect((stepperLeaves ? a : b).result, isNull);
      }
    });

    _mpTest('남은 쪽 소식이 끊기면 먼저 밟은 쪽이 기다리다 이긴다', (tester) async {
      final (a, b) = await speed(tester);
      _open(a.game, 1);
      b.service.onOpponent = null; // 밟은 소식이 b에게 닿지 않는다
      _step(a.game);
      await tester.pump(const Duration(seconds: 20));
      expect((a.result, a.suddenLeft), (null, 0));
      await tester.pump(const Duration(seconds: 6));
      expect(a.result, RaceResult.win);
    });

    _mpTest('앱을 내려 둬도 15초는 흐르고, 자리비움 알림은 안 뜬다', (tester) async {
      var clock = DateTime(2026);
      RaceController.now = () => clock;
      addTearDown(() => RaceController.now = DateTime.now);
      final (a, b) = await speed(tester);
      _open(a.game, 1);
      _step(a.game);
      await tester.pump(tick);
      for (final x in [a, b]) {
        x.setSceneActive(false);
        x.setSceneActive(true);
        expect((x.suddenLeft, x.afkWarning), (15, false));
      }
      b.setSceneActive(false);
      clock = clock.add(const Duration(seconds: 60));
      b.setSceneActive(true);
      await tester.pump(tick);
      expect((a.result, b.result), (RaceResult.win, RaceResult.lose));
    });

    _mpTest('봇: 내가 밟으면 봇이 15초 안에 넘는지로 정해진다', (tester) async {
      Future<RaceController> bot(Difficulty d) async {
        final a = RaceController(BotMatchService(rule: RaceRule.speed));
        _live.add(a);
        a.start(RaceMode.bot(d, RaceRule.speed));
        await tester.pump(const Duration(milliseconds: 1200));
        await tester.pump(const Duration(seconds: 3));
        return a;
      }

      // 시작하자마자 밟으면 봇이 따라잡고, 거의 다 열고 밟으면 못 따라잡는다.
      final a = await bot(Difficulty.beginner);
      _step(a.game);
      await tester.pump(const Duration(seconds: 25));
      expect(a.result, isNotNull);
      expect(a.result == RaceResult.lose, a.opponent.progress > a.myProgress);

      final b = await bot(Difficulty.expert);
      for (final (r, c) in _cells(b.game, (c) => !c.isMine).skip(1).toList()) {
        if (!b.game.grid[r][c].isRevealed) b.game.reveal(r, c);
        if (b.myProgress > .9) break;
      }
      _step(b.game);
      await tester.pump(const Duration(seconds: 14));
      expect(b.result, isNull);
      await tester.pump(const Duration(seconds: 2));
      expect(b.result, RaceResult.win);
    });

    _mpTest('내가 끊긴 사이 상대가 부전승했으면 돌아온 나는 패', (tester) async {
      final (a, b) = await _race(tester, Difficulty.beginner, RaceRule.speed);
      a.service.onOpponentLeft!(); // a에게는 b가 끊긴 것으로 보였다
      await tester.pump(const Duration(milliseconds: 100));
      expect((a.result, b.result), (RaceResult.win, RaceResult.lose));
    });

    _mpTest('상대가 나가면 부전승', (tester) async {
      final (a, b) = await _race(tester, Difficulty.beginner, RaceRule.speed);
      a.leave();
      await tester.pump(const Duration(milliseconds: 100));
      expect(b.result, RaceResult.win);
      expect(b.opponentLeft, isTrue);
    });
  });

  group('전적', () {
    (int, int) record() =>
        (LocalStore.shared.raceWins, LocalStore.shared.raceLosses);

    _mpTest('겨루다 나가면 패배로 남고, 끝난 뒤에는 더 남지 않는다', (tester) async {
      final (w, l) = record();
      final (a, b) = await _race(tester, Difficulty.beginner, RaceRule.score);
      a.forfeit();
      expect(record(), (w, l + 1));
      expect(a.shouldExit, isTrue);
      a.forfeit();
      await tester.pump(const Duration(milliseconds: 100));
      expect(b.result, RaceResult.win);
      expect(record(), (w + 1, l + 1));
    });

    _mpTest('합동은 이겨도 져도 나가도 전적에 안 남는다', (tester) async {
      final before = record();
      final (a, _) = await _race(tester, Difficulty.expert, RaceRule.coop);
      final (mr, mc) = _cells(a.game, (c) => c.isMine).first;
      a.game.reveal(mr, mc);
      await tester.pump(const Duration(milliseconds: 100));
      expect(a.result, RaceResult.lose);
      final (c, _) = await _race(tester, Difficulty.expert, RaceRule.coop);
      c.forfeit();
      await tester.pump(const Duration(milliseconds: 100));
      expect(record(), before);
    });

    testWidgets('X를 누르면 묻고, 나가기를 골라야 닫히며 패배로 남는다', (tester) async {
      final (w, l) = record();
      await tester.pumpWidget(MaterialApp(
          home: Builder(
              builder: (c) => TextButton(
                  onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(
                      builder: (_) => VersusScreen(
                          mode: RaceMode.bot(
                              Difficulty.beginner, RaceRule.speed)))),
                  child: const Text('시작')))));
      await tester.tap(find.text('시작'));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      final x = find.bySemanticsLabel('나가기').first;
      await tester.tap(x);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('계속하기'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(VersusScreen), findsOneWidget);
      expect(record(), (w, l));
      await tester.tap(x);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('나가기'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(VersusScreen), findsNothing);
      expect(find.text('시작'), findsOneWidget);
      expect(record(), (w, l + 1));
      await tester.pump(const Duration(seconds: 10));
    });
  });

  group('보상 코인', () {
    const tick = Duration(milliseconds: 100);
    int coins() => LocalStore.shared.coins;

    _mpTest('대전은 져도 10, 한 판에 한 번만', (tester) async {
      final (a, b) = await _race(tester, Difficulty.beginner, RaceRule.speed);
      final before = coins();
      _open(b.game, 2);
      _step(a.game);
      await tester.pump(tick);
      expect((a.earnedCoins, b.earnedCoins), (10, 20));
      // 끝난 뒤에 온 소식이나 나가기로 또 받지 않는다.
      a.service.onOpponent!(OpponentStatus(phase: RacerPhase.won));
      a.service.onOpponentLeft!();
      a.forfeit();
      await tester.pump(const Duration(seconds: 40));
      expect(coins(), before + 30);
    });

    _mpTest('봇에게 지면 5', (tester) async {
      final a = RaceController(BotMatchService(rule: RaceRule.speed));
      _live.add(a);
      a.start(RaceMode.bot(Difficulty.beginner, RaceRule.speed));
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pump(const Duration(seconds: 3));
      final before = coins();
      a.service.onOpponent!(
          OpponentStatus(progress: 1, phase: RacerPhase.won));
      expect((a.result, a.earnedCoins), (RaceResult.lose, 5));
      expect(coins(), before + 5);
    });

    _mpTest('중간에 나가거나 자리를 비우면 0', (tester) async {
      final (a, b) = await _race(tester, Difficulty.beginner, RaceRule.speed);
      final before = coins();
      a.forfeit(); // 나가기와 자리비움 항복이 함께 쓰는 길
      _step(a.game); // 화면이 닫히는 사이 눌러도
      await tester.pump(tick);
      expect((a.earnedCoins, b.earnedCoins), (0, 20));
      expect(coins(), before + 20);
    });

    _mpTest('지뢰 대결을 다 찾은 순간 나가면 전적은 점수대로, 진 코인은 0', (tester) async {
      final (a, b) = await _race(tester, Difficulty.beginner, RaceRule.score);
      final l = LocalStore.shared.raceLosses;
      for (final (r, c) in _cells(b.game, (c) => c.isMine).toList()) {
        b.game.toggleFlag(r, c);
      }
      await tester.pump(tick);
      expect((a.game.state, a.result), (GameState.won, null));
      a.forfeit();
      expect((a.result, a.earnedCoins), (RaceResult.lose, 0));
      expect(LocalStore.shared.raceLosses, l + 1);
    });

    _mpTest('지뢰찾기 협동 실패는 0', (tester) async {
      final (a, b) = await _race(tester, Difficulty.expert, RaceRule.coop);
      final before = coins();
      _step(a.game);
      await tester.pump(tick);
      expect((a.result, b.result), (RaceResult.lose, RaceResult.lose));
      expect((a.earnedCoins, b.earnedCoins), (0, 0));
      expect(coins(), before);
    });
  });

  group('지뢰찾기 · 지뢰 대결', () {
    _mpTest('지뢰를 모두 차지하면 끝 — 많이 찾은 쪽 승', (tester) async {
      final (a, b) = await _race(tester, Difficulty.beginner, RaceRule.score);
      for (final (r, c) in _cells(a.game, (c) => c.isMine).toList()) {
        a.game.toggleFlag(r, c);
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));
      expect(a.myScore, Difficulty.beginner.mineCount);
      expect(a.result, RaceResult.win);
      expect(b.result, RaceResult.lose);
      expect(b.opponentScore, Difficulty.beginner.mineCount);
    });

    _mpTest('하는 동안은 맞는 깃발과 틀린 깃발이 똑같이 보인다', (tester) async {
      final (a, b) = await _race(tester, Difficulty.beginner, RaceRule.score);
      final (mr, mc) = _cells(a.game, (c) => c.isMine).first;
      final (sr, sc) = _cells(a.game, (c) => !c.isMine && !c.isRevealed).first;
      for (final (r, c) in [(mr, mc), (sr, sc)]) {
        a.game.toggleFlag(r, c);
        await tester.pump(const Duration(milliseconds: 10));
        expect((a.myShownScore, b.opponentShownScore), (1, 1));
        expect(a.myBarProgress, 0.1);
        a.game.toggleFlag(r, c);
        await tester.pump(const Duration(milliseconds: 10));
        expect((a.myShownScore, b.opponentShownScore), (0, 0));
      }
      // 끝나면 틀린 깃발까지 셈한 진짜 점수가 나온다.
      a.game.toggleFlag(sr, sc);
      for (final (r, c) in _cells(a.game, (c) => c.isMine).toList()) {
        a.game.toggleFlag(r, c);
      }
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));
      expect((a.myShownScore, b.opponentShownScore), (9, 9));
    });

    _mpTest('반씩 찾으면 무승부', (tester) async {
      final (a, b) = await _race(tester, Difficulty.beginner, RaceRule.score);
      final mines = _cells(a.game, (c) => c.isMine).toList();
      for (var i = 0; i < mines.length; i++) {
        final (r, c) = mines[i];
        (i.isEven ? a : b).game.toggleFlag(r, c);
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));
      expect(a.result, RaceResult.draw);
      expect(b.result, RaceResult.draw);
    });

    /// 지뢰를 번갈아 차지해 마지막 [left]개만 남긴다.
    Future<List<(int, int)>> claimAllBut(WidgetTester tester, int left,
        RaceController a, RaceController b) async {
      final mines = _cells(a.game, (c) => c.isMine).toList();
      for (var i = 0; i < mines.length - left; i++) {
        final (r, c) = mines[i];
        (i.isEven ? a : b).game.toggleFlag(r, c);
        await tester.pump(const Duration(milliseconds: 10));
      }
      return mines.sublist(mines.length - left);
    }

    void delayBoard(RaceController a) =>
        (a.service as _Link).room.boardDelay = const Duration(milliseconds: 300);

    _mpTest('마지막 깃발이 늦게 도착해도 양쪽 결과가 같다', (tester) async {
      final (a, b) = await _race(tester, Difficulty.beginner, RaceRule.score);
      final [(r, c)] = await claimAllBut(tester, 1, a, b);
      delayBoard(a);
      b.game.toggleFlag(r, c); // 5:5
      await tester.pump(const Duration(milliseconds: 100));
      expect(a.result, isNull, reason: '마지막 깃발을 보기 전에 판정하면 안 된다');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect((a.myScore, a.opponentScore), (5, 5));
      expect((a.result, b.result), (RaceResult.draw, RaceResult.draw));
    });

    _mpTest('마지막 지뢰에 동시에 꽂아도 한 사람 것이 된다', (tester) async {
      final (a, b) = await _race(tester, Difficulty.beginner, RaceRule.score);
      final [(r, c)] = await claimAllBut(tester, 1, a, b);
      delayBoard(a);
      a.game.toggleFlag(r, c);
      b.game.toggleFlag(r, c);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(a.result, isNotNull);
      expect(b.result, isNotNull);
      expect(a.myScore + b.myScore, Difficulty.beginner.mineCount);
      expect((a.myScore, a.opponentScore), (b.opponentScore, b.myScore));
    });

    _mpTest('끝낸 상대가 바로 나가도 부전승이 아니라 점수로 정한다', (tester) async {
      final (a, b) = await _race(tester, Difficulty.beginner, RaceRule.score);
      for (final (r, c) in _cells(a.game, (c) => c.isMine).toList()) {
        a.game.toggleFlag(r, c);
      }
      delayBoard(a);
      await tester.pump(const Duration(milliseconds: 1500));
      a.leave();
      await tester.pump(const Duration(seconds: 2));
      expect((a.result, b.result), (RaceResult.win, RaceResult.lose));
    });

    _mpTest('봇과 겨뤄도 서로의 깃발이 남고 점수로 끝난다', (tester) async {
      final a = RaceController(BotMatchService(rule: RaceRule.score));
      _live.add(a);
      a.start(RaceMode.bot(Difficulty.beginner, RaceRule.score));
      for (var i = 0; i < 240 && a.game.oppFlagCount < 2; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(a.game.oppFlagCount, greaterThanOrEqualTo(2));
      final bot = a.game.oppFlagCount;
      final rest = _cells(a.game, (c) => c.isMine && !c.isFlagged && !c.isRevealed)
          .toList();
      for (final (r, c) in rest) {
        a.game.toggleFlag(r, c);
      }
      expect(a.game.oppFlagCount, bot, reason: '내 깃발을 꽂아도 봇 깃발은 남는다');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));
      expect(a.result, isNotNull);
      expect(a.myScore, rest.length + a.game.myBonus);
    });

    int near(GameModel g, int r, int c, FlagOwner who) => _cells(g, (x) => x.flagOwner == who)
        .where((p) => (p.$1 - r).abs() <= 1 && (p.$2 - c).abs() <= 1)
        .length;

    /// 아직 닫힌 칸을 [r],[c] 둘레에서 [n]개.
    List<(int, int)> closedNear(GameModel g, int r, int c) => _cells(g, (x) => !x.isRevealed)
        .where((p) => p != (r, c) && (p.$1 - r).abs() <= 1 && (p.$2 - c).abs() <= 1)
        .toList();

    _mpTest('지뢰 칸을 열어 터지면 주변 내 깃발이 빠지고 상대가 +1점', (tester) async {
      final (a, b) = await _race(tester, Difficulty.beginner, RaceRule.score);
      final (mr, mc) = _cells(a.game, (c) => c.isMine)
          .firstWhere((p) => closedNear(a.game, p.$1, p.$2).length >= 3);
      final [p1, p2, p3, ...] = closedNear(a.game, mr, mc);
      a.game.toggleFlag(p1.$1, p1.$2);
      a.game.toggleFlag(p2.$1, p2.$2);
      await tester.pump(const Duration(milliseconds: 10));
      b.game.toggleFlag(p3.$1, p3.$2);
      await tester.pump(const Duration(milliseconds: 10));
      a.game.reveal(mr, mc);
      await tester.pump(const Duration(milliseconds: 100));
      for (final (g, me, opp) in [
        (a.game, FlagOwner.me, FlagOwner.opponent),
        (b.game, FlagOwner.opponent, FlagOwner.me),
      ]) {
        expect(near(g, mr, mc, me), 0, reason: '터뜨린 사람 깃발은 빠진다');
        expect(near(g, mr, mc, opp), 1, reason: '상대 깃발은 그대로');
      }
      // 터진 지뢰는 바로 보이니 +1도 바로 보인다(깃발 1 + 보너스 1).
      expect((a.myShownScore, a.opponentShownScore), (0, 2));
      expect((b.myShownScore, b.opponentShownScore), (2, 0));
      expect((a.myScore, a.opponentScore), (b.opponentScore, b.myScore));
      expect((a.game.oppBonus, b.game.myBonus), (1, 1));
    });

    _mpTest('숫자를 눌러 터져도 상대가 +1점', (tester) async {
      final (a, b) = await _race(tester, Difficulty.beginner, RaceRule.score);
      final g = a.game;
      // 둘레에 지뢰 1개, 닫힌 안전 칸이 있는 숫자 1 → 안전 칸에 틀린 깃발을 꽂고 누른다.
      final (r, c) = _cells(g, (x) => x.isRevealed && x.adjacent == 1).firstWhere(
          (p) => closedNear(g, p.$1, p.$2).any((q) => !g.grid[q.$1][q.$2].isMine));
      final wrong = closedNear(g, r, c).firstWhere((q) => !g.grid[q.$1][q.$2].isMine);
      g.toggleFlag(wrong.$1, wrong.$2);
      g.reveal(r, c);
      await tester.pump(const Duration(milliseconds: 100));
      expect(g.explodedMines, 1);
      expect(g.grid[wrong.$1][wrong.$2].isFlagged, isFalse);
      expect((a.myScore, a.opponentScore), (0, 1));
      expect((b.myScore, b.opponentScore), (1, 0));
    });

    _mpTest('봇이 터뜨리면 내가, 내가 터뜨리면 봇이 +1점', (tester) async {
      final a = RaceController(BotMatchService(rule: RaceRule.score));
      _live.add(a);
      a.start(RaceMode.bot(Difficulty.ultimate, RaceRule.score));
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pump(const Duration(seconds: 3));
      final (mr, mc) = _cells(a.game, (c) => c.isMine && !c.isFlagged).first;
      a.game.reveal(mr, mc);
      await tester.pump(const Duration(seconds: 10));
      expect(a.game.oppBonus, 1, reason: '봇이 움직인 뒤에도 내가 터뜨린 것으로 남는다');
      // 봇은 가끔만 터지니 터질 때까지 판을 바꿔 가며 본다.
      for (var i = 0; i < 20000 && a.game.myBonus == 0; i++) {
        await tester.pump(const Duration(milliseconds: 500));
        a.game.onLocalAction?.call(); // 자리비움으로 끝나지 않게
        if (a.result != null) a.rematch();
      }
      expect(a.game.myBonus, 1);
    });

    _mpTest('상대 깃발을 누르면 빠진다 — 틀린 깃발 +2, 맞는 깃발 −3', (tester) async {
      final (a, b) = await _race(tester, Difficulty.beginner, RaceRule.score);
      final mine = _cells(a.game, (c) => c.isMine).first;
      final safe = _cells(a.game, (c) => !c.isMine && !c.isRevealed).first;
      a.game.toggleFlag(safe.$1, safe.$2);
      a.game.toggleFlag(mine.$1, mine.$2);
      await tester.pump(const Duration(milliseconds: 10));
      b.game.toggleFlag(safe.$1, safe.$2); // 깃발 모드로 누름
      b.game.reveal(mine.$1, mine.$2); // 열기 모드로 눌러도 열리지 않고 빠지기만 한다
      await tester.pump(const Duration(milliseconds: 10));
      for (final g in [a.game, b.game]) {
        for (final (r, c) in [safe, mine]) {
          expect(g.grid[r][c].isFlagged || g.grid[r][c].isRevealed, isFalse);
        }
      }
      expect((b.myShownScore, a.opponentShownScore), (-1, -1));

      // 같은 칸이라도 다시 꽂은 깃발을 빼면 또 쌓인다.
      a.game.toggleFlag(safe.$1, safe.$2);
      await tester.pump(const Duration(milliseconds: 10));
      b.game.toggleFlag(safe.$1, safe.$2);
      await tester.pump(const Duration(milliseconds: 10));
      expect((b.myShownScore, a.opponentShownScore), (1, 1));
      expect((b.myScore, b.opponentScore), (1, 0));
      expect((a.myScore, a.opponentScore), (0, 1));

      // 내 깃발을 스스로 빼면 점수는 그대로.
      a.game.toggleFlag(safe.$1, safe.$2);
      a.game.toggleFlag(safe.$1, safe.$2);
      await tester.pump(const Duration(milliseconds: 10));
      expect((a.myScore, b.opponentScore), (0, 0));
    });

    _mpTest('늦게 온 판 상태가 뺀 깃발을 되살려 두 번 빼게 하지 않는다', (tester) async {
      final (a, b) = await _race(tester, Difficulty.beginner, RaceRule.score);
      final cells = _cells(a.game, (c) => !c.isMine && !c.isRevealed).toList();
      final [(r, c), (r2, c2), ...] = cells;
      a.game.toggleFlag(r, c);
      await tester.pump(const Duration(milliseconds: 10));
      delayBoard(a);
      a.game.toggleFlag(r2, c2); // 이 상태가 b에게 오기 전에
      await tester.pump(const Duration(milliseconds: 100));
      b.game.toggleFlag(r, c);
      await tester.pump(const Duration(milliseconds: 250)); // 빼기 전 상태가 도착
      expect(b.game.grid[r][c].isFlagged, isFalse);
      expect(b.myShownScore, 2);
      await tester.pump(const Duration(seconds: 1));
      expect((b.myScore, a.opponentScore), (2, 2));
    });

    _mpTest('주인이 빼는 것과 동시에 빼도 점수는 한 번, 양쪽이 같다', (tester) async {
      final (a, b) = await _race(tester, Difficulty.beginner, RaceRule.score);
      final (r, c) = _cells(a.game, (c) => c.isMine).first;
      a.game.toggleFlag(r, c);
      await tester.pump(const Duration(milliseconds: 10));
      delayBoard(a);
      a.game.toggleFlag(r, c);
      b.game.toggleFlag(r, c);
      await tester.pump(const Duration(seconds: 1));
      expect((a.myScore, a.opponentScore), (0, -3));
      expect((b.myScore, b.opponentScore), (-3, 0));
      expect(a.game.grid[r][c].isFlagged, isFalse);
      expect(b.game.grid[r][c].isFlagged, isFalse);
    });

    _mpTest('봇 깃발을 빼도 점수가 남고, 다시 매칭하면 0부터', (tester) async {
      final a = RaceController(BotMatchService(rule: RaceRule.score));
      _live.add(a);
      a.start(RaceMode.bot(Difficulty.ultimate, RaceRule.score));
      for (var i = 0; i < 240 && a.game.oppFlagCount < 1; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      final (r, c) = _cells(a.game, (c) => c.flagOwner == FlagOwner.opponent).first;
      a.game.toggleFlag(r, c);
      expect(a.game.grid[r][c].isFlagged, isFalse);
      final pts = a.game.grid[r][c].isMine ? -3 : 2;
      expect(a.myShownScore, pts + a.game.myBonus);
      await tester.pump(const Duration(seconds: 10)); // 봇이 움직인 뒤에도
      expect(a.myShownScore, pts + a.game.myBonus);
      a.rematch();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 3));
      expect(a.flow, RaceFlow.racing);
      expect(a.game.myRemoved, isEmpty);
    });

    _mpTest('지뢰를 밟아도 탈락하지 않는다', (tester) async {
      final (a, b) = await _race(tester, Difficulty.beginner, RaceRule.score);
      final (mr, mc) = _cells(a.game, (c) => c.isMine).first;
      a.game.reveal(mr, mc);
      await tester.pump(const Duration(milliseconds: 100));
      expect(a.result, isNull);
      expect(b.result, isNull);
      expect(b.game.grid[mr][mc].exploded, isTrue,
          reason: '터진 칸이 상대에게도 보여야 한다');
    });
  });

  group('지뢰찾기 · 합동', () {
    _mpTest('파트너가 내 깃발을 빼면 내 화면에서도 빠진다', (tester) async {
      final (a, b) = await _race(tester, Difficulty.expert, RaceRule.coop);
      final (r, c) = _cells(a.game, (c) => c.isMine).first;
      a.game.toggleFlag(r, c);
      await tester.pump(const Duration(milliseconds: 10));
      expect(b.game.grid[r][c].isFlagged, isTrue);
      b.game.toggleFlag(r, c);
      await tester.pump(const Duration(milliseconds: 10));
      expect(a.game.grid[r][c].isFlagged, isFalse);
    });

    _mpTest('둘이 함께 다 열면 둘 다 승', (tester) async {
      final (a, b) = await _race(tester, Difficulty.expert, RaceRule.coop);
      final safe = _cells(a.game, (c) => !c.isMine).toList();
      for (var i = 0; i < safe.length; i++) {
        final (r, c) = safe[i];
        final g = (i.isEven ? a : b).game;
        if (!g.grid[r][c].isRevealed && g.state == GameState.playing) {
          g.reveal(r, c);
        }
        if (i % 50 == 0) await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pump(const Duration(milliseconds: 100));
      expect(a.result, RaceResult.win);
      expect(b.result, RaceResult.win);
    });

    _mpTest('누구든 지뢰를 밟으면 둘 다 패', (tester) async {
      final (a, b) = await _race(tester, Difficulty.expert, RaceRule.coop);
      final (mr, mc) = _cells(b.game, (c) => c.isMine).first;
      b.game.reveal(mr, mc);
      await tester.pump(const Duration(milliseconds: 100));
      expect(b.result, RaceResult.lose);
      expect(a.result, RaceResult.lose);
    });
  });

  group('보물찾기', () {
    Future<(TreasureController, TreasureController)> start(
        WidgetTester tester) async {
      final (la, lb) = _pair(777);
      final a = TreasureController(la), b = TreasureController(lb);
      _live.addAll([a, b]);
      a.start(RaceMode.host(Difficulty.beginner, RaceRule.speed));
      b.start(RaceMode.join('ROOM'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(a.flow, TreasureFlow.racing);
      expect(b.flow, TreasureFlow.racing);
      return (a, b);
    }

    _mpTest('보물을 먼저 열면 승, 상대는 패', (tester) async {
      final (a, b) = await start(tester);
      final g = a.game;
      var moved = true;
      while (moved && !g.won) {
        moved = false;
        for (var r = 0; r < g.size && !g.won; r++) {
          for (var c = 0; c < g.size && !g.won; c++) {
            final cell = g.grid[r][c];
            if (!cell.isRevealed && !cell.isMine && g.isFrontier(r, c)) {
              g.tap(r, c);
              moved = true;
            }
          }
        }
      }
      await tester.pump(const Duration(milliseconds: 100));
      expect(a.result, RaceResult.win);
      expect(b.result, RaceResult.lose);
      expect((a.game.progress, b.opponentProgress), (1, 1));
      expect((a.earnedCoins, b.earnedCoins), (20, 10));
      expect(a.opponentProgress, b.game.progress);
    });

    /// 갈 수 있는 안전한 칸을 보물이 열릴 때까지(또는 [steps]번) 연다.
    Future<void> dig(WidgetTester tester, TreasureModel g,
        {int steps = 1 << 30, bool Function(int r, int c)? where}) async {
      var moved = true;
      while (moved && steps > 0 && g.state == GameState.playing) {
        moved = false;
        for (var i = 0; i < g.size * g.size && steps > 0; i++) {
          final r = i ~/ g.size, c = i % g.size;
          final cell = g.grid[r][c];
          if (cell.isRevealed || cell.isMine || !g.isFrontier(r, c)) continue;
          if (cell.isTreasure || where?.call(r, c) == false) continue;
          g.tap(r, c);
          steps--;
          moved = true;
        }
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    Iterable<TrCell> cells(TreasureModel g) => g.grid.expand((row) => row);

    _mpTest('상대 흔적은 닫힌 칸이라 숫자를 쓸 수 없고, 내가 열고 지나갈 수 있다',
        (tester) async {
      final (a, b) = await start(tester);
      // b가 보물 둘레만 빼고 다 열어도 a의 판은 흔적뿐이다.
      final before = a.game.progress;
      bool far(int r, int c) =>
          (r - a.game.center).abs() > 5 || (c - a.game.center).abs() > 5;
      await dig(tester, b.game, where: far);
      await tester.pump(const Duration(seconds: 1));
      final g = a.game..autoFlagTickets = 3;
      expect(cells(g).where((c) => c.trail).length, greaterThan(500));
      expect(cells(g).where((c) => c.trail && c.isRevealed), isEmpty);
      expect(g.progress, before);
      expect(a.opponentProgress, b.game.progress);
      for (var r = 0; r < g.size; r++) {
        for (var c = 0; c < g.size; c++) {
          if (!g.grid[r][c].trail || g.isFrontier(r, c)) continue;
          expect(g.useAutoFlag(r, c), isFalse);
          g.primaryTap(r, c);
          expect(g.grid[r][c].isRevealed, isFalse);
        }
      }
      expect(g.autoFlagTickets, 3);

      // 상대가 온통 지나간 판에서도 그 칸들을 열고 보물까지 간다.
      await dig(tester, g);
      expect(cells(g).where((c) => c.trail && c.isRevealed).length,
          greaterThan(500));
      if (g.state == GameState.playing) {
        final (tr, tc) = [
          for (var r = g.center - 1; r <= g.center + 1; r++)
            for (var c = g.center - 1; c <= g.center + 1; c++)
              if (g.isFrontier(r, c)) (r, c)
        ].first;
        g.tap(tr, tc);
      }
      await tester.pump(const Duration(seconds: 1));
      expect((a.result, b.result), (RaceResult.win, RaceResult.lose));
      expect((b.opponentProgress, a.opponentProgress), (1, b.game.progress));
    });

    _mpTest('내가 연 칸은 흔적으로 되돌아오지 않고, 깃발도 그대로다', (tester) async {
      final (a, b) = await start(tester);
      final g = a.game;
      await dig(tester, g, steps: 30);
      await tester.pump(const Duration(seconds: 1));
      expect(cells(g).where((c) => c.isRevealed && c.trail), isEmpty);

      // a가 깃발을 꽂아 둔 칸을 b가 열어도 깃발은 남는다.
      final i = [
        for (var i = 0; i < g.size * g.size; i++)
          if (!g.grid[i ~/ g.size][i % g.size].isRevealed &&
              !g.grid[i ~/ g.size][i % g.size].isMine &&
              g.isFrontier(i ~/ g.size, i % g.size))
            i
      ].first;
      final cell = g.grid[i ~/ g.size][i % g.size];
      g.toggleFlag(i ~/ g.size, i % g.size);
      b.service.pushReveal([i], []);
      await tester.pump(const Duration(milliseconds: 100));
      expect((cell.isFlagged, cell.trail, cell.isRevealed), (true, true, false));
    });

    _mpTest('상대가 밟은 지뢰는 보이지 않는다', (tester) async {
      final (a, b) = await start(tester);
      final g = b.game;
      while (g.minesHit == 0) {
        for (var i = 0; i < g.size * g.size && g.minesHit == 0; i++) {
          final r = i ~/ g.size, c = i % g.size;
          if (g.grid[r][c].isMine && g.isFrontier(r, c)) g.tap(r, c);
        }
        if (g.minesHit == 0) await dig(tester, g, steps: 1);
      }
      await tester.pump(const Duration(seconds: 2));
      expect(cells(g).where((c) => c.exploded).length, 1);
      expect(cells(a.game).where((c) => c.isMine && (c.exploded || c.trail)),
          isEmpty);
    });

    _mpTest('진행도는 처음부터 마지막 값까지 상대에게 간다', (tester) async {
      final (a, b) = await start(tester);
      expect(a.game.progress, greaterThan(0));
      expect(b.opponentProgress, a.game.progress);
      await dig(tester, a.game, steps: 40); // 0.5초 안에 여러 칸
      await tester.pump(const Duration(seconds: 1));
      expect(b.opponentProgress, a.game.progress);
      // 방이 사라져 진행도 없이 온 결과에도 막대는 그대로다.
      final last = b.opponentProgress;
      b.service.onOpponent!(OpponentStatus(phase: RacerPhase.won));
      expect((b.result, b.opponentProgress), (RaceResult.lose, last));
    });

    _mpTest('지뢰를 5번 밟으면 자멸 — 상대 승', (tester) async {
      final (a, b) = await start(tester);
      final g = a.game;
      while (g.minesHit < 5 && g.state == GameState.playing) {
        final mines = <(int, int)>[];
        final safe = <(int, int)>[];
        for (var r = 0; r < g.size; r++) {
          for (var c = 0; c < g.size; c++) {
            final cell = g.grid[r][c];
            if (cell.isRevealed || !g.isFrontier(r, c)) continue;
            (cell.isMine ? mines : safe).add((r, c));
          }
        }
        final (r, c) = mines.isNotEmpty ? mines.first : safe.first;
        g.tap(r, c);
        await tester.pump(const Duration(seconds: 4)); // 지뢰 스턴 3초
      }
      await tester.pump(const Duration(milliseconds: 100));
      expect(a.result, RaceResult.lose);
      expect(b.result, RaceResult.win);
      expect((a.earnedCoins, b.earnedCoins), (10, 20));
    });

    _mpTest('상대가 나가면 부전승', (tester) async {
      final (a, b) = await start(tester);
      final before = LocalStore.shared.coins;
      b.leave();
      await tester.pump(const Duration(milliseconds: 100));
      expect(a.result, RaceResult.win);
      expect(a.opponentLeft, isTrue);
      expect((a.earnedCoins, b.earnedCoins), (20, 0));
      expect(LocalStore.shared.coins, before + 20);
    });
  });

  group('너에게 닿기를(협동)', () {
    Future<(CoopController, CoopController)> start(WidgetTester tester) async {
      final (la, lb) = _pair(20240923);
      final a = CoopController(la), b = CoopController(lb);
      _live.addAll([a, b]);
      a.start(RaceMode.host(Difficulty.beginner, RaceRule.coop));
      b.start(RaceMode.join('ROOM'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(a.flow, CoopFlow.racing);
      expect(b.flow, CoopFlow.racing);
      return (a, b);
    }

    _mpTest('만나면 둘 다 성공', (tester) async {
      final (a, b) = await start(tester);
      final g = a.game;
      var moved = true;
      while (moved && !g.won) {
        moved = false;
        for (var r = 0; r < g.size && !g.won; r++) {
          for (var c = 0; c < g.size && !g.won; c++) {
            final cell = g.grid[r][c];
            if (cell.onPath && !cell.isRevealed && g.isFrontier(r, c)) {
              g.tap(r, c);
              moved = true;
            }
          }
        }
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pump(const Duration(milliseconds: 100));
      expect(a.result, RaceResult.win);
      expect(b.result, RaceResult.win);
    });

    _mpTest('지뢰를 밟으면 탈락 대신 파트너 깃발 1개가 떨어진다', (tester) async {
      final (a, b) = await start(tester);
      // b가 자기 쪽에 깃발 하나를 꽂아 둔다(어느 칸이든 덮인 칸).
      final (fr, fc) = () {
        for (var r = 0; r < b.game.size; r++) {
          for (var c = 0; c < b.game.size; c++) {
            if (!b.game.grid[r][c].isRevealed) return (r, c);
          }
        }
        throw StateError('덮인 칸 없음');
      }();
      b.game.toggleFlag(fr, fc);
      expect(b.game.grid[fr][fc].isFlagged, isTrue);
      // a가 프런티어 지뢰를 밟는다(없으면 안전칸을 열어 넓힌다).
      final g = a.game;
      while (g.minesHit == 0) {
        (int, int)? mine, safe;
        for (var r = 0; r < g.size && mine == null; r++) {
          for (var c = 0; c < g.size; c++) {
            final cell = g.grid[r][c];
            if (cell.isRevealed || !g.isFrontier(r, c)) continue;
            if (cell.isMine) {
              mine = (r, c);
              break;
            }
            safe ??= (r, c);
          }
        }
        final (r, c) = mine ?? safe!;
        g.tap(r, c);
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pump(const Duration(seconds: 2));
      expect(a.result, isNull, reason: '협동은 지뢰로 끝나지 않는다');
      expect(b.result, isNull);
      expect(b.game.grid[fr][fc].isFlagged, isFalse, reason: '파트너 깃발이 떨어져야 한다');
    });

    _mpTest('파트너가 나가면 종료(실패)', (tester) async {
      final (a, b) = await start(tester);
      b.leave();
      await tester.pump(const Duration(milliseconds: 100));
      expect(a.result, RaceResult.lose);
      expect(a.opponentLeft, isTrue);
      expect(a.earnedCoins, 0);
    });
  });
}
