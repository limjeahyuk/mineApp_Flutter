import 'dart:math';

import 'package:flutter/material.dart';

import '../core/theme.dart';

/// 소리가 난 자리. 울린 칸([target], 판 화면 기준)이 보이면 그 칸, 아니면 화면 가운데에서
/// 그쪽으로 그은 선이 가장자리와 만나는 점.
Offset soundSpot(Offset target, Size view) {
  if ((Offset.zero & view).contains(target)) return target;
  final center = view.center(Offset.zero);
  final d = target - center;
  final k = min(d.dx == 0 ? double.infinity : center.dx / d.dx.abs(),
      d.dy == 0 ? double.infinity : center.dy / d.dy.abs());
  return center + d * k;
}

/// 화면 읽기 기능이 읽는 방향 — '오른쪽 위'.
String soundDirection(Offset target, Size view) {
  if ((Offset.zero & view).contains(target)) return '지금 보는 화면 안';
  final d = target - view.center(Offset.zero);
  const names = [
    '오른쪽', '오른쪽 아래', '아래쪽', '왼쪽 아래', //
    '왼쪽', '왼쪽 위', '위쪽', '오른쪽 위',
  ];
  return names[(d.direction / (pi / 4)).round() % 8];
}

/// 확성기 그림의 가운데 — 가장자리에서 27 안쪽. [covers](깃발 버튼·서랍)에 가려지면
/// 가장 조금 움직여 비킬 수 있는 자리로 옮긴다.
Offset soundBadge(Offset spot, Size view, Iterable<Rect> covers) {
  const inset = 27.0, r = 20.25, gap = 4.0; // r = 반지름 19 + 테두리 절반
  final room = (Offset.zero & view).deflate(inset);
  final at = Offset(spot.dx.clamp(room.left, max(room.left, room.right)),
      spot.dy.clamp(room.top, max(room.top, room.bottom)));
  bool clear(Offset p) => !covers
      .any((c) => c.overlaps(Rect.fromCircle(center: p, radius: r)));
  if (clear(at)) return at;
  final options = [
    for (final c in covers) ...[
      Offset(c.left - r - gap, at.dy),
      Offset(c.right + r + gap, at.dy),
      Offset(at.dx, c.top - r - gap),
      Offset(at.dx, c.bottom + r + gap),
    ]
  ].where((p) => room.inflate(0.1).contains(p) && clear(p)).toList()
    ..sort((a, b) => (a - at).distance.compareTo((b - at).distance));
  return options.firstOrNull ?? at;
}

/// 파트너가 울린 확성기 — 소리가 난 쪽 가장자리에서 노란 물결이 5초 동안 퍼진다.
/// 판(6,400칸)은 그대로 두고 이 효과만 다시 그린다.
class SoundWave extends StatefulWidget {
  const SoundWave(
      {super.key,
      required this.target,
      required this.scroll,
      this.covers = const []});

  /// 울린 칸의 가운데(지금 보는 판 화면 기준). 판을 밀면 달라진다.
  final Offset Function() target;

  /// 판을 밀 때 알리는 것들.
  final List<Listenable> scroll;

  /// 확성기 그림을 가릴 수 있는 것들(깃발 버튼·아이템 서랍).
  final List<GlobalKey> covers;

  static const duration = Duration(seconds: 5);

  @override
  State<SoundWave> createState() => _SoundWaveState();
}

