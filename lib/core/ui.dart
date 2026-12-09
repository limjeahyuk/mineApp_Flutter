import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'icons.dart';
import 'theme.dart';

/// SwiftUI 표현 방식을 흉내 내는 공용 UI 헬퍼.
/// - `presentSheet`: `.sheet` (iOS 카드형 시트, 아래로 끌어 닫기)
/// - `presentFullScreen`: `.fullScreenCover`
/// - `presentMediumSheet`: `.presentationDetents([.medium])` 반높이 시트
/// - `PlainButton`: `.buttonStyle(.plain)` — 누르는 동안 살짝 흐려지는 버튼(물결 효과 없음)
/// - `SheetScaffold`: 시트 안의 `NavigationStack` + inline 제목 + 우상단 "닫기"

/// iOS 시스템 강조색(닫기 버튼 등 툴바 텍스트).
const kSystemBlue = Color(0xFF0A84FF);
const kSystemBlueLight = Color(0xFF007AFF);

/// 예전 iOS 시스템 파랑 자리 — 시안의 포인트색(accent)으로 통일.
Color systemBlue(BuildContext c) => AppTheme.of(c).accent;

Future<T?> presentSheet<T>(BuildContext context, WidgetBuilder builder) {
  return Navigator.of(context).push<T>(CupertinoSheetRoute<T>(
    scrollableBuilder: (ctx, _) => builder(ctx),
  ));
}

Future<T?> presentFullScreen<T>(BuildContext context, WidgetBuilder builder) {
  return Navigator.of(context).push<T>(MaterialPageRoute<T>(
    fullscreenDialog: true,
    builder: builder,
  ));
}

/// 반높이(medium) 시트 + 드래그 인디케이터. `large`면 끌어서 전체 높이까지 키울 수 있다.
Future<T?> presentMediumSheet<T>(BuildContext context, WidgetBuilder builder,
    {bool large = false}) {
  final t = AppTheme.of(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: t.surface,
    barrierColor: t.dim,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14))),
    builder: (ctx) {
      final h = MediaQuery.of(ctx).size.height;
      if (!large) {
        // 키보드가 올라오면 시트를 그만큼 위로 밀어 올린다.
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: SizedBox(height: h * 0.5, child: builder(ctx)),
        );
      }
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        minChildSize: 0.4,
        maxChildSize: 1.0,
        builder: (ctx, _) => builder(ctx),
      );
    },
  );
}

/// 시트 안의 내비게이션 바(inline 제목 + 우상단 "닫기") + 배경.
class SheetScaffold extends StatelessWidget {
  const SheetScaffold({
    super.key,
    required this.title,
    required this.child,
    this.onClose,
    this.background,
    this.closeLabel = '닫기',
    this.leading,
  });

