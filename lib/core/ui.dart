import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// SwiftUI 표현 방식을 흉내 내는 공용 UI 헬퍼.
/// - `presentSheet`: `.sheet` (iOS 26 모양 시트, 아래로 끌어 닫기)
/// - `presentFullScreen`: `.fullScreenCover`
/// - `presentMediumSheet`: `.presentationDetents([.medium])` 반높이 시트
/// - `PlainButton`: `.buttonStyle(.plain)` — 누르는 동안 살짝 흐려지는 버튼(물결 효과 없음)
/// - `SheetScaffold`: 시트 안의 `NavigationStack` + inline 제목 + 우상단 "닫기"

/// 시트 뒤를 어둡게 하는 정도(iOS 시스템 값).
Color _dim(BuildContext c) => Colors.black
    .withValues(alpha: Theme.of(c).brightness == Brightness.dark ? 0.5 : 0.2);

/// 상태바 바로 아래부터 화면 끝까지 차는 iOS 26 모양 시트.
Future<T?> presentSheet<T>(BuildContext context, WidgetBuilder builder) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    barrierColor: _dim(context),
    constraints: const BoxConstraints(),
    builder: (ctx) => ClipRSuperellipse(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(38)),
      child: SizedBox(
          width: double.infinity, height: double.infinity, child: builder(ctx)),
    ),
  );
}

Future<T?> presentFullScreen<T>(BuildContext context, WidgetBuilder builder) {
  return Navigator.of(context).push<T>(MaterialPageRoute<T>(
    fullscreenDialog: true,
    builder: builder,
  ));
}

