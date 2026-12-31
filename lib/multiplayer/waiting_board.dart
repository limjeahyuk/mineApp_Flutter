import 'package:flutter/cupertino.dart';

import '../core/theme.dart';

/// 상대를 기다리는 동안 보여 주는 작은 땅(가로 5 × 세로 3칸).
/// 깃발이 꽂히다 지뢰가 터지면 다음 땅으로 넘어간다 — 깃발 수가 다른 땅 셋을 되풀이한다.
/// 휴대폰의 '동작 줄이기'가 켜져 있으면 첫 땅이 끝난 모습으로 멈춰 있다.
class WaitingBoard extends StatefulWidget {
  const WaitingBoard({super.key});

  @override
  State<WaitingBoard> createState() => _WaitingBoardState();
}

class _WaitingBoardState extends State<WaitingBoard>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: (_total * 1000).round()));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotionOf(context)) {
      _c.value = 4 / _total; // 첫 땅의 지뢰까지 터진 뒤(value를 넣으면 멈춘다)
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          size: const Size(_cols * _cell, _rows * _cell),
          painter: _WaitingPainter(_c, AppTheme.of(context)),
        ),
      );
}

const _rows = 3, _cols = 5, _cell = 44.0;

/// 땅마다 지뢰 자리(행, 열) — 앞 셋은 깃발을 꽂는 순서, 마지막은 밟는 지뢰.
/// 깃발은 [_flags]개까지만 꽂고, 남은 지뢰는 덮인 채로 둔다.
const _flags = [3, 1, 2];
const _scenes = [
  [(0, 1), (2, 0), (1, 3), (2, 4)],
  [(2, 3), (0, 0), (0, 4), (1, 1)],
  [(1, 4), (0, 2), (2, 1), (1, 0)],
];

// 시간(초)
const _firstFlag = 0.31, _flagGap = 0.78, _fade = 0.25;
double _blast(int k) => 0.44 + _flags[k] * _flagGap; // 지뢰가 터지는 때
double _length(int k) => _blast(k) + 1.92;
final _total = _length(0) + _length(1) + _length(2);

/// (초, 값) 사이를 이어 준다. 처음 전·마지막 뒤는 그 값에 머문다.
double _at(double s, List<(double, double)> keys, [Curve curve = Curves.easeOut]) {
  if (s <= keys.first.$1) return keys.first.$2;
  for (var i = 1; i < keys.length; i++) {
    final (t0, v0) = keys[i - 1];
    final (t1, v1) = keys[i];
    if (s < t1) return v0 + (v1 - v0) * curve.transform((s - t0) / (t1 - t0));
  }
  return keys.last.$2;
}

class _WaitingPainter extends CustomPainter {
  _WaitingPainter(this.time, this.t) : super(repaint: time);
  final Animation<double> time;
  final AppTheme t;

  final _glyphs = <(Object, Color), TextPainter>{};

  @override
  void paint(Canvas canvas, Size size) {
    var k = 0, s = time.value * _total;
    while (k < _scenes.length - 1 && s >= _length(k)) {
      s -= _length(k++);
    }
    if (k == 0) return _board(canvas, 0, s);
    // 새 땅이 앞 땅을 덮으며 나타나고, 마지막 땅은 걷히며 첫 땅이 드러난다.
    if (s < _fade) _board(canvas, k - 1, _length(k - 1) + s);
    final last = k == _scenes.length - 1;
    if (last && s > _length(k) - _fade) _board(canvas, 0, 0);
    _board(canvas, k, s,
        opacity: _at(s, [
          (0, 0),
          (_fade, 1),
          if (last) ...[(_length(k) - _fade, 1), (_length(k), 0)],
        ]));
  }

