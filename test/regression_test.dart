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
    expect(GameModel.parse(GameModel.makeCode(p.$1, p.$2)), p);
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
