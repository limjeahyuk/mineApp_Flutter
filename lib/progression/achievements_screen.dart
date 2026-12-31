import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' hide Title;

import '../core/haptics.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../game/game_header.dart';
import '../shop/rewarded_ads.dart';
import '../shop/shop_screen.dart';
import 'daily.dart';
import 'title.dart';

/// 업적 탭 — 도전과제 진행/달성과 칭호(착용·코인 구매)를 한 화면에서 본다. Swift AchievementsView 이식.
/// 위: 매일 갱신되는 일일 도전과제(코인), 아래: 장기 업적(칭호 해금).
class AchievementsScreen extends StatefulWidget {
  const AchievementsScreen({super.key});

  @override
  State<AchievementsScreen> createState() => _AchievementsScreenState();
}

enum _Tab { challenges, titles }

class _AchievementsScreenState extends State<AchievementsScreen> {
  final LocalStore _s = LocalStore.shared;
  final _toast = ToastController();
  _Tab _tab = _Tab.challenges;

  /// 칭호를 산 직후 잠깐 — 구매 버튼을 두 번 눌러도 바로 떼거나 다른 것을 사지 않게 한다.
  Timer? _justBought;

  /// 일일 도전과제(코인 보상) 강조색 — 황금지뢰 금색.
  static const _goldAccent = Color.fromRGBO(245, 194, 61, 1);

  @override
  void initState() {
    super.initState();
    // 진입 시 최신 평가(누락분 해금). 배너는 띄우지 않는다(시트 위라 안 보이므로).
    _s.refreshAchievements(announce: false);
  }

  @override
  void dispose() {
    _justBought?.cancel();
    _toast.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return PageScaffold(
      title: '업적',
      banner: true,
      trailing: CoinChip(
          onTap: () => presentFullScreen(
              context, (_) => const ShopScreen(initialTab: 1))),
      child: Stack(
        children: [
          ListenableBuilder(
            listenable: _s,
            builder: (_, _) => Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
              child: Column(
                children: [
                  SegmentedPicker<_Tab>(
                    value: _tab,
                    items: const {
                      _Tab.challenges: '도전과제',
                      _Tab.titles: '칭호'
                    },
                    onChanged: (v) => setState(() => _tab = v),
                  ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: SingleChildScrollView(
                      key: ValueKey(_tab), // 탭마다 맨 위에서 시작
                      physics: _KeepPlace(() => _justBought != null),
                      // 끝까지 내리면 마지막 글이 토스트 바로 위에서 끝난다.
                      padding: EdgeInsets.only(
                          bottom: BannerAdSlot.enabled ? 66 : 122),
                      child: _tab == _Tab.challenges
                          ? _challengesSection(t)
                          : _titlesSection(t),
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
                    16, 0, 16, BannerFrame.toastBottom(context, 74))),
          ),
        ],
      ),
    );
  }

  // MARK: - 도전과제 탭

  Widget _challengesSection(AppTheme t) => Column(
        children: [
          _dailySection(t),
          const SizedBox(height: 20),
          _achievementsList(t),
        ],
      );

  Widget _sectionHeader(AppTheme t, String title) => Align(
        alignment: Alignment.centerLeft,
        child: Text(title,
            style: TextStyle(
                color: t.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w600)),
      );

  Widget _dailySection(AppTheme t) {
    final today = DailyChallenge.forDay(LocalStore.todayKey());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(t, '오늘의 도전과제'),
        for (final c in today) ...[
          const SizedBox(height: 10),
          _dailyRow(t, c),
        ],
        const SizedBox(height: 10),
        Text('매일 자정에 새로 갱신돼요. 달성하면 코인을 받을 수 있어요.',
            style: TextStyle(color: t.textTertiary, fontSize: 11)),
      ],
    );
  }

