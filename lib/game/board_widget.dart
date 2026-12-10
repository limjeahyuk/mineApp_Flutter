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
    this.zoomed = false,
    this.onZoomChanged,
  });

  final GameModel game;
  final bool flagMode;
  final bool probing;
  final void Function(int r, int c)? onProbe;

  /// 확대 버튼 상태. 핀치로 배율이 바뀌면 [onZoomChanged]로 알려 버튼과 맞춘다.
  final bool zoomed;
  final ValueChanged<bool>? onZoomChanged;

  @override
  State<BoardWidget> createState() => _BoardWidgetState();
}

class _BoardWidgetState extends State<BoardWidget>
    with SingleTickerProviderStateMixin {
  static const _maxCell = 64.0;
  static const _spacing = 1.5;
  static const _padding = 5.0;
  static const _maxZoom = 4.0;
  static const _buttonZoom = 2.5; // 버튼으로 확대했을 때 배율

  final _view = TransformationController();
  late final AnimationController _anim = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 250))
    ..addListener(() => _view.value = _tween.evaluate(
        CurvedAnimation(parent: _anim, curve: Curves.easeInOut)));
  Matrix4Tween _tween = Matrix4Tween();
  Size _viewport = Size.zero;

  bool get _isZoomed => _view.value.getMaxScaleOnAxis() > 1.02;

  @override
  void didUpdateWidget(BoardWidget old) {
    super.didUpdateWidget(old);
    // 버튼으로 바뀐 경우만 배율을 적용한다(핀치로 바뀐 값은 이미 화면과 같다).
    if (old.zoomed == widget.zoomed || widget.zoomed == _isZoomed) return;
    final s = widget.zoomed ? _buttonZoom : 1.0;
    _tween = Matrix4Tween(
      begin: _view.value.clone(),
      end: Matrix4.diagonal3Values(s, s, 1)
        ..setTranslationRaw(_viewport.width * (1 - s) / 2,
            _viewport.height * (1 - s) / 2, 0),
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

  double _fitSide(Size size) {
    final cols = widget.game.cols, rows = widget.game.rows;
    final usableW = size.width - _padding * 2 - _spacing * (cols - 1);
    final usableH = size.height - _padding * 2 - _spacing * (rows - 1);
    final side = [usableW / cols, usableH / rows, _maxCell]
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
      final cell = _fitSide(viewport);
      return ClipRect(
        child: InteractiveViewer(
          transformationController: _view,
          onInteractionStart: (_) => _anim.stop(),
          onInteractionUpdate: (_) => _syncZoom(),
          onInteractionEnd: (_) => _syncZoom(),
          minScale: 1,
          maxScale: _maxZoom,
          child: SizedBox(
            width: viewport.width,
            height: viewport.height,
            child: Center(
              child: Container(
                padding: const EdgeInsets.all(_padding),
                decoration: SmoothBox(
                  color: t.boardFrame,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var r = 0; r < game.rows; r++)
                      Padding(
                        padding: EdgeInsets.only(top: r == 0 ? 0 : _spacing),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var c = 0; c < game.cols; c++)
                              Padding(
                                padding: EdgeInsets.only(
                                    left: c == 0 ? 0 : _spacing),
                                child: CellView(
                                  cell: game.grid[r][c],
                                  gameEnded: gameEnded,
                                  flagMode: widget.flagMode,
                                  size: cell,
                                  probing: widget.probing,
                                  onProbe: () => widget.onProbe?.call(r, c),
                                  onReveal: () => game.reveal(r, c),
                                  onFlag: () => game.toggleFlag(r, c),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}
