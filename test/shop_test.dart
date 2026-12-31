import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/core/local_store.dart';
import 'package:mine_app/core/theme.dart';
import 'package:mine_app/core/types.dart';
import 'package:mine_app/core/ui.dart';
import 'package:mine_app/progression/daily.dart';
import 'package:mine_app/shop/purchases.dart';
import 'package:mine_app/shop/shop_logic.dart';
import 'package:mine_app/shop/shop_screen.dart';

import 'prefs_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  LocalStore store() => LocalStore.shared;
  List<int> owned() =>
      [store().ownedFlags, store().ownedMegaphones, store().ownedRadars];
  Future<void> start(int coins) async {
    mockSavedPrefs({
      'shop.startGranted': true,
      'shop.starterFlagsGranted': true,
      'shop.starterMegaphonesGranted': true,
      'shop.starterRadarsGranted': true,
      'shop.coins': coins,
    });
    await LocalStore.init();
    store().addFlags(12);
    store().addMegaphones(5);
    store().addRadars(6);
  }

  ShopLogic seeded({required bool jackpot}) =>
      ShopLogic(rng: _Fixed(jackpot ? [2, 2, 2] : [2, 0, 0]));

  test('룰렛: 100코인에 3개, 99코인이면 안 된다', () async {
    await start(199);
    final r = seeded(jackpot: false).spin()!;
    expect(r.jackpot, isFalse);
    expect(r.gained.values.reduce((a, b) => a + b), 3);
    expect(owned(), [
      for (final (i, n) in [12, 5, 6].indexed)
        n + (r.gained[GachaItem.values[i]] ?? 0)
    ]);
    expect(store().coins, 99);
    expect(store().gachaDraws, 3);

    expect(ShopLogic().spin(), isNull);
    expect(store().coins, 99);
    expect(store().gachaDraws, 3);
  });

  test('룰렛 잭팟: 모든 아이템을 3개씩, 칭호 배너는 화면이 띄울 때까지 미룬다', () async {
    await start(100);
    store().pendingUnlockToast.value = null;
    final r = seeded(jackpot: true).spin()!;
    expect(r.jackpot, isTrue);
    expect(owned(), [15, 8, 9]);
    expect((store().coins, store().gachaJackpots), (0, 1));
    expect(r.unlocked.map((t) => t.id), contains('jackpot'));
    expect(store().pendingUnlockToast.value, isNull);
    store().announceUnlocks(r.unlocked);
    expect(store().pendingUnlockToast.value, isNotNull);
    store().pendingUnlockToast.value = null;
  });

  test('아이템 구매: 50코인에 하나, 뽑기 횟수·도전과제에는 안 센다', () async {
    await start(199);
    final shop = ShopLogic();
    expect(GachaItem.values.map(shop.buy), [true, true, true]);
    expect(owned(), [13, 6, 7]);
    expect(store().coins, 49);
    expect(shop.buy(GachaItem.flag), isFalse);
    expect((store().coins, store().ownedFlags), (49, 13));
    expect(store().gachaDraws, 0);
    expect(store().dailyProgress(DailyKind.draws.name), 0);
  });

  Future<void> open(WidgetTester tester,
      {Size size = const Size(402, 874), double text = 1, int tab = 0}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (c) => MediaQuery(
                data: MediaQuery.of(c)
                    .copyWith(textScaler: TextScaler.linear(text)),
                child: ShopScreen(initialTab: tab)))));
    await tester.pump();
  }

  Finder says(String text) => find.byWidgetPredicate(
      (w) => w is SfText && w.text == text, description: text);
  List<String> counts(WidgetTester tester) => tester
      .widgetList<RichText>(find.byType(RichText))
      .map((w) => w.text.toPlainText())
      .where((s) => RegExp(r'^\d+개').hasMatch(s))
      .toList();
  Finder spin() => find.bySemanticsLabel('3번 돌리기, 100코인');

  testWidgets('룰렛: 다 멈춘 뒤에야 개수가 오르고, 도는 동안 돌리기·구매가 막힌다', (tester) async {
    await start(300);
    await open(tester);
    expect(find.text('?'), findsNWidgets(3));
    expect(says('나올 확률은 자동깃발·확성기·레이더 모두 33.3%예요'), findsOneWidget);
    await tester.tap(spin());
    await tester.pump();
    expect(store().coins, 200); // 코인은 바로 빠진다
    expect(owned(), isNot([12, 5, 6])); // 이미 저장됐다
    for (var ms = 0; ms < 1800; ms += 100) {
      expect(counts(tester), ['12개', '5개', '6개']);
      expect(find.text('돌리는 중'), findsOneWidget);
      expect(find.bySemanticsLabel('자동깃발 1개 사기, 50코인'), findsOneWidget);
      if (ms == 500) {
        await tester.tap(find.text('돌리는 중'), warnIfMissed: false);
        await tester.tap(find.text('50').first, warnIfMissed: false);
        expect(store().coins, 200);
      }
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('3번 돌리기'), findsOneWidget);
    expect(counts(tester).where((s) => s.contains('+')), isNotEmpty);
    expect(says('3개가 모두 같으면 모든 아이템을 3개씩 드려요'), findsNothing);
    expect([for (final s in counts(tester)) int.parse(s.split('개').first)],
        owned());

    // 사면 방금 받은 표시가 산 것으로 바뀌고, 탭을 바꾸면 사라진다.
    final flags = store().ownedFlags;
    for (var i = 1; i <= 3; i++) {
      await tester.tap(find.bySemanticsLabel('자동깃발 1개 사기, 50코인'));
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect((store().coins, store().ownedFlags), (50, flags + 3));
    expect(counts(tester).first, '${flags + 3}개 +1');
    expect(counts(tester).skip(1).join().contains('+'), isFalse);
    expect(says('자동깃발 1개를 샀어요'), findsOneWidget);
    await tester.tap(says('🪙 충전'));
    await tester.pump(const Duration(seconds: 3));
    expect(counts(tester).join().contains('+'), isFalse);
  });

  testWidgets('룰렛이 도는 중에 나가도 받은 것은 남는다', (tester) async {
    await start(100);
    await open(tester);
    await tester.tap(spin());
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
    expect(owned().reduce((a, b) => a + b), greaterThanOrEqualTo(26));
    expect(store().coins, 0);
    store().pendingUnlockToast.value = null;
  });

  testWidgets('코인에 따라: 99는 룰렛만, 49는 구매까지 막히고 충전으로 안내한다', (tester) async {
    const short = '코인이 부족해요 · 충전에서 채울 수 있어요';
    await start(99);
    await open(tester);
    expect(says(short), findsNothing);
    await tester.tap(spin(), warnIfMissed: false);
    await tester.pump();
    expect(store().coins, 99);
    await tester.tap(find.bySemanticsLabel('레이더 1개 사기, 50코인'));
    await tester.pump();
    expect((store().coins, store().ownedRadars), (49, 7));
    await tester.tap(find.bySemanticsLabel('레이더 1개 사기, 50코인'),
        warnIfMissed: false);
    await tester.pump();
    expect((store().coins, store().ownedRadars), (49, 7));
    await tester.tap(says(short));
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('광고 보고 코인 받기'), findsOneWidget);
  });

  testWidgets('코인 칩: 뽑기에서만 충전으로 가고, 큰 수도 제목을 덮지 않는다', (tester) async {
    for (final (coins, size, text) in [
      (571, const Size(402, 874), 1.0),
      (1234567, const Size(402, 874), 1.0),
      (123456, const Size(320, 568), 1.6),
    ]) {
      await start(coins);
      await open(tester, size: size, text: text);
      final label = '내 코인 ${formatNumber(coins)}개';
      final chip = tester.getRect(find.bySemanticsLabel('$label, 충전하기'));
      final title = tester.getCenter(find.text('상점'));
      expect(title.dx, size.width / 2);
      expect(chip.left, greaterThan(title.dx + 18 * text));
      expect(chip.right, size.width - 20);
      await tester.tapAt(chip.centerLeft + const Offset(4, 0)); // 칩 전체가 눌린다
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('광고 보고 코인 받기'), findsOneWidget);
      expect(find.bySemanticsLabel(label), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('오늘 광고를 다 보면 흐리지 않은 회색 카드가 되고 눌리지 않는다', (tester) async {
    for (final dark in [false, true]) {
      await start(0);
      while (store().claimRewardedAd() != null) {}
      final coins = store().coins;
      await tester.pumpWidget(MaterialApp(
          key: UniqueKey(),
          theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
          home: const ShopScreen(initialTab: 1)));
      await tester.pump(const Duration(milliseconds: 300));
      final t = AppTheme(dark);
      for (final text in ['광고 보고 코인 받기', '오늘은 모두 받았어요 · 내일 다시!', '0/5', '오늘 남음']) {
        expect(tester.widget<Text>(find.text(text)).style!.color,
            t.textSecondary);
        expect(
            find.ancestor(
                of: find.text(text), matching: find.byType(PlainButton)),
            findsNothing);
      }
      await tester.tap(find.text('광고 보고 코인 받기'));
      await tester.pump();
      expect(store().coins, coins);
    }
  });

  testWidgets('작은 폰·큰 글씨에서도 넘치지 않고, 탭을 바꿔도 위쪽이 안 움직인다', (tester) async {
    Purchases.androidForTest = true; // 결제 문구가 더 긴 쪽
    addTearDown(() => Purchases.androidForTest = null);
    for (final (size, text) in [
      (const Size(320, 568), 1.0),
      (const Size(320, 568), 2.0),
      (const Size(402, 874), 1.6),
    ]) {
      await start(500);
      await open(tester, size: size, text: text);
      Rect top() => tester.getRect(find.byType(SegmentedPicker<int>));
      final before = top();
      await tester.tap(spin());
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      await tester.drag(
          find.byType(SingleChildScrollView), const Offset(0, -3000));
      await tester.pump();
      expect(tester.getRect(find.byType(SfText).last).bottom,
          lessThanOrEqualTo(size.height));
      await tester.tap(says('🪙 충전'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(top(), before);
      expect(find.text('3,000 코인'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    }
  });

  test('광고 무료 코인: 하루 5회 한도', () async {
    mockSavedPrefs({'shop.coins': 0});
    await LocalStore.init();
    final s = LocalStore.shared;

    for (var i = 0; i < LocalStore.dailyAdLimit; i++) {
      expect(s.claimRewardedAd(), LocalStore.adRewardCoins);
    }
    expect(s.remainingRewardedAds, 0);
    expect(s.claimRewardedAd(), isNull); // 한도 소진
    expect(s.coins, LocalStore.dailyAdLimit * LocalStore.adRewardCoins);
  });
}

/// 정한 순서대로 아이템이 나오는 난수.
class _Fixed implements Random {
  _Fixed(this.items);
  final List<int> items;
  int _i = 0;
  @override
  double nextDouble() => (items[_i++] + 0.5) / 3;
  @override
  int nextInt(int max) => throw UnimplementedError();
  @override
  bool nextBool() => throw UnimplementedError();
}
