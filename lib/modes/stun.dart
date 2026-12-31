import 'package:flutter/material.dart';

import '../core/theme.dart';

/// 멈춘 동안 노란 테두리 칸 위에 덮어 그리는 빨간 테두리. 1초에 한 번, 3초 동안 세 번 깜빡인다.
/// 판(최대 6,400칸)은 그대로 두고 이 테두리만 다시 그린다.
class StunBorders extends StatefulWidget {
  const StunBorders(this.cells, {super.key});
  final List<Rect> cells;

  @override
  State<StunBorders> createState() => _StunBordersState();
}

class _StunBordersState extends State<StunBorders>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 500));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotionOf(context)) {
      _c.value = 0; // 빨간색으로만
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(painter: _StunPainter(widget.cells, _c)),
        ),
      );
}

class _StunPainter extends CustomPainter {
  _StunPainter(this.cells, this.blink) : super(repaint: blink);
  final List<Rect> cells;
  final Animation<double> blink; // 0 빨강 ↔ 1 연한 분홍

  static const _red = Color(0xFFE0301E);

  @override
  void paint(Canvas canvas, Size size) {
    final v = Curves.easeInOut.transform(blink.value);
    final fill = Paint()..color = _red.withValues(alpha: 0.24 - 0.21 * v);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Color.lerp(_red, const Color(0xFFF6B3AA), v)!;
    for (final cell in cells) {
      final r =
          RRect.fromRectAndRadius(cell.deflate(0.8), const Radius.circular(1));
      canvas
        ..drawRRect(r, fill)
        ..drawRRect(r, line);
    }
  }

  @override
  bool shouldRepaint(_StunPainter old) => old.cells != cells;
}

/// 판 아래쪽의 빨간 안내 '지뢰! 3초 스턴!' — '금색 테두리 칸만…' 안내와 같은 높이.
class StunBanner extends StatelessWidget {
  const StunBanner(
      {super.key, required this.show, this.tail, this.second, this.other});
  final bool show;

  /// 같은 줄 뒤에 붙는 글 '(1/5)'.
  final String? tail;

  /// 둘째 줄.
  final String? second;

  /// 멈추지 않았을 때 같은 자리에 띄우는 다른 안내.
  final Widget? other;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
        color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold);
    return IgnorePointer(
      child: SafeArea(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            // 판 아래 여백 12 + 판 안 87(보물 표시 위)
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 99),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position:
                      Tween(begin: const Offset(0, 0.4), end: Offset.zero)
                          .animate(anim),
                  child: child,
                ),
              ),
              child: !show
                  ? other == null
                      ? const SizedBox.shrink()
                      : Padding(
                          // 빨간 안내와 가운데 높이를 맞춘다.
                          padding: const EdgeInsets.only(bottom: 2.5),
                          child: FittedBox(
                              fit: BoxFit.scaleDown, child: other))
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Container(
                        padding: EdgeInsets.fromLTRB(
                            16, 10, second == null ? 16 : 18, 10),
                        decoration: SmoothBox(
                            color: Colors.red.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(14)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const AppIcon('💥', 18, color: Colors.white),
                          SizedBox(width: second == null ? 8 : 10),
                          Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SfText('지뢰! 3초 스턴!', style: style),
                                if (second != null) ...[
                                  const SizedBox(height: 2),
                                  SfText(second!,
                                      style: style.copyWith(fontSize: 13)),
                                ],
                              ]),
                          if (tail != null) ...[
                            const SizedBox(width: 8),
                            SfText(tail!, style: style),
                          ],
                        ]),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
