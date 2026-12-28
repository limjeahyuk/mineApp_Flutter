import 'package:flutter/cupertino.dart';

import '../core/haptics.dart';
import '../core/theme.dart';
import '../core/ui.dart';

/// 솔로·그림 지뢰찾기가 같이 쓰는 헤더 조각: 빨간 숫자판, 얼굴(다시 시작), 켜고 끄는 버튼.
class LedCounter extends StatelessWidget {
  const LedCounter(this.text, {super.key, this.dense = false});
  final String text;
  final bool dense;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(
            horizontal: dense ? 8 : 12, vertical: dense ? 4 : 6),
        decoration: SmoothBox(
          color: CupertinoColors.black,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: AppTheme.of(context).fillElevated),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: AppTheme.ledRed,
            fontSize: dense ? 18 : 26,
            fontWeight: FontWeight.bold,
            fontFamily: monoFont,
            fontFamilyFallback: monoFallback,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      );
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
            Text(face, style: TextStyle(fontSize: emojiSize(dense ? 22 : 30))),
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
