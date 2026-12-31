import 'dart:async';
import 'dart:math';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/core/game_model.dart';
import 'package:mine_app/core/local_store.dart';
import 'package:mine_app/core/theme.dart';
import 'package:mine_app/core/ui.dart';
import 'package:mine_app/game/board_widget.dart';
import 'package:mine_app/game/cell_view.dart';
import 'package:mine_app/game/game_header.dart';
import 'package:mine_app/game/game_screen.dart';
import 'package:mine_app/game/item_dock.dart';
import 'package:mine_app/game/confetti.dart';
import 'package:mine_app/modes/coop_screen.dart';
import 'package:mine_app/modes/picture_screen.dart';
import 'package:mine_app/modes/stun.dart';
import 'package:mine_app/modes/sound_wave.dart';
import 'package:mine_app/modes/touch_board.dart';
import 'package:mine_app/modes/touch_model.dart';
import 'package:mine_app/modes/treasure_board.dart';
import 'package:mine_app/modes/treasure_model.dart';
import 'package:mine_app/modes/treasure_screen.dart';
import 'package:mine_app/modes/treasure_solo_screen.dart';
import 'package:mine_app/multiplayer/bot_match_service.dart';
import 'package:mine_app/multiplayer/waiting_board.dart';
import 'package:mine_app/multiplayer/match_widgets.dart';
import 'package:mine_app/multiplayer/multiplayer.dart';
import 'package:mine_app/multiplayer/race_controller.dart';
import 'package:mine_app/multiplayer/versus_menu_screen.dart';
import 'package:mine_app/multiplayer/versus_screen.dart';
import 'package:mine_app/notice/notice.dart';
import 'package:mine_app/notice/notice_popup.dart';
import 'package:mine_app/progression/achievements_screen.dart';
import 'package:mine_app/ranking/ranking_service.dart';
import 'package:mine_app/shop/rewarded_ads.dart';

import 'prefs_helper.dart';

/// 2026-12-29 전체 테스트에서 나온 화면 문제들(번호는 그 목록의 번호).
/// SfText는 글자 사이에 줄바꿈 방지 문자를 넣어 그려서 find.text로는 안 잡힌다.
Finder said(String text) =>
    find.byWidgetPredicate((w) => w is SfText && w.text.contains(text));

/// 방을 만들면 [onRoomCode]를 부를 때까지 기다리고, [start]로 상대가 들어온다.
class _WaitingRoom extends MatchService {
  final _entered = Completer<MatchInfo>();
  void start() => _entered.complete(MatchInfo(
      seed: 777,
      difficulty: Difficulty.beginner,
      safeR: 4,
      safeC: 4,
      opponentName: '상대',
      rule: RaceRule.speed,
      isHost: true));

  @override
  Future<MatchInfo> find(Difficulty d, RaceRule r) => _entered.future;
  @override
  Future<MatchInfo> createRoom(Difficulty d, RaceRule r) => _entered.future;
  @override
  dynamic noSuchMethod(Invocation i) => null; // 나머지는 아무 일도 하지 않는다
}

