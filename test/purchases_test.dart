import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
// ignore: depend_on_referenced_packages
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'package:mine_app/core/local_store.dart';
import 'package:mine_app/shop/purchases.dart';

import 'prefs_helper.dart';

/// Play 스토어 흉내 — 소비하지 않은 결제([owned])는 다시 물어볼 때마다 '복원됨'으로 온다.
class _Play extends InAppPurchasePlatform {
  /// 앱을 새로 켜면 바뀐다 — 꺼진 앱은 더 듣지 못한다.
  var _stream = StreamController<List<PurchaseDetails>>.broadcast();
  void relaunch() => _stream = StreamController.broadcast();

  final owned = <String, PurchaseWrapper>{};
  final consumed = <String>[], acknowledged = <String>[];
  final coinsWhenConsumed = <int>[];
  bool consumeFails = false;
  bool? autoConsume;

  static PurchaseWrapper purchase(String product, String token,
          {String order = '', bool pending = false, bool acked = false}) =>
      PurchaseWrapper(
          orderId: order,
          packageName: '',
          purchaseTime: 0,
          purchaseToken: token,
          signature: '',
          products: [product],
          isAutoRenewing: false,
          originalJson: '',
          isAcknowledged: acked,
          purchaseState: pending
              ? PurchaseStateWrapper.pending
              : PurchaseStateWrapper.purchased);

  /// 앱이 켜져 있을 때 오는 결제 소식.
  Future<void> update(PurchaseWrapper p) {
    owned[p.purchaseToken] = p;
    return send(GooglePlayPurchaseDetails.fromPurchase(p));
  }

  Future<void> send(List<PurchaseDetails> list) async {
    _stream.add(list);
    await pumpEventQueue();
  }

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _stream.stream;
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) async =>
      ProductDetailsResponse(productDetails: [
        for (final id in ids)
          ProductDetails(
              id: id,
              title: id,
              description: '',
              price: '₩1,100',
              rawPrice: 1100,
              currencyCode: 'KRW')
      ], notFoundIDs: []);
  @override
  Future<bool> buyConsumable(
      {required PurchaseParam purchaseParam, bool autoConsume = true}) async {
    this.autoConsume = autoConsume;
    return true;
  }

  @override
  Future<void> completePurchase(PurchaseDetails p) async =>
      acknowledged.add(p.productID);
  @override
  Future<void> restorePurchases({String? applicationUserName}) async =>
      _stream.add([
        for (final p in owned.values)
          for (final d in GooglePlayPurchaseDetails.fromPurchase(p))
            d..status = PurchaseStatus.restored
      ]);
}

