import 'dart:ui' show lerpDouble;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/haptics.dart';
import '../core/theme.dart';
import '../core/ui.dart';

/// 아이템(자동깃발·확성기·레이더) 도크 — Swift `AutoFlagDock`(대전·협동·보물) +
/// ContentView 솔로 아이템 UI 이식. 보드 위 Stack에 겹쳐 쓴다(스스로 `Positioned.fill`).
/// 모든 난이도·모드: 오른쪽 가장자리 탭(서랍). 손잡이를 눌러 열고, 위아래로 드래그해 옮긴다.
/// 열면 [손잡이][상자]가 한 덩어리로 화면 오른쪽 끝에서 미끄러져 나온다.
/// `probing`이 켜지면 호출부(BoardWidget)가 보드 탭을 자동깃발(onProbe)로 보낸다.
class ItemDock extends StatefulWidget {
  const ItemDock({
    super.key,
    required this.tickets,
    required this.ticketCap,
    required this.ticketsUsed,
    required this.isPlaying,
    required this.probing,
    required this.onProbingChanged,
    this.drawerBottomPadding = 56,
    this.megaphoneTickets,
    this.megaphoneCap = 0,
    this.megaphonesUsed = 0,
    this.onMegaphone,
    this.radarTickets,
    this.radarCap = 0,
    this.radarsUsed = 0,
    this.onRadar,
    this.solo = false,
    this.drawerKey,
  });

  /// 자동깃발 — 이번 판에 더 쓸 수 있는 수, 한 판 최대, 이번 판에 쓴 수. 글은 '2 / 3'.
  /// 더 쓸 수 없을 때는 쓴 수로 까닭을 가른다: 한 판 최대를 다 썼으면 '0 / 3',
  /// 그 전에 가진 것이 떨어졌으면 '상점에서 뽑기'. 레이더·확성기도 같다.
  final int tickets;
  final int ticketCap;
  final int ticketsUsed;
  final bool isPlaying;
  final bool probing;
  final ValueChanged<bool> onProbingChanged;
  final double drawerBottomPadding;

  /// 확성기 남은 수 — null이면 확성기 항목 없음(협동 전용).
  final int? megaphoneTickets;
  final int megaphoneCap;
  final int megaphonesUsed;
  final VoidCallback? onMegaphone;

  /// 레이더 남은 수 — null이면 레이더 항목 없음(레이더를 쓰는 게임은 0개여도 보인다).
  final int? radarTickets;
  final int radarCap;
  final int radarsUsed;
  final VoidCallback? onRadar;

  /// 솔로(ContentView) 스타일 — 손잡이는 판이 진행 중이 아니어도 아이템이 남아 있으면 파란색.
  final bool solo;

  /// 화면에 보이는 덩어리(손잡이, 열렸으면 상자까지)의 자리를 알고 싶을 때.
  final GlobalKey? drawerKey;

  @override
  State<ItemDock> createState() => _ItemDockState();
}

