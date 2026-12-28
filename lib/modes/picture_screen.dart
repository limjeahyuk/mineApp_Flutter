import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../core/haptics.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import 'picture_puzzle.dart';
import 'picture_stages.dart';

/// 깬 번호. ponytail: 시험판이라 앱을 끄면 사라진다 — 정식으로 넣을 때 LocalStore에 저장.
final _cleared = <int>{};

/// 그림 지뢰찾기(시험판) 번호 고르기.
class PictureListScreen extends StatefulWidget {
  const PictureListScreen({super.key});

  @override
  State<PictureListScreen> createState() => _PictureListScreenState();
}

class _PictureListScreenState extends State<PictureListScreen> {
  Future<void> _open(int index) async {
    Haptics.tap();
    await Navigator.of(context)
        .push(fadeRoute<void>((_) => PictureGameScreen(index: index)));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Scaffold(
      backgroundColor: t.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
              child: _TopBar(title: '그림 지뢰찾기', subtitle: '시험판'),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  _rules(t),
                  const SizedBox(height: 16),
                  for (var i = 0; i < pictureStages.length; i++) ...[
                    _row(t, i),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _rules(AppTheme t) {
    const lines = [
      '숨은 지뢰에 모두 깃발을 꽂으면 그림이 완성돼요.',
      '깃발을 꽂으면 칸이 색칠되고 숫자가 나와요.',
      '숫자는 주변 8칸 중 안전한 칸(지뢰가 없는 칸)의 수예요.',
      '안전한 칸은 열면 ×가 표시되고 숫자는 없어요.',
      '주변 지뢰에 깃발을 다 꽂고 숫자를 누르면 나머지가 열려요.',
      '반대로 안전한 칸을 다 찾고 누르면 나머지가 색칠돼요.',
      '틀리면 목숨이 하나 줄어요. 찍지 않아도 끝까지 풀 수 있어요.',
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration:
          SmoothBox(color: t.surface, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: SfText('· $l',
                  style: TextStyle(
                      color: t.textSecondary, fontSize: 13, height: 1.35)),
            ),
        ],
      ),
    );
  }

  Widget _row(AppTheme t, int i) {
    final s = pictureStages[i];
    final done = _cleared.contains(i);
    return PlainButton(
      onTap: () => _open(i),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration:
            SmoothBox(color: t.fill, borderRadius: BorderRadius.circular(14)),
        child: Row(
          children: [
            SizedBox(
              width: 48,
              height: 48,
              child: done
                  ? CustomPaint(painter: _ArtPainter(s))
                  : Center(
                      child: SfIcon(CupertinoIcons.photo, 22, t.textTertiary)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${i + 1}번',
                      style: TextStyle(
                          color: t.text,
                          fontSize: 17,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 3),
                  Text(
                      '${s.art.length}×${s.art.first.length} · 고민할 곳 ${s.thinking}군데',
                      style: TextStyle(
                          color: t.textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w500)),
                ],
              ),
            ),
            SfIcon(CupertinoIcons.chevron_right, 13, t.textTertiary,
                bold: true),
          ],
        ),
      ),
    );
  }
}

/// 그림 지뢰찾기 한 판.
class PictureGameScreen extends StatefulWidget {
  const PictureGameScreen({super.key, required this.index});
  final int index;

  @override
  State<PictureGameScreen> createState() => _PictureGameScreenState();
}

class _PictureGameScreenState extends State<PictureGameScreen> {
  late final PictureStage stage = pictureStages[widget.index];
  late PictureGame game = PictureGame(stage.puzzle);
  final _toast = ToastController();
  final _clock = Stopwatch()..start();
  bool flagMode = true;
  int hints = 0;
  int? hintCell;

  /// 완성 애니메이션이 끝났는지 — 끝난 뒤에 그림 이름과 버튼을 보여 준다.
  bool painted = false;

  @override
  void dispose() {
    _toast.dispose();
    super.dispose();
  }

  void _restart() => setState(() {
        game = PictureGame(stage.puzzle);
        _clock.reset();
        _clock.start();
        hints = 0;
        hintCell = null;
      });

  void _touch(int i, {required bool picture}) {
    if (game.won || game.lost) return;
    if (game.solved[i]) {
      if (!game.finishAround(i)) return;
      Haptics.tap();
    } else {
      final ok = game.mark(i, picture: picture);
      if (ok) {
        picture ? Haptics.flagTap() : Haptics.tap();
      } else {
        Haptics.error();
        if (!game.lost) {
          _toast
              .show('${picture ? '안전한 칸이에요' : '지뢰예요'} · 남은 목숨 ${game.lives}개');
        }
      }
    }
    setState(() {
      if (hintCell != null && game.solved[hintCell!]) hintCell = null;
    });
    if (game.won) {
      _clock.stop();
      _toast.value = null;
      _cleared.add(widget.index);
    } else if (game.lost) {
      _clock.stop();
      _toast.value = null; // 앞서 뜬 '남은 목숨' 안내를 내린다
      _showLost();
    }
  }