  final String title;
  final Widget child;
  final VoidCallback? onClose;
  final Color? background;
  final String closeLabel;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Material(
      color: background ?? t.surface,
      child: Column(
        children: [
          SizedBox(
            width: double.infinity,
            height: 52,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(title,
                    style: TextStyle(
                        color: t.text,
                        fontSize: 17,
                        fontWeight: FontWeight.w600)),
                if (leading != null)
                  Positioned(left: 8, child: leading!),
                Positioned(
                  right: 8,
                  child: PlainButton(
                    onTap: onClose ?? () => Navigator.of(context).maybePop(),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 8),
                      child: Text(closeLabel,
                          style: TextStyle(
                              color: t.accent,
                              fontSize: 16,
                              fontWeight: FontWeight.w500)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// `.buttonStyle(.plain)` 버튼 — 누르는 동안 흐려진다. 비활성(onTap==null)이면 그대로 표시.
class PlainButton extends StatefulWidget {
  const PlainButton({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.disabled = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool disabled;

  @override
  State<PlainButton> createState() => _PlainButtonState();
}

class _PlainButtonState extends State<PlainButton> {
  bool _down = false;

  bool get _enabled => !widget.disabled && widget.onTap != null;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: _enabled ? (_) => setState(() => _down = true) : null,
      onTapCancel: _enabled ? () => setState(() => _down = false) : null,
      onTapUp: _enabled ? (_) => setState(() => _down = false) : null,
      onTap: _enabled ? widget.onTap : null,
      onLongPress: widget.disabled ? null : widget.onLongPress,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 120),
        opacity: _down ? 0.55 : 1,
        child: widget.child,
      ),
    );
  }
}

/// 하단/상단에 잠깐 떴다 사라지는 검은 캡슐 안내(Swift toast 패턴).
class CapsuleToast extends StatelessWidget {
  const CapsuleToast(this.message, {super.key, this.fontSize = 13});
  final String message;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(message,
          textAlign: TextAlign.center,
          style: TextStyle(
              color: Colors.white,
              fontSize: fontSize,
              fontWeight: FontWeight.bold)),
    );
  }
}

/// 위젯에 붙여 쓰는 토스트 상태 — `show(msg)`로 띄우고 일정 시간 후 자동으로 내린다.
class ToastController extends ValueNotifier<String?> {
  ToastController() : super(null);

  void show(String msg, {Duration duration = const Duration(milliseconds: 1800)}) {
    value = msg;
    Future.delayed(duration, () {
      if (value == msg) value = null;
    });
  }
}

/// 토스트를 화면 위(top) 또는 아래(bottom)에 겹쳐 그린다.
class ToastOverlay extends StatelessWidget {
  const ToastOverlay({
    super.key,
    required this.controller,
    this.alignment = Alignment.bottomCenter,
    this.padding = const EdgeInsets.only(bottom: 24),
    this.fontSize = 13,
  });

  final ToastController controller;
  final Alignment alignment;
  final EdgeInsets padding;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SafeArea(
        child: Align(
          alignment: alignment,
          child: Padding(
            padding: padding,
            child: ValueListenableBuilder<String?>(
              valueListenable: controller,
              builder: (_, msg, _) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                    position: Tween(
                            begin: Offset(
                                0, alignment.y < 0 ? -0.6 : 0.6),
                            end: Offset.zero)
                        .animate(anim),
                    child: child,
                  ),
                ),
                child: msg == null
                    ? const SizedBox.shrink()
                    : CapsuleToast(msg, key: ValueKey(msg), fontSize: fontSize),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// SwiftUI `.alert` 스타일 확인 대화상자(iOS 모양). 버튼은 (라벨, 파괴적 여부, 값).
Future<T?> showAppAlert<T>(
  BuildContext context, {
  required String title,
  String? message,
  required List<AlertAction<T>> actions,
}) {
  return showCupertinoDialog<T>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => CupertinoAlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        for (final a in actions)
          CupertinoDialogAction(
            isDestructiveAction: a.destructive,
            isDefaultAction: a.isCancel,
            onPressed: () => Navigator.of(ctx).pop(a.value),
            child: Text(a.label),
          ),
      ],
    ),
  );
}

class AlertAction<T> {
  const AlertAction(this.label, this.value,
      {this.destructive = false, this.isCancel = false});
  final String label;
  final T? value;
  final bool destructive;
  final bool isCancel;
}

/// 시간 라벨 — 60초 미만은 "X초", 그 이상은 "M:SS" (Swift winTimeLabel/timeLabel).
String timeLabel(int sec) => sec < 60
    ? '$sec초'
    : '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}';

/// 천 단위 콤마(Swift `.formatted()`).
String formatNumber(int n) {
  final s = n.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return n < 0 ? '-$b' : b.toString();
}

/// 화면 방향 — 기본 세로, 최고급 판만 가로 회전 허용(Swift setAppOrientation/bigBoardOrientations).
void setAppOrientation({bool allowLandscape = false}) {
  SystemChrome.setPreferredOrientations(allowLandscape
      ? const [
          DeviceOrientation.portraitUp,
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]
      : const [DeviceOrientation.portraitUp]);
}

/// SwiftUI `.confirmationDialog` — iOS 액션 시트. 확인 버튼을 누르면 true.
Future<bool> showConfirmSheet(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final r = await showCupertinoModalPopup<bool>(
    context: context,
    builder: (ctx) => CupertinoActionSheet(
      title: Text(title),
      message: Text(message),
      actions: [
        CupertinoActionSheetAction(
          isDestructiveAction: destructive,
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel),
        ),
      ],
      cancelButton: CupertinoActionSheetAction(
        isDefaultAction: true,
        onPressed: () => Navigator.of(ctx).pop(false),
        child: const Text('취소'),
      ),
    ),
  );
  return r ?? false;
}

/// 세그먼트 컨트롤 — 시안 `.seg`(card2 바탕, 켜진 칸은 seg-on + 포인트색 글자).
class SegmentedPicker<T extends Object> extends StatelessWidget {
  const SegmentedPicker({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final T value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
          color: t.card2, borderRadius: BorderRadius.circular(10)),
      child: Row(
        children: [
          for (final e in items.entries)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(e.key),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: e.key == value ? t.segOn : null,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: e.key == value
                        ? const [
                            BoxShadow(
                                color: Color(0x1F000000),
                                blurRadius: 3,
                                offset: Offset(0, 1))
                          ]
                        : null,
                  ),
                  child: Text(e.value,
                      maxLines: 1,
                      style: TextStyle(
                          color: e.key == value ? t.accent : t.text2,
                          fontSize: 14,
                          fontWeight: e.key == value
                              ? FontWeight.w600
                              : FontWeight.w500)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 얇은 캡슐 진행 바(Swift progressBar).
class CapsuleProgress extends StatelessWidget {
  const CapsuleProgress(
      {super.key, required this.fraction, this.color, this.height = 4});
  final double fraction;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (_, c) => Stack(
          children: [
            Container(
                decoration: BoxDecoration(
                    color: t.card2,
                    borderRadius: BorderRadius.circular(height / 2))),
            Container(
              width: c.maxWidth * fraction.clamp(0.0, 1.0),
              decoration: BoxDecoration(
                  color: color ?? t.accent,
                  borderRadius: BorderRadius.circular(height / 2)),
            ),
          ],
        ),
      ),
    );
  }
}

/// 홈 ↔ 게임 화면 전환 — Swift RootView의 `.transition(.opacity)`(0.25초 크로스페이드).
Route<T> fadeRoute<T>(WidgetBuilder builder) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 250),
      reverseTransitionDuration: const Duration(milliseconds: 250),
      pageBuilder: (ctx, _, _) => builder(ctx),
      transitionsBuilder: (_, anim, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: anim, curve: Curves.easeInOut),
          child: child),
    );


