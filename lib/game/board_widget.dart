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
  });

  final GameModel game;
  final bool flagMode;
  final bool probing;
  final void Function(int r, int c)? onProbe;

  @override
  State<BoardWidget> createState() => _BoardWidgetState();
}

class _BoardWidgetState extends State<BoardWidget> {
  static const _maxCell = 64.0;
  static const _padding = 4.0;
  static const _maxZoom = 4.0;

  /// 숫자를 탭하면 주변 3×3을 표시한다(같은 칸을 다시 탭하거나 다른 곳을 누르면 해제).
  (int, int)? _sel;

  double _spacingFor(Size size) {
    final cols = widget.game.cols, rows = widget.game.rows;
    final rough = [size.width / cols, size.height / rows].reduce((a, b) => a < b ? a : b);
    return rough < 26 ? 1 : 2;
  }

  double _fitSide(Size size, double spacing) {
    final cols = widget.game.cols, rows = widget.game.rows;
    final usableW = size.width - _padding * 2 - spacing * (cols - 1);
    final usableH = size.height - _padding * 2 - spacing * (rows - 1);
    final side = [usableW / cols, usableH / rows, _maxCell]
        .reduce((a, b) => a < b ? a : b);
    return side < 1 ? 1 : side;
  }

  void _tapCell(int r, int c) {
    final game = widget.game;
    final cell = game.grid[r][c];
    setState(() {
      _sel = cell.isRevealed && cell.adjacent > 0 && _sel != (r, c)
          ? (r, c)
          : null;
    });
    game.reveal(r, c);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    final game = widget.game;
    final gameEnded =
        game.state == GameState.won || game.state == GameState.lost;
    final sel = _sel;
    if (sel != null &&
        (sel.$1 >= game.rows ||
            sel.$2 >= game.cols ||
            game.state != GameState.playing)) {
      _sel = null;
    }
    bool lit(int r, int c) =>
        _sel != null &&
        (r - _sel!.$1).abs() <= 1 &&
        (c - _sel!.$2).abs() <= 1 &&
        (r, c) != _sel;
    return LayoutBuilder(builder: (context, constraints) {
      final viewport = constraints.biggest;
      final spacing = _spacingFor(viewport);
      final cell = _fitSide(viewport, spacing);
      final step = cell + spacing;
      Widget? ring;
      if (_sel != null) {
        final (sr, sc) = _sel!;
        final r0 = (sr - 1).clamp(0, game.rows - 1),
            r1 = (sr + 1).clamp(0, game.rows - 1);
        final c0 = (sc - 1).clamp(0, game.cols - 1),
            c1 = (sc + 1).clamp(0, game.cols - 1);
        ring = Positioned(
          left: c0 * step - 3,
          top: r0 * step - 3,
          width: (c1 - c0 + 1) * cell + (c1 - c0) * spacing + 6,
          height: (r1 - r0 + 1) * cell + (r1 - r0) * spacing + 6,
          child: IgnorePointer(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: t.accent, width: 1.5),
                boxShadow: [BoxShadow(color: t.glow, blurRadius: 6)],
              ),
            ),
          ),
        );
      }
      return ClipRect(
        child: InteractiveViewer(
          minScale: 1,
          maxScale: _maxZoom,
          child: SizedBox(
            width: viewport.width,
            height: viewport.height,
            child: Center(
              child: Container(
                padding: const EdgeInsets.all(_padding),
                decoration: BoxDecoration(
                  color: t.boardFrame,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var r = 0; r < game.rows; r++)
                          Padding(
                            padding: EdgeInsets.only(top: r == 0 ? 0 : spacing),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (var c = 0; c < game.cols; c++)
                                  Padding(
                                    padding: EdgeInsets.only(
                                        left: c == 0 ? 0 : spacing),
                                    child: CellView(
                                      cell: game.grid[r][c],
                                      gameEnded: gameEnded,
                                      flagMode: widget.flagMode,
                                      size: cell,
                                      neighborLit: lit(r, c),
                                      probing: widget.probing,
                                      onProbe: () => widget.onProbe?.call(r, c),
                                      onReveal: () => _tapCell(r, c),
                                      onFlag: () {
                                        setState(() => _sel = null);
                                        game.toggleFlag(r, c);
                                      },
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    ?ring,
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
