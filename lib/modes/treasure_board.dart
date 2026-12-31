import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../core/haptics.dart';
import '../core/theme.dart';
import '../core/types.dart';
import '../core/ui.dart';
import 'stun.dart';
import 'treasure_model.dart';

/// 보물찾기 보드 렌더링 — 솔로/멀티 공용. Swift TreasureBoardView 이식.
/// 30pt 고정 셀 그리드(가로·세로 스크롤) + 프런티어 금색 테두리 + 지뢰 폭발 효과 + 밟을 때 보드 흔들림.
/// `flipped`(멀티 게스트)면 180° 뒤집어 그려 양쪽 모두 "내 출발점은 좌상단"으로 보인다.
class TreasureBoard extends StatefulWidget {
  const TreasureBoard({
    super.key,
    required this.game,
    required this.flagMode,
    this.flipped = false,
    this.probing = false,
    this.onProbe,
    this.reviewing = false,
  });

  final TreasureModel game;
  final bool flagMode;
  final bool flipped;
  final bool probing;
  final void Function(int r, int c)? onProbe;
  final bool reviewing;

  @override
  State<TreasureBoard> createState() => _TreasureBoardState();
}

class _TreasureBoardState extends State<TreasureBoard>
    with SingleTickerProviderStateMixin {
  static const _cell = 30.0;
  static const _gap = 0.8;
  static const _pad = 0.4;
  static const _gold = AppTheme.gold;
  static const _opp = Color.fromRGBO(242, 115, 77, 1);

  final _h = ScrollController();
  final _v = ScrollController();
  late final AnimationController _shake = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 400));
  int _lastHits = 0;
  int _lastSeed = 0;

  /// 내가 마지막으로 연 칸(화면 기준 행·열) — '내 자리' 버튼이 여기로 데려간다.
  (int, int) _mine = (0, 0);
  final _hint = ToastController();

  TreasureModel get game => widget.game;

  @override
  void initState() {
    super.initState();
    _lastHits = game.minesHit;
    _lastSeed = game.seed;
    game.addListener(_onGame);
    // 화면 크기를 알아야 보물 방향을 그릴 수 있다 — 첫 배치 뒤에 한 번 더 그린다.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant TreasureBoard old) {
    super.didUpdateWidget(old);
    if (old.game != widget.game) {
      old.game.removeListener(_onGame);
      widget.game.addListener(_onGame);
    }
    // 복기 진입 시 가운데 보물(💎)이 화면 중앙에 오도록 이동한다.
    if (widget.reviewing && !old.reviewing) {
      for (final d in const [0, 200, 450, 800]) {
        Future.delayed(Duration(milliseconds: d), _scrollToCenter);
      }
    }
  }

  @override
  void dispose() {
    game.removeListener(_onGame);
    _h.dispose();
    _v.dispose();
    _shake.dispose();
    _hint.dispose();
    super.dispose();
  }

  void _onGame() {
    // 지뢰를 밟을 때마다 보드를 잠깐 흔든다.
    if (game.minesHit != _lastHits) {
      _lastHits = game.minesHit;
      if (game.minesHit > 0) _shake.forward(from: 0);
      _hint.value = null; // 같은 자리에 지뢰 안내가 뜬다
    }
    // 새 판이면 출발점(좌상단)으로.
    if (game.seed != _lastSeed) {
      _lastSeed = game.seed;
      _mine = (0, 0);
      if (_h.hasClients) _h.jumpTo(0);
      if (_v.hasClients) _v.jumpTo(0);
    }
  }

  void _scrollToCenter() => _scrollTo(game.center, game.center);

  void _scrollTo(int row, int col) {
    if (!mounted || !_h.hasClients || !_v.hasClients) return;
    void go(ScrollController s, int i) {
      final target = (_middleOf(i) - s.position.viewportDimension / 2)
          .clamp(0.0, s.position.maxScrollExtent);
      s.animateTo(target,
          duration: const Duration(milliseconds: 400), curve: Curves.easeInOut);
    }

    go(_h, col);
    go(_v, row);
  }

  static double _middleOf(int i) => _pad + i * (_cell + _gap) + _cell / 2;

  void _open(int r, int c, int dr, int dc) {
    final d = game.grid[r][c];
    if (_tooFar(r, c)) return;
    game.tap(r, c);
    if (d.isRevealed) _mine = (dr, dc);
  }

  void _flag(int r, int c) {
    if (!game.grid[r][c].isFlagged && _tooFar(r, c)) return;
    game.toggleFlag(r, c);
  }

  /// 아직 닿지 않은 칸이면 왜 안 열리는지 알려 준다.
  bool _tooFar(int r, int c) {
    if (game.state != GameState.playing || game.stunned) return false;
    if (game.isFrontier(r, c)) return false;
    _hint.show('금색 테두리 칸만 열거나 깃발을 꽂을 수 있어요');
    return true;
  }

  /// 왼쪽 아래 '내 자리로' 버튼과, 보물이 안 보일 때 오른쪽 아래 모서리의 보물 표시.
  Widget _guides(AppTheme t) => AnimatedBuilder(
        animation: Listenable.merge([_h, _v]),
        builder: (_, _) {
          final ready = [_h, _v].every(
              (s) => s.hasClients && s.position.hasViewportDimension);
          if (!ready) return const SizedBox.shrink();
          final view = Offset(
              _h.position.viewportDimension, _v.position.viewportDimension);
          final mid = _middleOf(game.center);
          final to = Offset(mid - _h.offset - view.dx / 2,
              mid - _v.offset - view.dy / 2);
          // 보물이 화면 밖으로 벗어난 거리 — 0이면 막 보이는 자리.
          final out =
              max(to.dx.abs() - view.dx / 2, to.dy.abs() - view.dy / 2);
          final seen = out < 0;
          return Stack(clipBehavior: Clip.none, children: [
            Positioned(
              left: 8,
              bottom: 8,
              child: _guideButton(
                '내 자리로',
                () => _scrollTo(_mine.$1, _mine.$2),
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: t.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: t.border),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 6,
                          offset: const Offset(0, 2))
                    ],
                  ),
                  child: Center(child: SfIcon(sfMyLocation, 18, t.text)),
                ),
              ),
            ),
            Positioned(
              right: 1,
              bottom: 1,
              child: IgnorePointer(
                ignoring: seen,
                child: ExcludeSemantics(
                  excluding: seen,
                  child: AnimatedOpacity(
                    opacity: seen ? 0 : 1,
                    duration: const Duration(milliseconds: 200),
                    child: _guideButton(
                      '보물 쪽 보기',
                      _scrollToCenter,
                      CustomPaint(
                        size: const Size.square(_TreasurePin.side),
                        // 끝은 늘 보물 쪽(8방향) — 시작한 자리에서는 오른쪽 아래.
                        painter: _TreasurePin(
                            (to.direction / (pi / 4)).round() * pi / 4,
                            (out / 400).clamp(0, 1)),
                        child: const Padding(
                          // 다이아(38.75)는 동그라미 한가운데
                          padding:
                              EdgeInsets.all(_TreasurePin.center - 38.75 / 2),
                          child: AppIcon('💎', 38.75 / 1.2),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ]);
        },
      );

  Widget _guideButton(String label, VoidCallback onTap, Widget child) =>
      Semantics(
        button: true,
        label: label,
        child: PlainButton(
          onTap: () {
            Haptics.tap();
            onTap();
          },
          child: child,
        ),
      );

  (int, int) _flip(int r, int c) => widget.flipped
      ? (game.size - 1 - r, game.size - 1 - c)
      : (r, c);

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    final n = game.size;
    final side = _pad * 2 + n * _cell + (n - 1) * _gap;
    return AnimatedBuilder(
      animation: _shake,
      builder: (_, child) => Transform.translate(
        offset: Offset(3 * sin(_shake.value * pi * 3), 0),
        child: child,
      ),
      child: Stack(children: [
        Positioned.fill(child: _scroller(t, n, side)),
        if (!widget.reviewing)
          // 따로 그려서, 표시가 바뀌거나 흐려질 때 판까지 다시 그리지 않게 한다.
          Positioned.fill(child: RepaintBoundary(child: _guides(t))),
        Positioned.fill(
            child: ToastOverlay(
                controller: _hint,
                padding: const EdgeInsets.only(bottom: 87))), // 보물 표시 위
      ]),
    );
  }

  Widget _scroller(AppTheme t, int n, double side) => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          color: t.boardLine,
          child: Scrollbar(
            controller: _v,
            child: SingleChildScrollView(
              controller: _v,
              child: Scrollbar(
                controller: _h,
                notificationPredicate: (n) => n.depth == 0,
                child: SingleChildScrollView(
                  controller: _h,
                  scrollDirection: Axis.horizontal,
                  child: ListenableBuilder(
                    listenable: game,
                    builder: (_, _) => SizedBox(
                      width: side,
                      height: side,
                      child: Stack(
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(_pad),
                            child: Column(
                              children: [
                                for (var dr = 0; dr < n; dr++)
                                  Padding(
                                    padding: EdgeInsets.only(
                                        top: dr == 0 ? 0 : _gap),
                                    child: Row(
                                      children: [
                                        for (var dc = 0; dc < n; dc++)
                                          Padding(
                                            padding: EdgeInsets.only(
                                                left: dc == 0 ? 0 : _gap),
                                            child: _cellView(t, dr, dc),
                                          ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (game.stunned && game.state == GameState.playing)
                            Positioned.fill(child: StunBorders(_stunCells(n))),
                          for (final b in game.blasts)
                            Builder(builder: (_) {
                              final (dr, dc) = _flip(b.r, b.c);
                              final step = _cell + _gap;
                              final cx = _pad + dc * step + _cell / 2;
                              final cy = _pad + dr * step + _cell / 2;
                              return Positioned(
                                left: cx - _cell * 1.3,
                                top: cy - _cell * 1.3,
                                child: IgnorePointer(
                                  child: _TreasureBlast(
                                      key: ValueKey(b.id), cell: _cell),
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  /// 지금 노란 테두리가 있는 칸들.
  List<Rect> _stunCells(int n) => [
        for (var dr = 0; dr < n; dr++)
          for (var dc = 0; dc < n; dc++)
            if (_framed(_flip(dr, dc)))
              Rect.fromCenter(
                  center: Offset(_middleOf(dc), _middleOf(dr)),
                  width: _cell,
                  height: _cell),
      ];

  bool _framed((int, int) p) =>
      !game.grid[p.$1][p.$2].isRevealed && game.isFrontier(p.$1, p.$2);

  Widget _cellView(AppTheme t, int dr, int dc) {
    final (r, c) = _flip(dr, dc); // 화면 → 모델
    final d = game.grid[r][c];
    final frontier = _framed((r, c));
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        TapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
          TapGestureRecognizer.new,
          (rec) => rec.onTap = () {
            if (widget.probing) {
              widget.onProbe?.call(r, c); // 자동깃발 발동
            } else if (game.grid[r][c].isRevealed) {
              game.chord(r, c); // 열린 숫자 탭 = 주변 일괄 열기(모드 무관)
            } else if (widget.flagMode) {
              _flag(r, c);
            } else {
              _open(r, c, dr, dc);
            }
          },
        ),
        HoldGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<HoldGestureRecognizer>(
          () => HoldGestureRecognizer(
              duration: const Duration(milliseconds: 250)),
          (rec) => rec.onLongPress = () {
            if (widget.probing || game.grid[r][c].isRevealed) return;
            if (widget.flagMode) {
              _open(r, c, dr, dc);
            } else {
              _flag(r, c);
            }
          },
        ),
      },
      child: Container(
        width: _cell,
        height: _cell,
        alignment: Alignment.center,
        decoration: SmoothBox(
          color: _fill(t, d),
          borderRadius: BorderRadius.circular(2),
          border: frontier
              ? Border.all(color: _gold.withValues(alpha: 0.9), width: 1.6)
              : null,
        ),
        child: _label(t, d),
      ),
    );
  }

  Color _fill(AppTheme t, TrCell d) {
    Color over(Color base, Color c, double a) =>
        Color.alphaBlend(c.withValues(alpha: a), base);
    if (d.isRevealed) {
      if (d.isTreasure) return over(t.cellOpen, _gold, 0.32);
      return d.exploded ? t.cellExploded : t.cellOpen;
    }
    if (d.isFlagged) return d.isGolden ? _gold : t.cellFlag;
    final closed =
        d.isTreasure ? over(t.cellClosed, _gold, 0.18) : t.cellClosed;
    // 상대가 지나간 자리 — 닫힌 칸 그대로, 상대 색만 옅게.
    return d.trail ? over(closed, _opp, 0.26) : closed;
  }

  Widget? _label(AppTheme t, TrCell d) {
    const s = _cell;
    if (d.isRevealed) {
      if (d.isTreasure) {
        return AppIcon('💎', s * 0.6);
      }
      if (d.exploded) {
        return MineIcon(s * boardMineScale,
            golden: d.isGolden, color: t.text);
      }
      if (d.adjacent > 0) {
        return Text('${d.adjacent}',
            style: TextStyle(
                fontSize: s * 0.58,
                height: 1,
                fontWeight: FontWeight.w800, fontFamily: roundedFont,
                color: t.number(d.adjacent)));
      }
      return null;
    }
    if (d.isFlagged) {
      return boardFlagIcon(
          s, d.isGolden ? AppTheme.ownerFlagIcon : t.flagIcon);
    }
    if (game.won && d.isMine) {
      return MineIcon(s * boardMineScale,
            golden: d.isGolden, color: t.text);
    }
    if (d.isTreasure) {
      return Opacity(
          opacity: 0.5,
          child: AppIcon('💎', s * 0.5));
    }
    return null;
  }
}

/// 지뢰를 밟았을 때의 폭발 연출 — 충격파 링 + 불꽃 코어 + 💥가 커지며 사라진다.
class _TreasureBlast extends StatefulWidget {
  const _TreasureBlast({super.key, required this.cell});
  final double cell;

  @override
  State<_TreasureBlast> createState() => _TreasureBlastState();
}

class _TreasureBlastState extends State<_TreasureBlast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 500))
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cell = widget.cell;
    final box = cell * 2.6;
    return SizedBox(
      width: box,
      height: box,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) {
          final g = Curves.easeOut.transform(_c.value);
          return Stack(
            alignment: Alignment.center,
            children: [
              Opacity(
                opacity: 0.9 * (1 - g),
                child: Transform.scale(
                  scale: 0.25 + 0.75 * g,
                  child: Container(
                    width: box,
                    height: box,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: Colors.orange.withValues(alpha: 0.9),
                          width: 7 - 5.5 * g),
                    ),
                  ),
                ),
              ),
              Opacity(
                opacity: 1 - g,
                child: Transform.scale(
                  scale: 0.2 + 1.0 * g,
                  child: Container(
                    width: cell * 2,
                    height: cell * 2,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [
                        Colors.white,
                        Colors.yellow,
                        Colors.orange,
                        Colors.red.withValues(alpha: 0),
                      ]),
                    ),
                  ),
                ),
              ),
              Opacity(
                opacity: 1 - g,
                child: Transform.scale(
                  scale: 0.4 + 1.1 * g,
                  child: AppIcon('💥', cell * 1.1),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 보물 표시의 바탕 — 흰 바탕·검은 테두리 동그라미에서 [angle] 쪽 끝만 둥글게 뾰족한 물방울.
/// 어느 판·어느 밝기에서도 같은 모양이라 색을 테마에서 가져오지 않는다.
class _TreasurePin extends CustomPainter {
  _TreasurePin(this.angle, this.k);
  final double angle; // 끝이 가리키는 쪽
  final double k; // 보물까지 남은 거리 — 1 멀다(뾰족), 0 막 보이기 직전(뭉툭)

  static const side = 73.56;
  static const center = 35.5; // 동그라미 가운데(왼쪽 위에서)

  Path get shape {
    // 가장 가까울 때도 완전한 동그라미가 되지 않고 끝이 살짝 남는다.
    final p = 0.45 + 0.55 * k;
    // 큰 동그라미와 끝 동그라미를 접선으로 잇는다. 두 반지름의 차와 거리가 함께 줄어
    // 접선 각도가 늘 같으므로(27.5 - 8 = 0.625 × 31.2) 어느 단계에서도 꺾이지 않는다.
    final beta = acos(0.625);
    return Path()
      ..arcTo(
          Rect.fromCircle(
              center: Offset.fromDirection(angle, 31.2 * p),
              radius: 27.5 - 19.5 * p),
          angle - beta,
          2 * beta,
          true)
      ..arcTo(Rect.fromCircle(center: Offset.zero, radius: 27.5), angle + beta,
          2 * (pi - beta), false)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(center, center);
    final drop = shape;
    Paint line(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
        drop.shift(const Offset(0, 5)),
        line(Colors.black.withValues(alpha: 0.28), 10.5)
          ..style = PaintingStyle.fill
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7));
    canvas.drawPath(drop, line(Colors.white.withValues(alpha: 0.7), 10.5));
    canvas.drawPath(drop, Paint()..color = Colors.white);
    canvas.drawPath(drop, line(const Color(0xFF1D1E1F), 2.5));
  }

  @override
  bool shouldRepaint(_TreasurePin old) =>
      old.angle != angle || old.k != k;
}
