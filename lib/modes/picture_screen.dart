import 'dart:convert';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../core/board.dart';
import '../core/haptics.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../game/game_header.dart';
import 'picture_puzzle.dart';
import 'picture_stages.dart';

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
      '숫자는 모두 주변 8칸에 있는 지뢰의 수예요.',
      '연 칸에도, 꽂은 깃발에도 숫자가 나와요.',
      '지뢰를 열면 목숨이 하나 줄어요.',
      '깃발은 잘못 꽂아도 목숨이 줄지 않아요. 대신 알려 주지도 않아요.',
      '숫자나 깃발을 누르면 주변 3×3이 노래지고, 깃발을 뺀 남은 지뢰 수가 나와요.',
      '고른 숫자를 한 번 더 누르면 주변이 정리되고, 깃발이면 빠져요.',
      '남은 수가 0보다 작으면 어딘가 잘못 꽂은 깃발이 있는 거예요.',
      '안전한 칸을 다 열면 그림이 완성돼요. 찍지 않아도 끝까지 풀 수 있어요.',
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
    final done = LocalStore.shared.clearedPictures.contains(s.name);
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
                      '${s.art.length}×${s.art.first.length} · 고민할 곳 ${s.thinking}군데'
                      '${LocalStore.shared.pictureSave(s.name) == null ? '' : ' · 푸는 중'}',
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

