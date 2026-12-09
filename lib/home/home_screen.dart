import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';

import '../core/board.dart';
import '../core/haptics.dart';
import '../core/icons.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../game/game_screen.dart';
import '../guide/guide_screen.dart';
import '../guide/practice.dart';
import '../mail/mail.dart';
import '../mail/mail_screen.dart';
import '../modes/coop_screen.dart';
import '../modes/treasure_screen.dart';
import '../multiplayer/match_widgets.dart' show InviteLink;
import '../multiplayer/multiplayer.dart';
import '../multiplayer/versus_menu_screen.dart';
import '../multiplayer/versus_screen.dart';
import '../notice/notice.dart';
import '../notice/notice_popup.dart';
import '../notice/notice_screen.dart';
import '../profile/profile_screen.dart';
import '../progression/achievements_screen.dart';
import '../progression/daily.dart';
import '../ranking/ranking_screen.dart';
import '../settings/settings_screen.dart';
import '../shop/shop_screen.dart';

/// 시작 페이지 — Swift StartView 이식. 솔로 / 멀티 두 갈래 + 아이콘 행(가이드·랭킹·업적·내 정보·설정).
/// 상단 바: 왼쪽 공지 종 + 선물함, 오른쪽 코인 칩 + 상점.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final LocalStore _s = LocalStore.shared;
  List<Notice> _notices = [];
  List<MailGift> _gifts = [];

  static const _contentMaxWidth = 460.0;

  StreamSubscription<Uri>? _linkSub;

  @override
  void initState() {
    super.initState();
    _loadNotices();
    _reloadMail();
    _listenDeepLinks();
  }

  @override
  void dispose() {
    _linkSub?.cancel();
    super.dispose();
  }

  /// 방 초대 딥링크(mineapp://join?g=…&c=…) — 콜드/웜 런치 모두 해당 방으로 바로 들어간다.
  /// (Swift DeepLinkRouter: 다른 화면에 있었다면 그 화면을 닫고 새 방으로 전환)
  void _listenDeepLinks() {
    try {
      final links = AppLinks();
      _linkSub = links.uriLinkStream.listen(_openInvite, onError: (_) {});
    } catch (_) {/* 플랫폼 미지원(테스트 등) */}
  }

  void _openInvite(Uri uri) {
    if (uri.scheme.toLowerCase() != InviteLink.scheme || !mounted) return;
    final parsed = InviteLink.parse(uri);
    if (parsed == null) return;
    final (game, code) = parsed;
    final mode = RaceMode.join(code);
    final Widget screen = switch (game) {
      'treasure' => TreasureScreen(mode: mode),
      'touch' => CoopScreen(mode: mode),
      _ => VersusScreen(mode: mode),
    };
    final nav = Navigator.of(context);
    nav.popUntil((r) => r.isFirst);
    nav.push(fadeRoute((_) => screen));
  }

  /// 시작 시 한 번 공지를 불러와 오늘 아직 안 막은 첫 팝업 공지를 띄운다.
  Future<void> _loadNotices() async {
    try {
      final list = await NoticeService().fetchActive();
      if (!mounted) return;
      setState(() => _notices = list);
      for (final n in list) {
        if (n.showPopup && !_s.isNoticeDismissedToday(n.id)) {
          await showNoticePopup(context, n);
          break;
        }
      }
    } catch (_) {/* 조용히 무시 — 종 점만 안 뜸 */}
  }

  /// 홈 진입 시 선물함을 불러와 안 받은 선물 뱃지를 띄운다.
  Future<void> _reloadMail() async {
    try {
      final list = await MailService().fetchActive();
      if (mounted) setState(() => _gifts = list);
    } catch (_) {}
  }

  bool get _hasUnreadNotice {
    final last = _s.noticeLastSeen;
    return _notices.any((n) => n.date.isAfter(last));
  }

  bool get _hasUnclaimedMail => _gifts.any((g) => !_s.isMailClaimed(g.id));

  Future<void> _openShop(int tab) =>
      presentSheet(context, (_) => ShopScreen(initialTab: tab));

  Future<void> _sheet(Widget screen) async {
    Haptics.tap();
    await presentSheet(context, (_) => screen);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Scaffold(
      backgroundColor: t.bg,
      body: ListenableBuilder(
        listenable: _s,
        builder: (context, _) => SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _contentMaxWidth),
              child: Column(
                children: [
                  _topBar(t),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, c) => SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: c.maxHeight),
                          child: IntrinsicHeight(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(20, 48, 20, 24),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const ScreenHeading('지뢰 찾기',
                                      subtitle: '플레이 모드를 선택하세요'),
                                  const SizedBox(height: 32),
                                  _modeCard(t,
                                      title: '솔로 플레이',
                                      subtitle: '초급 · 중급 · 고급 난이도 도전',
                                      onTap: _pickSolo),
                                  const SizedBox(height: 10),
                                  _modeCard(t,
                                      title: '멀티 플레이',
                                      subtitle: '지뢰찾기 · 보물찾기 온라인 대전',
                                      onTap: () => presentFullScreen(context,
                                          (_) => const VersusMenuScreen())),
                                  const SizedBox(height: 10),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: PlainButton(
                                      onTap: () => openPractice(
                                          context, OnboardKind.solo),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 4, vertical: 10),
                                        child: Text('처음이라면 연습 보드부터',
                                            style: TextStyle(
                                                color: t.accent,
                                                fontSize: 14,
                                                fontWeight: FontWeight.w500)),
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  const SizedBox(height: 24),
                                  _menu(t),
                                ],
                              ),
                            ),
                          ),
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

  // MARK: 상단 바 — 알림·선물함 / 코인 칩·상점

  Widget _topBar(AppTheme t) {
    return AppNavBar(
      leading: [
        IconCircle(Ic.bell,
            semanticLabel: '알림',
            dot: _hasUnreadNotice,
            onTap: () => _sheet(const NoticeScreen())),
        IconCircle(Ic.gift,
            semanticLabel: '선물함',
            dot: _hasUnclaimedMail,
            onTap: () => _sheet(const MailScreen())),
      ],
      trailing: [
        Semantics(
          label: '코인 ${formatNumber(_s.coins)} · 충전',
          child: TopButton(
            onTap: () {
              Haptics.tap();
              _openShop(1);
            },
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              AppIcon(Ic.coin, size: 18, color: t.text2),
              const SizedBox(width: 6),
              Text(formatNumber(_s.coins),
                  style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontFeatures: AppText.tabular)),
            ]),
          ),
        ),
        IconCircle(Ic.shop, semanticLabel: '상점', onTap: () {
          Haptics.tap();
          _openShop(0);
        }),
      ],
    );
  }

  // MARK: 솔로 / 멀티 카드

  Widget _modeCard(AppTheme t,
      {required String title,
      required String subtitle,
      required VoidCallback onTap}) {
    return AppCard(
      onTap: () {
        Haptics.tap();
        onTap();
      },
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        color: t.text,
                        fontSize: 19,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text(subtitle, style: AppText.t2(t)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text('시작',
              style: TextStyle(
                  color: t.accent, fontSize: 14, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  // MARK: 메뉴 — 가이드 / 랭킹 / 업적 / 내 정보 / 설정

  Widget _menu(AppTheme t) {
    return AppList(children: [
      AppRow(
          icon: Ic.guide,
          title: '가이드',
          chevron: true,
          onTap: () => _sheet(const GuideScreen())),
      AppRow(
          icon: Ic.trophy,
          title: '랭킹',
          chevron: true,
          onTap: () => _sheet(const RankingScreen())),
      AppRow(
          icon: Ic.medal,
          title: '업적',
          chevron: true,
          trailing:
              Daily.claimableCount > 0 ? const AppTag('새 업적', accent: true) : null,
          onTap: () => _sheet(const AchievementsScreen())),
      AppRow(
          icon: Ic.person,
          title: '내 정보',
          chevron: true,
          onTap: () => _sheet(const ProfileScreen())),
      AppRow(
          icon: Ic.sliders,
          title: '설정',
          chevron: true,
          onTap: () => _sheet(const SettingsScreen())),
    ]);
  }

  // MARK: 솔로 난이도 선택 시트

  void _pickSolo() {
    presentMediumSheet<void>(
      context,
      (ctx) {
        final t = AppTheme.of(ctx);
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('솔로 플레이',
                        style: TextStyle(
                            color: t.text,
                            fontSize: 20,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text('난이도를 선택하세요', style: AppText.t2(t)),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: AppList(children: [
                  for (final d in Difficulty.values)
                    AppRow(
                      title: d.label,
                      minHeight: 58,
                      trailing: Text(
                          '${d.rows}×${d.cols} · 지뢰 ${d.mineCount}',
                          style: TextStyle(
                              fontSize: 14,
                              color: t.text2,
                              fontFeatures: AppText.tabular)),
                      onTap: () {
                        Haptics.tap();
                        Navigator.pop(ctx);
                        pushGame(context, () => GameScreen(initialDifficulty: d),
                            landscape: d.prefersLandscape);
                      },
                    ),
                ]),
              ),
              const SizedBox(height: 10),
              AppButton('취소',
                  kind: BtnKind.plain, onTap: () => Navigator.pop(ctx)),
            ],
          ),
        );
      },
    );
  }
}
