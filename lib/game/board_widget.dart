import 'package:flutter/material.dart';

import '../core/game_model.dart';
import '../core/theme.dart';
import '../core/types.dart';
import 'cell_view.dart';

/// 보드 렌더링(솔로·대전 공용) — Swift BoardView 이식.
/// 가용 영역 안에 보드 전체가 들어오는 정사각형 셀 크기를 정하고, 사진 앱처럼
/// 두 손가락 핀치 줌 + 드래그 패닝(1배에선 화면에 꽉 맞고 패닝 없음).
class BoardWidget extends StatefulWidget {
  const BoardWidget({
    super.key,
    required this.game,
    required this.flagMode,
    this.probing = false,
    this.onProbe,
    this.locked = false,
    this.zoomed = false,
    this.onZoomChanged,
    this.cover = Size.zero,
  });

  final GameModel game;
  final bool flagMode;
  final bool probing;
  final void Function(int r, int c)? onProbe;

  /// 보기만 한다 — 아직 안 끝난 판이라도 칸이 눌리지 않는다(확대·이동은 된다).
  final bool locked;

  /// 확대 버튼 상태. 핀치로 배율이 바뀌면 [onZoomChanged]로 알려 버튼과 맞춘다.
  final bool zoomed;
  final ValueChanged<bool>? onZoomChanged;

  /// 판 자리의 오른쪽 아래 구석을 덮는 것(떠 있는 깃발 버튼)의 크기.
  /// 판이 여기에 걸리면 아래를 그만큼 비우고, 그래서 칸이 너무 작아지면 밀어 올릴 수 있게 한다.
  final Size cover;

  @override
  State<BoardWidget> createState() => _BoardWidgetState();
}

class _BoardWidgetState extends State<BoardWidget>
    with SingleTickerProviderStateMixin {
  static const _maxCell = 64.0;
  static const _minCell = 18.0; // 버튼 자리를 비우느라 이보다 작아지지는 않게
  static const _maxZoom = 4.0;
  static const _buttonZoom = 2.5; // 버튼으로 확대했을 때 배율

  final _view = TransformationController();
  late final AnimationController _anim = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 250))
    ..addListener(() => _view.value =
        _tween.transform(Curves.easeInOut.transform(_anim.value)));
  Matrix4Tween _tween = Matrix4Tween();
  Size _viewport = Size.zero;

  /// 마지막으로 만진 자리(확대 전 좌표) — 확대 버튼은 여기를 가운데로 키운다.
  Offset? _touched;

  bool get _isZoomed => _view.value.getMaxScaleOnAxis() > 1.02;

  @override
  void initState() {
    super.initState();
    // 화면을 돌리면 판이 새로 만들어져 원래 크기로 돌아온다 — 켜져 있던 확대 버튼도 끈다.
    if (widget.zoomed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncZoom();
      });
    }
  }

  @override
  void didUpdateWidget(BoardWidget old) {
    super.didUpdateWidget(old);
    // 버튼으로 바뀐 경우만 배율을 적용한다(핀치로 바뀐 값은 이미 화면과 같다).
    if (old.zoomed == widget.zoomed || widget.zoomed == _isZoomed) return;
    final s = widget.zoomed ? _buttonZoom : 1.0;
    final center = _viewport.center(Offset.zero);
    final focus = _touched ?? center;
    _tween = Matrix4Tween(
      begin: _view.value.clone(),
      end: Matrix4.diagonal3Values(s, s, 1)
        ..setTranslationRaw(
            (center.dx - focus.dx * s).clamp(_viewport.width * (1 - s), 0),
            (center.dy - focus.dy * s).clamp(_viewport.height * (1 - s), 0),
            0),
    );
    _anim.forward(from: 0);
  }

  @override
  void dispose() {
    _anim.dispose();
    _view.dispose();
    super.dispose();
  }

  void _syncZoom() {
    if (_isZoomed != widget.zoomed) widget.onZoomChanged?.call(_isZoomed);
  }

  double _fitSide(Size size, int rows, int cols) {
    final side = [size.width / cols, size.height / rows, _maxCell]
        .reduce((a, b) => a < b ? a : b);
    return side < 1 ? 1 : side;
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    final game = widget.game;
    final gameEnded =
        game.state == GameState.won || game.state == GameState.lost;
    return LayoutBuilder(builder: (context, constraints) {
      final viewport = _viewport = constraints.biggest;
      // 세로로 긴 판을 가로 화면에서 볼 땐 눕혀서 그린다 — 그대로 두면 칸이 너무 작아진다.
      final turned =
          viewport.width > viewport.height && game.rows > game.cols;
      final (rows, cols) =
          turned ? (game.cols, game.rows) : (game.rows, game.cols);
      var cell = _fitSide(viewport, rows, cols);
      final cover = widget.cover;
      final covered =
          (viewport.width + cols * cell) / 2 > viewport.width - cover.width &&
              (viewport.height + rows * cell) / 2 >
                  viewport.height - cover.height;
      final small = _fitSide(
          Size(viewport.width, viewport.height - cover.height), rows, cols);
      final makeRoom = covered && small >= _minCell;
      if (makeRoom) cell = small;
      return ClipRect(
        child: Listener(
          onPointerDown: (e) => _touched = _view.toScene(e.localPosition),
          child: InteractiveViewer(
            transformationController: _view,
            onInteractionStart: (_) => _anim.stop(),
            onInteractionUpdate: (_) => _syncZoom(),
            onInteractionEnd: (_) => _syncZoom(),
            minScale: 1,
            maxScale: _maxZoom,
            boundaryMargin: EdgeInsets.only(
                bottom: covered && !makeRoom ? cover.height : 0),
            child: Container(
              padding: EdgeInsets.only(bottom: makeRoom ? cover.height : 0),
              width: viewport.width,
              height: viewport.height,
              child: Center(
                child: ColoredBox(
                  color: t.boardLine,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var y = 0; y < rows; y++)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var x = 0; x < cols; x++)
                              _cell(turned ? x : y, turned ? rows - 1 - y : x,
                                  cell, gameEnded),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }

  Widget _cell(int r, int c, double size, bool gameEnded) {
    final game = widget.game;
    return CellView(
      cell: game.grid[r][c],
      gameEnded: gameEnded,
      flagMode: widget.flagMode,
      size: size,
      probing: widget.probing,
      onProbe: () => widget.onProbe?.call(r, c),
      onReveal: () => widget.locked ? null : game.reveal(r, c),
      onFlag: () => widget.locked ? null : game.toggleFlag(r, c),
    );
  }
}
