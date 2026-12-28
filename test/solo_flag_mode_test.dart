import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/core/board.dart';
import 'package:mine_app/core/local_store.dart';
import 'package:mine_app/game/board_widget.dart';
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
}
