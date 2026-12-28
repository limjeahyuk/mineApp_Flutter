import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/core/local_store.dart';
import 'package:mine_app/modes/picture_puzzle.dart';
import 'package:mine_app/modes/picture_screen.dart';
import 'package:mine_app/modes/picture_stages.dart';

import 'prefs_helper.dart';

void main() {
  test('모든 판은 찍지 않고 풀리고, 고민할 곳의 수가 표시와 같다', () {
    for (final s in pictureStages) {
      final g = PictureSolver(s.puzzle).grade();
      expect(g, isNotNull, reason: '${s.name}: 추리로 안 풀림');
      expect(g!.thinking, s.thinking, reason: s.name);
    }
  });

  test('깃발 숫자는 주변의 안전한 칸 수. 안전한 칸을 다 찾은 숫자는 나머지를 색칠한다', () {
    PicturePuzzle p(List<bool> pic, List<int> start) =>
        PicturePuzzle(rows: 4, cols: 3, isPicture: pic, start: start);
    // 가운데 깃발 둘레에 안전한 칸 하나(오른쪽 위).
    final one = p([
      for (final c in '##.######...'.split('')) c == '#',
    ], [
      4
    ]);
    expect(one.safeCount[4], 1);
    final g = PictureGame(one);
    expect(g.solved.where((s) => s).length, 1);
    expect(g.finishAround(4), isFalse); // 안전한 칸을 아직 못 찾음
    g.mark(2, picture: false);
    expect(g.finishAround(4), isTrue);
    expect(g.solved.sublist(0, 9), everyElement(isTrue));
    expect(g.solved.sublist(9), everyElement(isFalse)); // 더 번지지 않는다
    expect(g.won, isTrue); // 남은 칸이 전부 안전
  });

  test('주변 지뢰에 깃발을 다 꽂은 숫자를 누르면 나머지가 열린다', () {
    final g = PictureGame(PicturePuzzle(
      rows: 4,
      cols: 3,
      isPicture: [for (final c in '##.##....#..'.split('')) c == '#'],
      start: [4],
    ));
    expect(g.puzzle.safeCount[4], 5);
    g.mark(0, picture: true);
    g.mark(1, picture: true);
    expect(g.finishAround(4), isFalse); // 깃발이 하나 모자람
    g.mark(3, picture: true);
    expect(g.finishAround(4), isTrue);
    expect(g.solved.sublist(0, 9), everyElement(isTrue));
    expect(g.solved.sublist(9), everyElement(isFalse));
    expect(g.lives, PictureGame.maxLives);
  });

  test('풀이기가 확정한 칸은 항상 정답과 같다', () {
    for (final s in pictureStages) {
      final p = s.puzzle;
      final solved = p.initial();
      while (!p.isDone(solved)) {
        final d = PictureSolver(p).next(solved)!;
        d.cells.forEach(
            (i, v) => expect(v, p.isPicture[i], reason: '${s.name} $i'));
        for (final i in d.cells.keys) {
          solved[i] = true;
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
    await tester
        .pumpWidget(const MaterialApp(home: PictureGameScreen(index: 0)));
    expect(find.textContaining('완성!'), findsNothing);
    final p = pictureStages.first.puzzle;
    for (var i = 0; i < p.length; i++) {
      if (p.isPicture[i]) await tester.tap(find.byKey(ValueKey('cell$i')));
      await tester.pump();
    }
    // 색칠 애니메이션이 끝난 뒤에 이름이 나온다.
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('사과 완성!'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('사과 완성!'), findsOneWidget);
    expect(find.textContaining('실수 0번'), findsOneWidget);
  });
}
