import 'dart:convert';
import 'dart:ui' show Tristate;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/core/local_store.dart';
import 'package:mine_app/core/theme.dart';
import 'package:mine_app/game/game_header.dart';
import 'package:mine_app/game/item_dock.dart';
import 'package:mine_app/modes/picture_puzzle.dart';
import 'package:mine_app/modes/picture_screen.dart';
import 'package:mine_app/modes/picture_stages.dart';

import 'prefs_helper.dart';

/// SfText는 글자 사이에 줄바꿈 막는 글자를 끼우므로 빼고 찾는다.
Finder says(String text) => find.byWidgetPredicate((w) =>
    w is RichText &&
    w.text.toPlainText().replaceAll('\u2060', '').contains(text));

const settleTip = '한 번 더 누르면 주변을 한꺼번에 정리해요.';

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
    expect(all, mines.length);
    expect(says(settleTip), findsOneWidget);
    for (final m in mines) {
      await tap(tester, m); // 보는 동안 꽂아도 계속 그 숫자를 본다
      expect(says(settleTip), findsOneWidget);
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
    for (final mode in ['깃발 모드 켜짐', '깃발 모드 꺼짐']) {
      // 어느 모드에서나 같다.
      await tap(tester, mine);
      if (mode == '깃발 모드 켜짐') await tap(tester, number); // 둘째 바퀴엔 이미 보고 있다
      expect(says(settleTip), findsOneWidget);
      if (mode == '깃발 모드 꺼짐') {
        await tester.tap(find.bySemanticsLabel('깃발 모드 켜짐'));
        await tester.pump();
      }
      await tap(tester, mine);
      expect(says('한 번 더 누르면 깃발이 빠져요.'), findsOneWidget);
      expect(save()['flags'], [mine]);
      await tap(tester, mine); // 빠지고, 보던 숫자로 돌아간다
      expect(save()['flags'], isEmpty);
      expect(says(settleTip), findsOneWidget);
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
    expect(find.text('이어하기'), findsNothing);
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
    await tester.tap(find.text('계속 풀기'));
    await tester.pumpAndSettle();
    expect(save()['flags'], [mines.first]);
    for (final i in mines.skip(1)) {
      await tap(tester, i);
    }
    await tester.pumpAndSettle();
    expect(find.text('${first.name} 완성!'), findsOneWidget);
    expect(LocalStore.shared.pictureSave(first.id), isNull);
  });

  group('Tip', () {
    String tip(WidgetTester tester) => tester
        .widgetList<SfText>(find.byType(SfText))
        .map((w) => w.text)
        .singleWhere((x) => x.startsWith('Tip. '))
        .substring(5);
    const open_ = '길게 누르면 모드 변경하지 않고 열 수 있어요.';
    const flag = '길게 누르면 모드 변경하지 않고 깃발을 꽂을 수 있어요.';
    const pan = '손가락으로 밀면 판을 움직일 수 있어요.';
    const item = '막히면 아이템을 써 보세요.';

    testWidgets('모드·확대·아이템에 맞는 것만 나오고, 바꿀 때마다 다른 것이 나온다', (tester) async {
      Future<Set<String>> seen({required bool zoom}) async {
        final all = <String>{};
        var last = tip(tester);
        for (var n = 0; n < 80; n++) {
          final on = find.bySemanticsLabel('깃발 모드 켜짐').evaluate().isNotEmpty;
          await tester
              .tap(find.bySemanticsLabel(on ? '깃발 모드 켜짐' : '깃발 모드 꺼짐'));
          await tester.pump();
          final now = tip(tester);
          expect(now, isNot(last));
          expect(now, isNot(on ? open_ : flag)); // 방금 모드를 바꿨다
          if (!zoom) expect(now, isNot(pan));
          all.add(last = now);
        }
        return all;
      }

      await show(tester);
      expect(await seen(zoom: false), hasLength(6));
      await tester.tap(find.bySemanticsLabel('확대 보기'));
      await tester.pumpAndSettle();
      expect(await seen(zoom: true), contains(pan));

      while (LocalStore.shared.consumeFlag()) {}
      while (LocalStore.shared.consumeRadar()) {}
      await show(tester);
      expect(await seen(zoom: false), hasLength(5));
      expect(tip(tester), isNot(item));
    });

    testWidgets('칸을 눌러도 그대로고, 숫자를 보다가 그만 보면 돌아온다', (tester) async {
      await show(tester);
      final before = tip(tester);
      final number = cells.firstWhere((i) => open[i] && p.mineCount[i] == 1);
      final hidden = p.neighbors[number].where((i) => !open[i]).toList();
      final away = cells
          .where((i) => !open[i] && !p.neighbors[number].contains(i))
          .toList();
      for (final i in away.take(5)) {
        await tap(tester, i);
        await tester.longPressAt(cell(tester, away.last).center);
        await tester.pump(const Duration(milliseconds: 500));
        if (tip(tester).startsWith('한 번 더')) continue; // 숫자 깃발을 눌렀다
        expect(tip(tester), before);
      }
      await tap(tester, number);
      expect(tip(tester), settleTip);
      for (final i in hidden) {
        if (!(save()['flags'] as List).contains(i)) await tap(tester, i);
      }
      expect(tip(tester), hidden.length > 1
          ? '숫자가 빨개지면 주변에 잘못 꽂은 깃발이 있어요.'
          : settleTip);
      final blank = cells.firstWhere((i) => open[i] && p.mineCount[i] == 0);
      await tap(tester, blank);
      expect(tip(tester), before);
    });

    testWidgets('아이템을 다 쓰면 아이템 Tip은 다른 것으로 바뀐다', (tester) async {
      while (LocalStore.shared.consumeFlag()) {}
      while (LocalStore.shared.ownedRadars > 1) {
        LocalStore.shared.consumeRadar();
      }
      await show(tester);
      for (var n = 0; tip(tester) != item && n < 500; n++) {
        await tester.tap(find.bySemanticsLabel(RegExp('^깃발 모드')));
        await tester.pump();
      }
      expect(tip(tester), item);
      await tester.tap(find.bySemanticsLabel('아이템 서랍 열기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('레이더'));
      await tester.pump();
      expect(tip(tester), isNot(item));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('아이템 서랍 열기'));
      await tester.pumpAndSettle();
      expect(says('상점에서 뽑기'), findsNWidgets(2)); // 레이더 버튼도 남아 있다
    });
  });

  group('아이템', () {
    LocalStore store() => LocalStore.shared;
    Finder drawer(String label) => find.bySemanticsLabel(label);
    Future<void> choose(WidgetTester tester, String item) async {
      await tester.tap(drawer('아이템 서랍 열기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(item));
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('자동깃발: 고른 숫자 주변에 꽂히고, 가진 수와 이 판의 몫이 준다', (tester) async {
      await show(tester);
      final owned = store().ownedFlags;
      final blank =
          cells.firstWhere((i) => open[i] && p.mineCount[i] == 0);
      final number = cells.firstWhere(
          (i) => open[i] && p.neighbors[i].any((n) => p.isMine[n]));
      final mines = p.neighbors[number].where((n) => p.isMine[n]);

      await choose(tester, '자동깃발');
      expect(says('숫자를 누르면 주변 지뢰에 깃발이 꽂혀요.'), findsOneWidget);
      expect(drawer('취소'), findsOneWidget);
      await tap(tester, blank); // 숫자가 없는 칸 — 해제만 된다
      expect(says('깃발이 꽂혀요'), findsNothing);
      expect(store().ownedFlags, owned);
      expect(store().pictureSave(first.id), isNull);

      await choose(tester, '자동깃발');
      await tap(tester, number);
      expect(says('한 번 더'), findsNothing); // 주변 보기로 가지 않는다
      expect(save()['flags'], containsAll(mines));
      expect(save()['usedAutoFlags'], 1);
      expect(store().ownedFlags, owned - 1);
      await tester.tap(drawer('아이템 서랍 열기'));
      await tester.pumpAndSettle();
      expect(says('2 / 3'), findsOneWidget);
      expect(says('3 / 3'), findsOneWidget);

      // 나갔다 와도 다시 셋이 되지 않는다.
      await LocalStore.init();
      await show(tester);
      expect(find.byType(ItemDock), findsNothing); // 묻는 창이 떠 있다
      await tester.tap(find.text('이어하기'));
      await tester.pumpAndSettle();
      await tester.tap(drawer('아이템 서랍 열기'));
      await tester.pumpAndSettle();
      expect(says('2 / 3'), findsOneWidget);

      // 다시 풀면 셋으로 돌아가지만, 쓴 아이템은 돌려주지 않는다.
      await tester.tap(find.byType(FaceButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('다시 풀기'));
      await tester.pumpAndSettle();
      await tester.tap(drawer('아이템 서랍 열기'));
      await tester.pumpAndSettle();
      expect(says('3 / 3'), findsNWidgets(2));
      expect(LocalStore.shared.ownedFlags, owned - 1);
    });

    testWidgets('레이더: 바로 셋을 열고 파란 테두리는 잠깐만 보인다. 가진 만큼만 쓴다', (tester) async {
      while (LocalStore.shared.ownedRadars > 1) {
        LocalStore.shared.consumeRadar();
      }
      await show(tester);
      await tester.tap(drawer('아이템 서랍 열기'));
      await tester.pumpAndSettle();
      expect(says('1 / 3'), findsOneWidget);
      await tester.tap(find.text('레이더'));
      await tester.pump(const Duration(milliseconds: 100));
      final scan = find.byWidgetPredicate((w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('scan'));
      expect(scan, findsOneWidget);
      expect((save()['opened'] as List).length,
          greaterThanOrEqualTo(open.where((o) => o).length + 3));
      expect(LocalStore.shared.ownedRadars, 0);
      await tester.pump(const Duration(milliseconds: 1500));
      expect(scan, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(scan, findsNothing);
    });

    testWidgets('레이더가 연 칸이 모두 화면 밖이면 그쪽으로 옮겨 보여 준다', (tester) async {
      final index = pictureStages.length - 1, stage = pictureStages[index];
      final q = stage.puzzle, shown = q.initial();
      final area = Offset.zero & const Size(402, 874);
      await show(tester, index);
      // 시작 칸에서 먼 구석을 보고 있다.
      final far = [
        for (final i in [0, q.cols - 1, q.length - q.cols, q.length - 1])
          Matrix4.identity()
            ..translateByDouble(
                i % q.cols == 0 ? 0 : -9999, i < q.cols ? 0 : -9999, 0, 1)
            ..scaleByDouble(6, 6, 1, 1)
      ];
      final viewer =
          tester.widget<InteractiveViewer>(find.byType(InteractiveViewer));
      var moved = 0;
      for (final m in far.take(3)) {
        viewer.transformationController!.value = m;
        await tester.pump();
        final before = view(tester);
        final had = LocalStore.shared.pictureSave(stage.id) == null
            ? {for (var i = 0; i < q.length; i++) if (shown[i]) i}
            : {...(save(stage)['opened'] as List).cast<int>()};
        await choose(tester, '레이더');
        await tester.pumpAndSettle();
        final box = tester.getRect(find.byType(InteractiveViewer));
        final fresh = (save(stage)['opened'] as List)
            .cast<int>()
            .where((i) => !had.contains(i));
        expect(
            fresh.any((i) => box.intersect(area).contains(cell(tester, i, q).center)),
            isTrue);
        if (view(tester) != before) moved++;
      }
      expect(moved, greaterThan(0));
      expect(LocalStore.shared.ownedRadars, 2);
    });

    testWidgets('마지막 깃발이 자동깃발로 꽂혀도 똑같이 완성된다', (tester) async {
      final number = cells.firstWhere(
          (i) => open[i] && p.neighbors[i].any((n) => p.isMine[n]));
      final g = PictureGame(p);
      g.flags.addAll(cells
          .where((i) => p.isMine[i] && !p.neighbors[number].contains(i)));
      LocalStore.shared
          .setPictureSave(first.id, jsonEncode({...g.toJson(), 'seconds': 3}));
      await show(tester);
      await tester.tap(find.text('이어하기'));
      await tester.pumpAndSettle();
      await choose(tester, '자동깃발');
      await tap(tester, number);
      await tester.pumpAndSettle();
      expect(find.text('${first.name} 완성!'), findsOneWidget);
      expect(find.byType(ItemDock), findsNothing);
      expect(LocalStore.shared.clearedPictures, {first.id});
    });
  });

  group('번호 고르기', () {
    Future<void> list(WidgetTester tester,
        {Size size = const Size(402, 874), double text = 1}) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
          key: UniqueKey(),
          builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c)
                  .copyWith(textScaler: TextScaler.linear(text)),
              child: child!),
          home: const PictureListScreen()));
      await tester.pumpAndSettle();
    }

    Finder number(int n) => find.bySemanticsLabel(RegExp('^$n번, '));
    bool picked(WidgetTester tester, int n) =>
        tester.getSemantics(number(n)).flagsCollection.isSelected ==
        Tristate.isTrue;
    Future<void> solve(WidgetTester tester, PictureStage stage) async {
      final q = stage.puzzle;
      for (var i = 0; i < q.length; i++) {
        if (!q.isMine[i]) continue;
        final flags = LocalStore.shared.pictureSave(stage.id);
        if (flags != null &&
            (jsonDecode(flags)['flags'] as List).contains(i)) {
          continue; // 8이 이미 꽂아 준 칸
        }
        await tester.tapAt(cell(tester, i, q).center);
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('${stage.name} 완성!'), findsOneWidget);
    }

    testWidgets('안 푼 그림의 이름은 글에도 화면 읽기에도 없다', (tester) async {
      final handle = tester.ensureSemantics();
      await list(tester);
      for (var i = 0; i < 18; i++) {
        await tester.tap(number(i + 1));
        await tester.pump();
        final s = pictureStages[i];
        expect(find.text('${i + 1}번'), findsOneWidget);
        expect(find.text('${i + 1}번 풀기'), findsOneWidget);
        expect(find.text('${s.art.first.length}×${s.art.length}칸'),
            findsOneWidget);
        for (final x in pictureStages) {
          expect(find.textContaining(x.name), findsNothing);
          expect(find.bySemanticsLabel(RegExp(x.name)), findsNothing);
        }
      }
      expect(find.text('다시 풀기'), findsNothing);
      handle.dispose();
    });

    testWidgets('번호를 누르면 시작하지 않고 액자와 버튼만 바뀐다', (tester) async {
      LocalStore.shared.markPictureCleared(first.id);
      final half = PictureGame(pictureStages[2].puzzle);
      LocalStore.shared.setPictureSave(pictureStages[2].id,
          jsonEncode({...half.toJson(), 'seconds': 3}));
      // 판이 바뀐 옛 저장은 푸는 중이 아니다.
      LocalStore.shared.setPictureSave(pictureStages[3].id,
          jsonEncode({...half.toJson(), 'seconds': 3}));
      await list(tester);
      expect(picked(tester, 1), isTrue); // 처음이면 1번
      expect(find.text('1번 · ${first.name}'), findsOneWidget);
      expect(find.text('다시 풀기'), findsOneWidget);
      expect(find.text('2번 풀기'), findsOneWidget);

      await tester.tap(number(3));
      await tester.pump();
      expect(find.byType(PictureGameScreen), findsNothing);
      expect(picked(tester, 1), isFalse);
      expect(picked(tester, 3), isTrue);
      expect(find.textContaining('푸는 중 · '), findsOneWidget);
      expect(find.text('3번 풀기'), findsOneWidget);
      expect(find.text('다시 풀기'), findsNothing);
      await tester.tap(number(4));
      await tester.pump();
      expect(find.textContaining('푸는 중'), findsNothing);

      // 푸는 중이면 들어간 뒤 이어서 풀지 묻는다.
      await tester.tap(number(3));
      await tester.pump();
      await tester.tap(find.text('3번 풀기'));
      await tester.pumpAndSettle();
      expect(find.text('이어하기'), findsOneWidget);
    });

    testWidgets('완성하고 돌아오면 그 그림이 골라져 있다 — 다음 번호를 거쳐도', (tester) async {
      await list(tester);
      await tester.tap(find.text('1번 풀기'));
      await tester.pumpAndSettle();
      await solve(tester, first);
      await tester.tap(find.text('다음 번호'));
      await tester.pumpAndSettle();
      await solve(tester, pictureStages[1]);
      await tester.tap(find.text('번호 고르기'));
      await tester.pumpAndSettle();
      expect(find.text('2번 · ${pictureStages[1].name}'), findsOneWidget);
      expect(find.text('3번 풀기'), findsOneWidget);
      expect(number(1), findsOneWidget);
      expect(find.bySemanticsLabel('1번, ${first.name}'), findsOneWidget);

      // 다른 번호를 고른 채 밝기만 바뀌면 고른 번호는 그대로다.
      await tester.tap(number(7));
      await tester.pump();
      tester.platformDispatcher.textScaleFactorTestValue = 1.2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(picked(tester, 7), isTrue);
    });

    testWidgets('마지막으로 연 번호가 있는 쪽에서 열리고, 뒤에 안 푼 것이 없으면 맨 앞으로', (tester) async {
      final last = pictureStages.length;
      for (final s in pictureStages.skip(2)) {
        LocalStore.shared.markPictureCleared(s.id);
      }
      LocalStore.shared.setLastPicture(pictureStages.last.id);
      await list(tester);
      expect(picked(tester, last), isTrue);
      expect(number(1), findsNothing); // 보이는 쪽만 만든다
      expect(find.text('1번 풀기'), findsOneWidget);

      // 앞쪽 번호를 열고 돌아오면 쪽도 따라 바뀐다.
      await tester.tap(find.text('1번 풀기'));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(PictureGameScreen))).pop();
      await tester.pumpAndSettle();
      expect(picked(tester, 1), isTrue);
      await tester.fling(find.byType(PageView), const Offset(-300, 0), 1500);
      await tester.pumpAndSettle();
      expect(number(last), findsOneWidget);
      expect(find.text('1번 풀기'), findsOneWidget); // 넘기기만 해서는 안 바뀐다
    });

    testWidgets('모두 풀었으면 다시 풀기만 남는다', (tester) async {
      for (final s in pictureStages) {
        LocalStore.shared.markPictureCleared(s.id);
      }
      await list(tester);
      expect(find.text('다시 풀기'), findsOneWidget);
      expect(find.textContaining(RegExp(r'\d번 풀기')), findsNothing);
    });

    testWidgets('작은 폰·큰 글씨에서도 넘치지 않는다', (tester) async {
      for (final s in pictureStages.take(9)) {
        LocalStore.shared.markPictureCleared(s.id);
      }
      for (final size in const [Size(320, 548), Size(402, 778)]) {
        for (final text in [1.0, 1.6, 3.0]) {
          await list(tester, size: size, text: text);
          for (final n in [1, 9, 12]) {
            await tester.ensureVisible(number(n));
            await tester.tap(number(n));
            await tester.pump();
          }
          expect(tester.takeException(), isNull, reason: '$size $text');
          if (text < 2) {
            final pages = tester.getRect(find.byType(PageView));
            expect(pages.bottom, lessThan(size.height));
          }
        }
      }
    });
  });
}