/// 반높이(medium) 시트 + 드래그 인디케이터 — 화면 가장자리에서 8pt 떠 있는 카드(iOS 26).
Future<T?> presentMediumSheet<T>(BuildContext context, WidgetBuilder builder) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    barrierColor: _dim(context),
    builder: (ctx) {
      final t = AppTheme.of(ctx);
      final mq = MediaQuery.of(ctx);
      final height = mq.size.height * 0.516;
      return Padding(
        // 키보드가 올라오면 시트를 그만큼 위로 밀어 올린다.
        padding: EdgeInsets.fromLTRB(8, 0, 8, 8 + mq.viewInsets.bottom),
        child: ClipRSuperellipse(
          borderRadius: const BorderRadius.vertical(
              top: Radius.circular(36), bottom: Radius.circular(50)),
          child: Material(
            color: t.surface,
            child: SizedBox(
              height: height,
              child: Stack(
                children: [
                  // iOS 26은 떠 있는 시트의 내용을 화면 폭으로 배치한 뒤 시트 폭에 맞춰 축소한다.
                  Positioned.fill(
                    child: FittedBox(
                      child: SizedBox(
                        width: mq.size.width,
                        height: height * mq.size.width / (mq.size.width - 16),
                        child: builder(ctx),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 5,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        width: 57,
                        height: 5,
                        decoration: SmoothBox(
                            color: const Color(0xFF636366),
                            borderRadius: BorderRadius.circular(3)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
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
            height: 70,
            child: Stack(
              alignment: const Alignment(0, 0.12),
              children: [
                Text(title,
                    style: TextStyle(
                        color: t.text,
                        fontSize: 17,
                        fontWeight: FontWeight.w600)),
                if (leading != null)
                  Positioned(left: 8, child: leading!),
                Positioned(
                  right: 16,
                  top: 16,
                  child: PlainButton(
                    onTap: onClose ?? () => Navigator.of(context).maybePop(),
                    child: GlassCapsule(
                      child: Text(closeLabel,
                          style: TextStyle(color: t.text, fontSize: 17)),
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

/// iOS 26 툴바 버튼의 유리 캡슐(높이 44).
class GlassCapsule extends StatelessWidget {
  const GlassCapsule({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: SmoothBox(
        color: t.dark ? const Color(0xFF383838) : const Color(0xFFFAFAFA),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
            color: t.dark ? const Color(0xFF474747) : const Color(0xFFDADADA),
            width: 0.7),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: t.dark ? 0.2 : 0.05),
              blurRadius: 10)
        ],
      ),
      child: Center(widthFactor: 1, child: child),
    );
  }
}

/// 판에서 쓰는 길게 누르기. 기본 인식기는 누름을 '처리한' 때부터 시간을 재서, 앱이 잠깐 멈춘
/// 사이에 길게 눌렀다 떼면 둘을 한꺼번에 처리하며 탭으로 여긴다(탭과 길게의 동작이 반대라 엉뚱한
/// 일이 된다). 손가락이 실제로 닿아 있던 시간이 길면 뗄 때라도 길게 누르기로 처리한다.
class HoldGestureRecognizer extends LongPressGestureRecognizer {
  HoldGestureRecognizer({required Duration super.duration});

  Duration? _downAt;

  @override
  void didExceedDeadline() {
    _downAt = null;
    super.didExceedDeadline();
  }

  @override
  void handlePrimaryPointer(PointerEvent event) {
    if (event is PointerDownEvent) _downAt = event.timeStamp;
    if (event is PointerUpEvent) {
      final downAt = _downAt;
      if (downAt != null && event.timeStamp - downAt >= deadline!) {
        didExceedDeadline();
      }
    }
    super.handlePrimaryPointer(event);
  }
}

/// `.buttonStyle(.plain)` 버튼 — 누르는 동안 흐려진다. 비활성(onTap==null)이면 반투명.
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
        opacity: !_enabled ? 0.5 : _down ? 0.55 : 1,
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
      decoration: SmoothBox(
        color: Colors.black.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(100),
      ),
      child: SfText(message,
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
    _timer?.cancel();
    _timer = Timer(duration, () => value = null);
  }

  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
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
        // iOS(SwiftUI role: .cancel)처럼 취소는 두 개면 왼쪽, 세 개 이상(세로 배열)이면 맨 아래.
        for (final a in [
          if (actions.length < 3) ...actions.where((a) => a.isCancel),
          ...actions.where((a) => !a.isCancel),
          if (actions.length >= 3) ...actions.where((a) => a.isCancel),
        ])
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

/// SwiftUI `Picker(.segmented)` — iOS 26 캡슐 세그먼트 컨트롤(높이 32).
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
    final index = items.keys.toList().indexOf(value);
    return Container(
      height: 32,
      padding: const EdgeInsets.all(2),
      decoration: SmoothBox(
          color: t.dark
              ? const Color(0xFF323235)
              : const Color(0xFF767680).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(16)),
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            alignment: Alignment(
                items.length < 2 ? 0 : index * 2 / (items.length - 1) - 1, 0),
            child: FractionallySizedBox(
              widthFactor: 1 / items.length,
              heightFactor: 1,
              child: DecoratedBox(
                  decoration: SmoothBox(
                      color: t.dark ? const Color(0xFF69696F) : Colors.white,
                      borderRadius: BorderRadius.circular(14))),
            ),
          ),
          Row(children: [
            for (final e in items.entries)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: e.key == value,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: e.key == value ? null : () => onChanged(e.key),
                    child: Center(
                      child: SfText(e.value,
                          style: TextStyle(
                              color: t.text,
                              fontSize: 13,
                              fontWeight: e.key == value
                                  ? FontWeight.w600
                                  : FontWeight.w500)),
                    ),
                  ),
                ),
              ),
          ]),
        ],
      ),
    );
  }
}

/// SwiftUI `Toggle` — iOS 26 모양의 넓은 스위치(63×28).
class AppSwitch extends StatelessWidget {
  const AppSwitch(
      {super.key,
      required this.value,
      required this.color,
      required this.onChanged});
  final bool value;
  final Color color;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Semantics(
      enabled: true, // 없으면 VoiceOver가 '비활성'으로 읽는다
      toggled: value,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 63,
          height: 28,
          padding: const EdgeInsets.all(2),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          decoration: SmoothBox(
              color: value
                  ? color
                  : t.dark
                      ? const Color(0xFF636366)
                      : const Color(0xFFB7B7B9),
              borderRadius: BorderRadius.circular(14)),
          child: Container(
            width: 37,
            height: 24,
            decoration: SmoothBox(
                color: Colors.white, borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ),
    );
  }
}

/// 얇은 캡슐 진행 바(Swift progressBar).
class CapsuleProgress extends StatelessWidget {
  const CapsuleProgress(
      {super.key, required this.fraction, required this.color, this.height = 6});
  final double fraction;
  final Color color;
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
                decoration: SmoothBox(
                    color: t.fill,
                    borderRadius: BorderRadius.circular(height))),
            Container(
              width: c.maxWidth * fraction.clamp(0.0, 1.0),
              decoration: SmoothBox(
                  color: color, borderRadius: BorderRadius.circular(height)),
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
