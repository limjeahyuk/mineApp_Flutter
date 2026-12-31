import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/cupertino.dart';

import '../core/game_model.dart';
import '../core/haptics.dart';
import '../core/theme.dart';
import '../core/types.dart';
import '../core/ui.dart';

/// 한 칸 렌더링 — Swift CellView 이식. 모양과 색은 그림 지뢰찾기 판과 같다.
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
        HoldGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<HoldGestureRecognizer>(
          () => HoldGestureRecognizer(
              duration: const Duration(milliseconds: 300)),
          (r) => r.onLongPress = _onLongPress,
        ),
      },
      child: Container(
        width: size,
        height: size,
        // 칸 사이로 판 바탕(선 색)이 비쳐 선이 된다. 작은 칸은 선도 가늘게.
        padding: EdgeInsets.all(0.4 * _line),
        child: DecoratedBox(
          decoration: BoxDecoration(
              color: _fill(t), borderRadius: BorderRadius.circular(2 * _line)),
          child: Center(child: _content(t)),
        ),
      ),
    );
  }

  double get _line => min(1, size / 25);

  Color _fill(AppTheme t) => cell.isRevealed
      ? (cell.exploded ? t.cellExploded : t.cellOpen)
      : cell.isFlagged
          ? (cell.wasExploded ? t.cellHitFlag : _ownerColor ?? t.cellFlag)
          : t.cellClosed;

  Widget? _content(AppTheme t) {
    final unit = size;
    if (cell.isFlagged && !cell.isRevealed) {
      // 게임이 끝났는데 지뢰가 아닌 곳에 깃발이면 오답 표시
      if (gameEnded && !cell.isMine) {
        return AppIcon('❌', unit * 0.75);
      }
      return boardFlagIcon(
          unit,
          cell.wasExploded
              ? t.hitFlagIcon
              : _ownerColor == null
                  ? t.flagIcon
                  : AppTheme.ownerFlagIcon);
    }
    if (cell.isRevealed) {
      if (cell.isMine) {
        return MineIcon(unit * boardMineScale,
            golden: cell.isGolden, color: t.text);
      }
      if (cell.adjacent > 0) {
        return Text(
          '${cell.adjacent}',
          style: TextStyle(
            fontSize: unit * 0.58,
            height: 1,
            fontWeight: FontWeight.w800, fontFamily: roundedFont,
            color: t.number(cell.adjacent),
          ),
        );
      }
    }
    return null;
  }

  /// 임자가 있는 깃발의 칸 색 (나=파랑, 상대=주황, 황금지뢰=금색)
  Color? get _ownerColor => switch (cell.flagOwner) {
        FlagOwner.me => AppTheme.meColor,
        FlagOwner.opponent => AppTheme.oppColor,
        null => cell.isGolden ? AppTheme.gold : null,
      };
}