class _ItemDockState extends State<ItemDock>
    with SingleTickerProviderStateMixin {
  bool _drawerOpen = false;
  late final AnimationController _slide = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 200));
  late final Animation<double> _shown =
      CurvedAnimation(parent: _slide, curve: Curves.easeOut);
  double _drawerOffsetY = 0; // 손잡이 세로 위치(드래그로 이동)
  double _drag = 0;

  static const _handleW = 18.0;
  static const _handleH = 84.0;
  static const _handleAccent = AppTheme.soloAccent;
  static const _itemAccent = AppTheme.itemPurple;
  static const _emptyHandle = Color(0xFF8B8C8E); // 흰 화살표가 보이는 회색
  static const _megaphoneAccent = AppTheme.gold;
  static const _radarAccent = AppTheme.radarSky;

  /// 아래로는 화면 밖으로 나가지 않는 데까지만 옮긴다.
  double get _maxDown => widget.drawerBottomPadding;

  bool get _disabled => widget.tickets <= 0 || !widget.isPlaying;
  bool get _megaphoneDisabled =>
      (widget.megaphoneTickets ?? 0) <= 0 || !widget.isPlaying;
  bool get _radarDisabled =>
      (widget.radarTickets ?? 0) <= 0 || !widget.isPlaying;
  /// 손잡이가 파란색인지(아니면 회색). 솔로는 남은 개수만 본다.
  bool get _anyItemReady =>
      (widget.solo || widget.isPlaying) &&
      (widget.tickets > 0 ||
          (widget.megaphoneTickets ?? 0) > 0 ||
          (widget.radarTickets ?? 0) > 0);

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  void _setOpen(bool open) {
    setState(() => _drawerOpen = open);
    open ? _slide.forward() : _slide.reverse();
  }

  void _toggleProbing() {
    Haptics.tap();
    if (widget.probing) {
      widget.onProbingChanged(false);
      return;
    }
    if (widget.tickets <= 0 || !widget.isPlaying) return;
    widget.onProbingChanged(true);
    _setOpen(false); // 서랍을 닫아 보드(숫자칸 선택)를 가리지 않는다
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    final limit = MediaQuery.of(context).size.height / 2 - 110;
    final y = (_drawerOffsetY + _drag).clamp(-limit, _maxDown);
    return Positioned.fill(
      child: CustomSingleChildLayout(
        delegate: _DrawerLayout(
            shown: _shown,
            centerFromBottom: widget.drawerBottomPadding - y + _handleH / 2),
        child: KeyedSubtree(
            key: widget.drawerKey, child: _edgeDrawer(t, limit)),
      ),
    );
  }

  Widget _chip(
    AppTheme t, {
    required bool dense,
    required IconData icon,
    required String title,
    required int count,
    required int cap,
    required int used,
    String? activeText,
    required Color accent,
    required bool disabled,
    bool active = false,
    required VoidCallback? onTap,
  }) {
    final empty = count <= 0 && !active;
    final toShop = empty && used < cap; // 한도가 남았는데 가진 것이 없다
    final fg = active ? Colors.white : (disabled ? t.textTertiary : t.text);
    final chip = AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: EdgeInsets.symmetric(
          horizontal: dense ? 12 : 16, vertical: dense ? 8 : 11),
      decoration: SmoothBox(
        color: active ? accent : t.fill,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(
          color: active
              ? Colors.white.withValues(alpha: 0.85)
              : accent.withValues(alpha: disabled ? 0 : 0.55),
          width: active ? 2 : 1.5,
        ),
        boxShadow: active
            ? [BoxShadow(color: accent.withValues(alpha: 0.6), blurRadius: 8)]
            : null,
      ),
      child: Row(
        children: [
          SfIcon(icon, dense ? 16 : 18, fg, bold: true),
          SizedBox(width: dense ? 6 : 8),
          // 남은 자리 전체에서 가운데 — 위아래 버튼의 가운데가 서로 맞는다.
          Expanded(
            child: Column(
              crossAxisAlignment:
                  toShop ? CrossAxisAlignment.start : CrossAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title,
                    style: TextStyle(
                        color: fg,
                        fontSize: dense ? 11 : 13,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 1),
                SfText(toShop ? '상점에서 뽑기' : activeText ?? '$count / $cap',
                    style: TextStyle(
                        color:
                            empty ? t.textSecondary : fg.withValues(alpha: 0.85),
                        fontSize: dense ? 9 : 11,
                        fontWeight: FontWeight.w500)),
              ],
            ),
          ),
        ],
      ),
    );
    // 0개면 눌러도 아무 일이 없지만, 흐리게 하지 않고 또렷하게 보여 준다.
    return empty ? chip : PlainButton(onTap: onTap, child: chip);
  }

  Widget _flagButton(AppTheme t, {required bool dense}) {
    final probing = widget.probing;
    return _chip(
      t,
      dense: dense,
      icon: CupertinoIcons.flag_fill,
      title: '자동깃발',
      count: widget.tickets,
      cap: widget.ticketCap,
      used: widget.ticketsUsed,
      activeText: probing ? '숫자칸 선택' : null,
      accent: _itemAccent,
      disabled: _disabled,
      active: probing,
      onTap: (_disabled && !probing) ? null : _toggleProbing,
    );
  }

  Widget _megaphoneButton(AppTheme t, {required bool dense}) {
    final count = widget.megaphoneTickets ?? 0;
    return _chip(
      t,
      dense: dense,
      icon: Icons.campaign,
      title: '확성기',
      count: count,
      cap: widget.megaphoneCap,
      used: widget.megaphonesUsed,
      accent: _megaphoneAccent,
      disabled: _megaphoneDisabled,
      onTap: _megaphoneDisabled
          ? null
          : () {
              Haptics.tap();
              widget.onMegaphone?.call();
              _setOpen(false);
            },
    );
  }

  Widget _radarButton(AppTheme t, {required bool dense}) {
    final count = widget.radarTickets ?? 0;
    return _chip(
      t,
      dense: dense,
      icon: CupertinoIcons.dot_radiowaves_left_right,
      title: '레이더',
      count: count,
      cap: widget.radarCap,
      used: widget.radarsUsed,
      accent: _radarAccent,
      disabled: _radarDisabled,
      onTap: _radarDisabled
          ? null
          : () {
              Haptics.tap();
              widget.onRadar?.call();
              _setOpen(false);
            },
    );
  }

  Widget _edgeDrawer(AppTheme t, double limit) {
    final probing = widget.probing;
    final handleIcon = probing
        ? CupertinoIcons.xmark
        : (_drawerOpen ? CupertinoIcons.chevron_right : CupertinoIcons.chevron_left);
    final handleColor = probing
        ? _handleAccent
        : (_anyItemReady ? _handleAccent : _emptyHandle.withValues(alpha: 0.9));
    return GestureDetector(
      onVerticalDragUpdate: (d) => setState(() => _drag += d.delta.dy),
      onVerticalDragEnd: (_) => setState(() {
        _drawerOffsetY = (_drawerOffsetY + _drag).clamp(-limit, _maxDown);
        _drag = 0;
      }),
      child: AnimatedBuilder(
        animation: _slide,
        builder: (context, _) => Stack(
          children: [
            if (_slide.isDismissed)
              const SizedBox(width: _handleW, height: _handleH)
            else
              // 손잡이가 상자의 왼쪽 테두리를 덮게 1 겹친다.
              Padding(
                  padding: const EdgeInsets.only(left: _handleW - 1),
                  child: IgnorePointer(ignoring: !_drawerOpen, child: _box(t))),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: _handleW,
              child: LayoutBuilder(
                builder: (context, c) => Center(
                  child: SizedBox(
                    height: lerpDouble(_handleH, c.maxHeight, _shown.value),
                    child: _handle(handleIcon, handleColor),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 화면 오른쪽 끝에 붙는 상자 — 모서리는 각지고 오른쪽 테두리는 없다.
  Widget _box(AppTheme t) {
    final side = BorderSide(color: t.border);
    return Container(
      constraints: const BoxConstraints(minHeight: _handleH),
      // 테두리 1을 더해 안쪽 여백이 사방 8.
      padding: const EdgeInsets.fromLTRB(7, 7, 8, 7),
      decoration: BoxDecoration(
        color: t.surface,
        border: Border(left: side, top: side, bottom: side),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 12, // SmoothBox의 8과 같은 번짐
              offset: const Offset(-2, 2))
        ],
      ),
      child: IntrinsicWidth(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _flagButton(t, dense: true),
            if (widget.megaphoneTickets != null) ...[
              const SizedBox(height: 6),
              _megaphoneButton(t, dense: true),
            ],
            if (widget.radarTickets != null) ...[
              const SizedBox(height: 6),
              _radarButton(t, dense: true),
            ],
          ],
        ),
      ),
    );
  }

  /// 가장자리 손잡이 — 발동 중이면 취소, 아니면 서랍 열고닫기.
  Widget _handle(IconData icon, Color color) {
    final probing = widget.probing;
    return Semantics(
      container: true,
      button: true,
      label: probing
          ? '취소'
          : (_drawerOpen ? '아이템 서랍 닫기' : '아이템 서랍 열기'),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Haptics.tap();
          if (probing) {
            widget.onProbingChanged(false);
          } else {
            _setOpen(!_drawerOpen);
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          decoration: SmoothBox(
            color: color,
            borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(12), bottomLeft: Radius.circular(12)),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 4,
                  offset: const Offset(-2, 0))
            ],
          ),
          child: Center(
            child: SfIcon(icon, widget.solo ? 12 : 13, Colors.white, bold: true),
          ),
        ),
      ),
    );
  }
}

/// 덩어리의 자리 — 닫히면 손잡이만, 열리면 상자까지 화면 안으로 들어온다.
/// 닫힌 손잡이의 가운데 높이를 지키되, 열린 상자가 위아래로 넘치지 않게 한다.
class _DrawerLayout extends SingleChildLayoutDelegate {
  _DrawerLayout({required this.shown, required this.centerFromBottom})
      : super(relayout: shown);
  final Animation<double> shown;
  final double centerFromBottom;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final top = size.height - centerFromBottom - childSize.height / 2;
    return Offset(
        size.width -
            lerpDouble(_ItemDockState._handleW, childSize.width, shown.value)!,
        top.clamp(0.0, (size.height - childSize.height).clamp(0.0, size.height)));
  }

  @override
  bool shouldRelayout(_DrawerLayout old) =>
      old.shown != shown || old.centerFromBottom != centerFromBottom;
}
