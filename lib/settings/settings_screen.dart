import 'package:flutter/material.dart';

import '../core/haptics.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/ui.dart';

/// 환경설정 시트 — Swift StartView.SettingsView 이식.
/// 화면 테마(시스템/라이트/다크) + 색상 테마(스킨) 갤러리 + 공용 햅틱·깃발 진동 on/off.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _hapticsOn = Haptics.isEnabled;
  bool _flagHapticsOn = Haptics.isFlagEnabled;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return SheetScaffold(
      title: '환경설정',
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _themeSection(t),
            const SizedBox(height: 24),
            const _ColorThemeGallery(),
            const SizedBox(height: 24),
            _hapticsSection(t),
          ],
        ),
      ),
    );
  }

  /// 화면 테마(시스템/라이트/다크) — 고르면 즉시 반영되고 이후로 고정된다.
  Widget _themeSection(AppTheme t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('화면 테마', style: AppText.label(t)),
        const SizedBox(height: 8),
        SegmentedPicker<ThemeMode>(
          value: themeModeNotifier.value,
          items: const {
            ThemeMode.system: '시스템',
            ThemeMode.light: '라이트',
            ThemeMode.dark: '다크',
          },
          onChanged: (mode) {
            Haptics.tap();
            setThemeMode(mode);
            setState(() {});
          },
        ),
        const SizedBox(height: 8),
        Text('시스템은 기기 설정을 따르고, 라이트·다크는 그 모드로 고정돼요',
            style: AppText.cap(t)),
      ],
    );
  }

  Widget _hapticsSection(AppTheme t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('게임', style: AppText.label(t)),
        const SizedBox(height: 8),
        AppList(children: [
          _toggle(t, '진동(햅틱)', '칸 열기·결과 시 진동', _hapticsOn, (v) {
            setState(() => _hapticsOn = v);
            Haptics.isEnabled = v;
          }),
          _toggle(t, '깃발 꽂으면 진동', '깃발을 꽂거나 뺄 때 진동', _flagHapticsOn, (v) {
            setState(() => _flagHapticsOn = v);
            Haptics.isFlagEnabled = v;
          }),
        ]),
      ],
    );
  }

  Widget _toggle(AppTheme t, String title, String subtitle, bool value,
      ValueChanged<bool> onChanged) {
    return AppRow(
      title: title,
      titleStyle: AppText.t1(t).copyWith(fontSize: 15),
      subtitle: subtitle,
      trailing: AppSwitch(value: value, onChanged: onChanged),
    );
  }
}

/// 색상 테마(스킨) 갤러리 — 보유 테마는 탭으로 바로 적용, 미보유는 1000코인에 구매.
class _ColorThemeGallery extends StatefulWidget {
  const _ColorThemeGallery();

  @override
  State<_ColorThemeGallery> createState() => _ColorThemeGalleryState();
}

class _ColorThemeGalleryState extends State<_ColorThemeGallery> {
  final LocalStore _s = LocalStore.shared;
  final _toast = ToastController();

  @override
  void dispose() {
    _toast.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([_s, colorThemeNotifier]),
      builder: (context, _) => Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(child: Text('색상 테마', style: AppText.label(t))),
                Text('보유 ${formatNumber(_s.coins)} 코인',
                    style: TextStyle(
                        color: t.text3,
                        fontSize: 13,
                        fontFeatures: AppText.tabular)),
              ]),
              const SizedBox(height: 8),
              // 3열 그리드
              for (var i = 0; i < ColorTheme.all.length; i += 3) ...[
                if (i > 0) const SizedBox(height: 8),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (var j = i; j < i + 3; j++) ...[
                    if (j > i) const SizedBox(width: 8),
                    Expanded(
                        child: j < ColorTheme.all.length
                            ? _card(t, ColorTheme.all[j])
                            : const SizedBox()),
                  ],
                ]),
              ],
              const SizedBox(height: 8),
              Text('테마를 구매하면 앱 전체 색이 바뀌어요. 보유한 테마는 언제든 바꿀 수 있어요.',
                  style: AppText.cap(t)),
            ],
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: -6,
            child: ToastOverlay(
                controller: _toast, padding: const EdgeInsets.only(bottom: 8)),
          ),
        ],
      ),
    );
  }

  Widget _card(AppTheme t, ColorTheme theme) {
    final owned = _s.ownsTheme(theme.id);
    final selected = ColorTheme.active.id == theme.id;
    final state = selected
        ? '사용 중'
        : owned
            ? '적용하기'
            : '${formatNumber(LocalStore.themeCost)} 코인';
    return PlainButton(
      onTap: () => _tap(theme),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: t.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: selected ? t.accent : Colors.transparent, width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 36,
              decoration: BoxDecoration(
                  color: theme.accent, borderRadius: BorderRadius.circular(6)),
            ),
            const SizedBox(height: 10),
            Text(theme.name,
                style: TextStyle(
                    color: t.text, fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            Text(state,
                maxLines: 1,
                style: TextStyle(
                    color: selected ? t.accent : t.text2,
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    fontFeatures: AppText.tabular)),
          ],
        ),
      ),
    );
  }

  Future<void> _tap(ColorTheme theme) async {
    Haptics.tap();
    if (_s.ownsTheme(theme.id)) {
      selectColorTheme(theme.id);
      return;
    }
    final ok = await showConfirmSheet(context,
        title: '테마 구매',
        message:
            '‘${theme.name}’ 테마를 ${formatNumber(LocalStore.themeCost)}코인에 구매합니다.\n지금 ${formatNumber(_s.coins)}코인 보유 중이에요.',
        confirmLabel: '${formatNumber(LocalStore.themeCost)}코인에 구매');
    if (!ok) return;
    if (_s.coins < LocalStore.themeCost) {
      Haptics.error();
      _toast.show('코인이 부족해요 · 상점에서 충전할 수 있어요');
      return;
    }
    if (_s.purchaseTheme(theme.id)) {
      Haptics.success();
      selectColorTheme(theme.id);
      _toast.show('‘${theme.name}’ 테마를 적용했어요!');
    }
  }
}
