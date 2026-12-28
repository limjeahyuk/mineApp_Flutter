import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/core/local_store.dart';
import 'package:mine_app/modes/picture_puzzle.dart';
import 'package:mine_app/modes/picture_screen.dart';
import 'package:mine_app/modes/picture_stages.dart';

import 'prefs_helper.dart';

void main() {
  test('모든 판은 찍지 않고 풀리고, 고민할 곳의 수가 표시와 같고 뒤로 갈수록 는다', () {
    final counts = [for (final s in pictureStages) s.thinking];
    expect(counts, [...counts]..sort());
    for (final s in pictureStages) {
      final g = PictureSolver(s.puzzle).grade();
      expect(g, isNotNull, reason: '${s.name}: 추리로 안 풀림');
      expect(g!.thinking, s.thinking, reason: s.name);
    }
  });

  test('풀이기가 확정한 칸은 항상 정답과 같다', () {
    for (final s in pictureStages) {
      final p = s.puzzle;
      final solved = p.initial();
      while (!p.isDone(solved)) {
        final d = PictureSolver(p).next(solved)!;
        d.cells
            .forEach((i, v) => expect(v, p.isMine[i], reason: '${s.name} $i'));
        for (final i in d.cells.keys) {
          p.reveal(solved, i);
        }
      }
    }
  });

  // 3열 판. #=지뢰, 처음에 [start]가 열린다.
  PictureGame game(String cells, int start) => PictureGame(PicturePuzzle(
        rows: cells.length ~/ 3,
        cols: 3,
        isMine: [for (final c in cells.split('')) c == '#'],
        start: start,
      ));

  test('모든 숫자는 주변 지뢰 수. 0은 번지고 깃발 칸은 건너뛴다', () {
    final g = game('#........', 1);
    expect(g.puzzle.mineCount[1], 1);
    g.press(6, flag: true); // 맨땅에 꽂은 깃발
    g.press(8, flag: false);
    expect(g.opened[8], isTrue);
    expect(g.opened[6], isFalse);
    expect(g.won, isFalse); // 잘못 꽂은 깃발을 빼고 열어야 끝난다
    g.press(6, flag: true);
    g.press(6, flag: false);
    expect(g.won, isTrue);
  });

  test('깃발은 맨땅에 꽂아도 목숨이 줄지 않고, 맞은 깃발과 똑같이 보인다', () {
    final g = game('##.......', 4);
    expect(g.press(0, flag: true), PictureMove.flagged);
    expect(g.press(2, flag: true), PictureMove.flagged);
    expect(g.lives, PictureGame.maxLives);
    for (final i in [0, 2]) {
      expect(g.isFlag(i) && g.showsNumber(i), isTrue);
    }
    expect(g.won, isFalse);
    // 깃발 수는 지뢰 수까지다.
    expect(g.flagsLeft, 0);
    expect(g.press(1, flag: true), PictureMove.outOfFlags);
    expect(g.press(2, flag: true), PictureMove.unflagged);
    expect(g.press(1, flag: true), PictureMove.flagged);
    expect(g.won, isTrue); // 지뢰에만 모두 꽂으면 끝
  });

  test('지뢰를 열면 목숨이 줄고 세 번이면 끝. 깃발은 열리지 않는다', () {
    final g = game('####.....', 4);
    g.press(3, flag: true);
    expect(g.press(3, flag: false), isNot(PictureMove.exploded));
    expect(g.lives, PictureGame.maxLives);
    for (var i = 0; i < 3; i++) {
      expect(g.press(i, flag: false), PictureMove.exploded);
      expect(g.lives, PictureGame.maxLives - i - 1);
    }
    expect(g.lost, isTrue);
    expect(g.won, isFalse);
  });

  test('숫자 누르기: 깃발이 숫자만큼이면 나머지를 열고, 잘못 꽂았으면 터진다', () {
    final ok = game('#........#..', 4);
    ok.press(0, flag: true);
    expect(ok.press(4, flag: false), PictureMove.opened);
    expect(ok.opened.sublist(1, 9), everyElement(isTrue));
    expect(ok.lives, PictureGame.maxLives);
    final g = game('##.......#..', 4);
    expect(g.press(4, flag: false), PictureMove.none); // 깃발이 모자람
    g.press(0, flag: true);
    g.press(2, flag: true); // 틀린 깃발
    expect(g.press(4, flag: false), PictureMove.exploded);
    expect(g.mistakes, 1);
    expect(g.exploded, {1});
  });

  test('숫자 누르기: 남은 칸이 전부 지뢰여야 하면 깃발을 꽂는다', () {
    final g = game('#####.###.##', 5);
    expect(g.puzzle.mineCount[5], 5);
    expect(g.press(5, flag: false), PictureMove.flagged);
    expect(g.flags, {1, 2, 4, 7, 8});
  });

  testWidgets('지뢰에 모두 깃발을 꽂으면 완성', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    await tester
        .pumpWidget(const MaterialApp(home: PictureGameScreen(index: 0)));
    expect(find.textContaining('완성!'), findsNothing);
    final p = pictureStages.first.puzzle;
    final open = p.initial();
    for (var i = 0; i < p.length; i++) {
      if (p.isMine[i] && !open[i]) {
        await tester.tap(find.byKey(ValueKey('cell$i')));
      }
      await tester.pump();
    }
    // 색칠 애니메이션이 끝난 뒤에 이름이 나온다.
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('${pictureStages.first.name} 완성!'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('${pictureStages.first.name} 완성!'), findsOneWidget);
    expect(find.textContaining('실수 0번'), findsOneWidget);
    // 앱을 껐다 켜도 깬 판이 남는다.
    await LocalStore.init();
    expect(LocalStore.shared.clearedPictures, {pictureStages.first.name});
  });

  test('판 이름은 겹치지 않는다(깬 기록의 키)', () {
    expect(
        {for (final s in pictureStages) s.name}.length, pictureStages.length);
  });

  testWidgets('큰 판은 시작 칸이 누를 만한 크기로 화면 안에 보인다', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    for (var i = 0; i < pictureStages.length; i++) {
      if (pictureStages[i].art.length < 20) continue;
      await tester.pumpWidget(
          MaterialApp(key: ValueKey(i), home: PictureGameScreen(index: i)));
      final cell =
          tester.getRect(find.byKey(ValueKey('cell${pictureStages[i].start}')));
      final view = tester.getRect(find.byType(InteractiveViewer));
      expect(cell.width, greaterThanOrEqualTo(29), reason: '$i');
      expect(view.inflate(1).contains(cell.topLeft), isTrue, reason: '$i');
      expect(view.inflate(1).contains(cell.bottomRight), isTrue, reason: '$i');
      // 확대 버튼: 이미 확대돼 있으니 끄고, 다시 켠다.
      double zoom() => tester
          .widget<InteractiveViewer>(find.byType(InteractiveViewer))
          .transformationController!
          .value
          .getMaxScaleOnAxis();
      await tester.pump();
      await tester.tap(find.byIcon(CupertinoIcons.zoom_out));
      await tester.pumpAndSettle();
      expect(zoom(), 1);
      await tester.tap(find.byIcon(CupertinoIcons.zoom_in));
      await tester.pumpAndSettle();
      expect(zoom(), 2.5);
      expect(find.byIcon(CupertinoIcons.zoom_out), findsOneWidget);
    }
  });

  testWidgets('숫자를 누르면 남은 수로 바뀌고, 깃발은 두 번째 탭에 빠진다', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    await tester
        .pumpWidget(const MaterialApp(home: PictureGameScreen(index: 0)));
    final p = pictureStages.first.puzzle, open = p.initial();
    // 지뢰가 옆에 숨어 있는 열린 숫자와 그 지뢰.
    final number = [for (var i = 0; i < p.length; i++) i].firstWhere((i) =>
        open[i] &&
        !p.isMine[i] &&
        p.neighbors[i].any((n) => p.isMine[n] && !open[n]));
    final mine = p.neighbors[number].firstWhere((n) => p.isMine[n] && !open[n]);
    final all = p.mineCount[number];
    Future<void> tap(int i) async {
      await tester.tap(find.byKey(ValueKey('cell$i')));
      await tester.pump();
    }

    void shows(int i, int? n) => expect(
        find.descendant(
            of: find.byKey(ValueKey('cell$i')), matching: find.text('$n')),
        n == null ? findsNothing : findsOneWidget);

    shows(number, all);
    await tap(mine); // 깃발
    shows(mine, p.mineCount[mine]);
    shows(number, all); // 누르기 전에는 원래 숫자
    await tap(number);
    shows(number, all - 1);
    await tap(mine); // 깃발은 한 번 누르면 보기만
    shows(number, all);
    expect(find.byIcon(CupertinoIcons.flag_fill), findsNWidgets(2));
    await tap(mine); // 한 번 더 누르면 빠지고, 보던 숫자로 돌아간다
    shows(mine, null);
    shows(number, all);
    await tap(mine); // 보는 동안 다시 꽂으면 바로 줄어든다
    shows(number, all - 1);
  });

  test('판이 바뀌었으면 옛 저장을 쓰지 않는다', () {
    final a = game('##.......#..', 4)..press(0, flag: true);
    final same = game('##.......#..', 4), other = game('##........#.', 4);
    expect(same.restore(a.toJson()), isTrue);
    expect(same.flags, {0});
    expect(other.restore(a.toJson()), isFalse);
    expect(other.flags, isEmpty);
  });

  testWidgets('풀던 판은 다시 들어오면 이어지고, 다 풀면 저장이 지워진다', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    final stage = pictureStages.first, p = stage.puzzle, open = p.initial();
    var visit = 0;
    Future<void> enter() async {
      await LocalStore.init(); // 앱을 껐다 켠 것처럼
      await tester.pumpWidget(MaterialApp(
          key: ValueKey(visit++), home: const PictureGameScreen(index: 0)));
      await tester.pumpAndSettle();
    }

    Finder cell(int i) => find.byKey(ValueKey('cell$i'));
    final flags = find.byIcon(CupertinoIcons.flag_fill);
    final hidden = [
      for (var i = 0; i < p.length; i++)
        if (!open[i]) i
    ];
    final mines = [...hidden.where((i) => p.isMine[i])];

    await enter();
    expect(find.text('이어서 풀까요?'), findsNothing);
    await tester.tap(cell(mines.first));
    await tester.longPress(cell(mines.last)); // 터뜨리기
    await tester.pump(const Duration(seconds: 3));
    expect(flags, findsNWidgets(3)); // 깃발·터진 지뢰·깃발 모드 버튼

    await enter();
    await tester.tap(find.text('이어하기'));
    await tester.pumpAndSettle();
    expect(flags, findsNWidgets(3));
    expect(find.byIcon(CupertinoIcons.heart_fill), findsNWidgets(2));

    await enter();
    await tester.tap(find.text('처음부터'));
    await tester.pumpAndSettle();
    expect(flags, findsOneWidget);
    expect(find.byIcon(CupertinoIcons.heart_fill), findsNWidgets(3));
    expect(LocalStore.shared.pictureSave(stage.name), isNull);

    // 얼굴: 손댄 판이면 묻고 다시 시작한다.
    await tester.tap(cell(mines.first));
    await tester.pump();
    await tester.tap(find.text('🙂'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(flags, findsNWidgets(2));
    await tester.tap(find.text('🙂'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('다시 풀기'));
    await tester.pumpAndSettle();
    expect(flags, findsOneWidget);

    for (final i in mines) {
      await tester.tap(cell(i));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('실수 0번'), findsOneWidget);
    expect(LocalStore.shared.pictureSave(stage.name), isNull);

    // 다 푼 판은 묻지 않고 바로 다시 시작한다.
    await tester.tap(find.text('😎'));
    await tester.pumpAndSettle();
    expect(find.textContaining('완성!'), findsNothing);
    expect(flags, findsOneWidget);
  });
}
