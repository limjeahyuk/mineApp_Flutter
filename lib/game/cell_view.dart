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
    this.neighborLit = false,
  });

  final Cell cell;
  final bool gameEnded;
  final bool flagMode;
  final double size;
  final VoidCallback onReveal;
  final VoidCallback onFlag;
  final bool probing;
  final VoidCallback? onProbe;

  /// 숫자 3×3 표시 중 주변 닫힌 칸(포인트색을 은은하게 섞는다).
  final bool neighborLit;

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
        child: _content(t),
      ),
    );
  }

  BoxDecoration _decoration(AppTheme t) {
    final r = BorderRadius.circular(size < 24 ? 2 : 3);
    if (cell.isRevealed) {
      return BoxDecoration(
          color: cell.exploded ? t.cellExploded : t.cellRevealed,
          borderRadius: r);
    }
    // 닫힌 칸 — 위 1px 밝은 선, 아래 2px 어두운 선(시안 inset 그림자).
    final base =
        neighborLit ? Color.lerp(t.cellClosed, t.accent, 0.10)! : t.cellClosed;
    return BoxDecoration(
      borderRadius: r,
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: [0, 1 / size, 1 / size, 1 - 2 / size, 1 - 2 / size, 1],
        colors: [
          Color.alphaBlend(t.cellHi, base),
          Color.alphaBlend(t.cellHi, base),
          base,
          base,
          Color.alphaBlend(t.cellLo, base),
          Color.alphaBlend(t.cellLo, base),
        ],
      ),
    );
  }

  Widget? _content(AppTheme t) {
    final unit = size;
    final glyph = unit * 0.56; // 시안: 39px 칸에 22px 글자
    if (cell.isFlagged && !cell.isRevealed) {
      // 게임이 끝났는데 지뢰가 아닌 곳에 깃발이면 오답 표시
      if (gameEnded && !cell.isMine) {
        return CustomPaint(
            size: Size.square(glyph), painter: WrongMarkPainter(t.flag));
      }
      final color = cell.flagOwner != null
          ? (cell.flagOwner == FlagOwner.me ? t.accent : t.opp)
          : (cell.isGolden ? AppTheme.gold : t.flag);
      return FlagGlyph(size: glyph, color: color);
    }
    if (cell.isRevealed) {
      if (cell.isMine) {
        return MineGlyph(
            size: glyph,
            color: cell.exploded
                ? Colors.white
                : (cell.isGolden ? AppTheme.gold : t.mine));
      }
      if (cell.adjacent > 0) {
        return Text(
          '${cell.adjacent}',
          style: TextStyle(
            fontSize: glyph,
            height: 1,
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: minesweeperNumberColor(cell.adjacent, t.dark),
          ),
        );
      }
    }
    return null;
  }
}

/// 시안 깃발 — 막대 + 삼각 깃발 한 덩어리(clip-path 폴리곤). 폭 .62em × 높이 .74em.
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

/// 시안 지뢰 — 십자 가시 + 동그란 몸통 + 좌상단 하이라이트.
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

/// 캔버스용 깃발(시안 폴리곤) — r 안에 그대로 채운다. 폭:높이 = .62:.74.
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

/// 캔버스용 지뢰 — 정사각 r 안에.
void drawMine(Canvas canvas, Rect box, Color color) {
  final w = box.width, c = box.center;
  final paint = Paint()..color = color;
  final bar = w * .146; // 가시 두께 .12em / 전체 .82em
  canvas.drawRect(Rect.fromCenter(center: c, width: w, height: bar), paint);
  canvas.drawRect(Rect.fromCenter(center: c, width: bar, height: w), paint);
  final r = w * (.56 / .82) / 2;
  canvas.drawCircle(c, r, paint);
  canvas.drawCircle(c + Offset(-r * .32, -r * .36), r * .26,
      Paint()..color = Colors.white.withValues(alpha: .75));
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