// ───────────────────────── 시안(app.css) 공용 조각 ─────────────────────────

/// 글자 스타일 — `.label` `.cap` `.t1` `.t2`.
class AppText {
  static TextStyle label(AppTheme t) =>
      TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.text2);
  static TextStyle cap(AppTheme t) =>
      TextStyle(fontSize: 12, height: 1.5, color: t.text3);
  static TextStyle t1(AppTheme t) =>
      TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: t.text);
  static TextStyle t2(AppTheme t) =>
      TextStyle(fontSize: 13, height: 1.45, color: t.text2);
  static const tabular = [FontFeature.tabularFigures()];
}

enum BtnKind { primary, secondary, plain }

/// `.btn` — primary(포인트 파랑)/secondary(card2)/plain(글자만). `small`은 `.btn.sm`.
class AppButton extends StatelessWidget {
  const AppButton(this.label,
      {super.key,
      this.onTap,
      this.kind = BtnKind.primary,
      this.icon,
      this.small = false,
      this.height,
      this.fontSize,
      this.expand = true,
      this.color});
  final String label;
  final VoidCallback? onTap;
  final BtnKind kind;
  final Ic? icon;
  final bool small;
  final double? height;
  final double? fontSize;
  final bool expand;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    final disabled = onTap == null;
    final (bg, fg) = disabled && kind != BtnKind.plain
        ? (t.card2, t.text3)
        : switch (kind) {
            BtnKind.primary => (color ?? t.accentBg, AppTheme.onAccent),
            BtnKind.secondary => (t.card2, t.text),
            BtnKind.plain => (null, t.text2),
          };
    final h = height ?? (small ? 36.0 : (kind == BtnKind.plain ? 44.0 : 48.0));
    final fs = fontSize ??
        (small ? 14.0 : (kind == BtnKind.plain ? 15.0 : 16.0));
    return PlainButton(
      onTap: onTap,
      child: Container(
        height: h,
        width: expand && !small ? double.infinity : null,
        padding: EdgeInsets.symmetric(horizontal: small ? 14 : 12),
        decoration: BoxDecoration(
            color: bg, borderRadius: BorderRadius.circular(small ? 8 : 10)),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              AppIcon(icon!, size: small ? 16 : 20, color: fg),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: fg,
                      fontSize: fs,
                      fontWeight: kind == BtnKind.plain
                          ? FontWeight.w500
                          : FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }
}

/// `.card` — 둥근 12 카드. onTap이 있으면 눌림 효과.
class AppCard extends StatelessWidget {
  const AppCard(
      {super.key,
      required this.child,
      this.padding = EdgeInsets.zero,
      this.onTap,
      this.radius = 12,
      this.color});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final double radius;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    final box = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
          color: color ?? t.card, borderRadius: BorderRadius.circular(radius)),
      child: child,
    );
    return onTap == null ? box : PlainButton(onTap: onTap, child: box);
  }
}