class _PictureGameScreenState extends State<PictureGameScreen>
    with SingleTickerProviderStateMixin {
  late final PictureStage stage = pictureStages[widget.index];
  late PictureGame game = PictureGame(stage.puzzle);
  final _toast = ToastController();
  final _view = TransformationController();
  bool _focused = false;

  /// 확대 버튼을 눌렀을 때 부드럽게 커지고 작아진다(핀치로 바뀐 값도 버튼에 반영).
  late final AnimationController _zoomAnim;
  Matrix4Tween _zoomTween = Matrix4Tween();
  bool zoomed = false;

  /// 판이 놓인 자리의 크기와 칸 크기(확대 전).
  Size _viewSize = Size.zero;
  double _cellSize = 0;
  final _clock = Stopwatch()..start();

  /// 이어서 푸는 판이면 지난번까지 걸린 시간(초).
  int _earlier = 0;
  final _everySecond = Stream<void>.periodic(const Duration(seconds: 1));
  bool flagMode = true; // 첫 칸이 이미 열려 있어 깃발부터 꽂는다

  /// 들여다보는 숫자(주변 3×3이 노래진다)와, 그 전에 보던 숫자.
  int? selected, _before;

  /// 완성 애니메이션이 끝났는지 — 끝난 뒤에 그림 이름과 버튼을 보여 준다.
  bool painted = false;

  int get _seconds => _earlier + _clock.elapsed.inSeconds;

  @override
  void initState() {
    super.initState();
    _zoomAnim = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 250))
      ..addListener(() => _view.value =
          _zoomTween.transform(Curves.easeInOut.transform(_zoomAnim.value)));
    final json = LocalStore.shared.pictureSave(stage.name);
    if (json == null) return;
    final save = jsonDecode(json) as Map<String, dynamic>;
    if (!game.restore(save)) return;
    _earlier = save['seconds'] as int;
    WidgetsBinding.instance.addPostFrameCallback((_) => _askResume());
  }

  Future<void> _askResume() async {
    _clock.stop();
    final fresh = await showAppAlert<bool>(
      context,
      title: '이어서 풀까요?',
      message: '풀던 판이 남아 있어요.',
      actions: const [
        AlertAction('처음부터', true),
        AlertAction('이어하기', false),
      ],
    );
    if (!mounted) return;
    fresh == true ? _restart() : _clock.start();
  }

  /// 한 수 둘 때마다 저장한다 — 앱이 갑자기 꺼져도 남는다. 끝난 판은 지운다.
  void _save() => LocalStore.shared.setPictureSave(
      stage.name,
      game.won || game.lost
          ? null
          : jsonEncode({...game.toJson(), 'seconds': _seconds}));

  @override
  void dispose() {
    _toast.dispose();
    _zoomAnim.dispose();
    _view.dispose();
    super.dispose();
  }

  void _restart() => setState(() {
        game = PictureGame(stage.puzzle);
        LocalStore.shared.setPictureSave(stage.name, null);
        _earlier = 0;
        _clock.reset();
        _clock.start();
        selected = _before = null;
        flagMode = true;
        painted = _focused = false;
      });

  /// 얼굴 버튼. 오래 푼 판이 실수로 날아가지 않게 손댄 판이면 한 번 묻는다.
  Future<void> _tapFace() async {
    if (LocalStore.shared.pictureSave(stage.name) != null) {
      final fresh = await showAppAlert<bool>(
        context,
        title: '처음부터 다시 풀까요?',
        message: '지금까지 푼 것이 지워져요.',
        actions: const [
          AlertAction('취소', false, isCancel: true),
          AlertAction('다시 풀기', true, destructive: true),
        ],
      );
      if (fresh != true || !mounted) return;
    }
    _restart();
  }

  void _syncZoom() {
    final z = _view.value.getMaxScaleOnAxis() > 1.02;
    if (mounted && z != zoomed) setState(() => zoomed = z);
  }

  void _toggleZoom() {
    final p = game.puzzle;
    setState(() => zoomed = !zoomed);
    _zoomTween = Matrix4Tween(
        begin: _view.value.clone(),
        end: zoomed
            ? _focusOn(selected ?? p.rows ~/ 2 * p.cols + p.cols ~/ 2, 2.5)
            : Matrix4.identity());
    _zoomAnim.forward(from: 0);
  }

  /// 숫자(깃발 포함)는 한 번 누르면 들여다보기만 하고, 한 번 더 누르면 깃발은 빼고 숫자는
  /// 주변을 정리한다. 들여다보는 동안 3×3 안에 깃발을 꽂거나 빼면 남은 수가 바로 바뀐다.
  void _tap(int i) {
    if (game.won || game.lost) return;
    if (!game.showsNumber(i)) {
      _act(i, flag: flagMode);
      return;
    }
    final blank = !game.isFlag(i) && game.puzzle.mineCount[i] == 0;
    if (selected != i && !blank) {
      Haptics.tap();
      setState(() {
        _before = selected;
        selected = i;
      });
      return;
    }
    final unflag = game.flags.contains(i);
    if (!_act(i, flag: unflag)) {
      setState(() => selected = null);
    } else if (unflag) {
      // 깃발을 빼면 보던 숫자로 돌아가 남은 수가 바뀐 걸 보여 준다.
      final b = _before;
      setState(() => selected =
          b != null && game.showsNumber(b) && _near(b, i) ? b : null);
    }
  }

  void _longPress(int i) => _act(i, flag: !game.showsNumber(i) && !flagMode);

  bool _near(int center, int i) =>
      center == i || game.puzzle.neighbors[center].contains(i);

  /// 바뀐 것이 있으면 true.
  bool _act(int i, {required bool flag}) {
    final move = game.press(i, flag: flag);
    switch (move) {
      case PictureMove.none:
        return false;
      case PictureMove.opened || PictureMove.unflagged:
        Haptics.tap();
      case PictureMove.flagged:
        Haptics.flagTap();
      case PictureMove.exploded:
        Haptics.error();
        if (!game.lost) _toast.show('지뢰가 터졌어요 · 남은 목숨 ${game.lives}개');
      case PictureMove.outOfFlags:
        Haptics.error();
        _toast.show('깃발이 모자라요. 잘못 꽂은 깃발이 있어요');
        return true;
    }
    setState(() {
      final s = selected;
      if (game.won || (s != null && !_near(s, i))) selected = null;
    });
    _save();
    if (game.won) {
      _clock.stop();
      _toast.value = null;
      LocalStore.shared.markPictureCleared(stage.name);
      _zoomAnim.stop();
      _view.value = Matrix4.identity(); // 확대를 풀어 그림 전체를 보여 준다
      _syncZoom();
    } else if (game.lost) {
      _clock.stop();
      _toast.value = null; // 앞서 뜬 '남은 목숨' 안내를 내린다
      _showLost();
    } else if (move == PictureMove.flagged && game.flagsLeft == 0) {
      _toast.show('깃발을 다 썼는데 그림이 안 나왔어요. 잘못 꽂은 깃발이 있어요',
          duration: const Duration(milliseconds: 2500));
    }
    return true;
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
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
              child: Column(
                children: [
                  _TopBar(
                    title: '${widget.index + 1}번',
                    subtitle: '고민할 곳 ${stage.thinking}군데',
                    trailing: _hearts(t),
                  ),
                  const SizedBox(height: 12),
                  _header(),
                  const SizedBox(height: 12),
                  Expanded(child: _board(t)),
                  const SizedBox(height: 12),
                  // 판이 끝나도 보드 위치가 흔들리지 않게 높이를 고정한다.
                  SizedBox(
                      height: 132,
                      child: painted
                          ? _result(t)
                          : game.won
                              ? null
                              : _guide(t)),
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

  /// 솔로와 같은 헤더: 남은 깃발 · 확대 · 얼굴(다시 풀기) · 깃발 모드 · 시간.
  Widget _header() => Row(
        children: [
          LedCounter('${game.flagsLeft}'.padLeft(3, '0')),
          const Spacer(),
          HeaderToggle(
              on: zoomed,
              icon: zoomed ? CupertinoIcons.zoom_out : CupertinoIcons.zoom_in,
              label: zoomed ? '확대 끄기' : '확대 보기',
              pt: 20,
              width: 50,
              height: 50,
              onFill: AppTheme.accentBlue,
              onStroke: const Color.fromRGBO(115, 166, 255, 1),
              onTap: _toggleZoom),
          const SizedBox(width: 12),
          FaceButton(
              game.won
                  ? '😎'
                  : game.lost
                      ? '😵'
                      : '🙂',
              onTap: _tapFace),
          const SizedBox(width: 12),
          HeaderToggle(
              on: flagMode,
              icon: CupertinoIcons.flag_fill,
              label: flagMode ? '깃발 모드 켜짐' : '깃발 모드 꺼짐',
              pt: 22,
              width: 50,
              height: 50,
              glow: true,
              onFill: AppTheme.dangerRed,
              onStroke: const Color.fromRGBO(255, 140, 115, 1),
              onTap: () => setState(() => flagMode = !flagMode)),
          const Spacer(),
          StreamBuilder<void>(
              stream: _everySecond,
              builder: (_, _) =>
                  LedCounter(Difficulty.expert.formatTimer(_seconds))),
        ],
      );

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

  /// [at] 칸이 가운데 오도록 [zoom]배로 확대한 화면. 판 자리 밖은 보이지 않게 막는다.
  Matrix4 _focusOn(int at, double zoom) {
    final p = game.puzzle;
    double shift(double view, int count, int at) =>
        (view / 2 - zoom * (view / 2 + (at + 0.5 - count / 2) * _cellSize))
            .clamp(view * (1 - zoom), 0);
    return Matrix4.identity()
      ..translateByDouble(shift(_viewSize.width, p.cols, at % p.cols),
          shift(_viewSize.height, p.rows, at ~/ p.cols), 0, 1)
      ..scaleByDouble(zoom, zoom, 1, 1);
  }

  Widget _board(AppTheme t) {
    final rows = game.puzzle.rows, cols = game.puzzle.cols;
    return LayoutBuilder(builder: (context, box) {
      final byW = box.maxWidth / cols, byH = box.maxHeight / rows;
      final size = (byW < byH ? byW : byH).clamp(0.0, 40.0).floorToDouble();
      final board = SizedBox(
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
          if (selected case final s?) _around3x3(t, s, size),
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
      if (!_focused) {
        _focused = true;
        _viewSize = box.biggest;
        _cellSize = size;
        // 칸이 작은 큰 판은 시작 칸 둘레를 누르기 좋은 크기로 확대해서 연다.
        _view.value = _focusOn(game.puzzle.start, size < 20 ? 30 / size : 1);
        WidgetsBinding.instance.addPostFrameCallback((_) => _syncZoom());
      }
      // 큰 판은 칸이 작아서 두 손가락으로 확대할 수 있게 한다.
      return InteractiveViewer(
        transformationController: _view,
        maxScale: 4,
        onInteractionStart: (_) => _zoomAnim.stop(),
        onInteractionEnd: (_) => _syncZoom(),
        child:
            SizedBox.fromSize(size: box.biggest, child: Center(child: board)),
      );
    });
  }

  /// 들여다보는 숫자 주변 3×3을 옅은 노란색으로 덮는다. 판 가장자리에서는 잘린 만큼만.
  Widget _around3x3(AppTheme t, int i, double size) {
    final p = game.puzzle, r = i ~/ p.cols, c = i % p.cols;
    final left = max(c - 1, 0), top = max(r - 1, 0);
    return Positioned(
      left: left * size,
      top: top * size,
      width: (min(c + 1, p.cols - 1) - left + 1) * size,
      height: (min(r + 1, p.rows - 1) - top + 1) * size,
      child: IgnorePointer(
          child: ColoredBox(
              color: AppTheme.gold.withValues(alpha: t.dark ? 0.12 : 0.22))),
    );
  }

  /// 작은 칸은 확대해서 보므로 선도 그만큼 가늘게 그린다.
  double _lineScale(double size) => min(1, size / 25);

  Widget _cell(AppTheme t, int i, double size) {
    final p = game.puzzle;
    final flag = game.isFlag(i), open = game.showsNumber(i);
    final focus = i == selected;
    final k = _lineScale(size);
    final n = focus ? game.remaining(i) : p.mineCount[i];

    final BoxDecoration box;
    if (!open) {
      box = BoxDecoration(
        color: Color.lerp(t.cellClosedTop, t.cellClosedBottom, 0.5),
        borderRadius: BorderRadius.circular(2 * k),
        border: Border.all(color: t.cellClosedBottom, width: 0.5 * k),
      );
    } else {
      box = BoxDecoration(
        color: focus
            ? (n < 0
                ? AppTheme.dangerRed
                // 어두운 화면에서는 노란색이 너무 튀어서 가라앉힌다.
                : t.dark
                    ? Color.lerp(AppTheme.gold, Colors.black, 0.3)
                    : AppTheme.gold)
            : flag
                ? AppTheme.accentBlue
                : t.surface,
        borderRadius: BorderRadius.circular(2 * k),
        border: game.exploded.contains(i)
            ? Border.all(color: AppTheme.dangerRed, width: 2 * k)
            : Border.all(color: t.cellClosedBottom, width: 0.5 * k),
      );
    }

    Widget? label;
    if (flag || focus || (open && n > 0)) {
      label = Text('$n',
          style: TextStyle(
              fontSize: size * 0.58,
              height: 1,
              fontWeight: FontWeight.w800,
              fontFamily: roundedFont,
              color: focus
                  ? (n < 0 ? Colors.white : Colors.black)
                  : flag
                      ? Colors.white
                      : minesweeperNumberColor(n, t.dark)));
    }
    if (flag) {
      label = Stack(alignment: Alignment.center, children: [
        SfIcon(
            CupertinoIcons.flag_fill,
            size * 0.66,
            (focus ? Colors.black : Colors.white)
                .withValues(alpha: focus ? 0.2 : 0.35)),
        label!,
      ]);
    }

    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        TapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
          TapGestureRecognizer.new,
          (g) => g.onTap = () => _tap(i),
        ),
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(
              duration: const Duration(milliseconds: 300)),
          (g) => g.onLongPress = () => _longPress(i),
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

  /// 아래 두 줄 안내 — 들여다보는 숫자가 있으면 그 셈을 보여 준다.
  Widget _guide(AppTheme t) {
    final String text;
    if (selected case final s?) {
      final n = game.puzzle.mineCount[s], left = game.remaining(s);
      text = '숫자 $n - 주변 깃발 ${n - left}개 = '
          '${left < 0 ? '깃발이 ${-left}개 많아요' : '남은 지뢰 $left개'}\n'
          '${game.flags.contains(s) ? '한 번 더 탭: 깃발 빼기 · 길게 누르기: 주변 정리' : '한 번 더 탭: 주변 정리'}';
    } else {
      text =
          '${flagMode ? '🚩 깃발 모드 · 탭: 깃발 꽂기 · 길게 누르기: 칸 열기' : '탭: 칸 열기 · 길게 누르기: 깃발'}\n'
          '숫자 탭: 주변 보기';
    }
    return Align(
      alignment: Alignment.bottomCenter,
      child: SfText(text,
          textAlign: TextAlign.center,
          style: TextStyle(
              color: t.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w500)),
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
        Text('${timeLabel(_seconds)} · 실수 ${game.mistakes}번',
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
