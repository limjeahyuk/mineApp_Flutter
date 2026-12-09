import 'dart:async';

import 'package:flutter/material.dart';

import '../core/haptics.dart';
import '../core/icons.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/types.dart';
import '../core/ui.dart';
import '../game/cell_view.dart' show MineGlyph;
import 'rewarded_ads.dart';
import 'shop_logic.dart';

/// 코인 상점 — Swift ShopView 이식. 잔액 + [뽑기 | 충전] 두 탭.
/// 뽑기: 결과 카드(슬롯 3칸 — 단일은 가운데만 / ×3은 3릴) + 뽑기 버튼 + 획득 확률 + 보유 아이템.
/// 충전: 광고 보고 무료 코인(하루 한도). 광고는 시뮬레이션(실제 AdMob 미연동).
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

  GachaItem? _lastDrawn;
  late final AnimationController _nope = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 240));

  // ×3 슬롯
  bool _tripleActive = false;
  bool _spinning = false;
  List<GachaItem> _reelItems = [GachaItem.flag, GachaItem.flag, GachaItem.flag];
  List<bool> _reelLanded = [false, false, false];
  TripleDrawResult? _tripleResult;
  bool _jackpotGlow = false;
  Timer? _spinTimer;

  @override
  void initState() {
    super.initState();
    RewardedAdManager.shared.load(); // 버튼 누를 때쯤 차 있도록 미리 준비(Swift onAppear)
  }

  @override
  void dispose() {
    _spinTimer?.cancel();
    _nope.dispose();
    _toast.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return SheetScaffold(
      title: '상점',
      child: Stack(
        children: [
          ListenableBuilder(
            listenable: _s,
            builder: (context, _) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppCard(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 18),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Expanded(child: Text('내 코인', style: AppText.label(t))),
                        Text(formatNumber(_s.coins),
                            style: TextStyle(
                                color: t.text,
                                fontSize: 30,
                                fontWeight: FontWeight.w700,
                                fontFeatures: AppText.tabular)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  SegmentedPicker<int>(
                    value: _tab,
                    items: const {0: '뽑기', 1: '충전'},
                    onChanged: (v) => setState(() => _tab = v),
                  ),
                  const SizedBox(height: 20),
                  if (_tab == 0) ...[
                    _resultCard(t),
                    const SizedBox(height: 20),
                    _oddsSection(t),
                    const SizedBox(height: 20),
                    _inventory(t),
                    const SizedBox(height: 20),
                    _earnHint(t),
                  ] else ...[
                    _freeCoinsSection(t),
                    const SizedBox(height: 20),
                    Text('코인은 계정 연동 시 클라우드에 안전하게 보관돼요.',
                        textAlign: TextAlign.center, style: AppText.cap(t)),
                  ],
                ],
              ),
            ),
          ),
          ToastOverlay(
              controller: _toast,
              padding: const EdgeInsets.only(bottom: 30),
              fontSize: 14),
        ],
      ),
    );
  }

  Widget _section(AppTheme t, String label, List<Widget> children) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: AppText.label(t)),
          const SizedBox(height: 8),
          ...children,
        ],
      );

  // MARK: 무료 코인 — 광고 보상

  Widget _freeCoinsSection(AppTheme t) {
    final remaining = _s.remainingRewardedAds;
    final soldOut = remaining <= 0;
    return _section(t, '무료 코인', [
      AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('광고 보고 코인 받기', style: AppText.t1(t)),
                    const SizedBox(height: 3),
                    Text(
                        soldOut
                            ? '오늘은 모두 받았어요 · 내일 다시!'
                            : '30초 광고 시청 시 +${LocalStore.adRewardCoins} 코인',
                        style: TextStyle(color: t.text2, fontSize: 13)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('$remaining / ${LocalStore.dailyAdLimit}',
                      style: TextStyle(
                          color: t.text,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          fontFeatures: AppText.tabular)),
                  const SizedBox(height: 2),
                  Text('오늘 남음', style: TextStyle(color: t.text3, fontSize: 11)),
                ],
              ),
            ]),
            const SizedBox(height: 14),
            AppButton(soldOut ? '내일 다시 받을 수 있어요' : '광고 보기',
                onTap: soldOut ? null : _watchRewardedAd),
          ],
        ),
      ),
      const SizedBox(height: 8),
      Text('하루 ${LocalStore.dailyAdLimit}번까지 광고를 보고 코인을 받을 수 있어요.',
          style: AppText.cap(t)),
    ]);
  }

  /// 광고 보고 코인 받기 — 실제 AdMob 보상형 광고. 미준비(로딩 중·노필·개발)면 시뮬레이션 광고로 폴백.
  /// 보상은 두 경로 모두 `claimRewardedAd`로 지급해 하루 한도를 지킨다(Swift와 동일).
  void _watchRewardedAd() {
    Haptics.tap();
    void reward() {
      final r = _s.claimRewardedAd();
      if (r != null) _toast.show('+$r 코인 받았어요');
    }

    if (RewardedAdManager.shared.present(reward)) return;
    Navigator.of(context).push(PageRouteBuilder<void>(
      opaque: false,
      fullscreenDialog: true,
      pageBuilder: (ctx, _, _) => _RewardedAdView(onReward: () {
        Navigator.of(ctx).pop();
        reward();
      }),
    ));
  }

  // MARK: 결과 카드 — 슬롯 3칸 + 제목/설명 + 뽑기 버튼 2개

  Widget _resultCard(AppTheme t) {
    final List<GachaItem?> slots;
    final List<bool> landed;
    if (_tripleActive) {
      slots = _reelItems;
      landed = _reelLanded;
    } else {
      slots = [null, _lastDrawn, null];
      landed = [false, _lastDrawn != null, false];
    }
    final String headline;
    final String blurb;
    if (_tripleActive) {
      headline = _tripleHeadline;
      blurb = _tripleBlurb;
    } else {
      headline = _lastDrawn?.itemName ?? '무엇이 나올까?';
      blurb = _lastDrawn?.blurb ?? '코인을 써서 아이템을 뽑아보세요';
    }
    return AnimatedBuilder(
      animation: _nope,
      builder: (_, child) => Transform.translate(
          offset: Offset(
              (_nope.value < 0.5 ? _nope.value : 1 - _nope.value) * 2 * 8, 0),
          child: child),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        decoration: BoxDecoration(
          color: t.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: _jackpotGlow ? t.accent : Colors.transparent, width: 1.5),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < 3; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  _slot(t, slots[i], landed[i]),
                ],
              ],
            ),
            const SizedBox(height: 18),
            Text(headline,
                style: TextStyle(
                    color: t.text, fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(blurb,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: _jackpotGlow ? t.accent : t.text2, fontSize: 13)),
            const SizedBox(height: 20),
            Opacity(
              opacity: _spinning ? 0.6 : 1,
              child: Row(children: [
                Expanded(
                    child: _drawButton(t,
                        title: '뽑기',
                        sub: '${LocalStore.drawCost} 코인',
                        enabled: _s.coins >= LocalStore.drawCost,
                        primary: false,
                        onTap: _performDraw)),
                const SizedBox(width: 8),
                Expanded(
                    child: _drawButton(t,
                        title: '×3 뽑기',
                        sub: '${LocalStore.tripleDrawCost} 코인 · 잭팟 찬스',
                        enabled: _s.coins >= LocalStore.tripleDrawCost,
                        primary: true,
                        onTap: _performTripleDraw)),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _slot(AppTheme t, GachaItem? item, bool landed) {
    return AnimatedScale(
      scale: landed ? 1.0 : 0.94,
      duration: const Duration(milliseconds: 250),
      curve: Curves.elasticOut,
      child: Container(
        width: 72,
        height: 72,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: landed ? t.accentSoft : t.card2,
          borderRadius: BorderRadius.circular(10),
        ),
        child: item == null
            ? Text('?',
                style: TextStyle(
                    color: t.text3, fontSize: 26, fontWeight: FontWeight.w700))
            : AppIcon(item.icon, size: 30, color: landed ? t.accent : t.text2),
      ),
    );
  }

  String get _tripleHeadline {
    if (_spinning) return '두근두근…';
    final r = _tripleResult;
    if (r == null) return '×3 뽑기';
    return r.jackpot ? '잭팟!' : '획득 완료';
  }

  String get _tripleBlurb {
    if (_spinning) return '슬롯 3개가 모두 같으면 잭팟!';
    final r = _tripleResult;
    if (r == null) return '';
    if (r.jackpot) return '모든 아이템을 3개씩 받았어요';
    return '${r.reels.map((e) => e.itemName).join(' · ')} 획득';
  }

  Widget _drawButton(AppTheme t,
      {required String title,
      required String sub,
      required bool enabled,
      required bool primary,
      required VoidCallback onTap}) {
    final on = enabled && !_spinning;
    final fg = primary ? AppTheme.onAccent : t.text;
    return PlainButton(
      onTap: on ? onTap : _coinShortFeedback,
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: Container(
          height: 56,
          decoration: BoxDecoration(
              color: primary ? t.accentBg : t.card2,
              borderRadius: BorderRadius.circular(10)),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(title,
                  style: TextStyle(
                      color: fg, fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(sub,
                  style: TextStyle(
                      color: primary ? fg.withValues(alpha: .85) : t.text2,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      fontFeatures: AppText.tabular)),
            ],
          ),
        ),
      ),
    );
  }

  // MARK: 획득 확률 (루트박스 확률 공개)

  static String _formatPercent(double p) =>
      p == p.roundToDouble() ? '${p.toInt()}%' : '${p.toStringAsFixed(1)}%';

  Widget _oddsSection(AppTheme t) {
    return _section(t, '획득 확률', [
      AppList(children: [
        for (final item in GachaItem.values)
          AppRow(
            minHeight: 46,
            leading: AppIcon(item.icon, size: 18, color: t.text2),
            title: item.itemName,
            titleStyle: TextStyle(color: t.text, fontSize: 14),
            trailing: Text(_formatPercent(item.drawPercent),
                style: TextStyle(
                    color: t.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppText.tabular)),
          ),
      ]),
      const SizedBox(height: 8),
      Text(
          '아이템은 위 확률에 따라 무작위로 지급돼요. ×3 뽑기는 위 확률로 3번 뽑고, 슬롯 3개가 모두 같으면 잭팟으로 모든 아이템을 3개씩 드려요.',
          style: AppText.cap(t)),
    ]);
  }

  // MARK: 보유 아이템

  int _owned(GachaItem item) => switch (item) {
        GachaItem.flag => _s.ownedFlags,
        GachaItem.megaphone => _s.ownedMegaphones,
        GachaItem.radar => _s.ownedRadars,
      };

  Widget _inventory(AppTheme t) {
    return _section(t, '보유 아이템', [
      AppList(children: [
        for (final item in GachaItem.values)
          AppRow(
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                  color: t.card2, borderRadius: BorderRadius.circular(10)),
              alignment: Alignment.center,
              child: AppIcon(item.icon, size: 22, color: t.text),
            ),
            title: item.itemName,
            subtitle: item.blurb,
            trailing: Text('×${_owned(item)}',
                style: TextStyle(
                    color: t.text,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppText.tabular)),
          ),
      ]),
    ]);
  }

  Widget _earnHint(AppTheme t) {
    return Column(
      children: [
        if (_s.coins < LocalStore.drawCost) ...[
          Text('코인이 부족해요 · 충전 탭에서 채울 수 있어요',
              style: TextStyle(
                  color: t.accent, fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
        ],
        Text(
            '코인은 솔로 클리어(초급 1·중급 5·고급 10·최고급 20)와\n황금지뢰 발견(+${LocalStore.goldenMineReward})으로도 모을 수 있어요',
            textAlign: TextAlign.center,
            style: AppText.cap(t)),
      ],
    );
  }

  // MARK: 동작

  void _performDraw() {
    if (_spinning) return;
    final item = _shop.draw();
    if (item == null) {
      _coinShortFeedback();
      return;
    }
    Haptics.success();
    setState(() {
      _tripleActive = false;
      _lastDrawn = item;
    });
    _toast.show('${item.itemName} 획득');
  }

  void _performTripleDraw() {
    if (_spinning) return;
    final result = _shop.drawTriple();
    if (result == null) {
      _coinShortFeedback();
      return;
    }
    Haptics.tap();
    const all = GachaItem.values;
    setState(() {
      _tripleActive = true;
      _tripleResult = result;
      _jackpotGlow = false;
      _reelLanded = [false, false, false];
      _reelItems = [for (var i = 0; i < 3; i++) all[i % all.length]];
      _spinning = true;
    });
    // 슬롯 3릴을 빠르게 굴리다 0.9 / 1.4 / 1.9초에 왼쪽부터 순차로 멈춘다.
    const landAt = [0.9, 1.4, 1.9];
    final startedAt = DateTime.now();
    _spinTimer?.cancel();
    _spinTimer = Timer.periodic(const Duration(milliseconds: 80), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final elapsed =
          DateTime.now().difference(startedAt).inMilliseconds / 1000;
      setState(() {
        for (var i = 0; i < 3; i++) {
          if (_reelLanded[i]) continue;
          if (elapsed >= landAt[i]) {
            _reelLanded[i] = true;
            _reelItems[i] = result.reels[i];
            Haptics.tap();
          } else {
            final idx = all.indexOf(_reelItems[i]);
            _reelItems[i] = all[(idx + 1) % all.length];
          }
        }
      });
      if (!_reelLanded.contains(false)) {
        timer.cancel();
        _finishTriple(result);
      }
    });
  }

  void _finishTriple(TripleDrawResult result) {
    Haptics.success();
    setState(() {
      _spinning = false;
      if (result.jackpot) _jackpotGlow = true;
    });
    _toast.show(result.jackpot
        ? '잭팟! 모든 아이템 3개씩 획득'
        : '${result.reels.map((e) => e.itemName).join(' · ')} 획득');
  }

  void _coinShortFeedback() {
    Haptics.tap();
    _nope.forward(from: 0);
  }
}

