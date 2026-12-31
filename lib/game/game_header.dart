import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Scaffold;

import '../core/haptics.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../shop/rewarded_ads.dart';

/// 상점·업적·랭킹·내 정보·설정·공지사항·선물함·가이드·연습 보드가 같이 쓰는 전체 화면 틀:
/// 맨 위 `<` · 가운데 제목 · 오른쪽 코인(있는 화면만), 그 아래 [child].
/// 아래쪽 안전 영역은 [child]가 챙긴다(목록이 화면 끝까지 흐르도록).
class PageScaffold extends StatelessWidget {
  const PageScaffold(
      {super.key,
      required this.title,
      required this.child,
      this.trailing,
      this.banner = false,
      this.onBack});
  final String title;
  final Widget child;
  final Widget? trailing;
  final bool banner; // 맨 아래에 광고 띠
  final VoidCallback? onBack; // 없으면 화면을 닫는다

  @override
  Widget build(BuildContext context) {
    final page = Scaffold(
      backgroundColor: AppTheme.of(context).bg,
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: Stack(
                alignment: Alignment.centerRight,
                children: [
                  TopBar(
                    title: title,
                    backLabel: '뒤로',
                    onBack: () {
                      Haptics.tap();
                      onBack != null
                          ? onBack!()
                          : Navigator.of(context).maybePop();
                    },
                  ),
                  if (trailing != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: ConstrainedBox(
                        // 가운데 제목을 덮지 않는 폭까지만 — 넘치면 글씨가 줄어든다.
                        constraints: BoxConstraints(
                            maxWidth:
                                MediaQuery.sizeOf(context).width / 2 - 56),
                        child: trailing,
                      ),
                    ),
                ],
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
    return banner ? BannerFrame(child: page) : page;
  }
}

/// 헤더 오른쪽의 내 코인. [onTap]이 있으면 충전하러 가는 버튼이 된다.
class CoinChip extends StatelessWidget {
  const CoinChip({super.key, this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: LocalStore.shared,
      builder: (context, _) {
        final t = AppTheme.of(context);
        final coins = formatNumber(LocalStore.shared.coins);
        final chip = SizedBox(
          height: 44, // 누르는 자리
          child: Center(
            widthFactor: 1,
            child: Container(
              height: 34,
              padding: const EdgeInsets.only(left: 12, right: 10),
              decoration: SmoothBox(
                color: t.fill,
                borderRadius: BorderRadius.circular(17),
                border: Border.all(color: AppTheme.gold.withValues(alpha: 0.4)),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: CoinLabel(coins, t.text, icon: 17, gap: 6, size: 15),
              ),
            ),
          ),
        );
        final label = '내 코인 $coins개';
        if (onTap == null) {
          return Semantics(label: label, excludeSemantics: true, child: chip);
        }
        void open() {
          Haptics.tap();
          onTap!();
        }

        return Semantics(
            button: true,
            label: '$label, 충전하기',
            excludeSemantics: true,
            onTap: open,
            child: PlainButton(onTap: open, child: chip));
      });
}

/// 솔로·멀티 메뉴의 맨 윗줄: 배경 없는 < · 가운데 제목 · 오른쪽 버튼(없으면 빈자리).
class TopBar extends StatelessWidget {
  const TopBar(
      {super.key,
      required this.title,
      required this.backLabel,
      required this.onBack,
      this.trailing});
  final String title;
  final String backLabel;
  final VoidCallback onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Row(
      children: [
        TopBarButton(
          label: backLabel,
          onTap: onBack,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 9),
              child: SfIcon(CupertinoIcons.chevron_left, 22.9, t.textSecondary,
                  stroke: 0.133),
            ),
          ),
        ),
        Expanded(
          child: Text(title,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: t.textSecondary,
                  fontSize: 18,
                  fontWeight: FontWeight.bold)),
        ),
        // 오른쪽 내용이 넓어도 제목이 화면 가운데에 남도록 <와 같은 폭만 차지하고 왼쪽으로 넘친다.
        SizedBox(
          width: 44,
          height: 44,
          child: OverflowBox(
            minWidth: 0,
            minHeight: 0,
            maxWidth: 88,
            alignment: Alignment.centerRight,
            child: trailing,
          ),
        ),
      ],
    );
  }
}

/// 배경 없는 아이콘 버튼 — 누르는 자리는 44×44.
class TopBarButton extends StatelessWidget {
  const TopBarButton(
      {super.key,
      required this.label,
      required this.onTap,
      required this.child});
  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: PlainButton(
          onTap: onTap,
          child: SizedBox(width: 44, height: 44, child: child),
        ),
      );
}

/// 솔로·그림 지뢰찾기가 같이 쓰는 헤더 조각: 숫자판(밝은 화면=회색 바탕에 검은 숫자, 어두운 화면=검은 바탕에 빨간 숫자), 얼굴(솔로=새 판, 그림=다시 풀기), 켜고 끄는 버튼.
class LedCounter extends StatelessWidget {
  const LedCounter(this.text, {super.key, this.dense = false});
  final String text;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: dense ? 8 : 12, vertical: dense ? 4 : 6),
      decoration: SmoothBox(
        color: t.dark ? CupertinoColors.black : t.fill,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: t.fillElevated),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: t.dark ? AppTheme.ledRed : t.text,
          fontSize: dense ? 18 : 26,
          fontWeight: FontWeight.bold,
          fontFamily: monoFont,
          fontFamilyFallback: monoFallback,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class FaceButton extends StatelessWidget {
  const FaceButton(this.face,
      {super.key, this.dense = false, required this.onTap});
  final String face;
  final bool dense;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return PlainButton(
      onTap: () {
        Haptics.tap();
        onTap();
      },
      child: Container(
        width: dense ? 44 : 56,
        height: dense ? 36 : 50,
        alignment: Alignment.center,
        decoration: SmoothBox(
          color: t.fillElevated,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: t.border),
        ),
        child:
            AppIcon(face, dense ? 22 : 30),
      ),
    );
  }
}

/// 켜고 끄는 버튼(확대·깃발) 공통 모양.
class HeaderToggle extends StatelessWidget {
  const HeaderToggle(
      {super.key,
      required this.on,
      required this.icon,
      required this.label,
      required this.pt,
      required this.width,
      required this.height,
      required this.onFill,
      required this.onStroke,
      this.glow = false,
      this.radius = 10,
      required this.onTap});
  final bool on, glow;
  final IconData icon;
  final String label;
  final double pt, width, height, radius;
  final Color onFill, onStroke;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Semantics(
      button: true,
      label: label,
      child: PlainButton(
        onTap: () {
          Haptics.tap();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: width,
          height: height,
          alignment: Alignment.center,
          decoration: SmoothBox(
            color: on ? onFill : t.fillElevated,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: on ? onStroke : t.border, width: 1.5),
            boxShadow: [
              if (on && glow)
                BoxShadow(color: onFill.withValues(alpha: 0.5), blurRadius: 10)
            ],
          ),
          child: SfIcon(icon, pt, on ? CupertinoColors.white : t.textSecondary,
              bold: icon != CupertinoIcons.flag_fill),
        ),
      ),
    );
  }
}
