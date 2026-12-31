import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import '../core/local_store.dart';

/// 인앱 결제 — 광고 제거(비소모성, iOS·Android) + 코인 묶음(소모성).
/// 상품 ID는 App Store Connect·Play Console에 같은 값으로 등록해야 목록에 뜬다.
/// ponytail: 영수증 서버 검증 없음(클라이언트 지급) — 부정 결제가 문제되면 서버 검증 추가.
class Purchases extends ChangeNotifier {
  Purchases._();
  static final shared = Purchases._();

  /// 테스트에서 앱을 새로 켠 것처럼 쓴다.
  @visibleForTesting
  factory Purchases.fresh() => Purchases._();
  @visibleForTesting
  static bool? androidForTest;

  static bool get isAndroid =>
      androidForTest ?? (!kIsWeb && Platform.isAndroid);

  /// Play Console은 상품 ID에 대문자를 못 쓴다.
  static String get _prefix =>
      isAndroid ? 'com.imjaehyeog.mineapp' : 'com.imjaehyeog.MineApp';
  static Map<String, int> get coinPacks =>
      {for (final n in const [300, 1500, 3000]) '$_prefix.coins$n': n};
  static String get removeAdsId => '$_prefix.removeads';

  static bool get supported => isAndroid || (!kIsWeb && Platform.isIOS);

  final _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _sub;

  /// 스토어에서 받아 온 상품(가격 문자열 포함). 비어 있으면 아직 로드 전이거나 미등록.
  Map<String, ProductDetails> products = {};
  bool loading = false;

  /// 결제 진행 중인 상품 ID(버튼 스피너용).
  String? busyId;

  /// 결과 안내(토스트) — 상점 화면이 열려 있을 때 연결한다.
  void Function(String message)? onMessage;

  /// '구매 복원'을 누르고 기다리는 동안만 값이 있다 — 안내가 이미 나갔으면 true.
  bool? _restoreAnswered;

  Future<void> start() async {
    if (!supported || _sub != null) return;
    _sub = _iap.purchaseStream.listen(_onPurchases, onError: (_) {});
    await loadProducts();
    await recheck();
  }

  /// Play는 앱이 꺼진 사이 승인된 결제를 다시 물어봐야 알려 준다(3일 안에 확인하지 않으면 자동 환불).
  /// 아직 못 준 코인을 주고, 소비하지 못한 결제를 다시 소비한다.
  Future<void> recheck() async {
    if (!isAndroid) return;
    try {
      await _iap.restorePurchases();
    } catch (_) {}
  }

  Future<void> loadProducts() async {
    if (!supported || loading) return;
    loading = true;
    notifyListeners();
    try {
      if (await _iap.isAvailable()) {
        final res = await _iap
            .queryProductDetails({...coinPacks.keys, removeAdsId});
        products = {for (final p in res.productDetails) p.id: p};
      }
    } catch (_) {}
    loading = false;
    notifyListeners();
  }

  Future<void> buy(String id) async {
    final p = products[id];
    if (p == null || busyId != null) return;
    busyId = id;
    notifyListeners();
    final param = PurchaseParam(productDetails: p);
    try {
      if (id == removeAdsId) {
        await _iap.buyNonConsumable(purchaseParam: param);
      } else {
        // Android의 자동 소비는 코인을 주기 전에 소비하고, 실패하면 결제 실패로 알린다 → 직접 소비한다.
        await _iap.buyConsumable(
            purchaseParam: param, autoConsume: !isAndroid);
      }
    } catch (_) {
      _done(_notStarted);
    }
  }