/// `.list` — 카드 안에 행을 쌓고 사이에 1px 선.
class AppList extends StatelessWidget {
  const AppList({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        color: t.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) Container(height: 1, color: t.line),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// `.row` — 아이콘 · 제목 · (꼬리) · (›).
class AppRow extends StatelessWidget {
  const AppRow(
      {super.key,
      this.icon,
      this.leading,
      required this.title,
      this.subtitle,
      this.trailing,
      this.chevron = false,
      this.onTap,
      this.minHeight = 52,
      this.titleStyle});
  final Ic? icon;
  final Widget? leading; // icon 대신 임의 위젯(아이콘 타일 등)
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool chevron;
  final VoidCallback? onTap;
  final double minHeight;
  final TextStyle? titleStyle;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    final row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            if (icon != null || leading != null) ...[
              leading ?? AppIcon(icon!, color: t.text2),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: titleStyle ?? AppText.t1(t)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(subtitle!, style: AppText.t2(t)),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 12), trailing!],
            if (chevron) ...[
              const SizedBox(width: 12),
              AppIcon(Ic.chevron, size: 18, color: t.text3),
            ],
          ],
        ),
      ),
    );
    return onTap == null ? row : PlainButton(onTap: onTap, child: row);
  }
}

/// `.tag` — 작은 라벨. accent면 포인트색.
class AppTag extends StatelessWidget {
  const AppTag(this.text, {super.key, this.accent = false});
  final String text;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Container(
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      alignment: Alignment.center,
      decoration: BoxDecoration(
          color: accent ? t.accentSoft : t.card2,
          borderRadius: BorderRadius.circular(5)),
      child: Text(text,
          style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: accent ? t.accent : t.text2)),
    );
  }
}

/// `.dot` — 안 읽음 점(7px, 포인트색).
class AppDot extends StatelessWidget {
  const AppDot({super.key});
  @override
  Widget build(BuildContext context) => Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(
          color: AppTheme.of(context).accent, shape: BoxShape.circle));
}

