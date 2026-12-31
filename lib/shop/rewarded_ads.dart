import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:url_launcher/url_launcher.dart';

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
    } catch (_) {} // 동의 창이 실패해도 광고는 시작한다
    try {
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

  String get _unitId => Platform.isAndroid
      ? (kDebugMode ? _androidTest : _androidLive)
      : (kDebugMode ? _iosTest : _iosLive);

  InterstitialAd? _ad;
  bool _loading = false;

  bool get _enabled => _unitId.isNotEmpty && !LocalStore.shared.adsRemoved;

  void load() {
    // SDK 시작 전(테스트 등)엔 부르지 않는다 — 시작되면 RewardedAdManager.start가 부른다.
    if (!RewardedAdManager.shared.ready.isCompleted) return;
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

  /// 판이 끝날 때마다(모든 모드) 부른다. 횟수는 저장돼 앱을 껐다 켜도 이어진다.
  void gameFinished() => LocalStore.shared.gamesSinceAd++;

  /// 마지막 광고 뒤로 세 판이 끝났으면 띄운다 — 끝난 판에서 나가거나 새 판을 시작할 때 부른다.
  /// 띄울 광고가 없으면 횟수를 남겨 두어 다음 기회에 띄운다.
  /// AdMob 광고가 아직 없으면 우리둘 자체 광고를 대신 띄운다.
  void maybeShow(BuildContext context) {
    if (!_enabled) return;
    final ad = _ad;
    if (LocalStore.shared.gamesSinceAd < _everyGames ||
        (ad == null && !HouseAd.enabled)) {
      load();
      return;
    }
    LocalStore.shared.gamesSinceAd = 0;
    final nav = Navigator.of(context, rootNavigator: true);
    if (ad == null) {
      // 호출부가 바로 화면을 닫을 수 있어(홈으로) 그 뒤에 루트 내비게이터에 올린다.
      scheduleMicrotask(() => HouseAd.showInterstitial(nav));
      load();
      return;
    }
    _ad = null;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        load();
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        a.dispose();
        if (HouseAd.enabled && nav.mounted) HouseAd.showInterstitial(nav);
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

  static bool get enabled =>
      _unitId.isNotEmpty && !LocalStore.shared.adsRemoved;

  @override
  State<BannerAdSlot> createState() => _BannerAdSlotState();
}

class _BannerAdSlotState extends State<BannerAdSlot> {
  BannerAd? _ad;
  bool _loaded = false;
  bool _failed = false;
  Timer? _retry;

  @override
  void initState() {
    super.initState();
    RewardedAdManager.shared.ready.future.then((_) => _load());
  }

  void _load() {
    if (!mounted || !BannerAdSlot.enabled) return;
    _ad = BannerAd(
      adUnitId: BannerAdSlot._unitId,
      size: AdSize.banner, // 320x50
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted) setState(() => _loaded = true);
        },
        // 첫 로드뿐 아니라 자동 새로고침이 실패해도 불린다 — 버린 광고를 다시 그리면 오류 화면이 뜬다.
        onAdFailedToLoad: (ad, _) {
          ad.dispose();
          if (!mounted) return;
          setState(() {
            _ad = null;
            _loaded = false;
            _failed = true;
          });
          _retry = Timer(const Duration(minutes: 1), _load);
        },
      ),
    )..load();
  }

  @override
  void dispose() {
    _retry?.cancel();
    _ad?.dispose();
    super.dispose();
  }

  @override
  // const로 쓰여 부모가 다시 그려도 안 바뀌므로 '광고 제거' 구매를 직접 구독한다.
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: LocalStore.shared,
        builder: (_, _) {
          final ad = _ad;
          if (!BannerAdSlot.enabled) return const SizedBox.shrink();
          // 자리는 처음부터 잡아 둔다 — 광고가 뜰 때 위 카드가 밀려 올라가지 않게.
          return SizedBox(
              width: 320,
              height: 50,
              child: ad != null && _loaded
                  ? AdWidget(ad: ad)
                  : _failed && HouseAd.enabled
                      ? const HouseBanner()
                      : null);
        },
      );
}