class _Consumer extends InAppPurchasePlatformAddition
    implements InAppPurchaseAndroidPlatformAddition {
  _Consumer(this.play);
  final _Play play;
  @override
  Future<BillingResultWrapper> consumePurchase(PurchaseDetails p) async {
    if (play.consumeFails) {
      return const BillingResultWrapper(
          responseCode: BillingResponse.networkError);
    }
    final token = p.verificationData.serverVerificationData;
    play.coinsWhenConsumed.add(LocalStore.shared.coins);
    play.consumed.add(token);
    play.owned.remove(token);
    return const BillingResultWrapper(responseCode: BillingResponse.ok);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const coins300 = 'com.imjaehyeog.mineapp.coins300';
  late _Play play;
  final said = <String>[];

  /// 앱을 (다시) 켠다.
  Future<Purchases> launch() async {
    play.relaunch();
    final iap = Purchases.fresh()..onMessage = said.add;
    await iap.start();
    await pumpEventQueue();
    addTearDown(iap.dispose);
    return iap;
  }

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux; // 진짜 결제 모듈을 안 부른다
    InAppPurchase.instance;
    debugDefaultTargetPlatformOverride = null;
    InAppPurchasePlatform.instance = play = _Play();
    InAppPurchasePlatformAddition.instance = _Consumer(play);
    Purchases.androidForTest = true;
    said.clear();
    mockSavedPrefs({'shop.startGranted': true, 'shop.coins': 10});
    await LocalStore.init();
  });
  tearDown(() => Purchases.androidForTest = null);

  int coins() => LocalStore.shared.coins;

  test('상품 ID: 안드로이드는 소문자, 아이폰은 그대로', () {
    expect(Purchases.coinPacks, {
      'com.imjaehyeog.mineapp.coins300': 300,
      'com.imjaehyeog.mineapp.coins1500': 1500,
      'com.imjaehyeog.mineapp.coins3000': 3000,
    });
    expect(Purchases.removeAdsId, 'com.imjaehyeog.mineapp.removeads');
    Purchases.androidForTest = false;
    expect(Purchases.coinPacks, {
      'com.imjaehyeog.MineApp.coins300': 300,
      'com.imjaehyeog.MineApp.coins1500': 1500,
      'com.imjaehyeog.MineApp.coins3000': 3000,
    });
    expect(Purchases.removeAdsId, 'com.imjaehyeog.MineApp.removeads');
  });

  test('바로 산 것: 코인을 준 뒤 소비하고, 같은 결제가 또 와도 한 번만 준다', () async {
    final iap = await launch();
    await iap.buy(coins300);
    expect(play.autoConsume, isFalse); // 자동 소비는 지급 전에 소비한다
    expect(iap.busyId, coins300);
    final p = _Play.purchase(coins300, 't1'); // 주문 번호가 비어 있다
    await play.update(p);
    expect(coins(), 310);
    expect(play.coinsWhenConsumed, [310]); // 지급 → 소비
    expect(play.acknowledged, isEmpty); // 소비가 확인을 겸한다
    expect(said, ['🪙 +300 코인 충전됐어요!']);
    expect(iap.busyId, isNull);

    await play.update(p);
    expect(coins(), 310);
    await play.update(_Play.purchase(coins300, 't2')); // 다시 산 것은 준다
    expect(coins(), 610);
  });

  test('앱이 꺼진 사이 승인된 것: 켤 때 주고 소비한다', () async {
    // 예전 코드가 확인만 해 둔 결제여도 아직 소비 전이면 준다.
    play.owned['t1'] = _Play.purchase(coins300, 't1', acked: true);
    play.owned['t2'] =
        _Play.purchase('com.imjaehyeog.mineapp.coins1500', 't2');
    await launch();
    expect(coins(), 1810);
    expect(play.consumed, ['t1', 't2']);
    await launch();
    expect(coins(), 1810);
  });

  test('승인 대기: 주지 않다가, 승인되면 한 번 준다', () async {
    await launch();
    await play.update(_Play.purchase(coins300, 't1', pending: true));
    expect(coins(), 10);
    expect(said, ['승인을 기다리고 있어요. 승인되면 자동으로 지급돼요']);
    final iap = await launch(); // 다시 켜도 아직
    expect(coins(), 10);
    expect(play.consumed, isEmpty);
    said.clear();
    await iap.restore();
    expect(said.toSet(), {'승인을 기다리고 있어요. 승인되면 자동으로 지급돼요'});

    play.owned['t1'] = _Play.purchase(coins300, 't1');
    await launch();
    expect(coins(), 310);
    expect(play.consumed, ['t1']);
  });

  test('소비 실패: 다시 켜면 소비만 하고 코인은 두 번 주지 않는다', () async {
    play.consumeFails = true;
    final iap = await launch();
    await play.update(_Play.purchase(coins300, 't1'));
    expect(coins(), 310);
    expect(iap.busyId, isNull);
    expect(play.owned, isNotEmpty);

    play.consumeFails = false;
    await LocalStore.init(); // 저장된 값만으로도 안다
    said.clear();
    await launch();
    expect(coins(), 310);
    expect(play.consumed, ['t1']);
    expect(said, isEmpty);
  });

  test('이미 산 상품이라는 오류가 오면 밀린 결제를 마저 처리한다', () async {
    await launch();
    play.owned['t1'] = _Play.purchase(coins300, 't1');
    await play.send([
      PurchaseDetails(
          productID: '',
          verificationData: PurchaseVerificationData(
              localVerificationData: '',
              serverVerificationData: '',
              source: 'google_play'),
          transactionDate: null,
          status: PurchaseStatus.error)
        ..error = IAPError(
            source: 'google_play',
            code: 'purchase_error',
            message: BillingResponse.itemAlreadyOwned.toString())
    ]);
    expect(coins(), 310);
    expect(play.consumed, ['t1']);
    expect(said.last, '🪙 +300 코인 충전됐어요!');
  });

  test('구매 복원 안내: 밀린 코인을 줬으면 그것만, 없으면 없다고 알린다', () async {
    final iap = await launch();
    await iap.restore();
    expect(said, ['복원할 구매 내역이 없어요']);
    said.clear();
    play.owned['t1'] = _Play.purchase(coins300, 't1');
    await iap.restore();
    expect(said, ['🪙 +300 코인 충전됐어요!']);
  });

  test('광고 제거: 확인하고 소비하지 않으며, 다시 확인할 때는 조용하다', () async {
    final iap = await launch();
    await play.update(_Play.purchase(Purchases.removeAdsId, 'a1'));
    expect(LocalStore.shared.adsRemoved, isTrue);
    expect(play.acknowledged, [Purchases.removeAdsId]);
    expect(play.consumed, isEmpty);
    expect(said, ['광고가 제거됐어요']);
    await iap.recheck();
    await pumpEventQueue();
    expect(said, ['광고가 제거됐어요']);
  });
}