  Future<void> _showLost() async {
    final again = await showAppAlert<bool>(
      context,
      title: '목숨을 다 썼어요',
      message: '처음부터 다시 풀어 볼까요?',
      actions: const [
        AlertAction('번호 고르기', false, isCancel: true),
        AlertAction('다시 하기', true),
      ],
    );
    if (!mounted) return;
    again == true ? _restart() : Navigator.of(context).pop();
  }

  void _hint() {
    Haptics.tap();
    final d = PictureSolver(game.puzzle).next(game.solved);
    if (d == null) return;
    setState(() {
      if (hintCell == null) hints++;
      hintCell = d.cells.keys.first;
    });
    _toast.show(d.level.hint, duration: const Duration(milliseconds: 2500));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Scaffold(
      backgroundColor: t.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Column(
                children: [
                  _TopBar(
                    title: '${widget.index + 1}번',
                    subtitle: '고민할 곳 ${stage.thinking}군데',
                    trailing: _hearts(t),
                  ),
                  const SizedBox(height: 12),
                  Expanded(child: Center(child: _board(t))),
                  const SizedBox(height: 12),
                  // 판이 끝나도 보드 위치가 흔들리지 않게 높이를 고정한다.
                  SizedBox(
                      height: 132,
                      child: painted
                          ? _result(t)
                          : game.won
                              ? null
                              : _controls(t)),
                ],
              ),
            ),
          ),
          ToastOverlay(
              controller: _toast,
              alignment: Alignment.topCenter,
              padding: const EdgeInsets.only(top: 64)),
        ],
      ),
    );
  }

  Widget _hearts(AppTheme t) => Semantics(
        label: '남은 목숨 ${game.lives}개',
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            for (var i = 0; i < PictureGame.maxLives; i++)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: SfIcon(
                    i < game.lives
                        ? CupertinoIcons.heart_fill
                        : CupertinoIcons.heart,
                    17,
                    i < game.lives ? AppTheme.dangerRed : t.textTertiary),
              ),
          ],
        ),
      );

  Widget _board(AppTheme t) {
    final rows = game.puzzle.rows, cols = game.puzzle.cols;
    return LayoutBuilder(builder: (context, box) {
      final byW = box.maxWidth / cols, byH = box.maxHeight / rows;
      final size = (byW < byH ? byW : byH).clamp(0.0, 40.0).floorToDouble();
      return SizedBox(
        width: size * cols,
        height: size * rows,
        child: Stack(children: [
          if (!painted)
            Column(
              children: [
                for (var r = 0; r < rows; r++)
                  Row(children: [
                    for (var c = 0; c < cols; c++) _cell(t, r * cols + c, size),
                  ]),
              ],
            ),
          if (game.won)
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: MediaQuery.of(context).disableAnimations
                  ? const Duration(milliseconds: 1)
                  : const Duration(milliseconds: 1800),
              onEnd: () {
                Haptics.success();
                setState(() => painted = true);
              },
              builder: (_, v, _) => CustomPaint(
                  size: Size(size * cols, size * rows),
                  painter: _ArtPainter(stage, v)),
            ),
        ]),
      );
    });
  }

  Widget _cell(AppTheme t, int i, double size) {
    final p = game.puzzle;
    final open = game.solved[i];

    final BoxDecoration box;
    if (!open) {
      box = BoxDecoration(
        gradient: LinearGradient(
          colors: [t.cellClosedTop, t.cellClosedBottom],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(3),
        border: i == hintCell
            ? Border.all(color: AppTheme.gold, width: 2.5)
            : Border.all(color: t.cellClosedStroke, width: 0.5),
      );
    } else {
      box = BoxDecoration(
        color: p.isPicture[i] ? AppTheme.accentBlue : t.surface,
        borderRadius: BorderRadius.circular(2),
        border: game.wrong.contains(i)
            ? Border.all(color: AppTheme.dangerRed, width: 2)
            : Border.all(color: t.cellRevealedStroke, width: 0.5),
      );
    }

    Widget? label;
    if (open && p.isPicture[i]) {
      label = Text('${p.safeCount[i]}',
          style: TextStyle(
              fontSize: size * 0.58,
              height: 1,
              fontWeight: FontWeight.w800,
              fontFamily: roundedFont,
              color: Colors.white));
    } else if (open) {
      label = SfIcon(CupertinoIcons.xmark, size * 0.3, t.textTertiary);
    }

    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        TapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
          TapGestureRecognizer.new,
          (g) => g.onTap = () => _touch(i, picture: flagMode),
        ),
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(
              duration: const Duration(milliseconds: 300)),
          (g) => g.onLongPress = () => _touch(i, picture: !flagMode),
        ),
      },
      child: Container(
        key: ValueKey('cell$i'),
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: box,
        child: label,
      ),
    );
  }

  Widget _controls(AppTheme t) {
    Widget button(IconData icon, String label, Color fill, Color color,
            VoidCallback onTap) =>
        Expanded(
          child: PlainButton(
            onTap: onTap,
            child: Container(
              height: 48,
              decoration: SmoothBox(
                  color: fill, borderRadius: BorderRadius.circular(13)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SfIcon(icon, 15, color),
                  const SizedBox(width: 7),
                  Text(label,
                      style: TextStyle(
                          color: color,
                          fontSize: 15,
                          fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ),
        );
    return Column(
      children: [
        SfText(
            '숫자 = 주변의 안전한 칸 수\n${flagMode ? '탭=깃발 · 길게=열기' : '탭=열기 · 길게=깃발'} · 숫자 탭=주변 열기',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: t.textTertiary,
                fontSize: 12,
                fontWeight: FontWeight.w500)),
        const SizedBox(height: 12),
        Row(
          children: [
            button(
                flagMode ? CupertinoIcons.flag_fill : sfHandTap,
                flagMode ? '깃발 모드' : '열기 모드',
                flagMode ? AppTheme.dangerRed : t.fill,
                flagMode ? Colors.white : t.text, () {
              Haptics.tap();
              setState(() => flagMode = !flagMode);
            }),
            const SizedBox(width: 10),
            button(CupertinoIcons.lightbulb_fill, '힌트', t.fill, t.text, _hint),
          ],
        ),
      ],
    );
  }

  Widget _result(AppTheme t) {
    final last = widget.index + 1 >= pictureStages.length;
    Widget button(String label, Color fill, Color color, VoidCallback onTap) =>
        Expanded(
          child: PlainButton(
            onTap: () {
              Haptics.tap();
              onTap();
            },
            child: Container(
              height: 48,
              alignment: Alignment.center,
              decoration: SmoothBox(
                  color: fill, borderRadius: BorderRadius.circular(13)),
              child: Text(label,
                  style: TextStyle(
                      color: color, fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ),
        );
    return Column(
      children: [
        Text('${stage.name} 완성!',
            style: TextStyle(
                color: t.text,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                fontFamily: roundedFont)),
        const SizedBox(height: 5),
        Text(
            '${timeLabel(_clock.elapsed.inSeconds)} · 실수 ${game.wrong.length}번 · 힌트 $hints번',
            style: TextStyle(
                color: t.textSecondary,
                fontSize: 14,
                fontWeight: FontWeight.w500)),
        const SizedBox(height: 14),
        Row(
          children: [
            button('번호 고르기', t.fill, t.text, () => Navigator.of(context).pop()),
            if (!last) ...[
              const SizedBox(width: 10),
              button(
                  '다음 번호',
                  AppTheme.gold,
                  Colors.black,
                  () => Navigator.of(context).pushReplacement(fadeRoute<void>(
                      (_) => PictureGameScreen(index: widget.index + 1)))),
            ],
          ],
        ),
      ],
    );
  }
}

/// 닫기 버튼 + 가운데 제목 + 오른쪽 내용.
class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, required this.subtitle, this.trailing});
  final String title, subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 84,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              label: '닫기',
              button: true,
              child: PlainButton(
                onTap: () => Navigator.of(context).pop(),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration:
                      BoxDecoration(color: t.fill, shape: BoxShape.circle),
                  child: SfIcon(CupertinoIcons.xmark, 15, t.textSecondary,
                      bold: true),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: Column(children: [
            Text(title,
                style: TextStyle(
                    color: t.text,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    fontFamily: roundedFont)),
            const SizedBox(height: 1),
            Text(subtitle,
                style: TextStyle(
                    color: t.textTertiary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600)),
          ]),
        ),
        SizedBox(width: 84, child: trailing),
      ],
    );
  }
}