  Widget _iconCircle(Color color, bool on, IconData icon, Color fg,
      {double size = 44, double iconSize = 18}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
          color: (on ? color : Colors.grey).withValues(alpha: 0.16),
          shape: BoxShape.circle),
      child: SfIcon(icon, iconSize, fg),
    );
  }

  Widget _rowCard(AppTheme t, Widget child,
      {Color? fill, Color? stroke}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: SmoothBox(
        color: fill ?? t.fill,
        borderRadius: BorderRadius.circular(14),
        border: stroke == null ? null : Border.all(color: stroke, width: 1.2),
      ),
      child: child,
    );
  }

  Widget _dailyRow(AppTheme t, DailyChallenge c) {
    final s = Daily.state(c.kind);
    return _rowCard(
      t,
      Row(
        children: [
          _iconCircle(_goldAccent, s.done, c.icon,
              s.done ? t.readable(_goldAccent) : t.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: t.text,
                        fontSize: 15,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 5),
                if (s.claimed)
                  Row(children: [
                    SfIcon(CupertinoIcons.checkmark_seal_fill, 12, t.textTertiary),
                    const SizedBox(width: 4),
                    Text('보상을 받았어요',
                        style: TextStyle(
                            color: t.textTertiary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600)),
                  ])
                else ...[
                  CapsuleProgress(
                      fraction: s.target > 0 ? s.current / s.target : 0,
                      color: _goldAccent,
                      track: t.fillElevated),
                  const SizedBox(height: 5),
                  Text('${s.current} / ${s.target}',
                      style: TextStyle(
                          color: t.textTertiary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 32),
          _dailyTrailing(t, c, s.done, s.claimed),
        ],
      ),
    );
  }

  Widget _dailyTrailing(AppTheme t, DailyChallenge c, bool done, bool claimed) {
    if (claimed) {
      return SfIcon(CupertinoIcons.checkmark_circle_fill, 22, _goldAccent.withValues(alpha: 0.55));
    }
    if (done) {
      return PlainButton(
        onTap: () => _claimDaily(c),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: SmoothBox(
              color: _goldAccent, borderRadius: BorderRadius.circular(100)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const CoinIcon(size: 13),
            const SizedBox(width: 3),
            Text('받기 +${c.reward}',
                style: const TextStyle(
                    color: Color.fromRGBO(64, 41, 0, 1),
                    fontSize: 13,
                    fontWeight: FontWeight.bold)),
          ]),
        ),
      );
    }
    return Row(mainAxisSize: MainAxisSize.min, children: [
      const CoinIcon(size: 12),
      const SizedBox(width: 3),
      Text('+${c.reward}',
          style: TextStyle(
              color: t.textTertiary,
              fontSize: 12,
              fontWeight: FontWeight.bold)),
    ]);
  }

  Widget _achievementsList(AppTheme t) {
    final all = Title.achievements;
    final done = all.where((x) => _s.isTitleOwned(x.id)).length;
    return Column(
      children: [
        _sectionHeader(t, '업적 · 달성 $done / 전체 ${all.length}'),
        for (final x in all) ...[
          const SizedBox(height: 10),
          _achievementRow(t, x),
        ],
      ],
    );
  }

  Widget _rarityTag(AppTheme t, TitleRarity r) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: SmoothBox(
            color: r.color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(100)),
        child: Text(r.label,
            style: TextStyle(
                color: t.readable(r.color), fontSize: 9, fontWeight: FontWeight.bold)),
      );

  Widget _achievementRow(AppTheme t, Title x) {
    final done = _s.isTitleOwned(x.id);
    final masked = x.hidden && !done;
    final accent = done ? t.readable(x.rarity.color) : t.textSecondary;
    final goal = x.source.goal;
    return _rowCard(
      t,
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _iconCircle(
              x.rarity.color,
              done,
              masked
                  ? CupertinoIcons.question
                  : (done ? CupertinoIcons.checkmark : CupertinoIcons.rosette),
              accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                    child: Row(children: [
                      Flexible(
                        child: Text(masked ? '???' : x.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: t.text,
                                fontSize: 15,
                                fontWeight: FontWeight.bold)),
                      ),
                      if (!masked) ...[
                        const SizedBox(width: 6),
                        _rarityTag(t, x.rarity)
                      ],
                    ]),
                  ),
                  if (done)
                    Row(children: [
                      SfIcon(CupertinoIcons.checkmark_seal_fill, 11, accent),
                      const SizedBox(width: 3),
                      Text('획득',
                          style: TextStyle(
                              color: accent,
                              fontSize: 11,
                              fontWeight: FontWeight.bold)),
                    ]),
                ]),
                const SizedBox(height: 4),
                SfText(masked ? '히든 업적 · 숨겨진 조건을 달성하면 공개돼요' : x.hint,
                    maxLines: 2,
                    style: TextStyle(color: t.textSecondary, fontSize: 12)),
                if (!done && !masked && goal != null) ...[
                  const SizedBox(height: 4),
                  Builder(builder: (_) {
                    final p = goalProgress(goal);
                    return CapsuleProgress(
                        fraction: p.target > 0 ? p.current / p.target : 0,
                        color: x.rarity.color,
                        track: t.fillElevated);
                  }),
                  const SizedBox(height: 4),
                  Text(goalDisplay(goal),
                      style: TextStyle(
                          color: t.textTertiary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // MARK: - 칭호 탭

  Widget _titlesSection(AppTheme t) => Column(
        children: [
          _sectionHeader(t, '내 칭호'),
          const SizedBox(height: 12),
          _previewCard(t),
          for (final x in Title.all) ...[
            const SizedBox(height: 12),
            _titleRow(t, x),
          ],
          const SizedBox(height: 12),
          SfText('도전과제를 깨거나 코인으로 칭호를 얻고, 탭하면 착용돼요. 착용한 칭호는 대전·랭킹에서 이름 밑에 보여요.',
              style: TextStyle(color: t.textTertiary, fontSize: 11)),
        ],
      );

  Widget _previewCard(AppTheme t) {
    final name = _s.equippedTitleName;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(top: 16),
      decoration: SmoothBox(
          color: t.fill, borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          Text(_s.nickname,
              style: TextStyle(
                  color: t.text, fontSize: 18, fontWeight: FontWeight.bold)),
          if (name.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 16),
              child: Text('칭호 미착용',
                  style: TextStyle(color: t.textTertiary, fontSize: 12)),
            )
          else
            Stack(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
                child: TitleBadge(name: name, size: 11, removable: true),
              ),
              // ×가 작아서 누르는 자리만 44×44로 얹는다.
              Positioned(
                right: 0,
                top: 0,
                width: 44,
                height: 44,
                child: Semantics(
                  button: true,
                  label: '칭호 떼기',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      _s.equip(null);
                      Haptics.tap();
                    },
                  ),
                ),
              ),
            ]),
        ],
      ),
    );
  }

  String _sourceText(Title x) {
    switch (x.source.kind) {
      case TitleSourceKind.starter:
        return '기본 제공';
      case TitleSourceKind.achievement:
        return x.hint;
      case TitleSourceKind.purchase:
        return x.hint;
    }
  }

  Widget _titleRow(AppTheme t, Title x) {
    final owned = _s.isTitleOwned(x.id);
    final equipped = owned && _s.equippedTitleId == x.id;
    final masked = x.hidden && !owned;
    final row = _rowCard(
      t,
      fill: equipped ? x.rarity.color.withValues(alpha: 0.14) : null,
      stroke: equipped ? x.rarity.color.withValues(alpha: 0.6) : null,
      Row(
        children: [
          _iconCircle(
              x.rarity.color,
              owned,
              masked
                  ? CupertinoIcons.question
                  : (owned ? CupertinoIcons.rosette : CupertinoIcons.lock_fill),
              owned ? t.readable(x.rarity.color) : t.textSecondary,
              size: 40,
              iconSize: 16),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Flexible(
                    child: Text(masked ? '???' : x.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: t.text,
                            fontSize: 15,
                            fontWeight: FontWeight.bold)),
                  ),
                  if (!masked) ...[
                    const SizedBox(width: 6),
                    _rarityTag(t, x.rarity)
                  ],
                ]),
                const SizedBox(height: 3),
                SfText(masked ? '히든 칭호' : _sourceText(x),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: t.textTertiary, fontSize: 11)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _trailing(t, x, owned, equipped),
        ],
      ),
    );
    // 코인 칭호는 사기 전까지 가격 버튼만 눌린다(확인 창이 없어서).
    if (!owned && x.purchaseCost != null) return row;
    return PlainButton(onTap: () => _tapTitle(x), child: row);
  }

  Widget _trailing(AppTheme t, Title x, bool owned, bool equipped) {
    if (equipped) {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        SfIcon(CupertinoIcons.checkmark_circle_fill, 12, t.text),
        const SizedBox(width: 3),
        Text('착용 중',
            style: TextStyle(
                color: t.text, fontSize: 12, fontWeight: FontWeight.bold)),
      ]);
    }
    if (owned) {
      return Text('착용',
          style: TextStyle(
              color: t.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600));
    }
    final cost = x.purchaseCost;
    if (cost != null) {
      final affordable = _s.coins >= cost;
      final price = formatNumber(cost);
      return Semantics(
        button: true,
        label: '${x.name} 칭호 사기, $price코인',
        excludeSemantics: true,
        onTap: () => _buy(x),
        child: PlainButton(
          onTap: () => _buy(x),
          child: Pill(
              color: affordable ? AppTheme.gold : t.fillElevated,
              minWidth: 82,
              pad: 8, // 1,000과 5,000의 폭이 같도록
              child: CoinLabel(price, affordable ? goldInk : t.textSecondary)),
        ),
      );
    }
    return const SizedBox.shrink(); // 왼쪽 자물쇠로 충분하다
  }

  // MARK: - 동작

  void _tapTitle(Title x) {
    if (_justBought != null) return;
    final owned = _s.isTitleOwned(x.id);
    if (owned && _s.equippedTitleId == x.id) {
      _s.equip(null); // 한 번 더 누르면 떼기
      Haptics.tap();
    } else if (owned) {
      _s.equip(x.id);
      Haptics.tap();
    } else {
      Haptics.warning();
      _toast.show(x.hidden
          ? '히든 칭호예요 · 숨겨진 조건을 달성하면 열려요'
          : '도전과제를 달성하면 열려요');
    }
  }

  /// 확인 창 없이 바로 사고 착용한다.
  void _buy(Title x) {
    if (_justBought != null) return;
    final cost = x.purchaseCost!;
    if (_s.coins < cost) {
      Haptics.error();
      _toast.show(coinShortMessage(cost));
      return;
    }
    _justBought = Timer(const Duration(seconds: 1), () => _justBought = null);
    if (_s.purchaseTitle(x.id)) {
      Haptics.success();
      _toast.show('‘${x.name}’ 칭호를 착용했어요!');
    }
  }

  void _claimDaily(DailyChallenge c) {
    final reward = Daily.claim(c.kind);
    if (reward == null) return;
    Haptics.success();
    _toast.show('일일 보상 +$reward 코인을 받았어요!');
  }
}

