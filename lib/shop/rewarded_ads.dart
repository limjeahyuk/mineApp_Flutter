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
import '../core/theme.dart';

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

/// 화면 맨 아래에 붙는 배너 띠 — [child](Scaffold 등)는 띠 위까지만 차지한다.
/// '광고 제거' 구매자이거나 [show]가 false면 띠째 없고 [child]가 화면을 다 쓴다.
class BannerFrame extends StatelessWidget {
  const BannerFrame({super.key, this.show = true, required this.child});
  final bool show;
  final Widget child;

  /// 토스트의 아래 여백 — 배너가 있으면 띠 위 18, 없으면 화면 맨 아래에서 [fromEdge] 위.
  static double toastBottom(BuildContext context, double fromEdge) =>
      BannerAdSlot.enabled
          ? 18
          : max(0, fromEdge - MediaQuery.paddingOf(context).bottom);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: LocalStore.shared,
        builder: (context, _) {
          final on = show && BannerAdSlot.enabled;
          final t = AppTheme.of(context);
          final mq = MediaQuery.of(context);
          final band = 58 + mq.viewPadding.bottom; // 선 1 + 여백 7 + 배너 50
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
            Expanded(
              child: MediaQuery(
                // 홈 막대 자리는 띠가 맡는다. 자판은 띠를 덮고 올라온다.
                data: !on
                    ? mq
                    : mq.removePadding(removeBottom: true).copyWith(
                        viewPadding: mq.viewPadding.copyWith(bottom: 0),
                        viewInsets: mq.viewInsets.copyWith(
                            bottom: max(0, mq.viewInsets.bottom - band))),
                child: child,
              ),
            ),
            if (on)
              Container(
                height: band,
                alignment: Alignment.topCenter,
                padding: const EdgeInsets.only(top: 7),
                decoration: BoxDecoration(
                    color: t.bg,
                    border: Border(top: BorderSide(color: t.fillElevated))),
                child: const BannerAdSlot(),
              ),
          ]);
        },
      );
}

/// 320x50 배너 — [BannerFrame] 안에서만 쓴다. 못 받으면 우리둘 자체 배너.
/// 게임 등 다른 화면이 위에 덮인 동안에는 새로 요청하지 않는다.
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
  bool _covered = false;
  Timer? _retry, _drop;

  @override
  void initState() {
    super.initState();
    final ready = RewardedAdManager.shared.ready;
    ready.isCompleted ? _load() : ready.future.then((_) => _load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 다른 화면이 완전히 덮으면 꺼진다(시트·팝업은 아니다).
    final covered = !TickerMode.valuesOf(context).enabled;
    if (covered == _covered) return;
    _covered = covered;
    _drop?.cancel();
    if (!covered) return _load();
    // 배너는 놔두면 스스로 새로 받는다 — 금방 돌아오면 그대로 쓰고, 오래 덮이면 버린다.
    _drop = Timer(const Duration(seconds: 30), () {
      _ad?.dispose();
      setState(() {
        _ad = null;
        _loaded = false;
      });
    });
  }

  void _load() {
    if (!mounted ||
        _covered ||
        _ad != null ||
        !RewardedAdManager.shared.ready.isCompleted) {
      return;
    }
    _retry?.cancel();
    _ad = BannerAd(
      adUnitId: BannerAdSlot._unitId,
      size: AdSize.banner, // 320x50
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (mounted && ad == _ad) setState(() => _loaded = true);
        },
        // 첫 로드뿐 아니라 자동 새로고침이 실패해도 불린다 — 버린 광고를 다시 그리면 오류 화면이 뜬다.
        onAdFailedToLoad: (ad, _) {
          if (!mounted || ad != _ad) return; // 이미 버린 광고
          ad.dispose();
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
    _drop?.cancel();
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    return SizedBox(
        width: 320,
        height: 50,
        child: ad != null && _loaded
            ? AdWidget(key: ObjectKey(ad), ad: ad)
            : _failed && HouseAd.enabled
                ? const HouseBanner()
                : null);
  }
}

/// 랜덤 매칭으로 찾는 동안의 300x250 광고 — 세 게임을 합쳐 두 번에 한 번.
/// 앱을 켠 뒤 첫 번째는 애니메이션, 두 번째는 광고. 미리 받아 둔 것이 없으면
/// 그번은 애니메이션이고 광고 차례는 다음번으로 넘어간다.
class SearchingAd {
  SearchingAd._();
  static final shared = SearchingAd._();

  // 지금은 하단 배너와 같은 광고 단위를 쓴다. 따로 만들면 여기만 바꾼다.
  static const _iosTest = BannerAdSlot._iosTest;
  static const _androidTest = BannerAdSlot._androidTest;
  static const _iosLive = BannerAdSlot._iosLive;
  static const _androidLive = BannerAdSlot._androidLive;
  static String get _unitId => Platform.isAndroid
      ? (kDebugMode ? _androidTest : _androidLive)
      : (kDebugMode ? _iosTest : _iosLive);

  BannerAd? _ad;
  DateTime? _loadedAt; // 없으면 아직 받는 중
  bool _adTurn = false;

  /// 찾기 시작할 때 한 번 부른다. 광고를 받으면 부른 쪽이 dispose까지 맡고, null이면 애니메이션.
  /// [fits]는 광고가 들어갈 만큼 화면이 높은지 — 아니면 차례를 넘긴다.
  BannerAd? take({bool fits = true}) {
    if (LocalStore.shared.adsRemoved) return null;
    if (_adTurn && !fits) return null;
    final loadedAt = _loadedAt;
    if (loadedAt != null &&
        DateTime.now().difference(loadedAt) > const Duration(minutes: 55)) {
      _ad?.dispose();
      _ad = _loadedAt = null;
    }
    if (!_adTurn || _loadedAt == null) {
      _adTurn = true;
      _load();
      return null;
    }
    final ad = _ad;
    _adTurn = false;
    _ad = _loadedAt = null;
    return ad;
  }

  void _load() {
    if (_ad != null || !RewardedAdManager.shared.ready.isCompleted) return;
    _ad = BannerAd(
      adUnitId: _unitId,
      size: AdSize.mediumRectangle, // 300x250
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (ad == _ad) _loadedAt = DateTime.now();
        },
        // 이미 내준 광고가 새로고침에 실패한 것이면 보이던 것을 그대로 둔다.
        onAdFailedToLoad: (ad, _) {
          if (ad != _ad) return;
          ad.dispose();
          _ad = _loadedAt = null;
        },
      ),
    )..load();
  }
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
