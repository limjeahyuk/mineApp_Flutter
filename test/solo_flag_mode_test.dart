import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/core/game_model.dart';
import 'package:mine_app/core/local_store.dart';
import 'package:mine_app/core/theme.dart';
import 'package:mine_app/game/board_widget.dart';
import 'package:mine_app/game/cell_view.dart';
import 'package:mine_app/game/game_screen.dart';

import 'prefs_helper.dart';

void main() {
  testWidgets('솔로: 첫 칸을 열면 깃발 모드가 켜지고, 직접 끄면 그대로, 다시 시작하면 꺼진다', (tester) async {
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

    game.resetCurrentGame();
    await tester.pump();
    game.reveal(0, 0);
    await tester.pump();
    expect(board().flagMode, isTrue);
    game.resetCurrentGame();
    await tester.pump();
    expect(board().flagMode, isFalse);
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
}
