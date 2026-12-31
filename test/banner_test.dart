import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:google_mobile_ads/src/ad_instance_manager.dart'
    show AdMessageCodec;
import 'package:mine_app/core/local_store.dart';
import 'package:mine_app/multiplayer/match_widgets.dart';
import 'package:mine_app/multiplayer/versus_menu_screen.dart';
import 'package:mine_app/multiplayer/waiting_board.dart';
import 'package:mine_app/shop/rewarded_ads.dart';

import 'prefs_helper.dart';

/// 하단 배너 띠와 상대 찾는 중 큰 광고 — 광고 SDK는 채널을 가로채 흉내 낸다.
void main() {
  RewardedAdManager.shared.ready.complete(); // SDK가 시작된 것으로 친다
  final ios = TargetPlatformVariant.only(TargetPlatform.iOS);
  final channel = MethodChannel('plugins.flutter.io/google_mobile_ads',
      StandardMethodCodec(AdMessageCodec()));
  final requested = <(int, AdSize)>[]; // 요청한 광고(번호, 크기)

  Future<void> answer(WidgetTester tester, int id, {bool ok = true}) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(MethodCall('onAdEvent', {
          'adId': id,
          'eventName': ok ? 'onAdLoaded' : 'onAdFailedToLoad',
          if (!ok) 'loadAdError': LoadAdError(3, 'test', 'no fill', null),
        })),
        (_) {});
    await tester.pump();
  }

  Future<void> start(WidgetTester tester,
      {Size size = const Size(402, 874)}) async {
    mockSavedPrefs({'shop.startGranted': true});
    await LocalStore.init();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'loadBannerAd') {
        requested.add((call.arguments['adId'], call.arguments['size']));
      }
      return null;
    });
    messenger.setMockMethodCallHandler(
        SystemChannels.platform_views, (_) async => null);
    requested.clear();
  }

  Widget app(Widget home, {EdgeInsets safe = EdgeInsets.zero, double keys = 0}) =>
      MaterialApp(
          builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c).copyWith(
                  padding: keys > 0 ? safe.copyWith(bottom: 0) : safe,
                  viewPadding: safe,
                  viewInsets: EdgeInsets.only(bottom: keys)),
              child: child!),
          home: home);

  testWidgets('배너 띠: 맨 아래에 붙고, 자판은 띠를 덮고, 광고 제거를 사면 띠째 없다', (tester) async {
    await start(tester);
    final slot = find.byType(BannerAdSlot);
    final list = find.byType(SingleChildScrollView);
    const home = VersusMenuScreen();

    await tester.pumpWidget(app(home,
        safe: const EdgeInsets.only(top: 62, bottom: 34)));
    await tester.pump();
    expect(tester.getRect(slot), const Rect.fromLTWH(41, 790, 320, 50));
    expect(tester.getRect(list.first).bottom, 782); // 띠가 내용을 가리지 않는다

    await tester.pumpWidget(app(home,
        safe: const EdgeInsets.only(top: 62, bottom: 34), keys: 336));
    await tester.pump();
    expect(tester.getRect(slot).top, 790);
    expect(tester.getRect(list.first).bottom, 874 - 336);

    await tester.pumpWidget(app(home, safe: const EdgeInsets.only(top: 20)));
    await tester.pump();
    expect(tester.getRect(slot).bottom, 874); // 홈 막대가 없는 폰

    LocalStore.shared.adsRemoved = true;
    await tester.pump();
    expect(slot, findsNothing);
    expect(tester.getRect(list.first).bottom, 874);
    expect(requested, hasLength(1));
  }, variant: ios);

  testWidgets('다른 화면이 덮은 동안에는 배너를 새로 요청하지 않는다', (tester) async {
    await start(tester);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
        navigatorKey: nav, home: const BannerFrame(child: SizedBox.expand())));
    await tester.pump();
    expect(requested, hasLength(1));
    await answer(tester, requested.last.$1);
    expect(find.byType(AdWidget), findsOneWidget);

    void cover() => nav.currentState!
        .push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    cover();
    await tester.pumpAndSettle();
    nav.currentState!.pop(); // 금방 돌아오면 받은 것을 그대로 쓴다
    await tester.pumpAndSettle();
    expect(find.byType(AdWidget), findsOneWidget);
    expect(requested, hasLength(1));

    cover();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 5));
    expect(requested, hasLength(1));
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    expect(requested, hasLength(2));

    // 못 받아서 1분 뒤 다시 받을 때도 덮여 있으면 기다린다.
    await answer(tester, requested.last.$1, ok: false);
    expect(find.byType(HouseBanner), findsOneWidget);
    cover();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 5));
    expect(requested, hasLength(2));
    await tester.pumpWidget(const SizedBox());
  }, variant: ios);

  testWidgets('찾는 중 큰 광고: 두 번에 한 번, 준비가 안 됐으면 애니메이션이고 차례는 다음번으로',
      (tester) async {
    await start(tester);
    // 한 번 찾기 시작했다가 끝낸다 — 광고가 나왔으면 true.
    Future<bool> search(
        {bool random = true, Future<void> Function()? during}) async {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: MatchSearchingView(
                  title: '상대를 찾는 중…',
                  detail: const MatchDetailText('같은 보드로 동시에 겨뤄요'),
                  random: random,
                  onCancel: () {}))));
      await tester.pump();
      final ad = find.byType(AdWidget).evaluate().isNotEmpty;
      expect(find.byType(WaitingBoard), ad ? findsNothing : findsOneWidget);
      expect(find.text('광고'), ad ? findsOneWidget : findsNothing);
      expect(find.byType(BannerAdSlot), findsNothing);
      await during?.call();
      // 찾는 도중에는 바뀌지 않는다.
      expect(find.byType(AdWidget).evaluate().isNotEmpty, ad);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      return ad;
    }

    Future<void> loaded() => answer(tester, requested.last.$1);
    Future<void> failed() => answer(tester, requested.last.$1, ok: false);

    expect(await search(during: loaded), isFalse); // 첫 번째
    expect(requested.single.$2, AdSize.mediumRectangle);
    expect(await search(random: false), isFalse); // 봇·방은 세지 않는다
    // 보던 광고가 새로고침에 실패해도 그대로 둔다.
    expect(await search(during: failed), isTrue);
    expect(requested, hasLength(1));

    expect(await search(during: failed), isFalse); // 애니메이션 차례
    expect(await search(during: loaded), isFalse); // 광고 차례지만 못 받았다
    expect(await search(), isTrue); // 다음번으로 넘어간다

    expect(await search(during: loaded), isFalse);
    LocalStore.shared.adsRemoved = true;
    expect(await search(), isFalse);
    expect(await search(), isFalse);
    LocalStore.shared.adsRemoved = false;
    expect(await search(), isTrue);
  }, variant: ios);
}
