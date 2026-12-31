import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'local_store.dart';
import 'theme.dart';

/// SwiftUI 표현 방식을 흉내 내는 공용 UI 헬퍼.
/// - `presentFullScreen`: `.fullScreenCover`
/// - `presentMediumSheet`: `.presentationDetents([.medium])` 반높이 시트
/// - `showAskSheet`: 내용 높이만큼만 올라오는 묻는 시트
/// - `PlainButton`: `.buttonStyle(.plain)` — 누르는 동안 살짝 흐려지는 버튼(물결 효과 없음)

/// 시트 뒤를 어둡게 하는 정도(iOS 시스템 값).
Color _dim(BuildContext c) => Colors.black
    .withValues(alpha: Theme.of(c).brightness == Brightness.dark ? 0.5 : 0.2);

Future<T?> presentFullScreen<T>(BuildContext context, WidgetBuilder builder) {
  return Navigator.of(context).push<T>(MaterialPageRoute<T>(
    fullscreenDialog: true,
    builder: builder,
  ));
}

/// [showAskSheet]의 버튼 — 누르면 시트가 닫히고 [value]를 돌려준다.
class SheetAction<T> {
  const SheetAction(this.label, this.value,
      {this.color, this.ink, this.icon, this.spoken});
  final String label;
  final T value;

  /// 버튼 색과 글씨 색. 없으면 회색 버튼.
  final Color? color, ink;
  final Widget? icon;

  /// 화면 읽기 기능이 읽는 이름([label]과 다를 때).
  final String? spoken;
}

/// 묻거나 알리는 바텀 시트(계정 삭제·테마 구매·공지·게임 중과 결과) — 내용만큼 올라온다.
/// 길면 화면의 80%에서 멈추고 [child]만 스크롤되며, [head]와 버튼은 늘 보인다.
/// 어두운 곳을 누르거나 아래로 끌면 null. [back]을 주면 꼭 골라야 하는 시트라 손잡이가 없고
/// 그렇게 닫히지 않으며, 안드로이드 뒤로 가기는 [back]을 고른 것으로 친다.
/// [backdrop]은 어두운 막과 시트 사이에 그린다(색종이).
Future<T?> showAskSheet<T>(
  BuildContext context, {
  Widget? head,
  required Widget child,
  required double gap,
  double bottom = 20,
  T? back,
  Widget? backdrop,
  required List<SheetAction<T>> actions,
}) =>
    Navigator.of(context).push(_AskSheetRoute<T>(
      backdrop: backdrop,
      capturedThemes: InheritedTheme.capture(
          from: context, to: Navigator.of(context).context),
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      modalBarrierColor: const Color(0x73000000),
      barrierLabel: '닫기',
      isDismissible: back == null,
      enableDrag: back == null,
      builder: (ctx) {
        final t = AppTheme.of(ctx);
        final screen = MediaQuery.sizeOf(ctx).height;
        final inset = MediaQuery.viewPaddingOf(ctx).bottom;
        final card = Container(
          margin: const EdgeInsets.all(8),
          // 낮은 가로 화면에서는 위아래 여백만 남긴다.
          constraints: BoxConstraints(
              maxHeight: screen < 500 ? screen - 16 : screen * 0.8),
          child: ClipRSuperellipse(
            borderRadius: BorderRadius.circular(32),
            child: Material(
              color: t.bg,
              child: Padding(
                // 안드로이드의 세 버튼 막대처럼 높은 막대는 버튼이 그 위로 올라오게 비킨다.
                padding: EdgeInsets.fromLTRB(
                    20, 8, 20, inset > 34 ? inset - 8 : bottom),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 36,
                      height: 5,
                      child: back != null
                          ? null
                          : DecoratedBox(
                              decoration: SmoothBox(
                                  color: t.border,
                                  borderRadius: BorderRadius.circular(3))),
                    ),
                    const SizedBox(height: 15),
                    if (head != null)
                      ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: screen * 0.35),
                        child: SingleChildScrollView(child: head),
                      ),
                    Flexible(child: SingleChildScrollView(child: child)),
                    SizedBox(height: gap),
                    Row(spacing: 10, children: [
                      for (final a in actions)
                        Expanded(child: _sheetButton(ctx, t, a)),
                    ]),
                  ],
                ),
              ),
            ),
          ),
        );
        final route = ModalRoute.of(ctx)!;
        // 판을 빠르게 누르던 손이 막 올라오는 시트를 닫지 않게, 다 올라온 뒤부터 닫힌다.
        return AnimatedBuilder(
          animation: route.animation!,
          child: card,
          builder: (_, child) => PopScope<Object?>(
            canPop: back == null && route.animation!.isCompleted,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop && back != null && route.isCurrent) {
                Navigator.of(ctx).pop(back);
              }
            },
            child: child!,
          ),
        );
      },
    ));

