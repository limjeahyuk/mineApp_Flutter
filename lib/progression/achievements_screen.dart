import 'package:flutter/material.dart' hide Title;

import '../core/haptics.dart';
import '../core/icons.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/ui.dart';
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

  @override
  void initState() {
    super.initState();
    // 진입 시 최신 평가(누락분 해금). 배너는 띄우지 않는다(시트 위라 안 보이므로).
    _s.refreshAchievements(announce: false);
  }

  @override
  void dispose() {
    _toast.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return SheetScaffold(
      title: '업적',
      child: Stack(
        children: [
          ListenableBuilder(
            listenable: _s,
            builder: (_, _) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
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
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(top: 24, bottom: 28),
                      child: _tab == _Tab.challenges
                          ? _challengesSection(t)
                          : _titlesSection(t),
                    ),
                  ),
                ],
              ),
            ),
          ),
          ToastOverlay(controller: _toast, padding: const EdgeInsets.only(bottom: 12)),
        ],
      ),
    );
  }

  // MARK: - 도전과제 탭

  Widget _challengesSection(AppTheme t) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _dailySection(t),
          const SizedBox(height: 24),
          _achievementsList(t),
        ],
      );

  Widget _sectionHeader(AppTheme t, String title, {String? trailing}) {
    return Row(
      children: [
        Expanded(child: Text(title, style: AppText.label(t))),
        if (trailing != null)
          Text(trailing,
              style: TextStyle(
                  color: t.text3, fontSize: 13, fontFeatures: AppText.tabular)),
      ],
    );
  }

  String get _coinsLabel => '보유 ${formatNumber(_s.coins)} 코인';

  Widget _progress(AppTheme t, double fraction, String label, {double? width}) {
    return Row(children: [
      Expanded(child: CapsuleProgress(fraction: fraction.clamp(0, 1))),
      const SizedBox(width: 10),
      SizedBox(
        width: width,
        child: Text(label,
            maxLines: 1,
            style: TextStyle(
                color: t.text3, fontSize: 12, fontFeatures: AppText.tabular)),
      ),
    ]);
  }

  Widget _dailySection(AppTheme t) {
    final today = DailyChallenge.forDay(LocalStore.todayKey());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeader(t, '오늘의 도전과제', trailing: _coinsLabel),
        const SizedBox(height: 8),
        AppList(children: [for (final c in today) _dailyRow(t, c)]),
        const SizedBox(height: 8),
        Text('매일 자정에 새로 갱신돼요. 달성하면 코인을 받을 수 있어요.',
            style: AppText.cap(t)),
      ],
    );
  }

  Widget _dailyRow(AppTheme t, DailyChallenge c) {
    final s = Daily.state(c.kind);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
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
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                _progress(
                    t,
                    s.claimed ? 1 : (s.target > 0 ? s.current / s.target : 0),
                    s.claimed ? '보상 받음' : '${s.current} / ${s.target}',
                    width: 64),
              ],
            ),
          ),
          const SizedBox(width: 14),
          SizedBox(
            width: 76,
            child: s.claimed
                ? Text('받음',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: t.text3, fontSize: 13))
                : s.done
                    ? AppButton('받기 +${c.reward}',
                        small: true, onTap: () => _claimDaily(c))
                    : Text('+${c.reward} 코인',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                            color: t.text2,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            fontFeatures: AppText.tabular)),
          ),
        ],
      ),
    );
  }

  Widget _achievementsList(AppTheme t) {
    final all = Title.achievements;
    final done = all.where((x) => _s.isTitleOwned(x.id)).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeader(t, '업적', trailing: '달성 $done / 전체 ${all.length}'),
        const SizedBox(height: 8),
        AppList(children: [for (final x in all) _achievementRow(t, x)]),
      ],
    );
  }

  Widget _achievementRow(AppTheme t, Title x) {
    final done = _s.isTitleOwned(x.id);
    final masked = x.hidden && !done;
    final goal = x.source.goal;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Flexible(
              child: Text(masked ? '???' : x.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: masked ? t.text3 : t.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w600)),
            ),
            if (!masked) ...[
              const SizedBox(width: 6),
              AppTag(x.rarity.label),
            ],
            const Spacer(),
            if (done) const AppTag('획득', accent: true),
          ]),
          const SizedBox(height: 4),
          Text(masked ? '히든 업적 · 숨겨진 조건을 달성하면 공개돼요' : x.hint,
              maxLines: 2,
              style: TextStyle(color: t.text2, fontSize: 13)),
          if (!done && !masked && goal != null) ...[
            const SizedBox(height: 8),
            Builder(builder: (_) {
              final p = goalProgress(goal);
              return _progress(t, p.target > 0 ? p.current / p.target : 0,
                  goalDisplay(goal));
            }),
          ],
        ],
      ),
    );
  }

  // MARK: - 칭호 탭

  Widget _titlesSection(AppTheme t) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHeader(t, '내 칭호', trailing: _coinsLabel),
          const SizedBox(height: 8),
          _previewCard(t),
          const SizedBox(height: 16),
          AppList(children: [for (final x in Title.all) _titleRow(t, x)]),
          const SizedBox(height: 8),
          Text('도전과제를 깨거나 코인으로 칭호를 얻고, 탭하면 착용돼요. 착용한 칭호는 대전·랭킹에서 이름 밑에 보여요.',
              style: AppText.cap(t)),
        ],
      );

  Widget _previewCard(AppTheme t) {
    final name = _s.equippedTitleName;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('이렇게 보여요',
                    style: TextStyle(color: t.text3, fontSize: 12)),
                const SizedBox(height: 4),
                Text(_s.nickname,
                    style: TextStyle(
                        color: t.text,
                        fontSize: 17,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                if (name.isEmpty)
                  Text('칭호 미착용',
                      style: TextStyle(color: t.text3, fontSize: 12))
                else
                  AppTag(name, accent: true),
              ],
            ),
          ),
          if (name.isNotEmpty) ...[
            const SizedBox(width: 12),
            AppButton('칭호 떼기',
                small: true,
                kind: BtnKind.secondary,
                expand: false,
                onTap: () {
                  _s.equip(null);
                  Haptics.tap();
                }),
          ],
        ],
      ),
    );
  }

  String _sourceText(Title x) {
    switch (x.source.kind) {
      case TitleSourceKind.starter:
        return '기본 제공';
      case TitleSourceKind.achievement:
        return '도전과제 보상 — ${x.hint}';
      case TitleSourceKind.purchase:
        return '코인 구매';
    }
  }

  Widget _titleRow(AppTheme t, Title x) {
    final owned = _s.isTitleOwned(x.id);
    final equipped = owned && _s.equippedTitleId == x.id;
    final masked = x.hidden && !owned;
    return PlainButton(
      onTap: () => _tapTitle(x),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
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
                              color: owned ? t.text : t.text2,
                              fontSize: 15,
                              fontWeight: FontWeight.w600)),
                    ),
                    if (!masked) ...[
                      const SizedBox(width: 6),
                      AppTag(x.rarity.label),
                    ],
                  ]),
                  const SizedBox(height: 4),
                  Text(masked ? '히든 칭호' : _sourceText(x),
                      style: TextStyle(
                          color: t.text2, fontSize: 12, height: 1.45)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            _trailing(t, x, owned, equipped),
          ],
        ),
      ),
    );
  }

  Widget _trailing(AppTheme t, Title x, bool owned, bool equipped) {
    if (equipped) return const AppTag('착용 중', accent: true);
    if (owned) {
      return SizedBox(
        width: 72,
        child: AppButton('착용',
            small: true, kind: BtnKind.secondary, onTap: () => _tapTitle(x)),
      );
    }
    final cost = x.purchaseCost;
    if (cost != null) {
      return SizedBox(
        width: 92,
        child: AppButton('${formatNumber(cost)} 코인',
            small: true, kind: BtnKind.secondary, onTap: () => _tapTitle(x)),
      );
    }
    return AppIcon(Ic.lock, size: 20, color: t.text3);
  }

  // MARK: - 동작

  Future<void> _tapTitle(Title x) async {
    final owned = _s.isTitleOwned(x.id);
    if (owned && _s.equippedTitleId == x.id) {
      _s.equip(null); // 한 번 더 누르면 떼기
      Haptics.tap();
    } else if (owned) {
      _s.equip(x.id);
      Haptics.tap();
    } else if (x.purchaseCost != null) {
      final cost = x.purchaseCost!;
      final ok = await showConfirmSheet(context,
          title: '칭호 구매',
          message:
              '‘${x.name}’ 칭호를 ${formatNumber(cost)}코인에 구매합니다.\n지금 ${formatNumber(_s.coins)}코인 보유 중이에요.',
          confirmLabel: '${formatNumber(cost)}코인에 구매');
      if (ok) _buy(x);
    } else {
      Haptics.warning();
      _toast.show(x.hidden
          ? '히든 칭호예요 · 숨겨진 조건을 달성하면 열려요'
          : '도전과제를 달성하면 열려요');
    }
  }

  void _buy(Title x) {
    final cost = x.purchaseCost;
    if (cost == null) return;
    if (_s.coins < cost) {
      Haptics.error();
      _toast.show('코인이 부족해요 · 상점에서 충전할 수 있어요');
      return;
    }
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

/// 새 칭호를 얻었을 때 화면 상단에 잠깐 뜨는 배너(Swift TitleUnlockBanner).
class TitleUnlockBanner extends StatelessWidget {
  const TitleUnlockBanner({super.key, required this.title});
  final Title title;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: t.line),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 12,
                  offset: const Offset(0, 4))
            ],
          ),
          child: Row(
            children: [
              AppIcon(Ic.medal, size: 22, color: t.accent),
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
              AppTag(title.rarity.label, accent: true),
            ],
          ),
        ),
      ),
    );
  }
}
