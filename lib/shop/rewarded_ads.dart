import 'dart:async';
import 'dart:io';

import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../core/local_store.dart';

/// 보상형 광고(AdMob) — Swift RewardedAdManager 이식.
/// 시작 시 SDK 초기화 + 미리 로드, 실패하면 지수 백오프로 재시도, 로드 55분 지나면 만료 취급.
/// `present`가 false면(미준비) 호출부가 시뮬레이션 광고로 폴백한다.
class RewardedAdManager {
  RewardedAdManager._();
  static final shared = RewardedAdManager._();

  static const _iosTest = 'ca-app-pub-3940256099942544/1712485313';
  static const _iosLive = 'ca-app-pub-9773018240020529/7768066534';
  static const _androidTest = 'ca-app-pub-3940256099942544/5224354917';
  static const _androidLive = 'ca-app-pub-9773018240020529/4015440583';

  String get adUnitId {
    if (Platform.isAndroid) return kDebugMode ? _androidTest : _androidLive;
    return kDebugMode ? _iosTest : _iosLive;
  }

  RewardedAd? _ad;
  bool _loading = false;
  DateTime? _loadedAt;
  Duration _retry = const Duration(seconds: 5);
  bool _started = false;

  /// SDK 초기화(ATT 이후) 완료 — 배너는 이걸 기다렸다 로드한다.
  final ready = Completer<void>();

  bool get _expired =>
      _loadedAt != null &&
      DateTime.now().difference(_loadedAt!) > const Duration(minutes: 55);

  bool get isReady => _ad != null && !_expired;

  /// 앱 시작 시 — 추적 동의(ATT)를 먼저 받고, 그 결과를 반영해 SDK를 시작한다.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    try {
      if (Platform.isIOS &&
          await AppTrackingTransparency.trackingAuthorizationStatus ==
              TrackingStatus.notDetermined) {
        await AppTrackingTransparency.requestTrackingAuthorization();
      }
      await MobileAds.instance.initialize();
      if (!ready.isCompleted) ready.complete();
      load();
      InterstitialAdManager.shared.load();
    } catch (_) {}
  }

  void load() {
    if (!_started) return; // SDK 시작 전(테스트 등)엔 아무것도 하지 않는다
    if (_ad != null && _expired) {
      _ad?.dispose();
      _ad = null;
      _loadedAt = null;
    }
    if (_ad != null || _loading) return;
    _loading = true;
    RewardedAd.load(
      adUnitId: adUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _ad = ad;
          _loadedAt = DateTime.now();
          _retry = const Duration(seconds: 5);
          _loading = false;
        },
        onAdFailedToLoad: (_) {
          _loading = false;
          final delay = _retry;
          _retry = Duration(seconds: (_retry.inSeconds * 2).clamp(5, 300));
          Timer(delay, load);
        },
      ),
    );
  }

  /// 준비된 광고를 띄운다. 끝까지 보면 onReward 1회. 미준비면 false(호출부 폴백).
  bool present(void Function() onReward) {
    final ad = _ad;
    if (ad == null || _expired) {
      if (_expired) {
        _ad?.dispose();
        _ad = null;
        _loadedAt = null;
      }
      load();
      return false;
    }
    _ad = null; // 1회용
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        load();
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        a.dispose();
        load();
      },
    );
    ad.show(onUserEarnedReward: (_, _) => onReward());
    return true;
  }
}

/// 전면 광고 — 판이 끝나고 다음으로 넘어갈 때(한 번 더·새 판·홈으로) [maybeShow].
/// 3판에 한 번, 직전 광고와 3분 이상 간격일 때만. '광고 제거' 구매자는 안 본다.
class InterstitialAdManager {
  InterstitialAdManager._();
  static final shared = InterstitialAdManager._();

  static const _iosTest = 'ca-app-pub-3940256099942544/4411468910';
  static const _androidTest = 'ca-app-pub-3940256099942544/1033173712';
  static const _iosLive = 'ca-app-pub-9773018240020529/5569253263';
  static const _androidLive = 'ca-app-pub-9773018240020529/5261985718';
  static const _everyGames = 3;
  static const _minGap = Duration(minutes: 3);

  String get _unitId => Platform.isAndroid
      ? (kDebugMode ? _androidTest : _androidLive)
      : (kDebugMode ? _iosTest : _iosLive);

  InterstitialAd? _ad;
  bool _loading = false;
  int _finished = 0;
  DateTime? _lastShown;

  bool get _enabled =>
      _unitId.isNotEmpty && !LocalStore.shared.adsRemoved;

  void load() {
    if (!_enabled || _ad != null || _loading) return;
    _loading = true;
    InterstitialAd.load(
      adUnitId: _unitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _ad = ad;
          _loading = false;
        },
        onAdFailedToLoad: (_) {
          _loading = false;
          Timer(const Duration(minutes: 1), load);
        },
      ),
    );
  }

  /// 끝난 판 하나를 세고, 조건이 맞으면 광고를 띄운다.
  void maybeShow() {
    if (!_enabled) return;
    _finished++;
    final ad = _ad;
    final gapOk =
        _lastShown == null || DateTime.now().difference(_lastShown!) >= _minGap;
    if (ad == null || _finished < _everyGames || !gapOk) {
      load();
      return;
    }
    _ad = null;
    _finished = 0;
    _lastShown = DateTime.now();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        load();
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        a.dispose();
        load();
      },
    );
    ad.show();
  }
}

/// 하단 320x50 배너 — '광고 제거' 구매자에겐 안 보인다. 로드 전·실패 시엔 자리를 차지하지 않는다.
class BannerAdSlot extends StatefulWidget {
  const BannerAdSlot({super.key});

  static const _iosTest = 'ca-app-pub-3940256099942544/2934735716';
  static const _androidTest = 'ca-app-pub-3940256099942544/6300978111';
  static const _iosLive = 'ca-app-pub-9773018240020529/9456527380';
  static const _androidLive = 'ca-app-pub-9773018240020529/6690763248';
  static String get _unitId => Platform.isAndroid
      ? (kDebugMode ? _androidTest : _androidLive)
      : (kDebugMode ? _iosTest : _iosLive);

  static bool get enabled => _unitId.isNotEmpty && !LocalStore.shared.adsRemoved;

  @override
  State<BannerAdSlot> createState() => _BannerAdSlotState();
}

class _BannerAdSlotState extends State<BannerAdSlot> {
  BannerAd? _ad;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    if (!BannerAdSlot.enabled) return;
    RewardedAdManager.shared.ready.future.then((_) {
      if (!mounted) return;
      _ad = BannerAd(
        adUnitId: BannerAdSlot._unitId,
        size: AdSize.banner, // 320x50
        request: const AdRequest(),
        listener: BannerAdListener(
          onAdLoaded: (_) {
            if (mounted) setState(() => _loaded = true);
          },
          onAdFailedToLoad: (ad, _) => ad.dispose(),
        ),
      )..load();
    });
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (ad == null || !_loaded || !BannerAdSlot.enabled) {
      return const SizedBox.shrink();
    }
    return SizedBox(width: 320, height: 50, child: AdWidget(ad: ad));
  }
}