  void _board(Canvas canvas, int k, double s, {double opacity = 1}) {
    final mines = _scenes[k];
    final area = Offset.zero & const Size(_cols * _cell, _rows * _cell);
    if (opacity < 1) {
      canvas.saveLayer(area.inflate(_cell),
          Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
    } else {
      canvas.save();
    }
    final h = s - _blast(k); // 터진 뒤 지난 시간
    canvas.translate(
        _at(h, const [
          (.03, 0), (.08, -2.5), (.16, 2.5), (.24, -1.5), (.32, 1), (.4, 0) //
        ]),
        _at(h, const [(.03, 0), (.08, 1), (.16, -1), (.24, 0)]));
    canvas.drawRect(area, Paint()..color = t.boardLine);

    for (var r = 0; r < _rows; r++) {
      for (var c = 0; c < _cols; c++) {
        final i = mines.indexOf((r, c));
        final center = _center((r, c));
        if (i < 0) {
          _tile(canvas, center, t.cellOpen);
          final n = mines
              .where((m) => (m.$1 - r).abs() <= 1 && (m.$2 - c).abs() <= 1)
              .length;
          if (n > 0) _glyph(canvas, center, n, t.number(n));
        } else if (i < _flags[k]) {
          final f = s - _firstFlag - i * _flagGap;
          _tile(canvas, center,
              Color.lerp(t.cellClosed, t.cellFlag, _at(f, _turn))!);
        } else if (i == 3) {
          _tile(canvas, center, t.cellClosed,
              scale: _at(h, const [(-.13, 1), (0, .84), (.08, 1)]));
          _tile(canvas, center,
              t.cellExploded.withValues(alpha: _at(h, const [(0, 0), (.05, 1)])));
        } else {
          _tile(canvas, center, t.cellClosed);
        }
      }
    }
    for (var i = 0; i < _flags[k]; i++) {
      _flag(canvas, _center(mines[i]), s - _firstFlag - i * _flagGap);
    }
    if (h > 0) _explosion(canvas, _center(mines[3]), h);
    canvas.restore();
  }

  /// 깃발이 닿는 순간 칸과 깃발의 색이 함께 바뀐다.
  static const _turn = [(.21, 0.0), (.31, 1.0)];

  Offset _center((int, int) m) =>
      Offset((m.$2 + .5) * _cell, (m.$1 + .5) * _cell);

  void _tile(Canvas canvas, Offset center, Color color, {double scale = 1}) =>
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCircle(center: center, radius: 21.5 * scale),
              Radius.circular(2 * scale)),
          Paint()..color = color);

  /// 위에서 떨어져 꽂히며 살짝 눌렸다 펴진다. [f]는 떨어지기 시작한 뒤 지난 시간.
  void _flag(Canvas canvas, Offset center, double f) {
    if (f <= 0) return;
    const foot = _cell * boardFlagScale / 2; // 깃발 발밑을 축으로 눌린다
    final landed = Color.alphaBlend(t.flagIcon, t.cellFlag);
    canvas
      ..save()
      ..translate(center.dx,
          center.dy + foot + _at(f, const [(0, -34), (.26, 0)], Curves.easeIn))
      ..scale(_at(f, const [(.26, 1), (.36, 1.14), (.52, .96), (.62, 1)]),
          _at(f, const [(.26, 1), (.36, .84), (.52, 1.05), (.62, 1)]));
    _glyph(
        canvas,
        const Offset(0, -foot),
        CupertinoIcons.flag_fill,
        Color.lerp(t.cellFlag, landed, _at(f, _turn))!
            .withValues(alpha: _at(f, const [(0, 0), (.05, 1)], Curves.easeIn)));
    canvas.restore();
  }

  /// 지뢰가 튀어나오고 불꽃과 주황 고리가 퍼지며 사라진다.
  void _explosion(Canvas canvas, Offset center, double h) {
    paintMine(canvas, center,
        29 * _at(h, const [(0, .3), (.18, 1.35), (.39, .92), (.55, 1)]),
        color: t.text.withValues(alpha: _at(h, const [(0, 0), (.18, 1)])));
    if (h >= .6) return;
    final g = Curves.easeOut.transform(h / .6);
    final fire = Rect.fromCircle(center: center, radius: 44 * (.2 + g));
    canvas.drawOval(
        fire,
        Paint()
          ..shader = RadialGradient(colors: [
            for (final c in const [
              Color(0xFFFFFFFF),
              Color(0xFFFFEB3B),
              Color(0xFFFF9800),
            ])
              c.withValues(alpha: 1 - g),
            const Color(0x00F44336),
          ]).createShader(fire));
    final scale = .25 + .75 * g, line = 7 - 5.5 * g;
    canvas.drawCircle(
        center,
        (57 - line / 2) * scale,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = line * scale
          ..color = const Color(0xFFFF9800).withValues(alpha: .81 * (1 - g)));
  }

  /// 숫자(int)나 아이콘(IconData)을 가운데 맞춰 그린다.
  void _glyph(Canvas canvas, Offset center, Object what, Color color) {
    final tp = _glyphs[(what, color)] ??= TextPainter(
      textDirection: TextDirection.ltr,
      text: what is IconData
          ? TextSpan(
              text: String.fromCharCode(what.codePoint),
              style: TextStyle(
                  fontFamily: what.fontFamily,
                  package: what.fontPackage,
                  fontSize: _cell * boardFlagScale,
                  height: 1,
                  color: color))
          : TextSpan(
              text: '$what',
              style: TextStyle(
                  fontFamily: roundedFont,
                  fontSize: _cell * .58,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  color: color)),
    )..layout();
    tp.paint(canvas, center - tp.size.center(Offset.zero));
  }

  @override
  bool shouldRepaint(_WaitingPainter old) => true;
}
