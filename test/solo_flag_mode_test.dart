import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/core/game_model.dart';
import 'package:mine_app/core/local_store.dart';
import 'package:mine_app/core/theme.dart';
import 'package:mine_app/core/ui.dart';
import 'package:mine_app/game/board_widget.dart';
import 'package:mine_app/game/cell_view.dart';
import 'package:mine_app/core/types.dart';
import 'package:mine_app/game/game_header.dart';
import 'package:mine_app/game/game_screen.dart';
import 'package:mine_app/game/item_dock.dart';

import 'prefs_helper.dart';

void main() {
  testWidgets('솔로: 첫 칸을 열면 깃발 모드가 켜지고, 직접 끄면 그대로, 얼굴을 누르면 새 판이 열리며 꺼진다', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    await tester.pumpWidget(const MaterialApp(
        home: GameScreen(initialDifficulty: Difficulty.beginner)));
    BoardWidget board() => tester.widget(find.byType(BoardWidget));
    final game = board().game;
    expect(board().flagMode, isFalse);

    game.toggleFlag(8, 8); // 깃발만 꽂은 것은 연 게 아니다
    await tester.pump();
    expect(board().flagMode, isFalse);

    game.reveal(0, 0);
    await tester.pump();
    expect(board().flagMode, isTrue);

    await tester.tap(find.bySemanticsLabel('깃발 모드 켜짐'));
    await tester.pump();
    game.toggleFlag(8, 8);
    await tester.pump();
    expect(board().flagMode, isFalse);

    // 얼굴 = 다른 판. 풀던 중이든 져서 끝난 뒤든 같다.
    for (final lose in [false, true]) {
      if (game.state == GameState.ready) game.reveal(0, 0);
      await tester.pump();
      if (lose) {
        expect(board().flagMode, isTrue);
        final i = game.grid.expand((r) => r).toList().indexWhere((c) => c.isMine);
        game.reveal(i ~/ game.cols, i % game.cols);
        expect(game.state, GameState.lost);
      }
      final old = game.seed;
      tester.widget<FaceButton>(find.byType(FaceButton)).onTap();
      await tester.pump();
      expect(game.state, GameState.ready);
      expect(game.seed, isNot(old));
      expect(game.grid.expand((r) => r).any((c) => c.isRevealed || c.isFlagged), isFalse);
      expect(board().flagMode, isFalse);
    }
    await tester.pumpWidget(const SizedBox()); // 타이머 정리
  });

  testWidgets('솔로 판: 깃발은 그림찾기와 같은 칸 색에 같은 아이콘, 늦게 처리된 길게 누르기도 구분한다',
      (tester) async {
    var flags = 0, reveals = 0;
    final cell = Cell(0)..isFlagged = true;
    await tester.pumpWidget(MaterialApp(
        home: Center(
            child: CellView(
                cell: cell,
                gameEnded: false,
                flagMode: true,
                size: 40,
                onReveal: () => reveals++,
                onFlag: () => flags++))));
    expect(find.text('🚩'), findsNothing);
    final icon = tester.widget<Icon>(find.byIcon(CupertinoIcons.flag_fill));
    final t = AppTheme(false);
    expect((icon.size, icon.color), (32.0, t.flagIcon));
    final box = tester.widget<DecoratedBox>(find.descendant(
        of: find.byType(CellView), matching: find.byType(DecoratedBox)));
    expect((box.decoration as BoxDecoration).color, t.cellFlag);

    for (final ms in [100, 600]) {
      final g = await tester.createGesture();
      await g.down(tester.getCenter(find.byType(CellView)),
          timeStamp: const Duration(seconds: 9));
      await g.up(timeStamp: Duration(milliseconds: 9000 + ms));
      await tester.pump();
    }
    expect((flags, reveals), (1, 1));
  });

  testWidgets('지뢰는 아이콘이고, 황금지뢰는 돈 그림이 아니라 노란 지뢰다', (tester) async {
    for (final golden in [false, true]) {
      final cell = Cell(0)
        ..isMine = true
        ..isRevealed = true
        ..exploded = true
        ..isGolden = golden;
      await tester.pumpWidget(MaterialApp(
          home: CellView(
              cell: cell,
              gameEnded: true,
              flagMode: true,
              size: 40,
              onReveal: () {},
              onFlag: () {})));
      expect(tester.widget<MineIcon>(find.byType(MineIcon)).golden, golden);
      expect(find.byType(Text), findsNothing);
    }
  });

  testWidgets('황금지뢰 알림은 판 아래쪽에 뜨고 안내 문구를 가리지 않는다', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    Finder said(String text) =>
        find.byWidgetPredicate((w) => w is SfText && w.text.contains(text));
    for (final (size, d) in [
      (const Size(402, 874), Difficulty.beginner),
      (const Size(402, 874), Difficulty.expert),
      (const Size(874, 402), Difficulty.ultimate), // 가로는 안내 문구가 없다
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(MaterialApp(
          key: UniqueKey(), home: GameScreen(initialDifficulty: d)));
      final game = tester.widget<BoardWidget>(find.byType(BoardWidget)).game;
      game.onGoldenMineFound!();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final toast = tester.getRect(find.byType(CapsuleToast));
      final board = tester.getRect(find.byType(BoardWidget));
      expect(toast.bottom, board.bottom - 9);
      expect(toast.center.dx, closeTo(size.width / 2, 1));
      if (size.height > size.width) {
        expect(toast.bottom, lessThan(tester.getRect(said('Tip.')).top));
      }
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 2)); // 시간이 지나 사라지기 시작
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.byType(CapsuleToast), findsNothing);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('지뢰 밟음 창: 이어하기·새 판·홈이 각각 제대로 동작한다', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    addTearDown(tester.view.reset);
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(640, 330); // 낮은 가로 화면에서도 넘치지 않는다
    await tester.pumpWidget(const MaterialApp(home: Text('첫 화면')));
    tester.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute(
        builder: (_) =>
            const GameScreen(initialDifficulty: Difficulty.ultimate)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final game = tester.widget<BoardWidget>(find.byType(BoardWidget)).game;
    Future<void> lose() async {
      if (game.state == GameState.ready) game.reveal(0, 0);
      final mine = game.grid
          .expand((r) => r)
          .firstWhere((c) => c.isMine && !c.isFlagged);
      game.reveal(mine.id ~/ game.cols, mine.id % game.cols);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('지뢰를 밟았어요!'), findsOneWidget);
      expect(tester.getRect(find.text('이어하기')).bottom, lessThan(330));
      // 꼭 골라야 한다 — 바깥을 누르거나 끌어내려도 그대로다.
      await tester.tapAt(const Offset(5, 5));
      await tester.fling(find.text('지뢰를 밟았어요!'), const Offset(0, 200), 1500);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('지뢰를 밟았어요!'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    Future<void> choose(String label) async {
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
    }

    await lose();
    await choose('이어하기');
    expect(game.state, GameState.playing);
    expect(find.text('지뢰를 밟았어요!'), findsNothing);

    await lose();
    await choose('새 판');
    expect(game.state, GameState.ready);
    expect(find.text('지뢰를 밟았어요!'), findsNothing);

    await lose();
    await tester.binding.handlePopRoute(); // 뒤로 가기는 홈과 같다
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('첫 화면'), findsOneWidget);
    expect(find.byType(GameScreen), findsNothing);
  });

  testWidgets('솔로 위 줄: 홈·⋯는 누르는 자리가 44이고 숫자판을 가리지 않는다', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    addTearDown(tester.view.reset);
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(402, 874);
    for (final d in [Difficulty.beginner, Difficulty.expert]) {
      await tester.pumpWidget(MaterialApp(
          key: UniqueKey(), home: GameScreen(initialDifficulty: d)));
      await tester.pump();
      final counter = tester.getRect(find.byType(LedCounter).first);
      for (final label in ['홈', '지뢰찾기 시드']) {
        final button = tester.getRect(find.bySemanticsLabel(label));
        expect(button.size, const Size(44, 44));
        // 고급은 좁아서 (눌리지 않는) 숫자판 윗선에 2까지 겹친다.
        expect(button.bottom, lessThanOrEqualTo(counter.top + 2));
      }
      expect(tester.getCenter(find.text(d.label)).dx, 201);
    }
    await tester.tapAt(tester
        .getRect(find.bySemanticsLabel('지뢰찾기 시드'))
        .topRight
        .translate(-2, 2));
    await tester.pumpAndSettle();
    expect(find.text('지뢰찾기 시드'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('아이템 서랍 손잡이: 솔로는 남은 개수만 보고 회색이 되고, 회색이어도 열린다', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    Future<Color> handle(
        {required bool solo,
        required bool playing,
        int flags = 0,
        int radars = 0}) async {
      await tester.pumpWidget(MaterialApp(
          key: UniqueKey(),
          home: Stack(children: [
            ItemDock(
                solo: solo,
                tickets: flags,
                ticketCap: 3,
                ticketsUsed: 0,
                radarTickets: radars,
                radarCap: 1,
                isPlaying: playing,
                probing: false,
                onProbingChanged: (_) {}),
          ])));
      final box = tester.widget<AnimatedContainer>(find.descendant(
          of: find.bySemanticsLabel('아이템 서랍 열기'),
          matching: find.byType(AnimatedContainer)));
      return (box.decoration! as SmoothBox).color!;
    }

    const blue = AppTheme.soloAccent;
    const grey = Color.fromRGBO(139, 140, 142, 0.9);
    Matcher near(Color c) => isSameColorAs(c, threshold: 0.002);
    for (final playing in [true, false]) {
      expect(await handle(solo: true, playing: playing, flags: 1), near(blue));
      expect(await handle(solo: true, playing: playing, radars: 1), near(blue));
      expect(await handle(solo: true, playing: playing), near(grey));
    }
    expect(await handle(solo: false, playing: true, flags: 1), near(blue));
    expect(await handle(solo: false, playing: false, flags: 1), near(grey));

    await handle(solo: true, playing: true);
    await tester.tap(find.bySemanticsLabel('아이템 서랍 열기'));
    await tester.pumpAndSettle();
    expect(find.text('자동깃발'), findsOneWidget);
    expect(find.bySemanticsLabel('아이템 서랍 닫기'), findsOneWidget);
  });

  testWidgets('클리어 창: 등수가 도착해도 버튼이 안 움직이고, 한 번 더·바깥 누르기(판 보기)·홈이 동작한다',
      (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    LocalStore.shared.adsRemoved = true; // 세 판째 전면 광고가 홈을 가리지 않게
    addTearDown(tester.view.reset);
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(402, 874);
    await tester.pumpWidget(const MaterialApp(home: Text('첫 화면')));
    tester.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute(
        builder: (_) =>
            const GameScreen(initialDifficulty: Difficulty.beginner)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final game = tester.widget<BoardWidget>(find.byType(BoardWidget)).game;
    final dynamic screen = tester.state(find.byType(GameScreen));
    Finder said(String text) =>
        find.byWidgetPredicate((w) => w is SfText && w.text.contains(text));
    Future<void> win() async {
      if (game.state == GameState.ready) game.reveal(0, 0);
      for (final c in game.grid.expand((r) => r).toList()) {
        if (!c.isMine) game.reveal(c.id ~/ game.cols, c.id % game.cols);
      }
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('클리어!'), findsOneWidget);
      expect(
          find.byWidgetPredicate((w) => w is SfText && w.text == '🎉 0초 클리어!'),
          findsOneWidget); // 판 아래 안내
    }

    Future<Rect> show({required bool loading, int? rank}) async {
      // ignore: avoid_dynamic_calls
      screen.winRank.value = (loading: loading, rank: rank);
      await tester.pump();
      expect(tester.takeException(), isNull);
      return tester.getRect(find.text('한 번 더'));
    }

    for (final best in [true, false]) {
      await win(); // 처음은 신기록, 두 번째는 같은 시간이라 신기록이 아니다
      expect(said('최고 기록 경신!'), best ? findsOneWidget : findsNothing);
      final button = await show(loading: true);
      expect(find.text('등수 집계 중…'), findsOneWidget);
      expect(await show(loading: false, rank: 1234), button);
      expect(said('전체 1234등'), findsOneWidget);
      expect(await show(loading: false), button);
      expect(said('온라인 연결 시'), findsOneWidget);
      expect(find.textContaining('내 최고'), best ? findsNothing : findsOneWidget);

      if (best) {
        await tester.tapAt(const Offset(200, 200));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
        expect(find.text('클리어!'), findsNothing);
        expect(game.state, GameState.won);
        tester.widget<FaceButton>(find.byType(FaceButton)).onTap();
        await tester.pump();
      }
    }
    await tester.tap(find.text('한 번 더'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(game.state, GameState.ready);
    expect(find.text('클리어!'), findsNothing);

    await win();
    await tester.tap(find.text('홈'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('첫 화면'), findsOneWidget);
    expect(find.byType(GameScreen), findsNothing);
  });

  testWidgets('이어서 할까요 창: 이어하기는 저장된 판을 되살리고, 새로 하기는 지우고 새 판', (tester) async {
    addTearDown(tester.view.reset);
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(640, 330); // 낮은 가로 화면에서도 넘치지 않는다
    for (final resume in [true, false]) {
      mockSavedPrefs({});
      await LocalStore.init();
      final saved = GameModel()..startSolo(Difficulty.ultimate);
      saved.reveal(0, 0);
      final snap = saved.makeResumeSnapshot()!..['elapsed'] = 21 * 60 + 35;
      final seed = saved.seed;
      saved.dispose();
      LocalStore.shared.saveSoloResume(jsonEncode(snap));

      await tester.pumpWidget(MaterialApp(
          key: UniqueKey(),
          home: const GameScreen(initialDifficulty: Difficulty.ultimate)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tapAt(const Offset(5, 5)); // 바깥을 눌러도 그대로
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
      expect(
          find.byWidgetPredicate((w) =>
              w is SfText && w.text == '최고급 · 21:35까지 진행한 판이 있어요.'),
          findsOneWidget);
      final game = tester.widget<BoardWidget>(find.byType(BoardWidget)).game;

      await tester.tap(find.text(resume ? '이어하기' : '새로 하기'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(find.text('이어서 할까요?'), findsNothing);
      expect(LocalStore.shared.soloResumeJson, isNull);
      if (resume) {
        expect(game.state, GameState.playing);
        expect(game.seed, seed);
        expect(game.elapsed, 21 * 60 + 35);
      } else {
        expect(game.state, GameState.ready);
        expect(game.elapsed, 0);
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('아이템 서랍: 열면 손잡이가 상자 왼쪽에 붙고, 끌어도 화면 안에 있다', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    for (final (size, radars) in [
      (const Size(402, 874), 1),
      (const Size(320, 568), 0), // 레이더가 0개여도 두 줄
      (const Size(640, 330), 1),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(MaterialApp(
          key: UniqueKey(),
          home: Stack(children: [
            ItemDock(
                solo: true,
                tickets: 2,
                ticketCap: 3,
                ticketsUsed: 0,
                radarTickets: radars,
                radarCap: 1,
                isPlaying: true,
                probing: false,
                onProbingChanged: (_) {}),
          ])));
      Rect handle(String label) => tester.getRect(find.bySemanticsLabel(label));
      final closed = handle('아이템 서랍 열기');
      expect(closed.size, const Size(18, 84));
      expect(closed.right, size.width);
      expect(find.text('자동깃발'), findsNothing);

      await tester.tapAt(closed.center);
      await tester.pumpAndSettle();
      final box = find
          .ancestor(of: find.text('자동깃발'), matching: find.byType(IntrinsicWidth))
          .first;
      Rect panel() => tester.getRect(
          find.ancestor(of: box, matching: find.byType(Container)).first);
      var open = handle('아이템 서랍 닫기');
      expect(panel().right, size.width);
      expect(open.right, panel().left + 1); // 테두리 1을 덮는다
      expect(open.height, panel().height);
      expect(open.height, greaterThan(84));
      expect(open.center.dy, moreOrLessEquals(closed.center.dy));
      expect(find.byWidgetPredicate((w) => w is SfText && w.text == '2 / 3'),
          findsOneWidget);
      if (radars > 0) {
        expect(tester.getCenter(find.text('레이더')).dx,
            moreOrLessEquals(tester.getCenter(find.text('자동깃발')).dx));
      }

      for (final dy in [900.0, -1800.0]) {
        await tester.dragFrom(open.center, Offset(0, dy));
        await tester.pump();
        open = handle('아이템 서랍 닫기');
        expect(open.top, greaterThanOrEqualTo(0));
        expect(open.bottom, lessThanOrEqualTo(size.height));
      }
      await tester.tapAt(open.center);
      await tester.pumpAndSettle();
      expect(handle('아이템 서랍 열기').size, const Size(18, 84));
      expect(find.text('자동깃발'), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('아이템 서랍: 솔로 난이도별 최대값, 쓰고 껐다 켜도 남은 수가 맞다', (tester) async {
    addTearDown(tester.view.reset);
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(402, 874);
    Finder said(String text) =>
        find.byWidgetPredicate((w) => w is SfText && w.text == text);
    Future<GameModel> open(Difficulty d) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(MaterialApp(home: GameScreen(initialDifficulty: d)));
      await tester.pump();
      return tester.widget<BoardWidget>(find.byType(BoardWidget)).game;
    }

    Future<void> openDrawer() async {
      await tester.tap(find.bySemanticsLabel('아이템 서랍 열기'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    for (final (d, flags, radars) in [
      (Difficulty.beginner, 3, 1),
      (Difficulty.intermediate, 3, 1),
      (Difficulty.expert, 5, 2),
      (Difficulty.ultimate, 7, 3),
    ]) {
      mockSavedPrefs({}); // 시작 지급: 자동깃발 10, 레이더 5
      await LocalStore.init();
      await open(d);
      await openDrawer();
      expect(said('$flags / $flags'), findsOneWidget);
      expect(said('$radars / $radars'), findsOneWidget);
    }

    mockSavedPrefs({});
    await LocalStore.init();
    var game = await open(Difficulty.expert);
    game.reveal(0, 0);
    expect(game.useRadar(), isTrue);
    final target = game.grid
        .expand((r) => r)
        .where((c) => c.isRevealed && c.adjacent > 0)
        .firstWhere((c) => game.useAutoFlag(c.id ~/ game.cols, c.id % game.cols));
    expect(target.isRevealed, isTrue);
    await tester.pump();
    await openDrawer();
    expect(said('4 / 5'), findsOneWidget);
    expect(said('1 / 2'), findsOneWidget);

    LocalStore.shared.saveSoloResume(jsonEncode(game.makeResumeSnapshot()));
    game = await open(Difficulty.expert);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('이어하기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    await openDrawer();
    expect(said('4 / 5'), findsOneWidget);
    expect(said('1 / 2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