/// 어두운 막 위, 시트 뒤에 [backdrop]을 그리는 바텀 시트.
class _AskSheetRoute<T> extends ModalBottomSheetRoute<T> {
  _AskSheetRoute({
    required super.builder,
    this.backdrop,
    super.capturedThemes,
    required super.isScrollControlled,
    super.useSafeArea,
    super.backgroundColor,
    super.elevation,
    super.modalBarrierColor,
    super.barrierLabel,
    super.isDismissible,
    super.enableDrag,
  });
  final Widget? backdrop;

  @override
  Widget buildModalBarrier() => backdrop == null
      ? super.buildModalBarrier()
      : Stack(fit: StackFit.expand, children: [
          super.buildModalBarrier(),
          FadeTransition(
              opacity: animation!, child: IgnorePointer(child: backdrop)),
        ]);
}

Widget _sheetButton<T>(BuildContext sheet, AppTheme t, SheetAction<T> a) =>
    Semantics(
      button: true,
      child: PlainButton(
        // 닫히는 중에 또 눌러도 뒤 화면까지 닫지 않는다.
        onTap: () {
          if (ModalRoute.of(sheet)!.isCurrent) Navigator.of(sheet).pop(a.value);
        },
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.center,
          decoration: SmoothBox(
              color: a.color ?? t.fill, borderRadius: BorderRadius.circular(14)),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: [
              ?a.icon,
              Text(a.label,
                  semanticsLabel: a.spoken,
                  style: TextStyle(
                      color: a.ink ?? t.text,
                      fontSize: 16,
                      fontWeight: FontWeight.bold)),
            ]),
          ),
        ),
      ),
    );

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

/// 금색 버튼 위 글씨.
const goldInk = Color.fromRGBO(51, 33, 0, 1);

/// 줄 오른쪽의 둥근 버튼 모양(높이 36) — 상점 가격·칭호 가격.
class Pill extends StatelessWidget {
  const Pill(
      {super.key,
      required this.color,
      required this.minWidth,
      this.pad = 12,
      required this.child});
  final Color color;
  final double minWidth, pad;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        constraints: BoxConstraints(minWidth: minWidth),
        height: 36,
        padding: EdgeInsets.symmetric(horizontal: pad),
        decoration:
            SmoothBox(color: color, borderRadius: BorderRadius.circular(18)),
        child: Center(widthFactor: 1, child: child),
      );
}

/// 코인 그림 + 숫자. 기본 크기는 [Pill] 안에 넣는 가격.
class CoinLabel extends StatelessWidget {
  const CoinLabel(this.text, this.color,
      {super.key, this.icon = 15, this.gap = 5, this.size = 14});
  final String text;
  final Color color;
  final double icon, gap, size;

  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        CoinIcon(size: icon),
        SizedBox(width: gap),
        Text(text,
            style: TextStyle(
                color: color,
                fontSize: size,
                fontWeight: FontWeight.bold,
                fontFamily: roundedFont)),
      ]);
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

/// 시간 라벨 — 60초 미만은 "X초", 그 이상은 "M:SS" (Swift winTimeLabel/timeLabel).
String timeLabel(int sec) => sec < 60
    ? '$sec초'
    : '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}';

/// 이름 뒤에 붙는 '와/과' — 마지막 글자에 받침이 있으면 '과'. 숫자·영어는 읽는 소리로 고른다.
String withWa(String name) {
  if (name.isEmpty) return name;
  final last = name.toLowerCase().codeUnitAt(name.length - 1);
  final closed = last >= 0xAC00 && last <= 0xD7A3
      ? (last - 0xAC00) % 28 != 0
      : '013678lmnr'.contains(String.fromCharCode(last));
  return '$name${closed ? '과' : '와'}';
}

/// 코인이 모자랄 때 구매 창 대신 띄우는 안내.
String coinShortMessage(int cost) =>
    '코인이 ${formatNumber(cost - LocalStore.shared.coins)}개 모자라요';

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
      {super.key,
      required this.fraction,
      required this.color,
      this.track,
      this.height = 6});
  final double fraction;
  final Color color;
  final Color? track; // 막대 바탕 — 카드(t.fill) 위에서는 더 진한 색을 넘긴다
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
                    color: track ?? t.fill,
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
