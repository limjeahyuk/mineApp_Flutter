import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/core/local_store.dart';
import 'package:mine_app/modes/picture_puzzle.dart';
import 'package:mine_app/modes/picture_screen.dart';
import 'package:mine_app/modes/picture_stages.dart';

import 'prefs_helper.dart';

void main() {
  test('모든 판은 찍지 않고 풀리고, 정한 단계의 추리가 꼭 필요하다', () {
    for (final s in pictureStages) {
      final solver = PictureSolver(s.puzzle);
      final steps = solver.grade(max: s.level);
      expect(steps, isNotNull, reason: '${s.name}: 추리로 안 풀림');
      if (s.level != LogicLevel.single) {
        final easier = LogicLevel.values[s.level.index - 1];
        expect(solver.grade(max: easier), isNull, reason: '${s.name}: 너무 쉬움');
      }
    }
  });

  test('풀이기가 확정한 칸은 항상 정답과 같다', () {
    for (final s in pictureStages) {
      final p = s.puzzle;
      final solved = p.initial();
      while (solved.contains(false)) {
        final d = PictureSolver(p).next(solved)!;
        d.cells.forEach(
            (i, v) => expect(v, p.isPicture[i], reason: '${s.name} $i'));
        for (final i in d.cells.keys) {
          p.solve(i, solved);
        }
      }
    }
  });

  test('틀리면 정답이 공개되고 목숨이 준다. 세 번이면 끝', () {
    final g = PictureGame(pictureStages.first.puzzle);
    final p = g.puzzle;
    for (var n = 1; n <= PictureGame.maxLives; n++) {
      final i = [for (var i = 0; i < p.length; i++) i]
          .firstWhere((i) => !g.solved[i] && p.isPicture[i]);
      expect(g.mark(i, picture: false), isFalse);
      expect(g.solved[i], isTrue);
      expect(g.lives, PictureGame.maxLives - n);
    }
    expect(g.lost, isTrue);
    expect(g.won, isFalse);
  });

  testWidgets('그림 칸에 모두 깃발을 꽂으면 완성', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    await tester.pumpWidget(
        const MaterialApp(home: PictureGameScreen(index: 0)));
    expect(find.textContaining('완성!'), findsNothing);
    await tester.tap(find.text('열기 모드'));
    await tester.pump(const Duration(milliseconds: 200));
    final p = pictureStages.first.puzzle;
    for (var i = 0; i < p.length; i++) {
      if (p.isPicture[i]) await tester.tap(find.byKey(ValueKey('cell$i')));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('사과 완성!'), findsOneWidget);
    expect(find.textContaining('실수 0번'), findsOneWidget);
  });
}