/// `.ib` — 원형 아이콘 버튼(40, lg=48). `dot`이면 우상단 점.
class IconCircle extends StatelessWidget {
  const IconCircle(this.icon,
      {super.key,
      this.onTap,
      this.dot = false,
      this.large = false,
      this.bare = false,
      this.background,
      this.iconSize,
      this.color,
      this.semanticLabel});
  final Ic icon;
  final VoidCallback? onTap;
  final bool dot;
  final bool large;
  final bool bare;
  final Color? background;
  final double? iconSize;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    final d = large ? 48.0 : 40.0;
    return Semantics(
      button: true,
      label: semanticLabel,
      child: PlainButton(
        onTap: onTap,
        child: SizedBox(
          width: d,
          height: d,
          child: Stack(
            children: [
              Container(
                decoration: BoxDecoration(
                    color: bare
                        ? null
                        : background ?? (large ? t.card2 : t.card),
                    shape: BoxShape.circle),
                alignment: Alignment.center,
                child: AppIcon(icon,
                    size: iconSize ?? (large ? 28 : 20),
                    color: color ?? (bare ? t.text2 : t.text)),
              ),
              if (dot) const Positioned(top: 8, right: 8, child: AppDot()),
            ],
          ),
        ),
      ),
    );
  }
}

/// `.tb` — 상단 텍스트 버튼(card 바탕, 36 높이). 예: "‹ 홈", 코인 칩.
class TopButton extends StatelessWidget {
  const TopButton({super.key, required this.child, this.onTap, this.leftPad = 12});
  final Widget child;
  final VoidCallback? onTap;
  final double leftPad;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return PlainButton(
      onTap: onTap,
      child: Container(
        height: 36,
        padding: EdgeInsets.only(left: leftPad, right: 12),
        decoration: BoxDecoration(
            color: t.card, borderRadius: BorderRadius.circular(8)),
        child: DefaultTextStyle.merge(
          style: TextStyle(
              color: t.text, fontSize: 14, fontWeight: FontWeight.w500),
          child: Row(mainAxisSize: MainAxisSize.min, children: [child]),
        ),
      ),
    );
  }
}

/// "‹ 홈" 같은 뒤로 버튼.
class BackTopButton extends StatelessWidget {
  const BackTopButton({super.key, this.label = '홈', this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return TopButton(
      leftPad: 6,
      onTap: onTap ?? () => Navigator.of(context).maybePop(),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        AppIcon(Ic.back, size: 18, color: t.text),
        const SizedBox(width: 6),
        Text(label),
      ]),
    );
  }
}

/// `.nav` — 44 높이 상단 바. 제목은 가운데 고정.
class AppNavBar extends StatelessWidget {
  const AppNavBar(
      {super.key, this.leading = const [], this.title, this.trailing = const []});
  final List<Widget> leading;
  final String? title;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return SizedBox(
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (title != null)
            IgnorePointer(
              child: Text(title!,
                  style: TextStyle(
                      color: t.text,
                      fontSize: 17,
                      fontWeight: FontWeight.w600)),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              for (var i = 0; i < leading.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                leading[i],
              ],
              const Spacer(),
              for (var i = 0; i < trailing.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                trailing[i],
              ],
            ]),
          ),
        ],
      ),
    );
  }
}

/// `.switch` — 50×30 토글.
class AppSwitch extends StatelessWidget {
  const AppSwitch({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Semantics(
      toggled: value,
      child: GestureDetector(
        onTap: () => onChanged(!value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 50,
          height: 30,
          padding: const EdgeInsets.all(2),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          decoration: BoxDecoration(
              color: value ? t.accentBg : t.card2,
              borderRadius: BorderRadius.circular(15)),
          child: Container(
            width: 26,
            height: 26,
            decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                      color: Color(0x40000000),
                      blurRadius: 3,
                      offset: Offset(0, 1))
                ]),
          ),
        ),
      ),
    );
  }
}

