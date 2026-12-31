import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/haptics.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../game/game_header.dart';
import '../multiplayer/match_widgets.dart' show InviteLink;
import '../shop/shop_screen.dart';

/// 환경설정 화면 — Swift StartView.SettingsView 이식.
/// 화면 테마(시스템/라이트/다크) + 색상 테마(스킨) 갤러리 + 공용 햅틱·깃발 진동 on/off.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const _accent = AppTheme.soloAccent; // (0.25,0.55,0.95)
  bool _hapticsOn = Haptics.isEnabled;
  bool _flagHapticsOn = Haptics.isFlagEnabled;
  final _toast = ToastController();

  @override
  void dispose() {
    _toast.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    // 업적 화면의 토스트와 같은 자리.
    final toastBottom = max(0.0, 74 - MediaQuery.paddingOf(context).bottom);
    return PageScaffold(
      title: '설정',
      trailing: CoinChip(
          onTap: () => presentFullScreen(
              context, (_) => const ShopScreen(initialTab: 1))),
      child: Stack(
        fit: StackFit.expand,
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _themeSection(t),
                const SizedBox(height: 20),
                _ColorThemeGallery(_toast),
                const SizedBox(height: 20),
                _hapticsSection(t),
                const SizedBox(height: 20),
                _infoSection(t),
              ],
            ),
          ),
          ToastOverlay(
              controller: _toast,
              padding: EdgeInsets.fromLTRB(16, 0, 16, toastBottom)),
        ],
      ),
    );
  }

  Widget _label(AppTheme t, String s) => Text(s,
      style: TextStyle(
          color: t.textSecondary, fontSize: 13, fontWeight: FontWeight.w600));

  /// 화면 테마(시스템/라이트/다크) — 고르면 즉시 반영되고 이후로 고정된다.
  Widget _themeSection(AppTheme t) {
    final current = themeModeNotifier.value;
    const modes = [
      (ThemeMode.system, '시스템', CupertinoIcons.device_phone_portrait),
      (ThemeMode.light, '라이트', CupertinoIcons.sun_max_fill),
      (ThemeMode.dark, '다크', CupertinoIcons.moon_fill),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(t, '화면 테마'),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final (mode, label, icon) in modes) ...[
              if (mode != ThemeMode.system) const SizedBox(width: 8),
              Expanded(
                child: PlainButton(
                  onTap: () {
                    Haptics.tap();
                    setThemeMode(mode);
                    setState(() {});
                  },
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 66),
                    decoration: SmoothBox(
                        color: current == mode ? _accent : t.fill,
                        borderRadius: BorderRadius.circular(12)),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SfIcon(icon, 18, current == mode
                                ? Colors.white
                                : t.textSecondary),
                        const SizedBox(height: 6),
                        Text(label,
                            style: TextStyle(
                                color: current == mode
                                    ? Colors.white
                                    : t.textSecondary,
                                fontSize: 13,
                                fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _hapticsSection(AppTheme t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(t, '게임'),
        const SizedBox(height: 8),
        _toggle(t, '진동(햅틱)', '칸 열기·결과 시 진동', _hapticsOn, (v) {
          setState(() => _hapticsOn = v);
          Haptics.isEnabled = v;
        }),
        const SizedBox(height: 8),
        _toggle(t, '깃발 꽂으면 진동', '깃발을 꽂거나 뺄 때 진동', _flagHapticsOn, (v) {
          setState(() => _flagHapticsOn = v);
          Haptics.isFlagEnabled = v;
        }),
      ],
    );
  }

  /// 개인정보처리방침 링크 — App Store 심사 지침 5.1.1: 앱 안에서도 열 수 있어야 한다.
  Widget _infoSection(AppTheme t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(t, '정보'),
        const SizedBox(height: 8),
        PlainButton(
          onTap: () {
            Haptics.tap();
            launchUrl(Uri.parse('${InviteLink.webBase}/privacy'),
                mode: LaunchMode.externalApplication);
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: SmoothBox(
                color: t.fill, borderRadius: BorderRadius.circular(12)),
            child: Row(
              children: [
                Expanded(
                  child: Text('개인정보처리방침',
                      style: TextStyle(
                          color: t.text,
                          fontSize: 16,
                          fontWeight: FontWeight.w600)),
                ),
                SfIcon(CupertinoIcons.chevron_right, 14, t.textTertiary),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _toggle(AppTheme t, String title, String subtitle, bool value,
      ValueChanged<bool> onChanged) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration:
          SmoothBox(color: t.fill, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        color: t.text,
                        fontSize: 16,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: TextStyle(
                        color: t.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w500)),
              ],
            ),
          ),
          AppSwitch(value: value, color: _accent, onChanged: onChanged),
        ],
      ),
    );
  }
}