/// 우리둘 자체 광고 — AdMob 배너·전면을 못 받았을 때 대신 보여 주고, 누르면 스토어로 보낸다.
class HouseAd {
  HouseAd._();

  // 비어 있는 플랫폼은 릴리스 빌드에서 자체 광고를 띄우지 않는다.
  // TODO: Play 스토어에 우리둘이 출시되면 playStoreUrl을 채운다.
  static const appStoreUrl = 'https://apps.apple.com/app/id6839859787';
  static const playStoreUrl =
      ''; // 예: https://play.google.com/store/apps/details?id=com.xxx.uridul

  static String get _url => Platform.isAndroid ? playStoreUrl : appStoreUrl;
  static bool get _available => kDebugMode || _url.isNotEmpty;
  static bool get enabled => !LocalStore.shared.adsRemoved && _available;

  static final _rng = Random();
  static String pick(String kind, int count) =>
      'assets/house_ads/${kind}_${'abc'[_rng.nextInt(count)]}.png';

  static void open() {
    if (_url.isEmpty) return;
    launchUrl(Uri.parse(_url), mode: LaunchMode.externalApplication);
  }

  /// '광고 보고 코인 받기'에서 AdMob 광고가 없을 때 — 5초 보고 닫으면 [onReward].
  /// 사용자가 직접 고른 광고라 '광고 제거' 구매자에게도 나온다. 띄울 수 없으면 false.
  static bool presentRewarded(NavigatorState nav, VoidCallback onReward) {
    if (!_available) return false;
    showInterstitial(nav, waitSeconds: 5).then((_) => onReward());
    return true;
  }

  static Future<void> showInterstitial(NavigatorState nav,
      {int waitSeconds = 0}) {
    final image = pick('interstitial', 2);
    return nav.push(PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 250),
      pageBuilder: (_, _, _) =>
          _HouseInterstitial(image: image, waitSeconds: waitSeconds),
      transitionsBuilder: (_, a, _, child) =>
          FadeTransition(opacity: a, child: child),
    ));
  }
}

/// 하단 320x50 자체 배너.
class HouseBanner extends StatefulWidget {
  const HouseBanner({super.key});

  @override
  State<HouseBanner> createState() => _HouseBannerState();
}

class _HouseBannerState extends State<HouseBanner> {
  final _image = HouseAd.pick('banner', 3); // 화면이 다시 그려져도 바뀌지 않게 한 번만 고른다.

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '우리둘 앱 광고',
        child: GestureDetector(
          onTap: HouseAd.open,
          child: Image.asset(_image, width: 320, height: 50),
        ),
      );
}

/// 전면 자체 광고 — 9:16 이미지를 가운데에, 오른쪽 위에 닫기([waitSeconds]초 뒤에 열림).
class _HouseInterstitial extends StatefulWidget {
  const _HouseInterstitial({required this.image, required this.waitSeconds});
  final String image;
  final int waitSeconds;

  @override
  State<_HouseInterstitial> createState() => _HouseInterstitialState();
}

class _HouseInterstitialState extends State<_HouseInterstitial> {
  late int _left = widget.waitSeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (_left > 0) {
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        setState(() => _left--);
        if (_left <= 0) t.cancel();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    void close() {
      if (_left <= 0) Navigator.of(context).pop();
    }

    return PopScope(
      canPop: _left <= 0,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Center(
            child: AspectRatio(
              aspectRatio: 9 / 16,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Semantics(
                      button: true,
                      label: '우리둘 앱 광고',
                      child: GestureDetector(
                        onTap: () {
                          HouseAd.open();
                          close();
                        },
                        child: Image.asset(widget.image, fit: BoxFit.contain),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Semantics(
                      button: true,
                      label: _left > 0 ? '$_left초 뒤에 닫을 수 있어요' : '닫기',
                      child: GestureDetector(
                        onTap: close,
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              shape: BoxShape.circle),
                          alignment: Alignment.center,
                          child: _left > 0
                              ? Text('$_left',
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold))
                              : const Icon(CupertinoIcons.xmark,
                                  size: 16, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