class _SoundWaveState extends State<SoundWave>
    with SingleTickerProviderStateMixin {
  // preserve: 애니메이션 끄기를 켜도 5초를 채운다(기본값은 0.25초로 줄어든다).
  late final AnimationController _c = AnimationController(
      vsync: this,
      duration: SoundWave.duration,
      animationBehavior: AnimationBehavior.preserve)
    ..forward();
  late final Listenable _repaint = Listenable.merge([_c, ...widget.scroll]);
  String? _direction; // 처음 울린 방향만 읽는다(판을 밀 때마다 다시 읽지 않게)

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  List<Rect> _coverRects() {
    final me = context.findRenderObject()! as RenderBox;
    return [
      for (final key in widget.covers)
        if (key.currentContext?.findRenderObject() case final RenderBox box
            when box.hasSize)
          me.globalToLocal(box.localToGlobal(Offset.zero)) & box.size,
    ];
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => Semantics(
          container: true,
          liveRegion: true,
          label: '파트너가 확성기를 울렸어요, '
              '${_direction ??= soundDirection(widget.target(), c.biggest)}',
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size.infinite,
                painter: _WavePainter(
                    time: _c,
                    repaint: _repaint,
                    target: widget.target,
                    covers: _coverRects,
                    still: reduceMotionOf(context)),
              ),
            ),
          ),
        ),
      );
}

class _WavePainter extends CustomPainter {
  _WavePainter(
      {required this.time,
      required Listenable repaint,
      required this.target,
      required this.covers,
      required this.still})
      : super(repaint: repaint);
  final Animation<double> time;
  final Offset Function() target;
  final List<Rect> Function() covers;
  final bool still; // 움직임 줄이기 — 물결 하나를 멈춘 채로

  static const _yellow = Color(0xFFFFC02E), _ink = Color(0xFF1D1E1F);

  static final _icon = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
          text: String.fromCharCode(Icons.campaign_rounded.codePoint),
          style: TextStyle(
              fontFamily: Icons.campaign_rounded.fontFamily,
              fontSize: 21.3,
              height: 1,
              color: Colors.white)))
    ..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value * SoundWave.duration.inMilliseconds / 1000;
    final shown = min(1.0, min(t / 0.2, (5 - t) / 0.5)); // 나타남 0.2 · 사라짐 0.5초
    if (shown <= 0) return;
    final spot = soundSpot(target(), size);

    canvas.drawCircle(
        spot,
        110,
        Paint()
          ..shader = RadialGradient(colors: [
            _yellow.withValues(alpha: 0.75 * shown),
            _yellow.withValues(alpha: 0),
          ]).createShader(Rect.fromCircle(center: spot, radius: 110)));

    // 노란 선(굵기 9) 양옆에 짙은 테두리 2씩. 겹치면 옅어질 때 갈색으로 비쳐서 따로 그린다.
    void ring(double scale, double alpha) {
      final line = Paint()..style = PaintingStyle.stroke;
      void circle(double r, double width, Color color) => canvas.drawCircle(
          spot,
          r * scale,
          line
            ..strokeWidth = width * scale
            ..color = color);
      final edge = _ink.withValues(alpha: 0.55 * alpha * shown);
      circle(144.5, 2, edge);
      circle(155.5, 2, edge);
      circle(150, 9, _yellow.withValues(alpha: alpha * shown));
    }

    if (still) {
      ring(0.6, 0.9);
    } else {
      for (var i = 0; i < 3; i++) {
        final since = t - i * 0.5; // 0.5초 간격, 하나가 1.5초
        if (since < 0) continue;
        final p = since / 1.5 % 1;
        ring(
            0.12 + 0.88 * Curves.easeOut.transform(p),
            p < 0.15
                ? Curves.easeOut.transform(p / 0.15)
                : 1 - Curves.easeOut.transform((p - 0.15) / 0.85));
      }
    }

    // 0.5초에 한 번 -9° ↔ 9°로 흔들린다.
    final half = t / 0.25 % 2;
    final sway =
        still ? 0.5 : Curves.easeInOut.transform(half < 1 ? half : 2 - half);
    final at = soundBadge(spot, size, covers());
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate((sway * 18 - 9) * pi / 180)
      ..scale(still ? 1 : 1 + 0.1 * sway)
      ..drawCircle(
          Offset.zero, 19, Paint()..color = _ink.withValues(alpha: shown))
      ..drawCircle(
          Offset.zero,
          19,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..color = Colors.white.withValues(alpha: shown));
    if (shown > 0.5) {
      _icon.paint(canvas, Offset(-_icon.width / 2, -_icon.height / 2));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.still != still;
}