/// 색상 테마(스킨) 갤러리 — 보유 테마는 탭으로 바로 적용, 미보유는 1000코인에 구매.
class _ColorThemeGallery extends StatelessWidget {
  const _ColorThemeGallery(this._toast);
  final ToastController _toast;
  LocalStore get _s => LocalStore.shared;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([_s, colorThemeNotifier]),
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('색상 테마',
              style: TextStyle(
                  color: t.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(2),
            child: Row(children: [
              for (final theme in ColorTheme.all) ...[
                if (theme != ColorTheme.classic) const SizedBox(width: 12),
                _card(context, t, theme),
              ],
            ]),
          ),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, AppTheme t, ColorTheme theme) {
    final accent = AppTheme(t.dark, theme).cellFlag;
    final owned = _s.ownsTheme(theme.id);
    final selected = ColorTheme.active.id == theme.id;
    return PlainButton(
      onTap: () => _tap(context, theme),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 96,
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: SmoothBox(
          color: t.fill,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: selected
                  ? accent
                  : t.border.withValues(alpha: 0.4),
              width: selected ? 2 : 1),
        ),
        child: Column(
          children: [
            _preview(AppTheme(t.dark, theme), owned),
            const SizedBox(height: 8),
            Text(theme.name,
                style: TextStyle(
                    color: t.text, fontSize: 13, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            if (selected)
              Row(mainAxisSize: MainAxisSize.min, children: [
                SfIcon(CupertinoIcons.checkmark_circle_fill, 10, accent),
                const SizedBox(width: 3),
                Text('사용 중',
                    style: TextStyle(
                        color: accent,
                        fontSize: 11,
                        fontWeight: FontWeight.bold)),
              ])
            else if (owned)
              Text('적용하기',
                  style: TextStyle(
                      color: t.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600))
            else
              Row(mainAxisSize: MainAxisSize.min, children: [
                const CoinIcon(size: 11),
                const SizedBox(width: 3),
                Text(formatNumber(LocalStore.themeCost),
                    style: TextStyle(
                        color: t.text,
                        fontSize: 11,
                        fontWeight: FontWeight.bold)),
              ]),
          ],
        ),
      ),
    );
  }

  /// 테마 고유색으로 만든 미니 보드 미리보기. 미보유면 자물쇠를 덮는다.
  Widget _preview(AppTheme p, bool owned) {
    Widget sq() => Container(
          width: 16,
          height: 16,
          decoration: SmoothBox(
              color: p.cellClosed,
              borderRadius: BorderRadius.circular(4)),
        );
    return SizedBox(
      width: 72,
      height: 56,
      child: Stack(
        children: [
          Container(
            decoration: SmoothBox(
                color: p.bg,
                borderRadius: BorderRadius.circular(12)),
          ),
          Positioned(
            right: 6,
            bottom: 6,
            child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                    color: p.cellFlag, shape: BoxShape.circle)),
          ),
          Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(mainAxisSize: MainAxisSize.min,
                  children: [sq(), const SizedBox(width: 4), sq()]),
              const SizedBox(height: 4),
              Row(mainAxisSize: MainAxisSize.min,
                  children: [sq(), const SizedBox(width: 4), sq()]),
            ]),
          ),
          if (!owned) ...[
            Container(
              decoration: SmoothBox(
                  color: Colors.black.withValues(alpha: 0.30),
                  borderRadius: BorderRadius.circular(12)),
            ),
            Center(
                child: SfIcon(CupertinoIcons.lock_fill, 18, Colors.white.withValues(alpha: 0.95))),
          ],
        ],
      ),
    );
  }

  Future<void> _tap(BuildContext context, ColorTheme theme) async {
    Haptics.tap();
    if (_s.ownsTheme(theme.id)) {
      selectColorTheme(theme.id);
      return;
    }
    if (_s.coins < LocalStore.themeCost) {
      Haptics.error();
      _toast.show(coinShortMessage(LocalStore.themeCost));
      return;
    }
    final t = AppTheme.of(context);
    final price = formatNumber(LocalStore.themeCost);
    final preview = AppTheme(t.dark, theme);
    final ok = await showAskSheet<bool>(
      context,
      gap: 18,
      actions: [
        const SheetAction('취소', false),
        SheetAction('$price 구매', true,
            color: AppTheme.gold,
            ink: goldInk,
            icon: const CoinIcon(size: 16),
            spoken: '$price코인으로 구매'),
      ],
      child: Column(children: [
        // 카드의 미리보기(72×56)를 키운 것. 바탕이 시트와 비슷해 테두리를 두른다.
        Container(
          width: 90,
          height: 70,
          foregroundDecoration: SmoothBox(
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: preview.border)),
          child: FittedBox(child: _preview(preview, true)),
        ),
        const SizedBox(height: 12),
        SfText('‘${theme.name}’ 테마를 살까요?',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: t.text,
                fontSize: 20,
                height: 25 / 20,
                fontWeight: FontWeight.bold)),
        const SizedBox(height: 5),
        SfText('사고 나면 ${formatNumber(_s.coins - LocalStore.themeCost)}코인이 남아요',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: t.textSecondary, fontSize: 14, height: 20 / 14)),
      ]),
    );
    if (ok != true) return;
    if (_s.purchaseTheme(theme.id)) {
      Haptics.success();
      selectColorTheme(theme.id);
      _toast.show('‘${theme.name}’ 테마를 적용했어요!');
    }
  }
}