/// [keep]인 동안 위쪽 내용의 높이가 바뀌어도 보던 줄을 제자리에 둔다
/// (칭호를 사면 맨 위 카드에 칭호가 생겨 목록이 밀린다).
class _KeepPlace extends ScrollPhysics {
  const _KeepPlace(this.keep, {super.parent});
  final bool Function() keep;

  @override
  _KeepPlace applyTo(ScrollPhysics? ancestor) =>
      _KeepPlace(keep, parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) =>
      keep()
          ? newPosition.pixels +
              newPosition.maxScrollExtent -
              oldPosition.maxScrollExtent
          : super.adjustPositionForNewDimensions(
              oldPosition: oldPosition,
              newPosition: newPosition,
              isScrolling: isScrolling,
              velocity: velocity);
}

/// 새 칭호를 얻었을 때 화면 상단에 잠깐 뜨는 배너(Swift TitleUnlockBanner).
class TitleUnlockBanner extends StatelessWidget {
  const TitleUnlockBanner({super.key, required this.title});
  final Title title;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    final c = title.rarity.color;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: SmoothBox(
            color: t.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.withValues(alpha: 0.5)),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 12,
                  offset: const Offset(0, 4))
            ],
          ),
          child: Row(
            children: [
              SfIcon(CupertinoIcons.rosette, 20, c),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('새 칭호 획득!',
                        style: TextStyle(
                            color: t.textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(title.name,
                        style: TextStyle(
                            color: t.text,
                            fontSize: 15,
                            fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: SmoothBox(
                    color: c.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(100)),
                child: Text(title.rarity.label,
                    style: TextStyle(
                        color: t.readable(c), fontSize: 10, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