/// 완성한 그림. [progress]가 0→1로 가면 왼쪽 위부터 대각선으로 칸이 톡톡 칠해진다.
class _ArtPainter extends CustomPainter {
  const _ArtPainter(this.stage, [this.progress = 1]);
  final PictureStage stage;
  final double progress;

  /// 칸 하나가 커지는 데 쓰는 시간(전체에 대한 비율).
  static const _pop = 0.25;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)));
    final rows = stage.art.length, cols = stage.art.first.length;
    final w = size.width / cols, h = size.height / rows;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final delay = (r + c) / (rows + cols - 2) * (1 - _pop);
        final t = ((progress - delay) / _pop).clamp(0.0, 1.0);
        if (t == 0) continue;
        // 칸 사이에 실금이 비치지 않게 살짝 겹쳐 그린다.
        final scale = Curves.easeOutBack.transform(t);
        canvas.drawRect(
            Rect.fromCenter(
                center: Offset((c + 0.5) * w, (r + 0.5) * h),
                width: (w + 1) * scale,
                height: (h + 1) * scale),
            Paint()
              ..color =
                  Color(picturePalette[stage.art[r][c]] ?? stage.background));
      }
    }
  }

  @override
  bool shouldRepaint(_ArtPainter old) =>
      old.stage != stage || old.progress != progress;
}
