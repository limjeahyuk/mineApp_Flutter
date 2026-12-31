import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoTextField;
import 'package:flutter/material.dart' hide Title;
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/core/account_deletion.dart';
import 'package:mine_app/core/local_store.dart';
import 'package:mine_app/core/theme.dart';
import 'package:mine_app/profile/profile_screen.dart';
import 'package:mine_app/progression/title.dart';

import 'prefs_helper.dart';

void main() {
  const safe = EdgeInsets.only(top: 62, bottom: 34);
  LocalStore store() => LocalStore.shared;
  Finder said(String part) =>
      find.byWidgetPredicate((w) => w is SfText && w.text.contains(part),
          description: part);
  final field = find.byType(CupertinoTextField);
  Finder saveButton() => find.bySemanticsLabel('저장');

  /// 삭제는 늘 가짜([delete])로만 한다.
  Future<void> show(WidgetTester tester,
      {Size size = const Size(402, 874),
      double text = 1,
      bool dark = false,
      String name = '지뢰왕27',
      String title = '',
      Future<void> Function()? delete}) async {
    mockSavedPrefs({'shop.startGranted': true});
    await LocalStore.init();
    if (title.isNotEmpty) store().unlockTitle(title);
    store().equip(title.isEmpty ? null : title);
    store().nickname = name;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        key: UniqueKey(),
        theme: ThemeData(
            brightness: dark ? Brightness.dark : Brightness.light,
            textTheme: const TextTheme(
                bodyMedium: TextStyle(height: 1.193, letterSpacing: 0))),
        builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(
                padding: safe,
                viewPadding: safe,
                textScaler: TextScaler.linear(text)),
            child: child!),
        home: ProfileScreen(
            deleteAccount: delete ?? () async => fail('삭제하면 안 된다'))));
    await tester.pump();
  }

  Future<void> edit(WidgetTester tester, [String? text]) async {
    await tester.tap(find.bySemanticsLabel(RegExp('^닉네임 변경')));
    await tester.pumpAndSettle();
    if (text != null) await tester.enterText(field, text);
    await tester.pump();
  }

  testWidgets('맨 위는 한 줄: 닉네임·연필·칭호, 아바타는 없다', (tester) async {
    await show(tester, title: 'race_rookie');
    expect(
        find.byWidgetPredicate(
            (w) => w is SfIcon && w.icon == CupertinoIcons.person_fill),
        findsNothing);
    final name = tester.getRect(find.text('지뢰왕27'));
    final badge = tester.getRect(find.byType(TitleBadge));
    expect(name.left, 20);
    expect(name.center.dy, 110 + 40);
    expect(badge.center.dy, 110 + 40);
    expect(badge.left - name.right, 5 + 17 + 8);
    expect(tester.getTopLeft(find.text('보유')).dy, 110 + 70);
    final button = tester.getRect(find.bySemanticsLabel(RegExp('^닉네임 변경')));
    expect(button, const Rect.fromLTWH(20, 128, 362, 44));

    await show(tester);
    expect(find.text('칭호 미착용'), findsOneWidget);
    expect(find.textContaining('업적 탭에서'), findsNothing);
  });

  testWidgets('이름: ✓와 완료는 앞뒤 빈칸을 떼고 저장하고, 아래 내용은 움직이지 않는다', (tester) async {
    await show(tester);
    final below = tester.getRect(find.text('보유'));
    await edit(tester);
    expect(tester.widget<CupertinoTextField>(field).controller!.text, '지뢰왕27');
    expect(tester.testTextInput.isVisible, isTrue);
    expect(find.text('5/16'), findsOneWidget);
    expect(tester.getRect(field), const Rect.fromLTWH(20, 130, 314, 40));
    expect(tester.getRect(saveButton()), const Rect.fromLTWH(342, 130, 40, 40));
    expect(tester.getRect(find.text('보유')), below);

    await tester.enterText(field, '  새 이름 ');
    await tester.pump();
    await tester.tap(saveButton());
    await tester.pumpAndSettle();
    expect(store().nickname, '새 이름');
    expect(field, findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(tester.getRect(find.text('보유')), below);

    await edit(tester, '완료로 저장');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(store().nickname, '완료로 저장');
    expect(field, findsNothing);
  });

  testWidgets('이름: 다른 곳을 누르거나 뒤로 가면 그대로이고, 아래 버튼도 같이 안 눌린다', (tester) async {
    await show(tester, size: const Size(402, 1400));
    for (final at in [
      tester.getCenter(find.text('계정 삭제')),
      tester.getCenter(find.text('보유')),
      const Offset(201, 88), // 헤더 제목
    ]) {
      await edit(tester, '버릴 이름');
      await tester.tapAt(at);
      await tester.pumpAndSettle();
      expect(field, findsNothing);
      expect(store().nickname, '지뢰왕27');
      expect(said('계정을 삭제할까요?'), findsNothing);
    }
    // 입력 칸 자체를 누르는 것은 그만두는 게 아니다.
    await edit(tester, '버릴 이름');
    await tester.tap(field);
    await tester.pumpAndSettle();
    expect(field, findsOneWidget);

    await tester.pumpWidget(const SizedBox()); // 화면을 떠남
    expect(store().nickname, '지뢰왕27');
  });

  testWidgets('이름: 비었거나 빈칸뿐이면 저장되지 않고 계속 고친다', (tester) async {
    for (final text in ['', '   ']) {
      await show(tester);
      await edit(tester, text);
      expect(find.text('${text.length}/16'), findsOneWidget);
      await tester.tap(saveButton());
      await tester.pumpAndSettle();
      expect(field, findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(field, findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(store().nickname, '지뢰왕27');
    }
  });

  testWidgets('이름: 16자까지만 들어가고, 한글을 조합하는 동안에는 자르지 않는다', (tester) async {
    await show(tester);
    await edit(tester, '가나다라마바사아자차카타파하가나다라');
    expect(tester.widget<CupertinoTextField>(field).controller!.text,
        '가나다라마바사아자차카타파하가나');
    expect(find.text('16/16'), findsOneWidget);

    // 조합하던 글자가 16자를 넘어가도 글은 그대로 두고, 저장할 때만 16자로 맞춘다.
    tester.testTextInput.updateEditingValue(const TextEditingValue(
        text: '가나다라마바사아자차카타파하가난',
        selection: TextSelection.collapsed(offset: 16),
        composing: TextRange(start: 15, end: 16)));
    await tester.pump();
    const composing = '가나다라마바사아자차카타파하가나ㄷ';
    tester.testTextInput.updateEditingValue(const TextEditingValue(
        text: composing,
        selection: TextSelection.collapsed(offset: 17),
        composing: TextRange(start: 16, end: 17)));
    await tester.pump();
    expect(
        tester.widget<CupertinoTextField>(field).controller!.text, composing);
    await tester.tap(saveButton());
    await tester.pumpAndSettle();
    expect(store().nickname, '가나다라마바사아자차카타파하가나');
  });

  testWidgets('로그인 안내는 버튼 아래에 있다', (tester) async {
    await show(tester);
    expect(tester.getTopLeft(said('로그인하면 코인')).dy,
        greaterThan(tester.getBottomLeft(find.text('Google로 계속하기')).dy));
  });

  final delete = find.text('계정 삭제');
  final info = said('영구 삭제되며');
  final sheet = said('계정을 삭제할까요?');

  Future<void> openSheet(WidgetTester tester) async {
    // 처음 위치 그대로 눌러야 문구가 홈 막대에 가리는 경우를 본다.
    if (tester.getRect(delete).bottom > tester.view.physicalSize.height - 34) {
      await tester.ensureVisible(delete);
      await tester.pumpAndSettle();
    }
    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(sheet, findsOneWidget);
  }

  testWidgets('삭제 시트: 취소·바깥 누름·아래로 끌기·뒤로 가기는 삭제하지 않는다', (tester) async {
    await show(tester); // 삭제가 불리면 실패한다
    for (final close in <Future<void> Function()>[
      () => tester.tap(find.text('취소')),
      () => tester.tapAt(const Offset(201, 200)),
      () => tester.fling(sheet, const Offset(0, 300), 1500),
      () => tester.binding.handlePopRoute(),
    ]) {
      await openSheet(tester);
      await close();
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(info, findsOneWidget);
      expect(find.byType(ProfileScreen), findsOneWidget);
    }
  });

  testWidgets('삭제: 취소·실패 결과는 버튼 아래에 나오고, 다시 시도하면 원래 문구로 돌아온다', (tester) async {
    var calls = 0;
    late Completer<void> job;
    await show(tester, delete: () {
      calls++;
      return (job = Completer<void>()).future;
    });
    for (final (error, message) in [
      (const DeletionCancelled(), '본인 확인이 취소되어 삭제하지 않았어요.'),
      ('인터넷 연결이 끊겼어요. ' * 12, '계정 삭제에 실패했어요: 인터넷 연결이'),
    ]) {
      await openSheet(tester);
      expect(info, findsOneWidget);
      await tester.tap(find.text('삭제'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('삭제 중…'), findsOneWidget);
      job.completeError(error);
      await tester.pumpAndSettle();
      expect(info, findsNothing);
      final text = tester.getRect(said(message));
      expect(text.top - tester.getRect(delete).center.dy, 24 + 8);
      expect(text.bottom, lessThan(874 - 27)); // 긴 문구도 홈 막대 위
      expect(find.text('알림'), findsNothing);
    }
    expect(calls, 2);
  });

  testWidgets('작은 폰·큰 글씨·긴 이름·긴 칭호·어두운 화면에서도 넘치지 않는다', (tester) async {
    final longest =
        Title.all.reduce((a, b) => a.name.length >= b.name.length ? a : b);
    for (final (size, text, dark) in [
      (const Size(402, 874), 1.0, false),
      (const Size(402, 874), 2.0, true),
      (const Size(320, 568), 1.0, true),
      (const Size(320, 568), 2.0, false),
    ]) {
      await show(tester,
          size: size,
          text: text,
          dark: dark,
          name: '가나다라마바사아자차카타파하가나',
          title: longest.id);
      tester.takeException(); // 아래 칸들은 테스트용 네모 글꼴로만 넘친다
      final badge = tester.getRect(find.byType(TitleBadge));
      expect(badge.right, lessThanOrEqualTo(size.width - 20));
      final name = tester.getRect(find.text(store().nickname));
      expect(name.width, greaterThan(40));
      expect(badge.left - name.right, 30);
      await edit(tester);
      expect(tester.takeException(), isNull);
      expect(tester.getRect(saveButton()).right, size.width - 20);
      await tester.tap(saveButton());
      await tester.pumpAndSettle();
      await openSheet(tester);
      expect(tester.takeException(), isNull);
      expect(
          tester.getRect(find.text('취소')).bottom, lessThan(size.height - 34));
      if (text == 1 && size.width == 402) {
        final card = tester.getRect(
            find.ancestor(of: sheet, matching: find.byType(ClipRSuperellipse)));
        expect((card.left, card.right, card.bottom), (8, 394, 866));
        // 설명 두 줄이면 206 — 테스트 글꼴은 넓어서 세 줄이다.
        expect(card.height, 206 + 20);
      }
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
    }
  });
}