void main() {
  void useScreen(WidgetTester tester, Size size) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
  }

  Widget page(Widget child) => MaterialApp(home: Scaffold(body: child));

  test('8: 이름 뒤 와/과', () {
    expect(withWa('스윕봇'), '스윕봇과');
    expect(withWa('군고구마'), '군고구마와');
    expect(withWa('스피드러너27'), '스피드러너27과'); // 칠
    expect(withWa('깃발장인90'), '깃발장인90과'); // 영
    expect(withWa('9초컷75'), '9초컷75와'); // 오
  });

  testWidgets('6: 최고급은 가로 화면에서 눕혀 그리고, 누른 칸이 그대로 열린다', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    useScreen(tester, const Size(800, 380));
    final game = GameModel()..startSolo(Difficulty.ultimate);
    await tester.pumpWidget(page(ListenableBuilder(
        listenable: game,
        builder: (_, _) => BoardWidget(game: game, flagMode: true))));
    final first = tester.widget<CellView>(find.byType(CellView).first);
    expect(first.size, 19); // 380 / 20줄. 눕히지 않으면 9.5
    expect(tester.takeException(), isNull);

    // 화면 위쪽 끝 줄은 원래 판의 마지막 열이다.
    await tester.tapAt(tester.getCenter(find.byType(CellView).first));
    await tester.pump();
    expect(game.grid[0][19].isFlagged, isTrue);
    game.dispose();
  });

  testWidgets('18: 확대 버튼은 마지막으로 만진 자리를 키운다', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    useScreen(tester, const Size(320, 320));
    final game = GameModel()..startSolo(Difficulty.intermediate);
    Widget board(bool zoomed) =>
        page(BoardWidget(game: game, flagMode: true, zoomed: zoomed));
    await tester.pumpWidget(board(false));
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpWidget(board(true));
    await tester.pumpAndSettle();
    // 왼쪽 위를 만졌으니 왼쪽 위 칸이 화면에 남아 있다(예전엔 가운데로 커져 밀려났다).
    expect(tester.getTopLeft(find.byType(CellView).first), Offset.zero);
    game.dispose();
  });

  testWidgets('18: 화면을 돌려 판이 새로 만들어지면 확대 버튼도 꺼진다', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    final game = GameModel()..startSolo(Difficulty.beginner);
    bool? zoomed;
    await tester.pumpWidget(page(BoardWidget(
        game: game,
        flagMode: true,
        zoomed: true,
        onZoomChanged: (v) => zoomed = v)));
    await tester.pump();
    expect(zoomed, isFalse);
    game.dispose();
  });

  testWidgets('7: 한도를 다 쓴 아이템은 0 / 한도, 가진 것이 없으면 상점으로 안내한다', (tester) async {
    Finder in_(String title, String text) => find.descendant(
        of: find.ancestor(of: find.text(title), matching: find.byType(Column))
            .first,
        matching: said(text));
    Future<void> open(WidgetTester tester) async {
      await tester.tap(find.bySemanticsLabel('아이템 서랍 열기'));
      await tester.pumpAndSettle();
    }

    // 솔로 초급: 자동깃발 3번, 레이더 1번.
    GameModel game(WidgetTester tester) =>
        tester.widget<BoardWidget>(find.byType(BoardWidget)).game;
    for (final (flags, radars, useFlags, useRadar, flagText, radarText) in [
      (0, 0, 0, false, '상점에서 뽑기', '상점에서 뽑기'), // 아예 없다
      (5, 5, 3, true, '0 / 3', '0 / 1'), // 한도를 다 썼다
      (3, 1, 3, true, '0 / 3', '0 / 1'), // 둘 다 — 뽑아 와도 이 판에선 못 쓴다
      (1, 1, 1, false, '상점에서 뽑기', '1 / 1'), // 한도 전에 바닥났다
    ]) {
      mockSavedPrefs({
        'shop.starterFlagsGranted': true,
        'shop.starterRadarsGranted': true,
        'shop.ownedFlags': flags,
        'shop.ownedRadars': radars,
      });
      await LocalStore.init();
      useScreen(tester, const Size(402, 874));
      await tester.pumpWidget(MaterialApp(
          key: UniqueKey(),
          home: const GameScreen(initialDifficulty: Difficulty.beginner)));
      await tester.pump(const Duration(milliseconds: 300));
      final g = game(tester);
      for (var seed = 1; g.flagsUsed < useFlags || seed == 1; seed++) {
        // 자동깃발을 쓸 자리가 넉넉한 판이 나올 때까지.
        g.startSolo(Difficulty.beginner);
        g.reveal(4, 4);
        for (var i = 0; i < 81 && g.flagsUsed < useFlags; i++) {
          g.useAutoFlag(i ~/ 9, i % 9);
        }
        if (g.flagsUsed < useFlags) {
          LocalStore.shared.grantMailReward(flags: g.flagsUsed);
        }
      }
      if (useRadar) expect(g.useRadar(), isTrue);
      await tester.pump();
      await open(tester);
      expect(in_('자동깃발', flagText), findsOneWidget);
      expect(in_('레이더', radarText), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }

    // 확성기도 같다(한 판 두 번).
    for (final (used, text) in [(0, '상점에서 뽑기'), (1, '상점에서 뽑기'), (2, '0 / 2')]) {
      await tester.pumpWidget(MaterialApp(
          key: UniqueKey(),
          home: Stack(children: [
            ItemDock(
                tickets: 1,
                ticketCap: 3,
                ticketsUsed: 0,
                megaphoneTickets: 0,
                megaphoneCap: 2,
                megaphonesUsed: used,
                isPlaying: true,
                probing: false,
                onProbingChanged: (_) {}),
          ])));
      await open(tester);
      expect(in_('확성기', text), findsOneWidget);
      expect(find.text('레이더'), findsNothing); // 레이더를 안 쓰는 게임
    }
  });

  test('7: 쓴 수는 새 판에서 0으로 돌아가고, 너에게 닿기를은 확성기도 센다', () {
    final g = TouchModel()
      ..autoFlagSupplier = (() => 5)
      ..megaphoneSupplier = (() => 5)
      ..startShared(seed: 7, asHost: true);
    expect(g.useMegaphone(), isTrue);
    expect(g.useMegaphone(), isTrue);
    expect(g.useMegaphone(), isFalse);
    expect((g.megaphoneTickets, g.megaphonesUsed), (0, 2));
    g.startShared(seed: 8, asHost: true);
    expect((g.megaphoneTickets, g.megaphonesUsed), (2, 0));
    g.dispose();
  });

  test('20: 봇 대전은 시작부터 반 넘게 풀린 판을 피한다', () {
    final rng = Random(7);
    for (var i = 0; i < 20; i++) {
      final seed = BotMatchService.fairSeed(Difficulty.beginner, rng);
      final g = GameModel()..difficulty = Difficulty.beginner;
      g.startSeededGame(seed, safeR: 4, safeC: 4);
      final open = g.grid.expand((r) => r).where((c) => c.isRevealed).length;
      expect(open / 71, lessThanOrEqualTo(0.5));
      g.dispose();
    }
  });

  testWidgets('20: 멀티 메뉴는 지난번 종류·난이도를 기억한다', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    useScreen(tester, const Size(402, 1200));
    await tester.pumpWidget(const MaterialApp(home: VersusMenuScreen()));
    await tester.tap(find.text('지뢰 대결'));
    await tester.tap(find.text('초급'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const MaterialApp(home: VersusMenuScreen()));
    expect(said('지뢰를 더 많이 찾은 사람이'), findsOneWidget);
    expect(LocalStore.shared.versusDifficulty, 'beginner');
  });

  testWidgets('멀티 메뉴: 솔로와 같은 위 줄, 협동은 고급·최고급만, 설명 카드는 56 이상', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    useScreen(tester, const Size(402, 874));
    await tester.pumpWidget(const MaterialApp(home: VersusMenuScreen()));
    expect(tester.getRect(find.bySemanticsLabel('뒤로')),
        const Rect.fromLTWH(4, 4, 44, 44));
    expect(tester.getCenter(find.text('멀티 플레이')).dx, 201);
    expect(find.byType(CoinIcon), findsNothing);

    await tester.tap(find.text('협동'));
    await tester.pumpAndSettle();
    expect(said('둘이 한 보드를 같이 풀어요.'), findsOneWidget);
    expect(find.text('실시간으로 파트너를 찾아 협동'), findsOneWidget);
    expect(find.text('중급'), findsNothing);
    expect(find.text('최고급'), findsOneWidget);
    expect(LocalStore.shared.versusRule, 'coop'); // 저장값은 그대로

    for (final (tab, text) in [('보물찾기', '지뢰밭을 헤치고'), ('너에게 닿기를', '80×80')]) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
      final card =
          find.ancestor(of: said(text), matching: find.byType(Container)).first;
      expect(tester.getSize(card).height, greaterThanOrEqualTo(56));
      expect(tester.getCenter(said(text)).dy, tester.getCenter(card).dy);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('대기 화면: 땅이 움직이다 방 코드가 나오면 빠지고, 동작 줄이기면 멈춘다',
      (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    Future<void> show(Size size, Widget detail,
        {bool still = false, double text = 1}) {
      useScreen(tester, size);
      return tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
              size: size,
              disableAnimations: still,
              textScaler: TextScaler.linear(text)),
          child: Scaffold(
              body: MatchSearchingView(
                  title: '상대를 찾는 중…', detail: detail, onCancel: () {})),
        ),
      ));
    }

    const detail = MatchDetailText('같은 보드로 동시에 겨뤄요');
    await show(const Size(402, 874), detail);
    expect(tester.getSize(find.byType(WaitingBoard)), const Size(220, 132));
    expect(tester.getTopLeft(find.byType(WaitingBoard)).dy,
        greaterThan(tester.getBottomLeft(said('동시에 겨뤄요')).dy));
    // 한 바퀴(11.8초)를 돌고도 계속 움직인다.
    for (var i = 0; i < 160; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.hasRunningAnimations, isTrue);

    // 방을 만드는 중에는 있고, 코드가 나오면 빠진다.
    RoomCodeBlock room(String? code) =>
        RoomCodeBlock(code: code, shareText: (c) => c);
    await show(const Size(402, 874), room(null));
    expect(find.byType(WaitingBoard), findsOneWidget);
    await show(const Size(402, 874), room('K7MPQ2'));
    expect(find.byType(WaitingBoard), findsNothing);
    expect(said('친구에게 코드를 전달해주세요.'), findsOneWidget);
    expect(find.text('방 코드'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    for (final size in const [Size(402, 874), Size(320, 480), Size(320, 260)]) {
      for (final d in [detail, room('K7MPQ2')]) {
        await show(size, d, still: true, text: 1.6);
        await tester.pumpAndSettle(); // 멈춰 있으니 끝난다
        expect(find.byType(WaitingBoard),
            d == detail ? findsOneWidget : findsNothing);
        expect(find.text('취소').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('세 게임 모두: 움직이는 땅은 방 코드가 보일 때만 없다', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    useScreen(tester, const Size(402, 874));
    final board = find.byType(WaitingBoard);
    for (final screen in <Widget Function(RaceMode, MatchService)>[
      (m, s) => VersusScreen(mode: m, service: s),
      (m, s) => TreasureScreen(mode: m, service: s),
      (m, s) => CoopScreen(mode: m, service: s),
    ]) {
      final room = _WaitingRoom();
      await tester.pumpWidget(MaterialApp(
          home: screen(
              RaceMode.host(Difficulty.expert, RaceRule.coop), room)));
      await tester.pump();
      expect(find.text('방을 만드는 중…'), findsOneWidget);
      expect(board, findsOneWidget);
      room.onRoomCode!('K7MPQ2');
      await tester.pump();
      expect(find.text('K7MPQ2'), findsOneWidget);
      expect(board, findsNothing);
      // 배너 띠와 '취소' 사이를 띄우고, 남은 내용은 띠 위 자리의 가운데에 온다.
      expect(tester.getRect(find.byType(BannerAdSlot)).bottom, 874);
      expect(tester.getBottomLeft(find.text('취소')).dy, 874 - 58 - 57);
      final top = tester.getRect(find.byWidgetPredicate(
          (w) => w is SfText && w.text.contains('기다리는 중'))).top;
      final bottom = tester.getRect(said('친구에게 코드를')).bottom;
      expect((top + bottom) / 2, closeTo((874 - 58) / 2, 3));

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(MaterialApp(
          home: screen(RaceMode.quick(Difficulty.expert, RaceRule.coop),
              _WaitingRoom())));
      await tester.pump();
      expect(board, findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('보물찾기 결과 시트: 이유 없이 코인과 버튼 둘, 바깥을 누르면 판', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    useScreen(tester, const Size(402, 874));
    for (final (phase, title, coins) in [
      (RacerPhase.won, '패배', 10),
      (RacerPhase.lost, '승리!', 20),
    ]) {
      final room = _WaitingRoom();
      await tester.pumpWidget(MaterialApp(
          home: TreasureScreen(
              mode: RaceMode.host(Difficulty.beginner, RaceRule.speed),
              service: room)));
      room.start();
      await tester.pump();
      room.onOpponent!(OpponentStatus(progress: 1, phase: phase));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(title), findsOneWidget);
      expect(said('+$coins 코인'), findsOneWidget);
      expect(said('밟'), findsNothing);
      expect(said('찾았어요'), findsNothing);
      expect(tester.getTopLeft(find.text('나가기')).dx,
          lessThan(tester.getTopLeft(find.text('다시 매칭')).dx));
      expect(find.text('보드 보기'), findsNothing);
      await tester.tapAt(const Offset(200, 200));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(title), findsNothing);
      expect(find.byType(ReviewBar), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }
  });

  test('21: 닉네임·칭호를 바꾸면 이미 올라간 기록만 고치고 새로 만들지는 않는다', () async {
    mockSavedPrefs({});
    await LocalStore.init();
    final s = LocalStore.shared;
    s.recordSolo(Difficulty.beginner, 30);
    s.recordSolo(Difficulty.expert, 300); // 온라인엔 안 올라간 기록
    final db = FakeFirebaseFirestore();
    final doc = db.collection('scores').doc('${s.deviceId}_초급');
    await doc.set({'name': '옛이름', 'title': '', 'timeSec': 30});
    s.nickname = '새이름';
    await RankingService(firestore: db).updateProfile(signIn: () async {});
    final saved = (await doc.get()).data()!;
    expect(saved['name'], '새이름');
    expect(saved['timeSec'], 30);
    expect((await db.collection('scores').get()).docs, hasLength(1));
  });

  testWidgets('17: 보물찾기 — 먼 칸은 이유를 알려 주고, 보물 쪽·내 자리로 옮겨 준다',
      (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    useScreen(tester, const Size(402, 874));
    await tester.pumpWidget(const MaterialApp(home: TreasureSoloScreen()));
    await tester.pump();
    final toTreasure = find.bySemanticsLabel(RegExp('보물 쪽 보기'));
    expect(toTreasure, findsOneWidget);
    await tester.tap(toTreasure);
    await tester.pumpAndSettle(const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    expect(find.semantics.byLabel(RegExp('보물 쪽 보기')),
        findsNothing); // 보물이 보이면 화살표는 사라진다

    await tester.tapAt(const Offset(201, 400)); // 아직 닿지 않은 가운데
    await tester.pump(const Duration(milliseconds: 300));
    expect(said('금색 테두리 칸만'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));

    await tester.tap(find.bySemanticsLabel(RegExp('내 자리로')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 100));
    expect(toTreasure, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('보물 표시: 가까울수록 뭉툭해지고, 보물이 보이면 흐려지며 사라진다',
      (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    useScreen(tester, const Size(390, 844));
    await tester.pumpWidget(const MaterialApp(home: TreasureSoloScreen()));
    await tester.pump();
    final pin = find.byWidgetPredicate((w) =>
        w is CustomPaint && '${w.painter.runtimeType}' == '_TreasurePin');
    double k() => (tester.widget<CustomPaint>(pin).painter as dynamic).k;
    // 버튼의 눌림 효과까지 겹친 투명도
    double opacity() => tester
        .widgetList<FadeTransition>(
            find.ancestor(of: pin, matching: find.byType(FadeTransition)))
        .fold(1, (a, w) => a * w.opacity.value);
    final label = find.semantics.byLabel(RegExp('보물 쪽 보기'));
    final [v, h] = [
      for (final a in [Axis.vertical, Axis.horizontal])
        tester
            .stateList<ScrollableState>(find.byType(Scrollable))
            .firstWhere((s) => s.position.axis == a)
            .position
    ];

    expect((opacity(), label.evaluate().length), (1, 1));
    expect(k(), greaterThan(.95));
    v.jumpTo(v.maxScrollExtent / 2); // 세로는 맞추고 가로로만 다가간다
    var last = 1.1;
    for (final x in [0.0, 100.0, 200.0, 300.0, 400.0]) {
      h.jumpTo(x);
      await tester.pump();
      expect(k(), lessThan(last));
      last = k();
    }
    expect((opacity(), label.evaluate().length), (1, 1));

    // 보인다 — 바로 눌리지 않게 되고, 0.2초 동안 흐려진다.
    final at = tester.getCenter(pin);
    h.jumpTo(h.maxScrollExtent / 2 - 60);
    await tester.pump();
    expect(k(), 0);
    // 가장 뭉툭할 때도 완전한 동그라미(지름 55)가 아니라 오른쪽으로 끝이 살짝 남는다.
    final Path shape =
        (tester.widget<CustomPaint>(pin).painter as dynamic).shape;
    expect([for (final x in [32.0, 33.5, -27.0, -28.0]) shape.contains(Offset(x, 0))],
        [true, false, true, false]);
    expect(label, findsNothing);
    await tester.pump(); // 여기서부터 흐려지기 시작
    await tester.pump(const Duration(milliseconds: 100));
    expect(opacity(), inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 150));
    expect(opacity(), 0);
    final x = h.pixels;
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 600));
    expect(h.pixels, x);

    h.jumpTo(0);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect((opacity(), label.evaluate().length), (1, 1));
    await tester.pump(const Duration(seconds: 3)); // 눌린 땅의 안내가 사라질 때까지
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('보물찾기 혼자 연습: 대전과 같은 위쪽 줄·내 막대 하나·결과 창', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    useScreen(tester, const Size(402, 874));
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (c) => TextButton(
                onPressed: () => Navigator.of(c).push(MaterialPageRoute(
                    builder: (_) => const TreasureSoloScreen())),
                child: const Text('시작')))));
    await tester.tap(find.text('시작'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(tester.widget<TopBar>(find.byType(TopBar)).title, '보물찾기');
    for (final gone in ['0초', '혼자 연습', '깃발 모드 ·', '지뢰 밟음']) {
      expect(said(gone), findsNothing);
      expect(find.textContaining(gone), findsNothing);
    }
    expect(find.byIcon(CupertinoIcons.arrow_clockwise), findsNothing);
    expect(tester.widget<RaceProgressRow>(find.byType(RaceProgressRow)).label,
        '나'); // 하나뿐
    final flag = find.byType(CircleFlagToggle);
    bool flagOn() => tester.widget<CircleFlagToggle>(flag).on;
    expect(flagOn(), isTrue);
    await tester.tap(flag);
    await tester.pump(const Duration(milliseconds: 200));
    expect(flagOn(), isFalse);

    // 보물 바로 옆까지 길이 난 것으로 치고 보물을 연다.
    final game = tester.widget<TreasureBoard>(find.byType(TreasureBoard)).game;
    Future<void> win() async {
      game.grid[game.center - 2][game.center].isRevealed = true;
      game.minesHit = 2;
      game.elapsed = 128;
      game.tap(game.center - 1, game.center);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    final coins = LocalStore.shared.coins;
    await win();
    expect(find.text('보물 발견!'), findsOneWidget);
    expect(said('2:08 · 지뢰 2번 밟음'), findsOneWidget);
    expect(said('코인'), findsNothing);
    expect(LocalStore.shared.coins, coins);

    await tester.fling(find.text('보물 발견!'), const Offset(0, 300), 1500);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('보물 발견!'), findsNothing);
    expect(
        tester.widget<ReviewBar>(find.byType(ReviewBar)).color, kRaceMe);
    await tester.tap(find.text('결과 보기'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('보물 발견!'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('한 번 더'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('보물 발견!'), findsNothing);
    expect((game.won, game.minesHit, game.elapsed), (false, 0, 0));
    expect(flagOn(), isTrue);

    await win();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('나가기'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(TreasureSoloScreen), findsNothing);
    expect(find.text('시작'), findsOneWidget);
  });

  /// 닿아 있는 지뢰를 밟는다. 없으면 나올 때까지 안전한 칸을 연다.
  void stepOnMine(dynamic g) {
    final hits = g.minesHit as int;
    while (g.minesHit == hits) {
      (int, int)? mine, safe;
      for (var r = 0; r < g.size && mine == null; r++) {
        for (var c = 0; c < g.size; c++) {
          if (g.grid[r][c].isRevealed || !g.isFrontier(r, c)) continue;
          if (g.grid[r][c].isMine) {
            mine = (r, c);
            break;
          }
          safe ??= (r, c);
        }
      }
      final (r, c) = mine ?? safe!;
      g.tap(r, c);
    }
  }

  testWidgets('지뢰를 밟으면 3초 멈추고, 멈춘 채 새 판이 시작돼도 옛 시간이 끼어들지 않는다', (tester) async {
    for (final dynamic g in [TreasureModel(size: 51), TouchModel()]) {
      g.startShared(seed: 777, asHost: true);
      stepOnMine(g);
      await tester.pump(const Duration(milliseconds: 2900));
      expect(g.stunned, isTrue);
      await tester.pump(const Duration(milliseconds: 200));
      expect(g.stunned, isFalse);

      stepOnMine(g);
      await tester.pump(const Duration(seconds: 2));
      g.startShared(seed: 778, asHost: true); // 멈춘 채 새 판
      expect(g.stunned, isFalse);
      stepOnMine(g);
      await tester.pump(const Duration(seconds: 2)); // 옛 판의 3초는 지났다
      expect(g.stunned, isTrue);
      await tester.pump(const Duration(milliseconds: 1100));
      expect(g.stunned, isFalse);
      g.dispose();
    }
  });

  testWidgets('지뢰를 밟은 화면: 아래쪽 안내와 빨간 테두리가 3초 뒤 사라진다', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    for (final (still, size, text) in const [
      (false, Size(402, 874), 1.0),
      (true, Size(320, 568), 1.6),
    ]) {
      useScreen(tester, size);
      final tops = <double>[];
      for (final (screen, board, tail) in <(
        Widget Function(MatchService),
        Type,
        String
      )>[
        (
          (s) => TreasureScreen(
              mode: RaceMode.host(Difficulty.beginner, RaceRule.speed),
              service: s),
          TreasureBoard,
          '(1/5)'
        ),
        (
          (s) => CoopScreen(
              mode: RaceMode.host(Difficulty.beginner, RaceRule.coop),
              service: s),
          TouchBoard,
          '파트너 깃발 1개 삭제'
        ),
      ]) {
        final room = _WaitingRoom();
        await tester.pumpWidget(MaterialApp(
            builder: (c, child) => MediaQuery(
                data: MediaQuery.of(c).copyWith(
                    disableAnimations: still,
                    textScaler: TextScaler.linear(text)),
                child: child!),
            home: screen(room)));
        room.start();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        final dynamic g = (tester.widget(find.byType(board)) as dynamic).game;
        final red = find.byType(StunBorders);
        expect(red, findsNothing);

        // 파트너가 꽂은 깃발이 있어야 '깃발 1개 삭제'가 나온다.
        if (g is TouchModel) g.grid[0][0].oppFlagged = true;
        stepOnMine(g);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));
        expect(said('지뢰! 3초 스턴!'), findsOneWidget);
        expect(said(tail), findsOneWidget);
        // 빨간 테두리는 지금 열 수 있는 칸 전부.
        var framed = 0;
        for (var r = 0; r < g.size; r++) {
          for (var c = 0; c < g.size; c++) {
            if (!g.grid[r][c].isRevealed && g.isFrontier(r, c)) framed++;
          }
        }
        expect(tester.widget<StunBorders>(red).cells, hasLength(framed));
        final opened = g.revealedCount;
        for (var r = 0; r < g.size; r++) {
          for (var c = 0; c < g.size; c++) {
            g.tap(r, c);
          }
        }
        expect(g.revealedCount, opened);
        final banner = tester.getRect(find
            .ancestor(of: said(tail), matching: find.byType(FittedBox))
            .first);
        final area = tester.getRect(find.byType(board));
        expect(banner.bottom, closeTo(area.bottom - 87, .1));
        expect(banner.left, greaterThanOrEqualTo(24));
        tops.add(banner.bottom);
        if (still) {
          // 폭발이 끝난 뒤에는 아무것도 움직이지 않는다.
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump(const Duration(milliseconds: 50));
          expect(tester.hasRunningAnimations, isFalse);
        }
        expect(tester.takeException(), isNull);

        await tester.pump(const Duration(milliseconds: 2400));
        await tester.pump(const Duration(milliseconds: 400));
        expect(red, findsNothing);
        expect(said('지뢰! 3초 스턴!'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
      expect(tops.first, closeTo(tops.last, .1));
    }
  });

  testWidgets('게임 화면의 맨 윗줄은 모두 같은 자리 — 배경 없는 <와 가운데 제목', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    for (final (size, text) in const [
      (Size(402, 874), 1.0),
      (Size(320, 568), 1.6),
    ]) {
      useScreen(tester, size);
      const safe = EdgeInsets.only(top: 62, bottom: 34);
      Future<void> show(Widget home, [_WaitingRoom? room]) async {
        await tester.pumpWidget(MaterialApp(
            key: UniqueKey(),
            builder: (c, child) => MediaQuery(
                data: MediaQuery.of(c).copyWith(
                    padding: safe,
                    viewPadding: safe,
                    textScaler: TextScaler.linear(text)),
                child: child!),
            home: home));
        room?.start();
        await tester.pump();
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(seconds: 1)); // 대전의 카운트다운
        }
        expect(tester.takeException(), isNull);
      }

      for (final (title, back, screen) in <(
        String,
        String,
        Widget Function(MatchService)
      )>[
        (
          RaceRule.speed.title,
          '나가기',
          (s) => VersusScreen(
              mode: RaceMode.host(Difficulty.beginner, RaceRule.speed),
              service: s)
        ),
        (
          '보물찾기',
          '나가기',
          (s) => TreasureScreen(
              mode: RaceMode.host(Difficulty.beginner, RaceRule.speed),
              service: s)
        ),
        (
          '너에게 닿기를',
          '나가기',
          (s) => CoopScreen(
              mode: RaceMode.host(Difficulty.beginner, RaceRule.coop),
              service: s)
        ),
        ('보물찾기', '나가기', (_) => const TreasureSoloScreen()),
        ('지뢰 그림찾기', '닫기', (_) => const PictureListScreen()),
        // 숫자판 줄은 작은 폰 + 큰 글씨에서 원래 넘친다 — 여기서는 보통 글씨로만 본다.
        if (text == 1)
          ('1번', '닫기', (_) => const PictureGameScreen(index: 0)),
      ]) {
        final room = _WaitingRoom();
        await show(screen(room), room);
        final bar = find.byType(TopBar);
        final name = find.descendant(of: bar, matching: find.text(title));
        expect(tester.getCenter(name), Offset(size.width / 2, 88),
            reason: title);
        expect(
            tester.getRect(find.descendant(
                of: bar,
                matching: find.byWidgetPredicate(
                    (w) => w is TopBarButton && w.label == back))),
            const Rect.fromLTWH(4, 66, 44, 44),
            reason: title);
        final flag = find.descendant(
            of: bar, matching: find.byType(CircleFlagToggle));
        if (flag.evaluate().isNotEmpty) {
          expect(tester.getRect(flag),
              Rect.fromLTWH(size.width - 50, 69, 38, 38));
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      }

      if (text != 1) continue;
      // 그림 게임의 숫자판·버튼 줄은 솔로와 같은 높이.
      final rows = <(Rect, Rect)>[];
      for (final home in const [
        GameScreen(initialDifficulty: Difficulty.beginner),
        PictureGameScreen(index: 0)
      ]) {
        await show(home);
        rows.add((
          tester.getRect(find.byType(LedCounter).first),
          tester.getRect(find.byType(FaceButton))
        ));
        expect(find.textContaining('×'), findsNothing); // 칸 수 줄이 없다
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      }
      expect(rows.last, rows.first);
      expect(rows.last.$2.top, 116);
    }
  });

  testWidgets('13·23: 칭호 탭은 맨 위에서 열리고, 코인이 모자라면 버튼을 누를 때만 알려 준다',
      (tester) async {
    mockSavedPrefs({'shop.coins': 100});
    await LocalStore.init();
    useScreen(tester, const Size(402, 874));
    await tester.pumpWidget(const MaterialApp(home: AchievementsScreen()));
    await tester.drag(
        find.byType(SingleChildScrollView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    await tester.tap(said('칭호'));
    await tester.pumpAndSettle();
    expect(find.text('칭호 미착용').hitTestable(), findsOneWidget);

    await tester.scrollUntilVisible(find.text('후원자'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('후원자')); // 카드는 눌리지 않는다
    await tester.pump(const Duration(milliseconds: 300));
    expect(said('900개 모자라요'), findsNothing);
    await tester.tap(find.bySemanticsLabel('후원자 칭호 사기, 1,000코인'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(said('900개 모자라요'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('대전: 큰 판의 오른쪽 아래 칸도 1배와 확대에서 모두 깃발 버튼에 안 가리고 눌린다',
      (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    for (final (size, safe, d, room) in const [
      // room: 처음부터 안 가린다(아래를 비웠거나 눕힌 판). 아니면 1배에서 판을 밀어 올린다.
      (Size(402, 874), EdgeInsets.fromLTRB(0, 62, 0, 34), Difficulty.expert, true),
      (Size(402, 874), EdgeInsets.fromLTRB(0, 62, 0, 34), Difficulty.ultimate, false),
      (Size(375, 667), EdgeInsets.only(top: 20), Difficulty.expert, false),
      (Size(375, 667), EdgeInsets.only(top: 20), Difficulty.ultimate, false),
      (Size(667, 375), EdgeInsets.zero, Difficulty.ultimate, true),
    ]) {
      useScreen(tester, size);
      await tester.pumpWidget(MaterialApp(
          key: UniqueKey(),
          builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c).copyWith(padding: safe, viewPadding: safe),
              child: child!),
          home: VersusScreen(mode: RaceMode.bot(d, RaceRule.speed))));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 900));
      }
      final why = '$size ${d.name}';
      final button = find.byType(CircleFlagToggle);
      expect(tester.getRect(button).bottomRight,
          Offset(size.width - 20, size.height - safe.bottom - 12));
      final cells = find.byType(CellView);
      Rect corner() => tester.getRect(cells.last);
      bool hidden() => tester.getRect(button).overlaps(corner());
      final board = tester.getRect(find.byType(BoardWidget));
      Future<void> push(Offset by) async {
        await tester.dragFrom(board.center, by);
        await tester.pump(const Duration(milliseconds: 600));
      }

      Future<void> flag() async {
        final cell = tester.widget<CellView>(cells.last).cell;
        final was = cell.isFlagged;
        await tester.tapAt(corner().center);
        await tester.pump(const Duration(milliseconds: 400));
        expect(cell.isFlagged, !was, reason: why);
      }

      expect(hidden(), !room, reason: why);
      final side = corner().width;
      if (!room) await push(const Offset(0, -150));
      expect(hidden(), isFalse, reason: why);
      expect(corner().width, side);
      await flag();

      // 두 손가락으로 벌리고, 오른쪽 아래 끝까지 민다.
      final at = board.center;
      final f1 = await tester.startGesture(at - const Offset(10, 0), pointer: 11);
      final f2 = await tester.startGesture(at + const Offset(10, 0), pointer: 12);
      for (var i = 1; i <= 10; i++) {
        await f1.moveBy(const Offset(-8, 0));
        await f2.moveBy(const Offset(8, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await f1.up();
      await f2.up();
      await tester.pump(const Duration(milliseconds: 300));
      for (var i = 0; i < 12; i++) {
        await push(const Offset(-120, -90));
      }
      expect(corner().width, greaterThan(side * 1.5));
      expect(hidden(), isFalse, reason: why);
      await flag();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }
  });

  testWidgets('너에게 닿기를: 깃발 버튼은 오른쪽 아래에 떠 있고, 게임 중에만 보인다', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    for (final (size, text) in const [
      (Size(402, 874), 1.0),
      (Size(320, 568), 1.6),
    ]) {
      useScreen(tester, size);
      final room = _WaitingRoom();
      const safe = EdgeInsets.only(top: 62, bottom: 34);
      await tester.pumpWidget(MaterialApp(
          key: UniqueKey(),
          builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c).copyWith(
                  padding: safe,
                  viewPadding: safe,
                  textScaler: TextScaler.linear(text)),
              child: child!),
          home: CoopScreen(
              mode: RaceMode.host(Difficulty.beginner, RaceRule.coop),
              service: room)));
      final button = find.byType(CircleFlagToggle);
      expect(button, findsNothing); // 기다리는 중
      room.start();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final at = tester.getRect(button); // 하나뿐 — 헤더에는 없다
      expect(at,
          Rect.fromLTWH(size.width - 84, size.height - 34 - 76, 64, 64));
      TouchBoard board() => tester.widget(find.byType(TouchBoard));
      expect(board().flagMode, isTrue);
      await tester.tap(button);
      await tester.pump(const Duration(milliseconds: 200));
      expect(board().flagMode, isFalse);

      // 서랍을 열어도, 지뢰를 밟아 안내가 떠도 버튼과 겹치지 않는다.
      await tester.tap(find.bySemanticsLabel('아이템 서랍 열기'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      for (final item in ['자동깃발', '확성기']) {
        expect(tester.getRect(find.text(item)).bottom, lessThan(at.top));
      }
      await tester.tap(find.bySemanticsLabel('아이템 서랍 닫기'));
      await tester.pump(const Duration(seconds: 1));
      final game = board().game;
      game.grid[0][0].oppFlagged = true;
      stepOnMine(game);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      final banner = find.ancestor(
          of: said('파트너 깃발 1개 삭제'), matching: find.byType(FittedBox));
      expect(tester.getRect(banner.first).bottom, lessThan(at.top));
      await tester.pump(const Duration(seconds: 3));

      // 판의 오른쪽 아래 끝 칸도 버튼 위로 올라온다.
      for (final s in tester.stateList<ScrollableState>(find.descendant(
          of: find.byType(TouchBoard), matching: find.byType(Scrollable)))) {
        s.position.jumpTo(s.position.maxScrollExtent);
      }
      await tester.pump();
      final paper = tester.getRect(find
          .descendant(
              of: find.byType(TouchBoard),
              matching: find.byType(RawGestureDetector))
          .last);
      expect(paper.bottom, lessThanOrEqualTo(at.top));

      expect(tester.takeException(), isNull);
      if (text == 1) {
        room.onOpponentLeft!();
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(button, findsNothing); // 결과 창
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }
  });

  test('확성기 물결: 소리가 난 자리·방향·그림 자리', () {
    const v = Size(300, 600);
    // (울린 칸, 소리가 난 자리, 방향)
    for (final (target, spot, name) in const [
      (Offset(150, -900), Offset(150, 0), '위쪽'),
      (Offset(150, 1500), Offset(150, 600), '아래쪽'),
      (Offset(-900, 300), Offset(0, 300), '왼쪽'),
      (Offset(1200, 300), Offset(300, 300), '오른쪽'),
      (Offset(410, -300), Offset(280, 0), '오른쪽 위'),
      (Offset(410, 900), Offset(280, 600), '오른쪽 아래'),
      (Offset(-110, 900), Offset(20, 600), '왼쪽 아래'),
      (Offset(-110, -300), Offset(20, 0), '왼쪽 위'),
      (Offset(300, 0), Offset(300, 0), '오른쪽 위'), // 꼭 모서리
      (Offset(40, 500), Offset(40, 500), '지금 보는 화면 안'),
    ]) {
      expect((soundSpot(target, v) - spot).distance, lessThan(0.01),
          reason: name);
      expect(soundDirection(target, v), name);
    }
    // 그림은 가장자리에서 27 안쪽.
    expect(soundBadge(const Offset(225, 0), v, []), const Offset(225, 27));
    expect(soundBadge(const Offset(300, 600), v, []), const Offset(273, 573));
    // 깃발 버튼에 가려지면 가장자리를 따라 비킨다.
    const flag = Rect.fromLTWH(228, 536, 64, 64);
    final low = soundBadge(const Offset(240, 600), v, const [flag]);
    expect(low.dy, 573);
    expect(low.dx, lessThan(228 - 20));
    final side = soundBadge(const Offset(300, 560), v, const [flag]);
    expect(side.dx, 273);
    expect(side.dy, lessThan(536 - 20));
    // 닫힌 손잡이는 그림에 닿지 않고, 열린 서랍은 비켜 간다.
    const closed = Rect.fromLTWH(294, 380, 18, 84);
    expect(soundBadge(const Offset(300, 420), v, const [closed]),
        const Offset(273, 420));
    const open = Rect.fromLTWH(190, 370, 122, 104);
    final up = soundBadge(const Offset(300, 420), v, const [open, flag]);
    expect(up.dx, 273);
    expect(up.dy, lessThan(370 - 20));
  });

  testWidgets('너에게 닿기를 확성기: 파트너가 울리면 물결, 내가 울리면 아래쪽 문구', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    useScreen(tester, const Size(402, 874));
    final sem = tester.ensureSemantics();
    final room = _WaitingRoom();
    const safe = EdgeInsets.only(top: 62, bottom: 34);
    await tester.pumpWidget(MaterialApp(
        builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(
                padding: safe, viewPadding: safe, disableAnimations: true),
            child: child!),
        home: CoopScreen(
            mode: RaceMode.host(Difficulty.beginner, RaceRule.coop),
            service: room)));
    room.start();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final game = tester.widget<TouchBoard>(find.byType(TouchBoard)).game;

    // 시작점의 바로 위 — 판의 맨 윗줄에서 울렸다.
    room.onPing!(game.myStart.$2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.bySemanticsLabel('파트너가 확성기를 울렸어요, 위쪽'), findsOneWidget);
    expect(find.textContaining('이쪽에서'), findsNothing);
    // 물결은 누르기를 가로막지 않는다.
    final wave = tester.getRect(find.byType(SoundWave));
    final hits = tester.hitTestOnBinding(wave.topCenter + const Offset(0, 27));
    expect(
        hits.path.any((e) =>
            e.target ==
            tester.renderObject(find
                .descendant(
                    of: find.byType(TouchBoard),
                    matching: find.byType(RawGestureDetector))
                .last)),
        isTrue);
    // 판을 밀면 울린 자리도 따라 움직인다.
    Offset target() => tester.widget<SoundWave>(find.byType(SoundWave)).target();
    final before = target();
    final scroll = tester
        .stateList<ScrollableState>(find.descendant(
            of: find.byType(TouchBoard), matching: find.byType(Scrollable)))
        .last
        .position;
    scroll.jumpTo(scroll.pixels + 100);
    expect((target() - before - const Offset(-100, 0)).distance, lessThan(0.01));
    await tester.pump(const Duration(milliseconds: 4700));
    expect(find.byType(SoundWave), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.byType(SoundWave), findsNothing);

    // 내가 울리면 아래쪽 문구만. 스턴 중에는 스턴 문구만 보인다.
    final mine = said('📣 파트너에게 확성기를 울렸어요!');
    expect(game.useMegaphone(), isTrue);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SoundWave), findsNothing);
    final mineY = tester.getCenter(find.byType(CapsuleToast)).dy;
    expect(mineY, closeTo(720, 1.5));
    expect(tester.getRect(mine).bottom,
        lessThan(tester.getRect(find.byType(CircleFlagToggle)).top));
    stepOnMine(game);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(mine, findsNothing);
    expect(said('파트너 깃발 1개 삭제'), findsNothing); // 파트너 깃발이 없었다
    final stun = find.ancestor(
        of: said('지뢰! 3초 스턴!'), matching: find.byType(FittedBox));
    // 테스트 글꼴은 넓어서 빨간 안내가 조금 줄어든다(아래 끝은 그대로).
    expect(tester.getCenter(stun.first).dy, closeTo(mineY, 4));
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    sem.dispose();
  });

  testWidgets('묻는 창: 작은 폰·큰 글씨·긴 글에서도 넘치지 않고 버튼이 보인다', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    late BuildContext context;
    for (final (size, text) in const [
      (Size(402, 874), 1.0),
      (Size(320, 568), 1.6),
    ]) {
      useScreen(tester, size);
      const safe = EdgeInsets.only(top: 20, bottom: 34);
      await tester.pumpWidget(MaterialApp(
          key: ValueKey(size),
          builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c).copyWith(
                  padding: safe,
                  viewPadding: safe,
                  textScaler: TextScaler.linear(text)),
              child: child!),
          home: Builder(builder: (c) {
            context = c;
            return const SizedBox();
          })));

      // 나갈지 묻기 — 바깥을 누르거나 끌어내리면 계속하기.
      Future<bool> leave;
      for (final stay in <Future<void> Function()>[
        () => tester.tap(find.text('계속하기')),
        () => tester.tapAt(const Offset(5, 5)),
        () => tester.fling(find.text('지금 나갈까요?'), const Offset(0, 300), 1500),
      ]) {
        leave = confirmLeaveMatch(context, '나가면 파트너의 판도 끝나요.');
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(find.text('나가기')).dx,
            lessThan(tester.getTopLeft(find.text('계속하기')).dx));
        await stay();
        await tester.pumpAndSettle();
        expect(await leave, isFalse);
      }
      leave = confirmLeaveMatch(context, '나가면 파트너의 판도 끝나요.');
      await tester.pumpAndSettle();
      await tester.tap(find.text('나가기'));
      await tester.pumpAndSettle();
      expect(await leave, isTrue);

      // 긴 공지 시트 — 본문만 스크롤되고 제목과 버튼은 화면 안에 있다.
      final notice = Notice(
          id: 'n$text',
          title: '긴 공지 제목이 두 줄을 넘겨도 괜찮아야 해요',
          body: '아주 긴 공지 내용이에요. ' * 80,
          date: DateTime(2026, 12, 28),
          pinned: false,
          showPopup: true);
      for (final (button, muted) in [('닫기', false), ('오늘은 그만 보기', true)]) {
        final shown = showNoticePopup(context, notice);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('2026.12.28'), findsOneWidget);
        expect(tester.getRect(find.text(button)).bottom,
            lessThan(size.height - 34));
        final sheet = tester.getRect(find.byType(ClipRSuperellipse));
        expect(sheet.height, size.height * 0.8);
        final title = said('긴 공지 제목');
        final top = tester.getRect(title);
        final body = tester.state<ScrollableState>(find.byType(Scrollable).last);
        expect(body.position.maxScrollExtent, greaterThan(0));
        await tester.dragFrom(
            sheet.center + const Offset(0, 40), const Offset(0, -200));
        await tester.pumpAndSettle();
        expect(body.position.pixels, greaterThan(0));
        expect(tester.getRect(title), top);
        await tester.tap(find.text(button));
        await tester.pumpAndSettle();
        await shown;
        expect(LocalStore.shared.isNoticeDismissedToday(notice.id), muted);
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('묻는 창: 화면 읽기에 제목과 버튼이 읽힌다', (tester) async {
    final sem = tester.ensureSemantics();
    mockSavedPrefs({});
    await LocalStore.init();
    late BuildContext context;
    await tester.pumpWidget(page(Builder(builder: (c) {
      context = c;
      return const SizedBox();
    })));
    showNoticePopup(
        context,
        Notice(
            id: 'n',
            title: '새 소식',
            body: '내용',
            date: DateTime(2026, 12, 28),
            pinned: false,
            showPopup: true));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('새 소식'), findsWidgets);
    expect(
        tester.getSemantics(find.bySemanticsLabel('오늘은 그만 보기')),
        isSemantics(isButton: true, hasTapAction: true));
    sem.dispose();
  });

  testWidgets('너에게 닿기를 결과: 성공·나감 모두 버튼 둘, 닫고 판을 봤다가 다시 연다', (tester) async {
    for (final (size, text) in const [
      (Size(402, 874), 1.0),
      (Size(320, 568), 1.6),
    ]) {
      for (final (how, title, note) in [
        ('won', '서로에게 닿았어요!', '걸린 시간'),
        ('left', '게임 종료', '파트너가 나갔어요'),
      ]) {
        mockSavedPrefs({});
        await LocalStore.init();
        useScreen(tester, size);
        final room = _WaitingRoom();
        await tester.pumpWidget(MaterialApp(
            key: UniqueKey(),
            builder: (c, child) => MediaQuery(
                data: MediaQuery.of(c)
                    .copyWith(textScaler: TextScaler.linear(text)),
                child: child!),
            home: CoopScreen(
                mode: RaceMode.host(Difficulty.beginner, RaceRule.coop),
                service: room)));
        room.start();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        if (how == 'won') {
          room.onOpponent!(OpponentStatus(phase: RacerPhase.won));
        } else {
          room.onOpponentLeft!();
        }
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
        expect(find.text(title), findsOneWidget);
        expect(said(note), findsOneWidget);
        expect(find.byType(ConfettiView),
            how == 'won' ? findsOneWidget : findsNothing);
        expect(find.text('다시 하기'), findsOneWidget);
        expect(tester.getRect(find.text('나가기')).bottom, lessThan(size.height));
        await tester.tapAt(const Offset(150, 100));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.text(title), findsNothing);
        await tester.tap(find.text('결과 보기'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.text(title), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 3));
      }
    }
  });

  testWidgets('나갈지 묻는 사이 판이 끝나면 묻는 시트 대신 결과가 뜨고, 막 올라올 때 누른 것으로는 안 닫힌다',
      (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    useScreen(tester, const Size(402, 874));
    final mode = RaceMode.host(Difficulty.beginner, RaceRule.coop);
    for (final screen in <Widget Function(MatchService)>[
      (s) => CoopScreen(mode: mode, service: s),
      (s) => TreasureScreen(mode: mode, service: s),
    ]) {
      final room = _WaitingRoom();
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: screen(room)));
      room.start();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final games = LocalStore.shared.gamesSinceAd;
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('지금 나갈까요?'), findsOneWidget);
      room.onOpponent!(OpponentStatus(phase: RacerPhase.won));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(const Offset(200, 200));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('지금 나갈까요?'), findsNothing);
      expect(find.text('나가기'), findsOneWidget);
      expect(find.byType(ReviewBar), findsNothing);
      expect(LocalStore.shared.gamesSinceAd, games + 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    }
  });

  testWidgets('자리비움: 60초에 뜨고 70초에 나간다. 화면을 만지거나 판을 밀면 다시 센다', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    var clock = DateTime(2026);
    RaceController.now = () => clock;
    addTearDown(() => RaceController.now = DateTime.now);
    for (final (size, text) in const [
      (Size(402, 874), 1.0),
      (Size(320, 568), 1.6),
    ]) {
      useScreen(tester, size);
      const safe = EdgeInsets.only(top: 62, bottom: 34);
      late BuildContext home;
      await tester.pumpWidget(MaterialApp(
          key: UniqueKey(),
          builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c).copyWith(
                  padding: safe,
                  viewPadding: safe,
                  textScaler: TextScaler.linear(text)),
              child: child!),
          home: Builder(builder: (c) {
            home = c;
            return const SizedBox();
          })));
      Navigator.of(home).push(MaterialPageRoute(
          builder: (_) => VersusScreen(
              mode: RaceMode.bot(Difficulty.expert, RaceRule.speed))));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 900));
      }
      Future<void> pass(int seconds) async {
        for (var i = 0; i < seconds; i++) {
          clock = clock.add(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
        }
      }

      final banner = find.byType(AfkWarningBanner);
      final flag = find.byType(CircleFlagToggle);
      final board = tester.getCenter(find.byType(BoardWidget));
      await tester.tapAt(const Offset(200, 90)); // 여기서부터 센다
      await pass(59);
      expect(banner, findsNothing);
      await pass(1);
      expect(said('10초 후 자동으로 나가요 · 탭하면 계속하기'), findsOneWidget);
      final box = tester.getRect(find
          .descendant(of: banner, matching: find.byType(GestureDetector))
          .first);
      final button = tester.getRect(flag);
      expect(box.left, 16);
      expect(box.right, button.left - 12);
      expect(box.bottom, lessThanOrEqualTo(button.bottom + .1));
      // 한 줄이면 깃발 버튼과 가운데를 맞추고, 글이 길면 아래를 맞춰 위로 커진다.
      box.height <= button.height
          ? expect(box.center.dy, closeTo(button.center.dy, .1))
          : expect(box.bottom, closeTo(button.bottom, .1));
      await pass(3);
      expect(said('7초 후 자동으로 나가요'), findsOneWidget);

      // 안내를 누르면 사라지고, 다시 60초를 센다.
      await tester.tapAt(box.center);
      await tester.pump();
      expect(banner, findsNothing);
      await pass(50);

      // 판을 밀기만 해도(칸은 그대로) 다시 60초.
      final game = tester.widget<BoardWidget>(find.byType(BoardWidget)).game;
      String cells() => [
            for (final row in game.grid)
              for (final c in row) '${c.isRevealed}${c.isFlagged}'
          ].join();
      final before = cells();
      await tester.dragFrom(board, const Offset(-60, -40));
      await tester.pump();
      expect(cells(), before);
      await pass(59);
      expect(banner, findsNothing);
      await pass(1);
      expect(banner, findsOneWidget);

      // 안내가 떠 있을 때 화면 아무 데나 만져도 사라진다.
      await tester.tapAt(const Offset(200, 90));
      await tester.pump();
      expect(banner, findsNothing);

      // 나갈지 묻는 창에서 '계속하기'를 눌러도 다시 센다.
      await pass(50);
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 400));
      await pass(15);
      await tester.tap(find.text('계속하기'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(banner, findsNothing);

      final losses = LocalStore.shared.raceLosses;
      await pass(69);
      expect(find.byType(VersusScreen), findsOneWidget);
      expect(said('1초 후 자동으로 나가요'), findsOneWidget);
      await pass(1);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(VersusScreen), findsNothing);
      expect(LocalStore.shared.raceLosses, losses + 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }
  });

  testWidgets('대전 스피드: 밟으면 버튼·서랍 없이 지켜보고, 결과 시트는 이유 없이 버튼 둘', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    useScreen(tester, const Size(402, 874));
    await tester.pumpWidget(MaterialApp(
        home: VersusScreen(
            mode: RaceMode.bot(Difficulty.beginner, RaceRule.speed))));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 900));
    }
    expect(find.text('스피드'), findsOneWidget);
    expect(find.byType(CircleFlagToggle), findsOneWidget);
    // 서랍은 깃발 버튼보다 나중에 그려진다(겹치면 위).
    final order = tester.allWidgets.toList();
    expect(order.indexWhere((w) => w is ItemDock),
        greaterThan(order.indexWhere((w) => w is CircleFlagToggle)));

    final game = tester.widget<BoardWidget>(find.byType(BoardWidget)).game;
    final i = [
      for (final row in game.grid) ...row
    ].indexWhere((c) => c.isMine);
    game.reveal(i ~/ game.cols, i % game.cols);
    await tester.pump();
    expect(said('상대를 지켜보는 중'), findsOneWidget);
    expect(find.text('15초'), findsOneWidget);
    expect(find.byType(CircleFlagToggle), findsNothing);
    expect(find.byType(ItemDock), findsNothing);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(said('지켜보는 중'), findsNothing);
    expect(said('밟았어요'), findsNothing);
    expect(find.text('나가기'), findsOneWidget);
    expect(find.text('다시 매칭'), findsOneWidget);
    await tester.tapAt(const Offset(200, 200));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('다시 매칭'), findsNothing);
    expect(find.byType(ReviewBar), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
