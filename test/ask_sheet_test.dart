import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/core/local_store.dart';
import 'package:mine_app/core/theme.dart';
import 'package:mine_app/core/ui.dart';
import 'package:mine_app/notice/notice.dart';
import 'package:mine_app/notice/notice_popup.dart';
import 'package:mine_app/settings/settings_screen.dart';

import 'prefs_helper.dart';

/// 바텀 시트: 테마 구매와 공지. (계정 삭제는 profile_test)
void main() {
  const safe = EdgeInsets.only(top: 62, bottom: 34);
  LocalStore store() => LocalStore.shared;
  Finder said(String part) =>
      find.byWidgetPredicate((w) => w is SfText && w.text.contains(part),
          description: part);
  final sheet = find.byType(ClipRSuperellipse);
  final toast = find.byType(CapsuleToast);

  Future<void> show(WidgetTester tester, Widget home,
      {int coins = 3571,
      Size size = const Size(402, 874),
      double text = 1,
      bool dark = false}) async {
    mockSavedPrefs({'shop.startGranted': true, 'shop.coins': coins});
    await LocalStore.init();
    selectColorTheme('classic');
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
        home: home));
    await tester.pump();
  }

  final ocean = ColorTheme.all.firstWhere((t) => t.id != 'classic');
  Future<void> tapTheme(WidgetTester tester) async {
    await tester.ensureVisible(find.text(ocean.name));
    await tester.tap(find.text(ocean.name));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('테마 구매 시트: 취소·어두운 곳·끌기는 사지 않고, 두 번 눌러도 한 번만 산다', (tester) async {
    await show(tester, const SettingsScreen());
    for (final close in <Future<void> Function()>[
      () => tester.tap(find.text('취소')),
      () => tester.tapAt(const Offset(201, 200)),
      () => tester.fling(said('테마를 살까요?'), const Offset(0, 300), 1500),
    ]) {
      await tapTheme(tester);
      expect(said('‘${ocean.name}’ 테마를 살까요?'), findsOneWidget);
      expect(said('사고 나면 2,571코인이 남아요'), findsOneWidget);
      expect(tester.getRect(sheet), const Rect.fromLTRB(8, 616, 394, 866));
      await close();
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(store().coins, 3571);
      expect(ColorTheme.active.id, 'classic');
    }

    await tapTheme(tester);
    expect(find.bySemanticsLabel('1,000코인으로 구매'), findsOneWidget);
    final at = tester.getCenter(find.text('1,000 구매'));
    await tester.tapAt(at);
    await tester.tapAt(at); // 화면이 다시 그려지기 전에 한 번 더
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(store().coins, 2571);
    expect(store().ownsTheme(ocean.id), isTrue);
    expect(store().purchaseTheme(ocean.id), isFalse);
    expect(ColorTheme.active.id, ocean.id);
    expect(tester.widget<CapsuleToast>(toast).message,
        '‘${ocean.name}’ 테마를 적용했어요!');
    expect(tester.getRect(toast).bottom, 874 - 74);
    await tester.pump(const Duration(seconds: 4));
    selectColorTheme('classic');
  });

  testWidgets('테마: 코인이 모자라면 시트 없이 아래쪽 토스트만 뜬다', (tester) async {
    await show(tester, const SettingsScreen(), coins: 571);
    await tapTheme(tester);
    expect(sheet, findsNothing);
    expect(tester.widget<CapsuleToast>(toast).message, '코인이 429개 모자라요');
    expect(tester.getRect(toast).bottom, 874 - 74);
    await tester.pump(const Duration(seconds: 4));
  });

  Notice notice({String title = '업데이트 안내', String body = '공지 내용이에요.'}) =>
      Notice(
          id: 'n',
          title: title,
          body: body,
          date: DateTime(2026, 12, 28),
          pinned: false,
          showPopup: true);

  testWidgets('공지 시트: 닫기·어두운 곳·끌기는 이번만, 오늘은 그만 보기는 오늘 하루 막는다', (tester) async {
    late BuildContext context;
    await show(tester, Scaffold(body: Builder(builder: (c) {
      context = c;
      return const SizedBox();
    })));
    for (final (close, muted) in <(Future<void> Function(), bool)>[
      (() => tester.tap(find.text('닫기')), false),
      (() => tester.tapAt(const Offset(201, 200)), false),
      (() => tester.fling(said('업데이트'), const Offset(0, 300), 1500), false),
      (() => tester.tap(find.text('오늘은 그만 보기')), true),
    ]) {
      final done = showNoticePopup(context, notice());
      await tester.pumpAndSettle();
      expect(tester.getRect(sheet), const Rect.fromLTRB(8, 660, 394, 866));
      expect(tester.getTopLeft(said('업데이트')), const Offset(64, 691));
      expect(tester.getTopLeft(said('공지 내용')), const Offset(28, 750));
      await close();
      await tester.pumpAndSettle();
      await done;
      expect(sheet, findsNothing);
      expect(store().isNoticeDismissedToday('n'), muted);
    }
  });

  testWidgets('작은 폰·큰 글씨·어두운 화면·긴 제목에서도 넘치지 않고 버튼이 보인다', (tester) async {
    for (final (size, text, dark) in [
      (const Size(320, 568), 1.0, true),
      (const Size(320, 568), 2.0, false),
      (const Size(402, 874), 2.0, true),
    ]) {
      late BuildContext context;
      await show(tester, Scaffold(body: Builder(builder: (c) {
        context = c;
        return const SizedBox();
      })), size: size, text: text, dark: dark);
      showNoticePopup(
          context, notice(title: '아주 긴 공지 제목이에요 ' * 6, body: '긴 글 ' * 300));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
          tester.getRect(find.text('닫기')).bottom, lessThan(size.height - 28));
      expect(tester.getRect(sheet).height, size.height * 0.8);
      await tester.tap(find.text('닫기'));
      await tester.pumpAndSettle();

      await show(tester, const SettingsScreen(),
          size: size, text: text, dark: dark);
      tester.takeException(); // 뒤 화면은 테스트용 네모 글꼴로만 넘친다
      await tapTheme(tester);
      expect(sheet, findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(
          tester.getRect(find.text('취소')).bottom, lessThan(size.height - 28));
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
    }
  });
}
