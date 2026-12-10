import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../core/game_model.dart';
import '../core/haptics.dart';
import '../core/theme.dart';
import '../core/types.dart';

/// 한 칸 렌더링 — Swift CellView 이식. 원본 팔레트(무채색 적응) 사용.
/// 일반 모드 → 탭: 칸 열기 / 길게(0.3초): 깃발
/// 깃발 모드 → 탭: 깃발(열린 숫자는 주변 일괄 열기) / 길게: 칸 열기
/// 자동깃발 발동 대기(probing) → 어떤 탭이든 이 칸을 발동(onProbe)으로 보낸다.
class CellView extends StatelessWidget {
  const CellView({
    super.key,
    required this.cell,
    required this.gameEnded,
    required this.flagMode,
    required this.size,
    required this.onReveal,
    required this.onFlag,
    this.probing = false,
    this.onProbe,
  });

  final Cell cell;
  final bool gameEnded;
  final bool flagMode;
  final double size;
  final VoidCallback onReveal;
  final VoidCallback onFlag;
  final bool probing;
  final VoidCallback? onProbe;

  /// 황금지뢰 깃발 색(금색) — (0.95, 0.74, 0.18)
  static const _goldFlag = Color.fromRGBO(242, 189, 46, 1);

  void _flagAction() {
    Haptics.flagTap();
    onFlag();
  }

  void _onTap() {
    if (probing) {
      onProbe?.call();
      return;
    }
    if (flagMode) {
      if (cell.isRevealed) {
        onReveal();
      } else {
        _flagAction();
      }
    } else {
      onReveal();
    }
  }

  void _onLongPress() {
    if (probing) {
      onProbe?.call();
      return;
    }
    if (flagMode) {
      onReveal();
    } else {
      _flagAction();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        TapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
          TapGestureRecognizer.new,
          (r) => r.onTap = _onTap,
        ),
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(
              duration: const Duration(milliseconds: 300)),
          (r) => r.onLongPress = _onLongPress,
        ),
      },
      child: Container(
        width: size,
        height: size,
        decoration: _decoration(t),
        alignment: Alignment.center,
        child: _content(t.dark),
      ),
    );
  }

  BoxDecoration _decoration(AppTheme t) {
    if (cell.isRevealed) {
      return BoxDecoration(
        color: cell.exploded ? t.cellExploded : t.cellRevealed,
        borderRadius: BorderRadius.circular(2),
        border: Border.all(color: t.cellRevealedStroke, width: 0.5),
      );
    }
    return BoxDecoration(
      gradient: LinearGradient(
        colors: [t.cellClosedTop, t.cellClosedBottom],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(3),
      border: Border.all(color: t.cellClosedStroke, width: 0.5),
    );
  }

  Widget? _content(bool dark) {
    final unit = size;
    if (cell.isFlagged && !cell.isRevealed) {
      // 게임이 끝났는데 지뢰가 아닌 곳에 깃발이면 오답 표시
      if (gameEnded && !cell.isMine) {
        return CustomPaint(
            size: Size.square(unit * 0.6),
            painter: WrongMarkPainter(AppTheme.dangerRed));
      }
      final color = cell.flagOwner != null
          ? _flagColor(cell.flagOwner!)
          : cell.isGolden
              ? _goldFlag
              : flagRed;
      return FlagGlyph(size: unit * 0.62, color: color);
    }
    if (cell.isRevealed) {
      if (cell.isMine) {
        return MineGlyph(
            size: unit * 0.62,
            color: cell.isGolden ? AppTheme.gold : mineInk(dark));
      }
      if (cell.adjacent > 0) {
        return Text(
          '${cell.adjacent}',
          style: TextStyle(
            fontSize: unit * 0.58,
            height: 1,
            fontWeight: FontWeight.w800,
            color: minesweeperNumberColor(cell.adjacent, dark),
          ),
        );
      }
    }
    return null;
  }

  /// 깃발 소유자 색 (나=파랑, 상대=주황)
  Color _flagColor(FlagOwner owner) =>
      owner == FlagOwner.me ? AppTheme.meColor : AppTheme.oppColor;
}

/// 보드 깃발 빨강.
const flagRed = Color.fromRGBO(226, 59, 48, 1);

/// 지뢰 몸통 색 — 다크에선 밝게, 라이트에선 거의 검정.
Color mineInk(bool dark) =>
    dark ? const Color(0xFFE4E4E6) : const Color(0xFF1E1E20);

/// 깃발 — 막대 + 삼각 깃발 한 덩어리. 폭 .62 × 높이 .74 (size 기준).
class FlagGlyph extends StatelessWidget {
  const FlagGlyph({super.key, required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size(size * .62, size * .74), painter: _FlagPainter(color));
}

class _FlagPainter extends CustomPainter {
  _FlagPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size s) => drawFlag(canvas, Offset.zero & s, color);

  @override
  bool shouldRepaint(_FlagPainter o) => o.color != color;
}

/// 지뢰 — 십자 가시 + 둥근 몸통 + 좌상단 하이라이트.
class MineGlyph extends StatelessWidget {
  const MineGlyph({super.key, required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size * .82), painter: _MinePainter(color));
}

class _MinePainter extends CustomPainter {
  _MinePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size s) => drawMine(canvas, Offset.zero & s, color);

  @override
  bool shouldRepaint(_MinePainter o) => o.color != color;
}

/// 캔버스용 깃발 — r 안에 채운다. 폭:높이 = .62:.74.
void drawFlag(Canvas canvas, Rect r, Color color) {
  final p = Path()
    ..moveTo(r.left + r.width * .08, r.top)
    ..lineTo(r.right, r.top + r.height * .30)
    ..lineTo(r.left + r.width * .22, r.top + r.height * .60)
    ..lineTo(r.left + r.width * .22, r.bottom)
    ..lineTo(r.left + r.width * .08, r.bottom)
    ..close();
  canvas.drawPath(p, Paint()..color = color);
}

/// 캔버스용 지뢰 — 정사각 box 안에. 둥근 몸통 + 가시 8개(상하좌우 길게, 대각 짧게).
void drawMine(Canvas canvas, Rect box, Color color) {
  final w = box.width, c = box.center;
  final r = w * .30;
  final spike = Paint()
    ..color = color
    ..strokeWidth = w * .09
    ..strokeCap = StrokeCap.round;
  for (var k = 0; k < 8; k++) {
    final a = k * pi / 4;
    final len = k.isEven ? w * .46 : w * .40;
    canvas.drawLine(c, c + Offset(cos(a), sin(a)) * len, spike);
  }
  canvas.drawCircle(c, r, Paint()..color = color);
  final hi = color.computeLuminance() > .5 ? Colors.black : Colors.white;
  canvas.drawCircle(c + Offset(-r * .38, -r * .38), r * .24,
      Paint()..color = hi.withValues(alpha: .45));
}

/// 틀린 깃발 — 가는 X.
class WrongMarkPainter extends CustomPainter {
  WrongMarkPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = color
      ..strokeWidth = s.width * .12
      ..strokeCap = StrokeCap.round;
    final a = s.width * .22, b = s.width * .78;
    canvas.drawLine(Offset(a, a), Offset(b, b), p);
    canvas.drawLine(Offset(b, a), Offset(a, b), p);
  }

  @override
  bool shouldRepaint(WrongMarkPainter o) => o.color != color;
}
