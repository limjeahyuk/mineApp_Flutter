import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' hide Title;
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/core/local_store.dart';
import 'package:mine_app/core/theme.dart';
import 'package:mine_app/core/ui.dart';
import 'package:mine_app/game/game_header.dart';
import 'package:mine_app/guide/guide_screen.dart';
import 'package:mine_app/guide/practice.dart';
import 'package:mine_app/home/home_screen.dart';
import 'package:mine_app/profile/profile_screen.dart';
import 'package:mine_app/progression/achievements_screen.dart';
import 'package:mine_app/progression/title.dart' show Title, TitleBadge;
import 'package:mine_app/ranking/ranking_screen.dart';
import 'package:mine_app/settings/settings_screen.dart';

import 'prefs_helper.dart';

void main() {
  const safe = EdgeInsets.only(top: 62, bottom: 34);

  Future<void> show(WidgetTester tester, Widget home,
      {Size size = const Size(402, 874), double text = 1, int coins = 571}) async {
    mockSavedPrefs({'shop.startGranted': true, 'shop.coins': coins});
    await LocalStore.init();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        key: UniqueKey(),
        // main.dart와 같은 줄 높이
        theme: ThemeData(
            textTheme: const TextTheme(
                bodyMedium: TextStyle(height: 1.193, letterSpacing: 0))),
        builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(
                padding: safe,
                viewPadding: safe,
                textScaler: TextScaler.linear(text)),
            child: child!),
        home: home));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Finder said(String part) => find.byWidgetPredicate(
      (w) => w is SfText && w.text.contains(part),
      description: part);
  LocalStore store() => LocalStore.shared;
  final back = find.byWidgetPredicate((w) => w is TopBarButton && w.label == '뒤로');

  testWidgets('홈의 일곱 화면이 같은 헤더로 열리고, <와 기기의 뒤로 가기로 닫힌다', (tester) async {
    await show(tester, const HomeScreen());
    for (final (button, title, coins) in [
      ('공지사항', '공지사항', false),
      ('선물함', '선물함', false),
      ('가이드', '가이드', false),
      ('랭킹', '랭킹', false),
      ('업적', '업적', true),
      ('내 정보', '내 정보', false),
      ('설정', '설정', true),
    ]) {
      for (final byButton in [true, false]) {
        await tester.tap(find.bySemanticsLabel(button).last);
        await settle(tester);
        expect(find.byType(PageScaffold), findsOneWidget, reason: button);
        final name = find.descendant(
            of: find.byType(TopBar), matching: find.text(title));
        expect(tester.getCenter(name), const Offset(201, 88), reason: button);
        expect(tester.getTopLeft(back), const Offset(4, 66));
        expect(find.byType(CoinChip), coins ? findsOneWidget : findsNothing);
        byButton
            ? await tester.tap(back)
            : await tester.binding.handlePopRoute();
        await settle(tester);
        expect(find.byType(PageScaffold), findsNothing, reason: button);
        expect(find.byType(HomeScreen), findsOneWidget);
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('업적·설정의 코인을 누르면 충전 탭이 열리고, 돌아오면 새 값이 보인다', (tester) async {
    for (final page in const [AchievementsScreen(), SettingsScreen()]) {
      await show(tester, page);
      await tester.tap(find.bySemanticsLabel('내 코인 571개, 충전하기'));
      await settle(tester);
      expect(find.text('광고 보고 코인 받기'), findsOneWidget);
      store().addCoins(1000);
      await tester.tap(back.hitTestable());
      await settle(tester);
      expect(find.text('광고 보고 코인 받기'), findsNothing);
      expect(find.bySemanticsLabel('내 코인 1,571개, 충전하기'), findsOneWidget);
      expect(find.text('1,571'), findsOneWidget); // 헤더에만 있다
    }
  });

  testWidgets('탭이 있는 화면은 탭 위쪽이 122에서 시작한다', (tester) async {
    await show(tester, const AchievementsScreen());
    expect(tester.getTopLeft(find.byWidgetPredicate((w) => w is SegmentedPicker)),
        const Offset(18, 122));
    for (final (page, label, center) in const [
      (RankingScreen(), '솔로 랭킹', 122 + 24),
      (GuideScreen(), '튜토리얼', 122 + 21),
    ]) {
      await show(tester, page);
      expect(tester.getCenter(find.text(label)).dy, center);
    }
  });

  Finder price(String name, String cost) =>
      find.bySemanticsLabel('$name 칭호 사기, $cost코인');

  Future<void> openTitles(WidgetTester tester,
      {int coins = 3571, Size size = const Size(402, 874), double text = 1}) async {
    await show(tester, const AchievementsScreen(),
        coins: coins, size: size, text: text);
    await tester.tap(said('칭호'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -9000));
    await tester.pumpAndSettle();
  }

  testWidgets('칭호: 버튼만 눌리고, 빠르게 두 번 눌러도 한 번 사고 착용한 채 남는다', (tester) async {
    await openTitles(tester);
    final button = price('골드 멤버', '1,500');
    final rect = tester.getRect(button);
    expect(rect.height, 36);

    await tester.tap(find.text('골드 멤버')); // 카드의 다른 곳
    await tester.pump();
    expect(store().coins, 3571);

    await tester.tapAt(rect.topCenter + const Offset(0, 2));
    await tester.pump(const Duration(milliseconds: 100));
    // 산 뒤에도 그 줄이 제자리에 있다.
    expect(tester.getCenter(find.text('착용 중')).dy, rect.center.dy);
    await tester.tapAt(rect.topCenter + const Offset(0, 2));
    await tester.pump(const Duration(milliseconds: 300));
    expect(store().coins, 2071);
    expect(store().equippedTitleName, '골드 멤버');
    expect(tester.widget<CapsuleToast>(find.byType(CapsuleToast)).message,
        '‘골드 멤버’ 칭호를 착용했어요!');

    await tester.pump(const Duration(seconds: 3));
    await tester.tapAt(rect.center); // 잠시 뒤에는 지금까지처럼 뗀다
    await tester.pump();
    expect(store().equippedTitleId, isNull);
    expect(store().coins, 2071);
  });

  testWidgets('칭호: 모자라면 회색 버튼이 눌리고, 토스트가 마지막 글을 가리지 않는다', (tester) async {
    await openTitles(tester, coins: 571);
    final button = price('골드 멤버', '1,500');
    final pill = tester.widget<Pill>(
        find.descendant(of: button, matching: find.byType(Pill)));
    expect(pill.color, AppTheme(false).fillElevated);
    await tester.tap(button);
    await settle(tester);
    expect(store().coins, 571);
    final toast = tester.getRect(find.byType(CapsuleToast));
    expect(tester.widget<CapsuleToast>(find.byType(CapsuleToast)).message,
        coinShortMessage(1500));
    expect(toast.bottom, 782 - 18); // 배너 띠(782부터) 위
    final last = tester.getRect(
        find.byWidgetPredicate((w) => w is SfText && w.text.startsWith('도전과제를 깨거나')));
    expect(last.bottom, 782 - 66);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('내 칭호 카드: 배지 안의 ×만 칭호를 떼고, 다른 화면의 배지에는 ×가 없다', (tester) async {
    final cross = find.byWidgetPredicate(
        (w) => w is SfIcon && w.icon == CupertinoIcons.xmark);
    final remove = find.bySemanticsLabel('칭호 떼기');
    Future<void> open(String id, Size size, double text) async {
      await show(tester, const AchievementsScreen(), size: size, text: text);
      store().unlockTitle(id);
      store().equip(id);
      await tester.tap(said('칭호'));
      await tester.pump(const Duration(milliseconds: 300));
    }

    double cardHeight() => tester
        .getSize(find
            .ancestor(
                of: find.text(store().nickname), matching: find.byType(Container))
            .first)
        .height;

    final longest = Title.all.reduce((a, b) => a.name.length >= b.name.length ? a : b);
    for (final (id, size, text) in [
      ('gold_member', const Size(402, 874), 1.0),
      (longest.id, const Size(402, 874), 1.0),
      (longest.id, const Size(320, 568), 1.3),
    ]) {
      await open(id, size, text);
      final badge = tester.getRect(find.byType(TitleBadge));
      final x = tester.getRect(cross);
      final hit = tester.getRect(remove);
      expect(badge.center.dx, size.width / 2);
      expect(badge.right - x.right, moreOrLessEquals(11, epsilon: 0.01));
      expect(hit.size, const Size(44, 44));
      expect(hit.contains(x.topLeft) && hit.contains(x.bottomRight), isTrue);
      if (text == 1) expect(badge.height, 24);
      if (text == 1) expect(cardHeight(), moreOrLessEquals(85, epsilon: 0.6));
      await tester.tapAt(badge.centerLeft + const Offset(6, 0)); // 배지의 나머지
      await tester.pump();
      expect(store().equippedTitleId, isNotNull);
      await tester.tapAt(hit.bottomRight - const Offset(2, 2)); // × 둘레
      await tester.pump();
      expect(store().equippedTitleId, isNull);
      expect(find.text('칭호 미착용'), findsOneWidget);
      expect(cross, findsNothing);
      if (text == 1) expect(cardHeight(), moreOrLessEquals(75, epsilon: 0.8));
      expect(tester.takeException(), isNull);
    }

    await show(tester, const ProfileScreen());
    store().unlockTitle(longest.id);
    store().equip(longest.id);
    await tester.pump();
    expect(find.byType(TitleBadge), findsOneWidget);
    expect(cross, findsNothing);
  });

  testWidgets('연습 보드: <로 언제든 나가고, 마지막 단계에도 있다', (tester) async {
    for (final kind in OnboardKind.values) {
      var left = 0;
      final script = kind.script;
      for (final steps in [script.steps, [script.steps.last]]) {
        await show(
            tester,
            PracticeScreen(
                script: PracticeScript(
                    title: script.title,
                    rows: script.rows,
                    cols: script.cols,
                    mines: script.mines,
                    steps: steps),
                finishTitle: '닫기',
                onFinish: () => left++));
        expect(find.text('${script.title} 연습'), findsOneWidget);
        expect(find.text('건너뛰기'), findsNothing);
        await tester.tap(back);
      }
      expect(left, 2);
    }
  });

  testWidgets('작은 폰·큰 글씨에서도 업적 화면이 넘치지 않는다', (tester) async {
    for (final (size, text) in [
      (const Size(320, 568), 1.0),
      (const Size(320, 568), 1.3), // 테스트용 네모 글꼴은 실제보다 넓다
    ]) {
      await openTitles(tester, coins: 1234567, size: size, text: text);
      await tester.tap(price('VIP', '5,000'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 3));
    }
  });
}
