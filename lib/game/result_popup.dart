import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/ui.dart';
import 'confetti.dart';

/// 게임 중·결과 바텀 시트 — 그림, 제목(+[badge]), [detail], 버튼. 맨 오른쪽 버튼이 초록.
/// [won]이면 색종이가 날리고 그림이 튀어 오른다. 닫히는 규칙은 [showAskSheet]와 같다.
Future<T?> showGameSheet<T>(
  BuildContext context, {
  required String emoji,
  required String title,
  Widget? badge,
  Widget? detail,
  bool won = false,
  double iconSize = 56,
  double gap = 22,
  T? back,
  required List<(String, T)> buttons,
}) =>
    showAskSheet<T>(
      context,
      gap: gap,
      bottom: 22,
      back: back,
      backdrop: won ? const ConfettiView() : null,
      actions: [
        for (final (label, value) in buttons)
          value == buttons.last.$2
              ? SheetAction(label, value,
                  color: AppTheme.accentGreen, ink: Colors.white)
              : SheetAction(label, value),
      ],
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ExcludeSemantics(
          child: SizedBox.square(
            dimension: iconSize,
            child: won
                ? BounceEmoji(emoji, iconSize / 1.2)
                : emoji == '💥'
                    ? MineIcon(iconSize, color: AppTheme.dangerRed)
                    : AppIcon(emoji, iconSize / 1.2),
          ),
        ),
        SizedBox(height: iconSize < 56 ? 8 : 6),
        // 큰 글씨에서도 한 줄로.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
            Builder(
              builder: (context) => Text(title,
                  style: TextStyle(
                      color: AppTheme.of(context).text,
                      fontSize: 22,
                      height: 27 / 22,
                      fontWeight: FontWeight.w800)),
            ),
            ?badge,
          ]),
        ),
        ?detail,
      ]),
    );

/// [showGameSheet]의 제목 아래 글 — 한 줄 설명과 코인.
class SheetNote extends StatelessWidget {
  const SheetNote(this.note, {super.key, this.coins = 0, this.size = 14});
  final String? note;
  final int coins;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Padding(
      padding: EdgeInsets.only(top: note != null || coins > 0 ? 6 : 0),
      child: Column(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
        if (note != null)
          SfText(note!,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: t.textSecondary, fontSize: size, height: 20 / size)),
        if (coins > 0)
          SfText('🪙 +$coins 코인',
              style: TextStyle(
                  color: t.text,
                  fontSize: 15,
                  height: 20 / 15,
                  fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

/// 대전·협동·보물찾기의 결과 시트. 다시 하기를 고르면 true, 나가기는 false,
/// 닫고 판을 보면 null. 나갈지 묻는 시트가 떠 있었으면 그것부터 닫는다.
Future<bool?> showMatchResult(
  BuildContext context, {
  required bool won,
  required String emoji,
  required String title,
  int coins = 0,
  String? note,
  required String againLabel,
}) {
  final route = ModalRoute.of(context);
  Navigator.of(context).popUntil((r) => r == route);
  return showGameSheet<bool>(context,
      won: won,
      emoji: emoji,
      title: title,
      detail: SheetNote(note, coins: coins),
      buttons: [('나가기', false), (againLabel, true)]);
}

/// [showPopup]의 버튼 — 누르면 창이 닫히고 [value]를 돌려준다.
class PopupAction<T> {
  const PopupAction(this.label, this.icon, this.value,
      {this.primary = false, this.danger = false});
  final String label;
  final IconData icon;
  final T? value;
  final bool primary, danger;
}

/// 묻거나 알리는 가운데 창(지뢰 그림찾기·상점 계정 연결) — 아이콘·제목·설명·정사각형 버튼.
/// 긴 설명은 그 안에서만 스크롤되고 버튼은 늘 보인다. 바깥을 눌러도 닫히지 않는다.
Future<T?> showPopup<T>(
  BuildContext context, {
  required Widget icon,
  required String title,
  required String message,
  required List<PopupAction<T>> actions,
}) =>
    showDialog<T>(
      context: context,
      barrierDismissible: false,
      barrierColor: const Color.fromRGBO(0, 0, 0, 0.6),
      useSafeArea: false,
      builder: (context) {
        final t = AppTheme.of(context);
        return Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: title,
          child: _PopupCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                    child:
                        SizedBox(height: 54 * 1.2, child: Center(child: icon))),
                const SizedBox(height: 14),
                SfText(title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: t.text,
                        fontSize: 21,
                        fontWeight: FontWeight.bold)),
                if (message.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(context).height * 0.4),
                    child: SingleChildScrollView(
                      child: SfText(message,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: t.textSecondary,
                              fontSize: 14,
                              height: 20 / 14)),
                    ),
                  ),
                ],
                const SizedBox(height: 25),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 14,
                  children: [
                    for (final a in actions)
                      SquareButton(a.label, a.icon,
                          primary: a.primary,
                          danger: a.danger,
                          onTap: () => Navigator.of(context).pop(a.value)),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

/// 창 아래 한 줄에 놓이는 정사각형 버튼. [primary]면 초록, [danger]면 빨강(되돌릴 수 없는 일에만).
class SquareButton extends StatelessWidget {
  const SquareButton(this.label, this.icon,
      {super.key,
      this.primary = false,
      this.danger = false,
      required this.onTap});
  final String label;

  final IconData icon;
  final bool primary, danger;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    final fg = primary || danger ? Colors.white : t.text;
    return Semantics(
        button: true,
        child: PlainButton(
          onTap: onTap,
          child: Container(
            width: 66,
            height: 66,
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
            decoration: SmoothBox(
                color: danger
                    ? AppTheme.dangerRed
                    : primary
                        ? AppTheme.accentGreen
                        : t.fillElevated,
                borderRadius: BorderRadius.circular(13)),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SizedBox(
                    height: 25,
                    child: Center(
                        child: SfIcon(icon, 19, fg,
                            bold: icon.fontFamily != Icons.logout.fontFamily))),
                SizedBox(
                  height: 16,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label,
                        style: TextStyle(
                            color: fg,
                            fontSize: 13,
                            fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ),
        ));
  }
}

/// 가운데 창의 카드.
class _PopupCard extends StatelessWidget {
  const _PopupCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Container(
      alignment: Alignment.center,
      padding: MediaQuery.viewPaddingOf(context) + const EdgeInsets.all(36),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 300),
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(26),
            decoration: SmoothBox(
              color: t.fill,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: t.fillElevated),
            ),
            // 낮은 가로 화면·좁은 폰에서는 창 전체를 줄여 넘치지 않게 한다.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(width: 248, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// 그림이 시트보다 살짝 늦게 통통 튀어 오른다.
class BounceEmoji extends StatefulWidget {
  const BounceEmoji(this.emoji, this.pt, {super.key});
  final String emoji;
  final double pt;

  @override
  State<BounceEmoji> createState() => _BounceEmojiState();
}

class _BounceEmojiState extends State<BounceEmoji>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 120), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = CurvedAnimation(parent: _c, curve: Curves.elasticOut);
    return AnimatedBuilder(
      animation: a,
      builder: (_, child) => Transform.rotate(
        angle: (1 - a.value) * -0.52,
        child: Transform.scale(scale: 0.2 + 0.8 * a.value, child: child),
      ),
      child: AppIcon(widget.emoji, widget.pt),
    );
  }
}
