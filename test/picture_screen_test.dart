import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/core/local_store.dart';
import 'package:mine_app/game/game_header.dart';
import 'package:mine_app/modes/picture_puzzle.dart';
import 'package:mine_app/modes/picture_screen.dart';
import 'package:mine_app/modes/picture_stages.dart';

import 'prefs_helper.dart';

/// SfText는 글자 사이에 줄바꿈 막는 글자를 끼우므로 빼고 찾는다.
Finder says(String text) => find.byWidgetPredicate((w) =>
    w is RichText &&
    w.text.toPlainText().replaceAll('\u2060', '').contains(text));

void main() {
  final first = pictureStages.first, p = first.puzzle, open = p.initial();
  final cells = [for (var i = 0; i < p.length; i++) i];

  setUp(() async {
    mockSavedPrefs({});
    await LocalStore.init();
  });

  Future<void> show(WidgetTester tester, [int index = 0]) async {
    // iPhone 17 크기.
    tester.view
      ..physicalSize = const Size(402, 874)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
        MaterialApp(key: UniqueKey(), home: PictureGameScreen(index: index)));
    await tester.pumpAndSettle();
  }

  // 판은 한 장으로 그리므로 칸 자리는 판의 크기에서 셈한다.
  Rect cell(WidgetTester tester, int i, [PicturePuzzle? puzzle]) {
    final q = puzzle ?? p;
    final board = tester.getRect(find.byKey(const ValueKey('board')));
    final size = board.width / q.cols;
    return board.topLeft + Offset(i % q.cols * size, i ~/ q.cols * size) &
        Size.square(size);
  }

  Future<void> tap(WidgetTester tester, int i) async {
    await tester.tapAt(cell(tester, i).center);
    await tester.pump();
  }

  Map<String, dynamic> save([PictureStage? stage]) =>
      jsonDecode(LocalStore.shared.pictureSave((stage ?? first).id)!)
          as Map<String, dynamic>;
  Matrix4 view(WidgetTester tester) => tester
      .widget<InteractiveViewer>(find.byType(InteractiveViewer))
      .transformationController!
      .value
      .clone();

  testWidgets('지뢰에 모두 깃발을 꽂으면 완성', (tester) async {
    await show(tester);
    for (final i in cells.where((i) => p.isMine[i])) {
      await tap(tester, i);
    }
    // 색칠 애니메이션이 끝난 뒤에 이름이 나온다.
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('${first.name} 완성!'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('${first.name} 완성!'), findsOneWidget);
    expect(find.textContaining('실수 0번'), findsOneWidget);
    // 앱을 껐다 켜도 깬 판이 남는다.
    await LocalStore.init();
    expect(LocalStore.shared.clearedPictures, {first.id});
  });

  testWidgets('큰 판은 시작 칸이 누를 만한 크기로 화면 안에 보인다', (tester) async {
    for (var i = 0; i < pictureStages.length; i++) {
      if (pictureStages[i].art.length < 20) continue;
      await show(tester, i);
      final start =
          cell(tester, pictureStages[i].open.first, pictureStages[i].puzzle);
      final area = tester.getRect(find.byType(InteractiveViewer)).inflate(1);
      expect(start.width, greaterThanOrEqualTo(29), reason: '$i');
      expect(area.contains(start.topLeft), isTrue, reason: '$i');
      expect(area.contains(start.bottomRight), isTrue, reason: '$i');
      // 확대 버튼: 이미 확대돼 있으니 끄고, 다시 켠다.
      await tester.tap(find.byIcon(CupertinoIcons.zoom_out));
      await tester.pumpAndSettle();
      expect(view(tester).getMaxScaleOnAxis(), 1);
      await tester.tap(find.byIcon(CupertinoIcons.zoom_in));
      await tester.pumpAndSettle();
      expect(cell(tester, 0, pictureStages[i].puzzle).width,
          greaterThanOrEqualTo(29));
      expect(find.byIcon(CupertinoIcons.zoom_out), findsOneWidget);
    }
  });

  testWidgets('땅 숫자: 한 번 누르면 남은 수, 한 번 더 누르면 정리', (tester) async {
    await show(tester);
    // 시작부터 숫자가 보이는 땅과 그 옆의 숨은 지뢰.
    final number = cells
        .firstWhere((i) => open[i] && p.neighbors[i].any((n) => p.isMine[n]));
    final mines = p.neighbors[number].where((n) => p.isMine[n]).toList();
    final all = p.mineCount[number];
    await tap(tester, number);
    expect(says('숫자 $all - 주변 깃발 0개 = 남은 지뢰 $all개'), findsOneWidget);
    for (final (k, m) in mines.indexed) {
      await tap(tester, m); // 보는 동안 꽂으면 바로 줄어든다
      expect(says('남은 지뢰 ${all - k - 1}개'), findsOneWidget);
    }
    await tap(tester, number); // 한 번 더 = 정리
    expect(save()['opened'],
        containsAll(p.neighbors[number].where((n) => !p.isMine[n])));
    expect(save()['mistakes'], 0);
  });

  testWidgets('숫자가 있는 깃발: 한 번은 보기, 한 번 더는 빼기, 길게는 주변 정리', (tester) async {
    await show(tester);
    final number = cells.firstWhere(
        (i) => open[i] && p.neighbors[i].any((n) => p.numbered.contains(n)));
    final mine = p.neighbors[number].firstWhere((n) => p.numbered.contains(n));
    final all = p.mineCount[number], n = p.mineCount[mine];
    for (final mode in ['깃발 모드 켜짐', '깃발 모드 꺼짐']) {
      // 어느 모드에서나 같다.
      await tap(tester, mine);
      if (mode == '깃발 모드 켜짐') await tap(tester, number); // 둘째 바퀴엔 이미 보고 있다
      expect(says('숫자 $all - 주변 깃발 1개'), findsOneWidget);
      if (mode == '깃발 모드 꺼짐') {
        await tester.tap(find.bySemanticsLabel('깃발 모드 켜짐'));
        await tester.pump();
      }
      await tap(tester, mine);
      expect(says('숫자 $n - 주변 깃발 0개 = 남은 지뢰 $n개'), findsOneWidget);
      expect(save()['flags'], [mine]);
      await tap(tester, mine); // 빠지고, 보던 숫자로 돌아간다
      expect(save()['flags'], isEmpty);
      expect(says('숫자 $all - 주변 깃발 0개'), findsOneWidget);
    }

    // 주변 지뢰에 모두 깃발을 꽂고 길게 누르면 나머지가 열린다.
    await tester.tap(find.bySemanticsLabel('깃발 모드 꺼짐'));
    await tester.pump();
    final around = p.neighbors[mine].where((n) => p.isMine[n]);
    for (final i in [mine, ...around]) {
      // 8이 이미 꽂아 준 칸은 건너뛴다.
      if (!(save()['flags'] as List).contains(i)) await tap(tester, i);
    }
    await tester.longPressAt(cell(tester, mine).center);
    await tester.pump();
    expect(save()['flags'], containsAll([mine, ...around]));
    expect(save()['opened'],
        containsAll(p.neighbors[mine].where((n) => !p.isMine[n])));
    expect(save()['mistakes'], 0);
  });

  testWidgets('숫자가 없는 깃발은 깃발 모드에서 한 번에 빠진다', (tester) async {
    final index = pictureStages
        .indexWhere((s) => s.puzzle.numbered.length < s.puzzle.totalMines);
    final stage = pictureStages[index], q = stage.puzzle;
    await show(tester, index);
    final mine = [for (var i = 0; i < q.length; i++) i]
        .firstWhere((i) => q.isMine[i] && !q.showsFlagCount(i));
    Future<void> press() async {
      await tester.tapAt(cell(tester, mine, q).center);
      await tester.pump();
    }

    await press();
    expect(save(stage)['flags'], [mine]);
    await press();
    expect(save(stage)['flags'], isEmpty);
    await press();
    // 여는 모드에서는 빠지지 않는다. 길게 누르면 반대 모드라 빠진다.
    await tester.tap(find.bySemanticsLabel('깃발 모드 켜짐'));
    await tester.pump();
    await press();
    expect(save(stage)['flags'], [mine]);
    await tester.longPressAt(cell(tester, mine, q).center);
    await tester.pump();
    expect(save(stage)['flags'], isEmpty);
  });

  testWidgets('확대한 판은 끝까지 밀어도 판 밖의 빈 곳이 보이지 않는다', (tester) async {
    final index = pictureStages.length - 1, q = pictureStages[index].puzzle;
    await show(tester, index);
    final area = tester.getRect(find.byType(InteractiveViewer));
    tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!
        .value = view(tester)..setTranslationRaw(0, 0, 0);
    await tester.pump();
    expect((cell(tester, 0, q).topLeft - area.topLeft).distance, lessThan(0.1));
  });

  testWidgets('손가락으로 그어도 칸은 바뀌지 않는다', (tester) async {
    await show(tester);
    final row = cells
        .firstWhere((i) => i % p.cols <= p.cols - 4 && !open[i] && !open[i + 3]);
    Offset at(int i) => cell(tester, i).center;
    await tester.dragFrom(at(row), at(row + 3) - at(row));
    await tester.pumpAndSettle();
    expect(LocalStore.shared.pictureSave(first.id), isNull);

    // 길게 누른 채 그으면 처음 누른 칸만 반대 모드로 처리한다.
    await tester.tap(find.bySemanticsLabel('깃발 모드 켜짐'));
    await tester.pump();
    final g = await tester.startGesture(at(row));
    await tester.pump(const Duration(milliseconds: 400));
    await g.moveTo(at(row + 3));
    await g.up();
    await tester.pump();
    expect(save()['flags'], [row]);
  });

  testWidgets('앱이 멈칫해 누름과 뗌이 한꺼번에 처리돼도 길게 누르기는 길게 누르기다', (tester) async {
    await show(tester);
    final safe = cells.firstWhere((i) => !open[i] && !p.isMine[i]);
    final other = cells.lastWhere((i) => !open[i]);
    Future<void> press(int i, int ms) async {
      final g = await tester.createGesture();
      await g.down(cell(tester, i).center, timeStamp: const Duration(seconds: 9));
      await g.up(timeStamp: Duration(milliseconds: 9000 + ms));
      await tester.pump();
    }

    await press(safe, 600); // 깃발 모드에서 길게 = 열기
    expect(save()['opened'], contains(safe));
    expect(save()['flags'], isEmpty);
    await press(other, 100); // 짧게 = 깃발
    expect(save()['flags'], [other]);
  });

  testWidgets('깃발을 다 쓰면 문구 없이 누른 칸의 빨간 테두리만 잠깐 빛난다', (tester) async {
    await show(tester);
    // 안전한 칸부터 꽂아서, 깃발을 다 써도 완성되지 않게 한다.
    final hidden = cells.where((i) => !open[i]).toList()
      ..sort((a, b) => (p.isMine[a] ? 1 : 0) - (p.isMine[b] ? 1 : 0));
    var flags = <dynamic>[];
    for (final i in hidden) {
      if (flags.length == p.totalMines) break;
      if (flags.contains(i)) continue; // 8이 이미 꽂아 준 칸
      await tap(tester, i);
      flags = save()['flags'] as List;
    }
    final denied = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('denied'));
    final before = flags;
    final extra = hidden.lastWhere((i) => !before.contains(i));
    expect(before.length, p.totalMines);
    expect(denied, findsNothing);
    for (var n = 0; n < 2; n++) {
      await tap(tester, extra);
      expect(tester.getRect(denied).center, cell(tester, extra).center);
      expect(says('깃발이'), findsNothing);
    }
    await tester.pumpAndSettle();
    expect(denied, findsNothing);
    expect(save()['flags'], before);
  });

  testWidgets('확대한 판은 어느 칸에서 밀어도, 두 손가락으로도 움직이고 칸은 바뀌지 않는다', (tester) async {
    final index = pictureStages.length - 1, stage = pictureStages[index];
    final q = stage.puzzle, shown = q.initial();
    await show(tester, index);
    final area = tester.getRect(find.byType(InteractiveViewer)).deflate(20);
    Offset at(int i) => cell(tester, i, q).center;
    // 화면 안에서 오른쪽으로 [n]칸이 이어지는 자리.
    int runOf(int n, bool Function(int) ok) =>
        [for (var i = 0; i < q.length; i++) i].firstWhere((i) =>
            i % q.cols <= q.cols - n &&
            [for (var k = 0; k < n; k++) i + k]
                .every((x) => ok(x) && area.contains(at(x))));

    var before = view(tester);
    await tester.dragFrom(
        at(runOf(1, (i) => shown[i])), const Offset(-60, -40));
    await tester.pumpAndSettle();
    expect(view(tester), isNot(before));
    expect(LocalStore.shared.pictureSave(stage.id), isNull);

    before = view(tester);
    await tester.dragFrom(
        at(runOf(1, (i) => !shown[i])), const Offset(60, 40));
    await tester.pumpAndSettle();
    expect(view(tester), isNot(before));
    expect(LocalStore.shared.pictureSave(stage.id), isNull);

    before = view(tester);
    final other = runOf(4, (i) => !shown[i]);
    final a = await tester.startGesture(at(other));
    final b = await tester.startGesture(at(other + 2));
    for (var k = 0; k < 6; k++) {
      await a.moveBy(const Offset(-12, -8));
      await b.moveBy(const Offset(-12, -8));
    }
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(view(tester), isNot(before));
    expect(LocalStore.shared.pictureSave(stage.id), isNull);
  });

  testWidgets('풀던 판은 다시 들어오면 이어지고, 다 풀면 저장이 지워진다', (tester) async {
    final mines = cells.where((i) => p.isMine[i]).toList();
    final hearts = find.byIcon(CupertinoIcons.heart_fill);

    await show(tester);
    expect(find.text('이어서 풀까요?'), findsNothing);
    await tap(tester, mines.first);
    await tester.longPressAt(cell(tester, mines.last).center); // 터뜨리기
    await tester.pump(const Duration(seconds: 3));
    expect(save()['flags'], [mines.first]);
    expect(save()['exploded'], [mines.last]);

    await LocalStore.init(); // 앱을 껐다 켠 것처럼
    await show(tester);
    await tester.tap(find.text('이어하기'));
    await tester.pumpAndSettle();
    expect(hearts, findsNWidgets(2));

    await show(tester);
    await tester.tap(find.text('처음부터'));
    await tester.pumpAndSettle();
    expect(hearts, findsNWidgets(3));
    expect(LocalStore.shared.pictureSave(first.id), isNull);

    // 얼굴: 손댄 판이면 묻고 다시 시작한다.
    await tap(tester, mines.first);
    await tester.tap(find.byType(FaceButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(save()['flags'], [mines.first]);
    for (final i in mines.skip(1)) {
      await tap(tester, i);
    }
    await tester.pumpAndSettle();
    expect(find.text('${first.name} 완성!'), findsOneWidget);
    expect(LocalStore.shared.pictureSave(first.id), isNull);
  });
}
