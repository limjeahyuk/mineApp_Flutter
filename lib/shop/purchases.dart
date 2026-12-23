import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import '../core/local_store.dart';

/// 인앱 결제 — 광고 제거(비소모성, iOS·Android) + 코인 묶음(소모성, iOS만).
/// 상품 ID는 App Store Connect·Play Console에 같은 값으로 등록해야 목록에 뜬다.
/// ponytail: 영수증 서버 검증 없음(클라이언트 지급) — 부정 결제가 문제되면 서버 검증 추가.
class Purchases extends ChangeNotifier {
  Purchases._();
  static final shared = Purchases._();

  static const coinPacks = {
    'com.imjaehyeog.MineApp.coins300': 300,
    'com.imjaehyeog.MineApp.coins1500': 1500,
    'com.imjaehyeog.MineApp.coins3000': 3000,
  };
  /// Play Console은 상품 ID에 대문자를 못 쓴다.
  static final removeAdsId = Platform.isAndroid
      ? 'com.imjaehyeog.mineapp.removeads'
      : 'com.imjaehyeog.MineApp.removeads';

  static bool get supported =>
      !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  /// 코인 묶음은 iOS만 판다.
  static bool get sellsCoins => !kIsWeb && Platform.isIOS;

  final _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _sub;

  /// 스토어에서 받아 온 상품(가격 문자열 포함). 비어 있으면 아직 로드 전이거나 미등록.
  Map<String, ProductDetails> products = {};
  bool loading = false;

  /// 결제 진행 중인 상품 ID(버튼 스피너용).
  String? busyId;

  /// 결과 안내(토스트) — 상점 화면이 열려 있을 때 연결한다.
  void Function(String message)? onMessage;

  Future<void> start() async {
    if (!supported || _sub != null) return;
    _sub = _iap.purchaseStream.listen(_onPurchases, onError: (_) {});
    await loadProducts();
    if (Platform.isAndroid) {
      // Play는 앱이 꺼진 사이 승인된 결제를 다시 물어봐야 알려 준다(3일 안에 확인하지 않으면 자동 환불).
      try {
        await _iap.restorePurchases();
      } catch (_) {}
    }
  }

  Future<void> loadProducts() async {
    if (!supported || loading) return;
    loading = true;
    notifyListeners();
    try {
      if (await _iap.isAvailable()) {
        final res = await _iap
            .queryProductDetails({if (sellsCoins) ...coinPacks.keys, removeAdsId});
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
        await _iap.buyConsumable(purchaseParam: param);
      }
    } catch (_) {
      _done('결제를 시작하지 못했어요. 잠시 후 다시 시도해 주세요');
    }
  }

  Future<void> restore() async {
    if (!supported) return;
    try {
      await _iap.restorePurchases();
      // 복원할 게 없으면 스트림에 아무것도 안 온다 — 잠깐 기다렸다가 결과를 알려 준다.
      await Future<void>.delayed(const Duration(seconds: 1));
      onMessage?.call(LocalStore.shared.adsRemoved
          ? '광고 제거가 적용되어 있어요'
          : '복원할 구매 내역이 없어요');
    } catch (_) {
      onMessage?.call('구매 내역을 불러오지 못했어요');
    }
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      // Android 복원은 아직 결제가 안 끝난 건도 '복원됨'으로 준다 — 결제가 끝나야 지급한다.
      if (p is GooglePlayPurchaseDetails &&
          p.billingClientPurchase.purchaseState !=
              PurchaseStateWrapper.purchased &&
          p.status == PurchaseStatus.restored) {
        continue;
      }
      switch (p.status) {
        case PurchaseStatus.pending: // 가족 승인 요청 등 — 승인되면 purchased로 다시 온다
          _done('승인을 기다리고 있어요. 승인되면 자동으로 지급돼요');
          continue;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          _deliver(p);
        case PurchaseStatus.error:
          _done('결제에 실패했어요');
        case PurchaseStatus.canceled:
          _done(null);
      }
      if (p.pendingCompletePurchase) await _iap.completePurchase(p);
    }
  }

  void _deliver(PurchaseDetails p) {
    final s = LocalStore.shared;
    final coins = coinPacks[p.productID];
    if (coins != null) {
      if (p.status == PurchaseStatus.restored) return; // 소모성은 복원 대상이 아니다
      final id = p.purchaseID;
      if (id != null && !s.markPurchaseDelivered(id)) return _done(null);
      s.addCoins(coins);
      _done('🪙 +$coins 코인 충전됐어요!');
    } else if (p.productID == removeAdsId) {
      s.adsRemoved = true;
      _done('광고가 제거됐어요');
    }
  }

  void _done(String? message) {
    busyId = null;
    notifyListeners();
    if (message != null) onMessage?.call(message);
  }
}
