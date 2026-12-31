import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/core/game_model.dart';
import 'package:mine_app/core/local_store.dart';
import 'package:mine_app/core/types.dart';
import 'package:mine_app/modes/treasure_model.dart';
import 'package:mine_app/shop/rewarded_ads.dart';

import 'prefs_helper.dart';

/// 2026-12 전체 점검에서 고친 버그가 되살아나지 않는지.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('50판이 넘어도 클리어 횟수와 최고 기록이 남는다', () async {
    mockSavedPrefs({});
    final s = await LocalStore.init();
    s.recordSolo(Difficulty.beginner, 10);
    for (var i = 0; i < 60; i++) {
      s.recordSolo(Difficulty.beginner, 100);
    }
    expect(s.soloClearCount(Difficulty.beginner), 61);
    expect(s.soloBest(Difficulty.beginner), 10);
    expect(s.recordSolo(Difficulty.beginner, 50), isFalse);
  });

  test('같은 결제 거래는 한 번만 지급된다', () async {
    mockSavedPrefs({});
    final s = await LocalStore.init();
    expect(s.markPurchaseDelivered('T1'), isTrue);
    expect(s.markPurchaseDelivered('T1'), isFalse);
    expect(s.markPurchaseDelivered('T2'), isTrue);
  });

  test('32비트를 넘는 판 코드도 표시 코드와 같은 판이 된다', () {
    final p = GameModel.parse('B-ZZZZZZZZ')!;
    expect(GameModel.parse(GameModel.makeCode(p.$1, p.$2, p.$3)), p);
  });

  test('판 코드: 첫 칸을 어디로 열었든 코드를 넣으면 똑같은 판이 나온다', () {
    String mines(GameModel g) => [
          for (final row in g.grid)
            for (final c in row) c.isMine ? '*' : (c.isRevealed ? 'o' : '.')
        ].join();
    for (final d in Difficulty.values) {
      for (final (r, c) in [(0, 0), (d.rows - 1, d.cols - 1), (4, 5)]) {
        final a = GameModel()..startSolo(d);
        expect(a.boardCode, isNull, reason: '지뢰가 정해지기 전에는 코드가 없다');
        a.reveal(r, c);
        final board = mines(a);
        final b = GameModel();
        expect(b.loadCode(a.boardCode!), isTrue);
        expect(mines(b), board);
        expect((b.state, b.boardCode), (GameState.ready, a.boardCode));
        a.dispose();
        b.dispose();
      }
    }
    // 첫 칸이 없는 예전 코드도 열린다.
    final old = GameModel();
    expect(old.loadCode('B-TEST1'), isTrue);
    expect(old.grid.expand((r) => r).any((c) => c.isRevealed), isFalse);
    old.dispose();
  });

  test('이어하기: 이 판에서 쓴 아이템 횟수는 다시 차지 않는다', () {
    GameModel game() => GameModel()
      ..autoFlagSupplier = (() => 10)
      ..radarSupplier = (() => 10);
    final a = game()
      ..startSolo(Difficulty.expert)
      ..reveal(8, 8);
    expect((a.autoFlagTickets, a.radarTickets), (5, 2));
    expect(a.useRadar(), isTrue);
    outer:
    for (var r = 0; r < a.rows; r++) {
      for (var c = 0; c < a.cols; c++) {
        if (a.useAutoFlag(r, c)) break outer;
      }
    }
    expect((a.autoFlagTickets, a.radarTickets), (4, 1));
    // 두 번 껐다 켜도 그대로다.
    final b = game()..restore(a.makeResumeSnapshot()!);
    final c = game()..restore(b.makeResumeSnapshot()!);
    expect((c.autoFlagTickets, c.radarTickets), (4, 1));
    expect(c.boardCode, a.boardCode);
    // 보유분이 더 적으면 보유분까지만.
    final d = GameModel()
      ..autoFlagSupplier = (() => 1)
      ..restore(a.makeResumeSnapshot()!);
    expect((d.autoFlagTickets, d.radarTickets), (1, 0));
    for (final g in [a, b, c, d]) {
      g.dispose();
    }
  });

  test('이어하기: 밟은 지뢰는 빨간 깃발로 남고, 껐다 켜도 유지된다', () {
    final a = GameModel()..loadCode('B-29VG05I8');
    List<Cell> cells(GameModel g) => g.grid.expand((r) => r).toList();
    Set<int> red(GameModel g) =>
        {for (final c in cells(g)) if (c.wasExploded && c.isFlagged) c.id};
    final mines = [for (final c in cells(a)) if (c.isMine) c.id];
    void step(int i) => a.reveal(i ~/ a.cols, i % a.cols);

    a.toggleFlag(mines[4] ~/ a.cols, mines[4] % a.cols); // 직접 꽂은 깃발은 보통 깃발
    for (var n = 1; n <= 2; n++) {
      step(mines[n]);
      expect(a.state, GameState.lost);
      a.continueGame();
      expect(a.state, GameState.playing);
      expect(red(a), mines.sublist(1, n + 1).toSet()); // 앞서 밟은 것도 계속
      expect(a.minesRemaining, mines.length - 1 - n); // 남은 지뢰 수는 그대로 센다
    }

    // 앱을 껐다 켜기(JSON으로 저장됐다 돌아온다).
    final saved = jsonDecode(jsonEncode(a.makeResumeSnapshot()))
        as Map<String, dynamic>;
    final b = GameModel()..restore(saved);
    expect(red(b), red(a));
    expect(b.minesRemaining, a.minesRemaining);

    // 표시가 없는 옛 저장은 보통 깃발로 열린다.
    for (final c in saved['cells'] as List) {
      (c as Map).remove('w');
    }
    final old = GameModel()..restore(saved);
    expect(old.state, GameState.playing);
    expect(red(old), isEmpty);
    expect(old.minesRemaining, a.minesRemaining);

    a.newGame();
    expect(cells(a).any((c) => c.wasExploded), isFalse);
    for (final g in [a, b, old]) {
      g.dispose();
    }
  });

  test('망가진 이어하기 값은 무시한다', () {
    const d = Difficulty.beginner;
    final g = GameModel()
      ..restore({
        'difficulty': d.label,
        'cells': [for (var i = 0; i < d.rows * d.cols; i++) <String, Object>{}],
      });
    expect(g.state, GameState.ready);
    g.dispose();
  });

  testWidgets('지뢰를 밟은 직후 화면을 닫아도 오류가 없다', (tester) async {
    final m = TreasureModel(size: 15);
    outer:
    for (var r = 0; r < m.size; r++) {
      for (var c = 0; c < m.size; c++) {
        if (m.grid[r][c].isMine && m.isFrontier(r, c)) {
          m.tap(r, c);
          break outer;
        }
      }
    }
    expect(m.minesHit, 1);
    m.dispose();
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('전면 광고는 세 판이 끝날 때마다 한 번, 광고 제거를 사면 안 뜬다', (tester) async {
    mockSavedPrefs({});
    final s = await LocalStore.init();
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final ads = InterstitialAdManager.shared;
    final close = find.bySemanticsLabel('닫기');

    // 판을 n번 끝낸 뒤 나갈 때 광고가 떴는지.
    Future<bool> shownAfter(int n) async {
      for (var i = 0; i < n; i++) {
        ads.gameFinished();
      }
      ads.maybeShow(tester.element(find.byType(SizedBox).first));
      await tester.pumpAndSettle();
      final shown = close.evaluate().isNotEmpty;
      if (shown) {
        await tester.tap(close);
        await tester.pumpAndSettle();
      }
      return shown;
    }

    expect(await shownAfter(2), isFalse);
    expect(await shownAfter(1), isTrue);
    expect(await shownAfter(0), isFalse); // 띄운 뒤엔 다시 0부터
    expect(await shownAfter(3), isTrue); // 바로 이어서 세 판이어도 뜬다
    s.adsRemoved = true;
    expect(await shownAfter(5), isFalse);
  });
}