  Future<void> restore() async {
    if (!supported) return;
    _restoreAnswered = false;
    try {
      await _iap.restorePurchases();
      // 복원할 게 없으면 스트림에 아무것도 안 온다 — 잠깐 기다렸다가 결과를 알려 준다.
      await Future<void>.delayed(const Duration(seconds: 1));
      if (_restoreAnswered == true) return; // 밀린 코인·승인 대기를 이미 알렸다
      onMessage?.call(LocalStore.shared.adsRemoved
          ? '광고 제거가 적용되어 있어요'
          : '복원할 구매 내역이 없어요');
    } catch (_) {
      onMessage?.call('구매 내역을 불러오지 못했어요');
    } finally {
      _restoreAnswered = null;
    }
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      // Android 복원은 아직 결제가 안 끝난 건도 '복원됨'으로 준다 — 결제가 끝나야 지급한다.
      if (p is GooglePlayPurchaseDetails &&
          p.billingClientPurchase.purchaseState !=
              PurchaseStateWrapper.purchased &&
          p.status == PurchaseStatus.restored) {
        if (_restoreAnswered != null) {
          _restoreAnswered = true;
          _done(_waiting);
        }
        continue;
      }
      switch (p.status) {
        case PurchaseStatus.pending: // 가족 승인 요청 등 — 승인되면 purchased로 다시 온다
          _done(_waiting);
          continue;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          if (isAndroid && coinPacks.containsKey(p.productID)) {
            await _deliverPlayCoins(p);
            continue;
          }
          _deliver(p);
        case PurchaseStatus.error:
          if (isAndroid &&
              p.error?.message == '${BillingResponse.itemAlreadyOwned}') {
            // 지난 결제가 아직 소비되지 않았다 — 마저 처리하면 다시 살 수 있다.
            _done(_notStarted);
            unawaited(recheck());
          } else {
            _done('결제에 실패했어요');
          }
        case PurchaseStatus.canceled:
          _done(null);
      }
      try {
        if (p.pendingCompletePurchase) await _iap.completePurchase(p);
      } catch (_) {} // 하나가 실패해도 뒤에 온 결제는 마저 지급한다(실패한 것은 다시 온다)
    }
  }

  static const _waiting = '승인을 기다리고 있어요. 승인되면 자동으로 지급돼요';
  static const _notStarted = '결제를 시작하지 못했어요. 잠시 후 다시 시도해 주세요';
  static String _charged(int coins) => '🪙 +$coins 코인 충전됐어요!';

  /// Play 코인 — 소비되지 않은 결제는 아직 못 준 코인이므로 '복원됨'으로 와도 준다.
  /// 지급 → 저장 → 소비 순서. 소비에 실패하면 [recheck]에서 다시 오고, 그때는 소비만 한다.
  Future<void> _deliverPlayCoins(PurchaseDetails p) async {
    final s = LocalStore.shared;
    // 주문 번호는 비어 있을 수 있어 결제마다 하나뿐인 구매 토큰으로 구분한다.
    final coins = coinPacks[p.productID]!;
    if (s.markPurchaseDelivered(p.verificationData.serverVerificationData)) {
      s.addCoins(coins);
      if (_restoreAnswered != null) _restoreAnswered = true;
      onMessage?.call(_charged(coins));
    }
    try {
      if (await s.flushCoins()) {
        await _iap
            .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>()
            .consumePurchase(p)
            .timeout(const Duration(seconds: 10));
      }
    } catch (_) {}
    _done(null);
  }

  void _deliver(PurchaseDetails p) {
    final s = LocalStore.shared;
    final coins = coinPacks[p.productID];
    if (coins != null) {
      if (p.status == PurchaseStatus.restored) return; // 소모성은 복원 대상이 아니다
      final id = p.purchaseID;
      if (id != null && !s.markPurchaseDelivered(id)) return _done(null);
      s.addCoins(coins);
      _done(_charged(coins));
    } else if (p.productID == removeAdsId) {
      // Android는 상점을 열 때마다 다시 확인하므로 이미 적용돼 있으면 조용히 넘어간다.
      final known = isAndroid && s.adsRemoved;
      s.adsRemoved = true;
      _done(known ? null : '광고가 제거됐어요');
    }
  }

  void _done(String? message) {
    busyId = null;
    notifyListeners();
    if (message != null) onMessage?.call(message);
  }
}
