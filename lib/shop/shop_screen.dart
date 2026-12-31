import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/board.dart';
import '../core/cloud_backup.dart';
import '../core/haptics.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/types.dart';
import '../core/ui.dart';
import '../game/game_header.dart';
import '../game/result_popup.dart';
import '../profile/profile_screen.dart';
import 'purchases.dart';
import 'rewarded_ads.dart';
import 'shop_logic.dart';

/// 상점 — 멀티 플레이와 같은 전체 화면. 맨 위(< · 상점 · 내 코인)와 가진 아이템 줄은 두 탭이 같고,
/// 그 아래만 [🎰 뽑기 | 🪙 충전]으로 바뀐다.
/// 뽑기: 룰렛(한 번에 3개) + 아이템 구매. 충전: 광고 보고 무료 코인(하루 한도) + 인앱 결제.
class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key, this.initialTab = 0});
  final int initialTab; // 0=뽑기, 1=충전

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen>
    with SingleTickerProviderStateMixin {
  final LocalStore _s = LocalStore.shared;
  final ShopLogic _shop = ShopLogic();
  final _toast = ToastController();
  late int _tab = widget.initialTab;

  /// 룰렛 — 셋이 왼쪽부터 0.9 / 1.4 / 1.9초에 멈춘다.
  static const _landAt = [0.9, 1.4, 1.9];
  late final AnimationController _reels;
  SpinResult? _result;
  bool _spinning = false;
  int _landed = 0; // 멈춘 칸 수

  /// 방금 받은 것 — 아이템 줄에 금색 '+2'로 보인다.
  Map<GachaItem, int> _gained = const {};

  static const _gold = AppTheme.gold;

  @override
  void initState() {
    super.initState();
    _reels = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1900))
      ..addListener(_onReelTick)
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) _finishSpin();
      });
    RewardedAdManager.shared.load(); // 버튼 누를 때쯤 차 있도록 미리 준비(Swift onAppear)
    final iap = Purchases.shared;
    iap.onMessage = _toast.show;
    if (iap.products.isEmpty) iap.loadProducts();
    iap.recheck();
  }

  @override
  void dispose() {
    Purchases.shared.onMessage = null;
    // 도는 중에 나가도 받은 것은 이미 저장돼 있다. 미뤄 둔 칭호 배너만 마저 띄운다.
    if (_spinning) {
      final unlocked = _result!.unlocked;
      Future.microtask(() => _s.announceUnlocks(unlocked));
    }
    _reels.dispose();
    _toast.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return PageScaffold(
      title: '상점',
      banner: true,
      // 뽑기 탭에서 누르면 충전 탭으로 간다.
      trailing: CoinChip(onTap: _tab == 1 ? null : () => _select(1)),
      child: Stack(
        children: [
          SafeArea(
            top: false,
            child: ListenableBuilder(
              listenable: _s,
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                    child: Column(children: [
                      _ownedRow(t),
                      const SizedBox(height: 16),
                      SegmentedPicker<int>(
                          value: _tab,
                          items: const {0: '🎰 뽑기', 1: '🪙 충전'},
                          onChanged: _select),
                    ]),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      key: ValueKey(_tab), // 탭을 바꾸면 맨 위부터
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: _tab == 0 ? _drawTab(t) : _chargeTab(t),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          ListenableBuilder(
            listenable: _s,
            builder: (context, _) => ToastOverlay(
                controller: _toast,
                padding: EdgeInsets.fromLTRB(
                    16, 0, 16, BannerFrame.toastBottom(context, 47)),
                fontSize: 14),
          ),
        ],
      ),
    );
  }

  void _select(int tab) => setState(() {
        _tab = tab;
        if (!_spinning) _gained = const {};
      });

  List<Widget> _chargeTab(AppTheme t) => [
        _freeCoinsSection(t),
        const SizedBox(height: 18),
        if (Purchases.supported) ...[
          _paidSection(t),
          const SizedBox(height: 18),
        ],
        Text(
            CloudBackup.linkedUid != null
                ? '코인은 연결한 계정에 안전하게 보관돼요.'
                : '계정을 연결해야 코인이 안전하게 보관돼요.\n연결하지 않으면 앱을 지울 때 코인도 사라져요.',
            textAlign: TextAlign.center,
            style: TextStyle(color: t.textSecondary, fontSize: 12)),
      ];

  // MARK: 가진 아이템 한 줄

  int _owned(GachaItem item) => switch (item) {
        GachaItem.flag => _s.ownedFlags,
        GachaItem.megaphone => _s.ownedMegaphones,
        GachaItem.radar => _s.ownedRadars,
      };

  Widget _ownedRow(AppTheme t) {
    final narrow = MediaQuery.sizeOf(context).width < 370;
    return Container(
      height: 60,
      decoration:
          SmoothBox(color: t.fill, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        for (final item in GachaItem.values) ...[
          if (item != GachaItem.values.first)
            Container(width: 1, height: 28, color: t.fillElevated),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: narrow ? 10 : 20, right: 4),
              child: Row(children: [
                AppIcon(item.emoji, 20),
                SizedBox(width: narrow ? 6 : 10),
                Expanded(child: _ownedText(t, item)),
              ]),
            ),
          ),
        ],
      ]),
    );
  }

  Widget _ownedText(AppTheme t, GachaItem item) {
    final gained = _gained[item] ?? 0;
    // 도는 동안은 받기 전 개수를 보여 준다 — 먼저 오르면 결과가 미리 보인다.
    final count = _owned(item) - (_spinning ? gained : 0);
    Widget line(Widget child) => Flexible(
        child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: child));
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        line(Text(item.itemName,
            style: TextStyle(
                color: t.textSecondary,
                fontSize: 11,
                height: 14 / 11,
                fontWeight: FontWeight.w600))),
        line(Text.rich(
          TextSpan(text: '$count개', children: [
            if (gained > 0 && !_spinning)
              TextSpan(
                  text: ' +$gained',
                  style: TextStyle(color: t.goldText, fontSize: 12)),
          ]),
          style: TextStyle(
              color: t.text,
              fontSize: 17,
              height: 21 / 17,
              fontWeight: FontWeight.w800,
              fontFamily: roundedFont),
        )),
      ],
    );
  }

  Widget _sectionLabel(AppTheme t, String text, Color accent) => Row(children: [
        Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: accent, shape: BoxShape.circle)),
        const SizedBox(width: 7),
        Text(text,
            style: TextStyle(
                color: t.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.bold)),
      ]);

  // MARK: 유료 — 코인 묶음 · 광고 제거 (인앱 결제)

  Widget _paidSection(AppTheme t) => ListenableBuilder(
        listenable: Purchases.shared,
        builder: (_, _) {
          final iap = Purchases.shared;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionLabel(t, '광고 제거', AppTheme.accentBlue),
              const SizedBox(height: 10),
              _productRow(t,
                  id: Purchases.removeAdsId,
                  leading: SfIcon(CupertinoIcons.nosign, 22, t.textSecondary),
                  title: '광고 제거',
                  subtitle: '배너·전면 광고를 영구히 없애요',
                  owned: _s.adsRemoved),
              const SizedBox(height: 18),
              _sectionLabel(t, '코인 충전', _gold),
              const SizedBox(height: 10),
              for (final e in Purchases.coinPacks.entries) ...[
                _productRow(t,
                    id: e.key,
                    leading: const CoinIcon(size: 28),
                    title: '${formatNumber(e.value)} 코인'),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(iap.loading
                        ? '상품 불러오는 중…'
                        : iap.products.isEmpty
                            ? '지금은 상품을 불러올 수 없어요'
                            : Purchases.isAndroid
                                ? '결제는 Google 계정으로 처리돼요'
                                : '결제는 Apple ID로 처리돼요',
                        style: TextStyle(color: t.textTertiary, fontSize: 11)),
                  ),
                  const SizedBox(width: 8),
                  PlainButton(
                    onTap: iap.restore,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text('구매 복원',
                          style: TextStyle(
                              color: t.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline)),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      );

  /// 코인은 '구매 복원'이 안 되므로 계정을 연결하지 않았으면 사기 전에 한 번 알린다.
  /// 연결을 강제하지는 않는다(App Store 심사 지침 5.1.1 — 구매에 로그인을 요구할 수 없음).
  Future<void> _buy(String id) async {
    if (Purchases.coinPacks.containsKey(id) && CloudBackup.linkedUid == null) {
      final link = await showPopup<bool>(
        context,
        icon: const AppIcon('🔗', 53),
        title: '계정을 연결할까요?',
        message: '계정을 연결해야 코인이 안전하게 보관돼요. '
            '연결하지 않으면 앱을 지우거나 폰을 바꿀 때 코인이 사라지고 되돌릴 수 없어요.',
        actions: const [
          PopupAction('계정 연결', Icons.link, true, primary: true),
          PopupAction('그냥 구매', Icons.shopping_cart, false),
          PopupAction('취소', Icons.close, null),
        ],
      );
      if (link == null || !mounted) return;
      if (link) {
        await presentFullScreen<void>(context, (_) => const ProfileScreen());
        if (mounted) setState(() {}); // 아래 안내 문구 갱신
        return;
      }
    }
    await Purchases.shared.buy(id);
  }

  Widget _productRow(AppTheme t,
      {required String id,
      required Widget leading,
      required String title,
      String? subtitle,
      bool owned = false}) {
    final iap = Purchases.shared;
    final product = iap.products[id];
    final busy = iap.busyId == id;
    final enabled = product != null && !owned && iap.busyId == null;
    return _row(
      t,
      leading: leading,
      title: title,
      subtitle: subtitle,
      trailing: PlainButton(
        onTap: enabled
            ? () {
                Haptics.tap();
                _buy(id);
              }
            : null,
        child: Pill(
            color: owned
                ? t.fillElevated
                : _gold.withValues(alpha: enabled || busy ? 1 : 0.45),
            minWidth: 78,
            child: busy
                ? const CupertinoActivityIndicator(color: Colors.black)
                : Text(owned ? '구매함' : product?.price ?? '—',
                    style: TextStyle(
                        color: owned ? t.textSecondary : Colors.black,
                        fontSize: 14,
                        fontWeight: FontWeight.bold))),
      ),
    );
  }

  /// 충전 상품·아이템 구매가 같이 쓰는 한 줄. 아이템([small])은 설명이 길어 글씨가 조금 작다.
  Widget _row(AppTheme t,
          {required Widget leading,
          required String title,
          String? subtitle,
          required Widget trailing,
          bool small = false}) =>
      Container(
        padding: EdgeInsets.fromLTRB(small ? 14 : 16, 12, 12, 12),
        decoration:
            SmoothBox(color: t.fill, borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            SizedBox(width: small ? 32 : 34, child: Center(child: leading)),
            SizedBox(width: small ? 11 : 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          color: t.text,
                          fontSize: small ? 15 : 16,
                          fontWeight: FontWeight.bold)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    SfText(subtitle,
                        style: TextStyle(
                            color: t.textSecondary,
                            fontSize: small ? 11 : 12,
                            fontWeight: small ? FontWeight.w500 : null)),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing,
          ],
        ),
      );

  // MARK: 무료 코인 — 광고 보상

  Widget _freeCoinsSection(AppTheme t) {
    final remaining = _s.remainingRewardedAds;
    final soldOut = remaining <= 0;
    const green1 = Color.fromRGBO(51, 168, 133, 1);
    const green2 = Color.fromRGBO(41, 133, 107, 1);
    // 다 봤으면 다른 줄과 같은 회색 바탕에 회색 글씨.
    Color fg([double alpha = 1]) =>
        soldOut ? t.textSecondary : Colors.white.withValues(alpha: alpha);
    final card = Container(
      padding: const EdgeInsets.all(16),
      decoration: SmoothBox(
        color: soldOut ? t.fill : null,
        gradient: soldOut
            ? null
            : const LinearGradient(
                colors: [green1, green2],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: soldOut
            ? null
            : [
                BoxShadow(
                    color: green2.withValues(alpha: 0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 5))
              ],
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
                color: soldOut
                    ? t.fillElevated
                    : Colors.white.withValues(alpha: 0.22),
                shape: BoxShape.circle),
            child: SfIcon(CupertinoIcons.play_rectangle_fill, 20, fg()),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('광고 보고 코인 받기',
                    style: TextStyle(
                        color: fg(),
                        fontSize: 16,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 3),
                Text(
                    soldOut
                        ? '오늘은 모두 받았어요 · 내일 다시!'
                        : '30초 광고 시청 시 +${LocalStore.adRewardCoins} 코인',
                    style: TextStyle(
                        color: fg(0.9),
                        fontSize: 12,
                        fontWeight: FontWeight.w500)),
              ],
            ),
          ),
          Column(
            children: [
              Text('$remaining/${LocalStore.dailyAdLimit}',
                  style: TextStyle(
                      color: fg(),
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      fontFamily: roundedFont)),
              const SizedBox(height: 2),
              Text('오늘 남음',
                  style: TextStyle(
                      color: fg(0.85),
                      fontSize: 10,
                      fontWeight: FontWeight.w500)),
            ],
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel(t, '무료 코인', AppTheme.multiAccent),
        const SizedBox(height: 10),
        soldOut ? card : PlainButton(onTap: _watchRewardedAd, child: card),
      ],
    );
  }

  /// 광고 보고 코인 받기 — 실제 AdMob 보상형 광고. 미준비(로딩 중·노필)면 우리둘 자체 광고로 대신한다.
  /// 보상은 두 경로 모두 `claimRewardedAd`로 지급해 하루 한도를 지킨다(Swift와 동일).
  void _watchRewardedAd() {
    Haptics.tap();
    void reward() {
      final r = _s.claimRewardedAd();
      if (r != null && mounted) _toast.show('🪙 +$r 코인 받았어요!');
    }

    if (RewardedAdManager.shared.present(reward)) return;
    if (HouseAd.presentRewarded(
        Navigator.of(context, rootNavigator: true), reward)) {
      return;
    }
    _toast.show('지금은 볼 수 있는 광고가 없어요. 잠시 후 다시 시도해 주세요');
  }

  // MARK: 뽑기 탭

  List<Widget> _drawTab(AppTheme t) => [
        _sectionLabel(t, '룰렛', _gold),
        const SizedBox(height: 8),
        _roulette(t),
        const SizedBox(height: 18),
        _sectionLabel(t, '아이템 구매', _gold),
        for (final (i, item) in GachaItem.values.indexed) ...[
          SizedBox(height: i == 0 ? 8 : 10),
          _itemRow(t, item),
        ],
        const SizedBox(height: 26),
        _earnHint(t),
      ];

  bool _canPay(int cost) => !_spinning && _s.coins >= cost;

  /// 못 누를 때는 흐려지지 않고 회색 바탕([child]가 그린다)으로만 보인다.
  Widget _button(
          {required bool enabled,
          required String label,
          required VoidCallback onTap,
          required Widget child}) =>
      Semantics(
          button: true,
          enabled: enabled,
          label: label,
          excludeSemantics: true,
          onTap: enabled ? onTap : null,
          child: enabled ? PlainButton(onTap: onTap, child: child) : child);

  Widget _roulette(AppTheme t) {
    final result = _spinning ? null : _result;
    final jackpot = result?.jackpot ?? false;
    final percent = GachaItem.values.first.drawPercent.toStringAsFixed(1);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 15),
      decoration: SmoothBox(
        color: t.fill,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: jackpot ? _gold : _gold.withValues(alpha: 0),
            width: jackpot ? 2 : 0),
        boxShadow: [
          BoxShadow(
              color: _gold.withValues(alpha: jackpot ? 0.6 : 0),
              blurRadius: 15)
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                flex: 196,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Row(children: [
                      for (var i = 0; i < 3; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(child: _reel(t, i)),
                      ],
                    ]),
                    if (jackpot)
                      Positioned(
                          top: -29,
                          left: 0,
                          right: 0,
                          child: Center(child: _jackpotBadge())),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(flex: 118, child: _spinButton(t)),
            ],
          ),
          const SizedBox(height: 12),
          SfText(
              result == null
                  ? '3개가 모두 같으면 모든 아이템을 3개씩 드려요'
                  : jackpot
                      ? '모든 아이템을 3개씩 받았어요!'
                      : '${result.gained.entries.map((e) => '${e.key.itemName} ${e.value}개').join(', ')}를 받았어요!',
              textAlign: TextAlign.center,
              style: result == null
                  ? TextStyle(
                      color: t.text,
                      fontSize: 12.5,
                      height: 16 / 12.5,
                      fontWeight: FontWeight.w600)
                  : TextStyle(
                      color: t.goldText,
                      fontSize: 13,
                      height: 16 / 13,
                      fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          // 스토어 규정(확률 공개) — 지우지 말 것.
          SfText(
              '나올 확률은 ${GachaItem.values.map((e) => e.itemName).join('·')} 모두 $percent%예요',
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: t.textSecondary,
                  fontSize: 11,
                  height: 15 / 11,
                  fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _jackpotBadge() => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 450),
        curve: Curves.elasticOut,
        builder: (_, v, child) => Transform.scale(scale: v, child: child),
        child: Container(
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 17),
          decoration: SmoothBox(
            color: _gold,
            borderRadius: BorderRadius.circular(13),
            boxShadow: [
              BoxShadow(
                  color: _gold.withValues(alpha: 0.6),
                  blurRadius: 5,
                  offset: const Offset(0, 2))
            ],
          ),
          child: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('잭팟!',
                style: TextStyle(
                    color: goldInk, fontSize: 14, fontWeight: FontWeight.w800)),
          ),
        ),
      );

  /// 룰렛 한 칸 — 돌리기 전엔 ?, 도는 동안은 아이템이 위로 흐르고, 멈추면 나온 것.
  Widget _reel(AppTheme t, int i) {
    final result = _result;
    final landed = result != null && i < _landed;
    return Container(
      height: 64,
      clipBehavior: Clip.antiAlias,
      decoration: SmoothBox(
          color: t.surface, borderRadius: BorderRadius.circular(12)),
      foregroundDecoration: SmoothBox(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: landed ? _gold : t.fillElevated, width: landed ? 2 : 1),
      ),
      child: result == null
          ? Center(
              child: Text('?',
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                      color: t.textTertiary,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      fontFamily: roundedFont)))
          : landed
              ? Center(child: AppIcon(result.reels[i].emoji, 25))
              : AnimatedBuilder(
                  animation: _reels, builder: (_, _) => _rollingStrip(i)),
    );
  }

  Widget _rollingStrip(int i) {
    const step = 48.0, all = GachaItem.values;
    // 한 바퀴(3개)에 0.4초. 칸마다 다른 그림에서 시작한다.
    final at = _seconds / 0.4 * all.length + i;
    final first = at.floor();
    return Stack(children: [
      for (var k = 0; k < 3; k++)
        Positioned(
          left: 0,
          right: 0,
          top: 8 + (k - (at - first)) * step - step / 2,
          height: step,
          child: Center(child: AppIcon(all[(first + k) % all.length].emoji, 25)),
        ),
    ]);
  }

  Widget _spinButton(AppTheme t) {
    final enabled = _canPay(LocalStore.spinCost);
    final fg = enabled ? goldInk : t.textTertiary;
    final title = _spinning ? '돌리는 중' : '3번 돌리기';
    return _button(
      enabled: enabled,
      label: '$title, ${LocalStore.spinCost}코인',
      onTap: _spin,
      child: Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        alignment: Alignment.center,
        decoration: SmoothBox(
            color: enabled ? _gold : t.fillElevated,
            borderRadius: BorderRadius.circular(14)),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(children: [
            Text(title,
                style: TextStyle(
                    color: fg,
                    fontSize: 15,
                    height: 19 / 15,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 3),
            CoinLabel('${LocalStore.spinCost}', fg, icon: 14, gap: 4),
          ]),
        ),
      ),
    );
  }

  Widget _itemRow(AppTheme t, GachaItem item) {
    final enabled = _canPay(LocalStore.itemCost);
    return _row(
      t,
      small: true,
      leading: AppIcon(item.emoji, 21.5),
      title: item.itemName,
      subtitle: item.blurb,
      trailing: _button(
        enabled: enabled,
        label: '${item.itemName} 1개 사기, ${LocalStore.itemCost}코인',
        onTap: () => _buyItem(item),
        child: Pill(
            color: enabled ? _gold : t.fillElevated,
            minWidth: 68,
            child: CoinLabel('${LocalStore.itemCost}',
                enabled ? goldInk : t.textTertiary)),
      ),
    );
  }

  Widget _earnHint(AppTheme t) {
    return Column(
      children: [
        if (_s.coins < LocalStore.itemCost)
          PlainButton(
            onTap: () {
              Haptics.tap();
              _select(1);
            },
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SfText('코인이 부족해요 · 충전에서 채울 수 있어요',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: t.goldText,
                      fontSize: 12.5,
                      height: 16 / 12.5,
                      fontWeight: FontWeight.bold)),
            ),
          ),
        SfText(
            '코인은 솔로 클리어(초급 ${LocalStore.clearReward(Difficulty.beginner)}·중급 ${LocalStore.clearReward(Difficulty.intermediate)}·고급 ${LocalStore.clearReward(Difficulty.expert)}·최고급 ${LocalStore.clearReward(Difficulty.ultimate)})와\n황금지뢰 발견(+${LocalStore.goldenMineReward})으로도 모을 수 있어요',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: t.textSecondary,
                fontSize: 11,
                height: 15 / 11,
                fontWeight: FontWeight.w500)),
      ],
    );
  }

  // MARK: 동작

  double get _seconds =>
      _reels.value * _reels.duration!.inMilliseconds / 1000;

  void _buyItem(GachaItem item) {
    if (_spinning || !_shop.buy(item)) return;
    Haptics.success();
    setState(() => _gained = {item: 1});
    _toast.show('${item.itemName} 1개를 샀어요');
  }

  void _spin() {
    if (_spinning) return;
    final result = _shop.spin();
    if (result == null) return;
    Haptics.tap();
    setState(() {
      _result = result;
      _gained = result.gained;
      _landed = 0;
      _spinning = true;
    });
    _reels.forward(from: 0);
  }

  void _onReelTick() {
    final landed = _landAt.where((at) => _seconds >= at).length;
    if (landed == _landed) return;
    Haptics.tap();
    setState(() => _landed = landed);
  }

  void _finishSpin() {
    Haptics.success();
    setState(() {
      _landed = 3;
      _spinning = false;
    });
    _s.announceUnlocks(_result!.unlocked);
  }
}