/// 보상형 광고(시뮬레이션) — 짧은 카운트다운 후 자동으로 보상 지급. Swift RewardedAdView 이식.
class _RewardedAdView extends StatefulWidget {
  const _RewardedAdView({required this.onReward});
  final VoidCallback onReward;

  @override
  State<_RewardedAdView> createState() => _RewardedAdViewState();
}

class _RewardedAdViewState extends State<_RewardedAdView> {
  static const _duration = 4;
  int _secondsLeft = _duration;
  bool _finished = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _secondsLeft -= 1);
      if (_secondsLeft <= 0) {
        t.cancel();
        setState(() => _finished = true);
        widget.onReward(); // 끝까지 봤으니 곧바로 보상 지급 + 닫기
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false, // 끝나기 전엔 닫기 불가 → 보상 보장
      child: Material(
        color: Colors.black.withValues(alpha: 0.94),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Row(children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                        color: Colors.yellow,
                        borderRadius: BorderRadius.circular(5)),
                    child: const Text('AD',
                        style: TextStyle(
                            color: Colors.black,
                            fontSize: 12,
                            fontWeight: FontWeight.w900)),
                  ),
                  const Spacer(),
                  if (!_finished)
                    Text('$_secondsLeft초',
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.7),
                            fontSize: 13,
                            fontWeight: FontWeight.w600)),
                ]),
                const Spacer(),
                const MineGlyph(size: 72, color: Colors.white),
                const SizedBox(height: 14),
                const Text('지뢰 마스터',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w900)),
                const SizedBox(height: 14),
                Text('광고 미리보기',
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.55),
                        fontSize: 13,
                        fontWeight: FontWeight.w500)),
                const Spacer(),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (_duration - _secondsLeft) / _duration,
                    color: AppTheme.accentBlue,
                    backgroundColor: Colors.white.withValues(alpha: 0.15),
                  ),
                ),
                const SizedBox(height: 12),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (_finished) ...[
                    const AppIcon(Ic.check, size: 14, color: AppTheme.meColor),
                    const SizedBox(width: 6),
                  ],
                  Text(
                      _finished
                          ? '+${LocalStore.adRewardCoins} 코인을 지급했어요!'
                          : '광고를 끝까지 보면 코인을 받아요',
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                          fontSize: 12,
                          fontWeight: FontWeight.w500)),
                ]),
                const SizedBox(height: 12),
                Text('실제 광고는 출시 버전에서 표시됩니다',
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.4),
                        fontSize: 10,
                        fontWeight: FontWeight.w500)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

extension GachaItemIcon on GachaItem {
  Ic get icon => switch (this) {
        GachaItem.flag => Ic.autoFlag,
        GachaItem.megaphone => Ic.megaphone,
        GachaItem.radar => Ic.radar,
      };
}