/// `.opt` — 선택 칩 줄(같은 폭, 켜진 칩은 포인트 파랑).
class OptionChips<T> extends StatelessWidget {
  const OptionChips(
      {super.key,
      required this.value,
      required this.items,
      required this.onChanged});
  final T? value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Row(
      children: [
        for (final (i, e) in items.entries.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: PlainButton(
              onTap: () => onChanged(e.key),
              child: Container(
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: e.key == value ? t.accentBg : t.card2,
                    borderRadius: BorderRadius.circular(10)),
                child: Text(e.value,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: e.key == value ? AppTheme.onAccent : t.text2)),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// `.field` — 테두리 입력칸(48 높이).
class AppField extends StatelessWidget {
  const AppField(
      {super.key,
      required this.controller,
      this.hint,
      this.onSubmitted,
      this.textCapitalization = TextCapitalization.none,
      this.keyboardType});
  final TextEditingController controller;
  final String? hint;
  final ValueChanged<String>? onSubmitted;
  final TextCapitalization textCapitalization;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
          color: t.card,
          border: Border.all(color: t.line),
          borderRadius: BorderRadius.circular(10)),
      child: TextField(
        controller: controller,
        onSubmitted: onSubmitted,
        autocorrect: false,
        textCapitalization: textCapitalization,
        keyboardType: keyboardType,
        style: TextStyle(color: t.text, fontSize: 15),
        cursorColor: t.accent,
        decoration: InputDecoration.collapsed(
            hintText: hint, hintStyle: TextStyle(color: t.text3, fontSize: 15)),
      ),
    );
  }
}

/// `.stat` — 작은 라벨(아이콘) 위에 큰 숫자.
class StatBlock extends StatelessWidget {
  const StatBlock(
      {super.key,
      this.icon,
      required this.label,
      required this.value,
      this.end = false,
      this.center = false,
      this.labelSize = 11,
      this.valueSize = 22,
      this.valueColor});
  final Ic? icon;
  final bool center;
  final double labelSize;
  final String label;
  final String value;
  final bool end;
  final double valueSize;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    final labelRow = Row(mainAxisSize: MainAxisSize.min, children: [
      if (icon != null) ...[
        AppIcon(icon!, size: 13, color: t.text3),
        const SizedBox(width: 4),
      ],
      Text(label,
          style: TextStyle(
              fontSize: labelSize, fontWeight: FontWeight.w500, color: t.text3)),
    ]);
    final valueText = Text(value,
            style: TextStyle(
                fontSize: valueSize,
                fontWeight: FontWeight.w700,
                letterSpacing: valueSize * .02,
                color: valueColor ?? t.text,
                fontFeatures: AppText.tabular));
    return Column(
      crossAxisAlignment: center
          ? CrossAxisAlignment.center
          : end
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      // 가운데 정렬(.stat center)은 값이 위, 라벨이 아래.
      children: center
          ? [valueText, const SizedBox(height: 2), labelRow]
          : [labelRow, const SizedBox(height: 2), valueText],
    );
  }
}

/// `.popup` — 가운데 팝업 카드(310 폭). 바깥은 `.popup-dim`.
class AppPopup extends StatelessWidget {
  const AppPopup({super.key, required this.children, this.width = 310});
  final List<Widget> children;
  final double width;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Center(
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          width: width,
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          decoration: BoxDecoration(
              color: t.card,
              borderRadius: BorderRadius.circular(16),
              boxShadow: t.shadow),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: children,
          ),
        ),
      ),
    );
  }

  static TextStyle title(AppTheme t) =>
      TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: t.text);
  static TextStyle body(AppTheme t) =>
      TextStyle(fontSize: 14, height: 1.5, color: t.text2);
}

/// 팝업을 dim 위에 띄운다(바깥 탭으로 닫히지 않음).
Future<T?> showAppPopup<T>(BuildContext context, WidgetBuilder builder,
    {bool dismissible = false}) {
  final t = AppTheme.of(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    barrierLabel: '닫기',
    barrierColor: t.dim,
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (ctx, _, _) => builder(ctx),
    transitionBuilder: (_, anim, _, child) => FadeTransition(
      opacity: anim,
      child: ScaleTransition(
          scale: Tween(begin: .96, end: 1.0)
              .animate(CurvedAnimation(parent: anim, curve: Curves.easeOut)),
          child: child),
    ),
  );
}

/// 화면 상단 큰 제목 + 설명(홈 등).
class ScreenHeading extends StatelessWidget {
  const ScreenHeading(this.title, {super.key, this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.6,
                color: t.text)),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(subtitle!, style: TextStyle(fontSize: 15, color: t.text2)),
        ],
      ],
    );
  }
}
