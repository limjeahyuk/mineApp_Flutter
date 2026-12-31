import 'dart:convert';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../core/board.dart';
import '../core/haptics.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../game/result_popup.dart';
import '../game/game_header.dart';
import '../game/item_dock.dart';
import 'picture_puzzle.dart';
import 'picture_stages.dart';

/// 그림 지뢰찾기 시험판을 보일지 — 스토어용 릴리스 빌드에는 보이지 않는다(홈 카드·가이드 공용).
/// TestFlight 시험판만 `--dart-define=PICTURE_TRIAL=true`로 켠다.
const showPictureTrial =
    !kReleaseMode || bool.fromEnvironment('PICTURE_TRIAL');

/// 그림 지뢰찾기(시험판) 번호 고르기 — 위는 고른 번호의 그림 액자, 아래는 번호판.
/// 안 푼 그림은 모양도 이름도 드러내지 않는다(화면 읽어 주기 포함).
class PictureListScreen extends StatefulWidget {
  const PictureListScreen({super.key});

  @override
  State<PictureListScreen> createState() => _PictureListScreenState();
}

class _PictureListScreenState extends State<PictureListScreen> {
  static const _cols = 6, _perPage = _cols * 3;

  PageController? _pages;
  bool _current = false;
  int _selected = 0, _page = 0;
  Set<String> _cleared = const {};

  /// 푸는 중인 판의 진행(0~1). 저장된 판은 돌아올 때마다 한 번만 읽는다.
  final _progress = <int, double?>{};

  /// 게임 화면이 '다음 번호'로 바뀌면 처음 push의 기다림은 그때 끝난다. 그래서 이 화면이
  /// 다시 맨 위가 되는 순간을 보고 읽는다.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.isCurrentOf(context) ?? true;
    if (current && !_current) _load();
    _current = current;
  }

  void _load() {
    final store = LocalStore.shared, last = store.lastPicture;
    _cleared = store.clearedPictures;
    _progress.clear();
    _selected = max(0, pictureStages.indexWhere((s) => s.id == last));
    _page = _selected ~/ _perPage;
    if (_pages == null) {
      _pages = PageController(initialPage: _page);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_pages!.hasClients) _pages!.jumpToPage(_page);
      });
    }
  }

  @override
  void dispose() {
    _pages?.dispose();
    super.dispose();
  }

  bool _done(int i) => _cleared.contains(pictureStages[i].id);

  /// 푸는 중이면 열었거나 깃발을 꽂은 칸의 비율, 아니면 null.
  double? _progressOf(int i) => _progress.putIfAbsent(i, () {
        final stage = pictureStages[i];
        final json = LocalStore.shared.pictureSave(stage.id);
        if (json == null || _done(i)) return null;
        final game = PictureGame(stage.puzzle), n = game.puzzle.length;
        if (!game.restore(jsonDecode(json))) return null; // 판이 바뀐 옛 저장
        return [for (var c = 0; c < n; c++) c]
                .where((c) => !game.isClosed(c))
                .length /
            n;
      });

  /// 노란 버튼이 열 번호: 안 푼 번호면 그 번호, 푼 번호면 그 뒤(없으면 맨 앞)의 안 푼 번호.
  int? get _next {
    final n = pictureStages.length;
    for (var k = 0; k < n; k++) {
      final i = (_selected + k) % n;
      if (!_done(i)) return i;
    }
    return null;
  }

  void _open(int index) {
    Haptics.tap();
    Navigator.of(context)
        .push(fadeRoute<void>((_) => PictureGameScreen(index: index)));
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
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: TopBar(
                  title: '지뢰 그림찾기',
                  backLabel: '닫기',
                  onBack: () => Navigator.of(context).pop()),
            ),
            Expanded(child: LayoutBuilder(builder: (context, box) {
              // 번호판은 402 폭에서 칸 50·사이 12, 좁으면 칸을 줄인다.
              final pitch = min(62.0, (box.maxWidth - 28) / _cols);
              final label = MediaQuery.textScalerOf(context).scale(14);
              final grid = 3 * (label + 3 + pitch - 12) + 2 * 11 + 3;
              // 낮은 화면은 액자를 줄이고, 그래도 모자라면 스크롤된다.
              final frame =
                  (box.maxHeight - grid - 142).clamp(130.0, 312.0);
              return SingleChildScrollView(
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    _frame(t, min(320, box.maxWidth - 40), frame),
                    const SizedBox(height: 16),
                    Center(
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 402),
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: _actions(t),
                      ),
                    ),
                    const SizedBox(height: 32),
                    SizedBox(
                      height: grid,
                      child: PageView.builder(
                        controller: _pages,
                        itemCount: (pictureStages.length / _perPage).ceil(),
                        onPageChanged: (p) => setState(() => _page = p),
                        itemBuilder: (_, p) => _numbers(t, p, pitch, label),
                      ),
                    ),
                    const SizedBox(height: 22),
                    _dots(t),
                    const SizedBox(height: 12),
                  ],
                ),
              );
            })),
          ],
        ),
      ),
    );
  }

  /// 고른 번호의 그림 액자.
  Widget _frame(AppTheme t, double width, double height) {
    final stage = pictureStages[_selected];
    final cols = stage.art.first.length, rows = stage.art.length;
    final size = '$cols×$rows칸', progress = _progressOf(_selected);
    final done = _done(_selected);
    final small = TextStyle(
        color: t.textSecondary, fontSize: 15, fontWeight: FontWeight.w500);
    return Semantics(
      container: true,
      label: done
          ? '${stage.name} 그림'
          : '${progress == null ? '아직 안 푼 그림' : '푸는 중인 그림'}, $size',
      excludeSemantics: true,
      child: Container(
        width: width,
        height: height,
        padding: const EdgeInsets.all(16),
        alignment: Alignment.center,
        decoration: SmoothBox(
          color: t.cellOpen, // 그림의 바탕과 같은 색
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [
            BoxShadow(
                color: Color(0x1A000000), blurRadius: 14, offset: Offset(0, 3))
          ],
        ),
        child: done
            ? AspectRatio(
                aspectRatio: cols / rows,
                child: CustomPaint(painter: _ArtPainter(t, stage)))
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('?',
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                              color: t.border,
                              fontSize: 112,
                              height: 1.2,
                              fontWeight: FontWeight.w800,
                              fontFamily: roundedFont)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (progress != null) ...[
                    _bar(t.fill, progress, const Size(140, 8)),
                    const SizedBox(height: 12),
                  ],
                  FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(progress == null ? size : '푸는 중 · $size',
                          style: small)),
                ],
              ),
      ),
    );
  }

  Widget _bar(Color track, double value, Size size) => ClipRRect(
        borderRadius: BorderRadius.circular(size.height / 2),
        child: Container(
          width: size.width,
          height: size.height,
          color: track,
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
              widthFactor: value,
              heightFactor: 1,
              child: const ColoredBox(color: AppTheme.gold)),
        ),
      );

  /// 액자 아래 줄 — 번호(푼 것만 이름도)와 풀기 버튼.
  Widget _actions(AppTheme t) {
    final done = _done(_selected), next = _next;
    Widget button(String label, double width, Color fill, Color color,
            int index) =>
        Semantics(
          container: true,
          button: true,
          label: label,
          child: PlainButton(
            onTap: () => _open(index),
            child: ExcludeSemantics(
              child: Container(
                width: width,
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                alignment: Alignment.center,
                decoration: SmoothBox(
                    color: fill, borderRadius: BorderRadius.circular(12)),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label,
                      style: TextStyle(
                          color: color,
                          fontSize: done ? 14 : 15,
                          fontWeight: FontWeight.bold)),
                ),
              ),
            ),
          ),
        );
    return Row(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
                '${_selected + 1}번'
                '${done ? ' · ${pictureStages[_selected].name}' : ''}',
                style: TextStyle(
                    color: t.text, fontSize: 19, fontWeight: FontWeight.bold)),
          ),
        ),
        const SizedBox(width: 8),
        if (done) button('다시 풀기', 88, t.fill, t.text, _selected),
        if (done && next != null) const SizedBox(width: 8),
        if (next != null)
          button('${next + 1}번 풀기', done ? 92 : 120, AppTheme.gold,
              Colors.black, next),
      ],
    );
  }

  /// 번호판 한 쪽 — 6칸씩 3줄.
  Widget _numbers(AppTheme t, int page, double pitch, double label) {
    return Column(
      children: [
        for (var r = 0; r < 3; r++) ...[
          if (r > 0) const SizedBox(height: 11),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var c = 0; c < _cols; c++)
                SizedBox(
                  width: pitch,
                  height: label + 3 + pitch - 12,
                  child: switch (page * _perPage + r * _cols + c) {
                    final i when i < pictureStages.length =>
                      _number(t, i, pitch - 12, label),
                    _ => null,
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _number(AppTheme t, int i, double side, double label) {
    final stage = pictureStages[i], selected = i == _selected;
    final done = _done(i), progress = _progressOf(i);
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: '${i + 1}번, '
          '${done ? stage.name : progress == null ? '안 풀었어요' : '푸는 중'}',
      child: PlainButton(
        onTap: () {
          Haptics.tap();
          setState(() => _selected = i);
        },
        child: ExcludeSemantics(
          child: Column(
            children: [
              SizedBox(
                height: label,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('${i + 1}',
                      style: TextStyle(
                          color:
                              selected ? AppTheme.soloAccent : t.textSecondary,
                          fontSize: 11,
                          fontWeight:
                              selected ? FontWeight.bold : FontWeight.w500)),
                ),
              ),
              const SizedBox(height: 3),
              SizedBox.square(
                dimension: side,
                child: Stack(
                  clipBehavior: Clip.none,
                  fit: StackFit.expand,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      alignment: Alignment.center,
                      decoration: SmoothBox(
                          color: done ? t.cellOpen : t.fill,
                          borderRadius: BorderRadius.circular(8)),
                      child: done
                          ? AspectRatio(
                              aspectRatio:
                                  stage.art.first.length / stage.art.length,
                              child: CustomPaint(painter: _ArtPainter(t, stage)))
                          : FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('?',
                                  style: TextStyle(
                                      color: t.textTertiary,
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold))),
                    ),
                    if (progress != null)
                      Positioned(
                          left: 7,
                          bottom: 5,
                          child: _bar(
                              t.fillElevated, progress, Size(side - 14, 4))),
                    if (selected)
                      Positioned(
                        // 선은 가운데가 테두리에 걸린다 — 바깥 끝이 칸에서 3.
                        left: -1.75,
                        top: -1.75,
                        right: -1.75,
                        bottom: -1.75,
                        child: DecoratedBox(
                          decoration: SmoothBox(
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                  color: AppTheme.soloAccent, width: 2.5)),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dots(AppTheme t) {
    final count = (pictureStages.length / _perPage).ceil();
    return Semantics(
      container: true,
      label: '$count쪽 중 ${_page + 1}쪽',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: FittedBox(
          fit: BoxFit.scaleDown, // 쪽이 많아도 화면을 넘지 않게
          child: Row(
            children: [
              for (var p = 0; p < count; p++)
                Container(
                  width: 6,
                  height: 6,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p == _page ? t.textSecondary : t.border),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 그림 지뢰찾기 한 판. 깃발 칸과 연 칸의 두 색만으로 그림이 된다 — 푸는 동안 보이는 것이
/// 곧 완성 그림이다.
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

  /// 깃발이 없어서 못 꽂은 칸 — 빨간 테두리가 잠깐 빛난다. 횟수는 다시 누를 때 새로 빛나게 한다.
  int? _denied;
  int _denials = 0;

  /// 자동깃발을 쓸 숫자를 고르는 중.
  bool probing = false;

  /// 레이더가 막 연 칸 — 파란 테두리를 잠깐 보여 준다.
  List<int> _scanned = const [];
  int _scans = 0;

  /// 이 판에서 더 쓸 수 있는 아이템 수.
  int get _autoFlags => min(LocalStore.shared.ownedFlags,
      PictureGame.maxItems - game.usedAutoFlags);
  int get _radars => min(
      LocalStore.shared.ownedRadars, PictureGame.maxItems - game.usedRadars);

  /// 아래에 보여 주는 Tip. 칸을 누를 때마다 바뀌지 않게 뽑아 둔다.
  String? _tip;

  /// 지금 상황에 맞는 Tip들.
  List<String> get _tips => [
        flagMode
            ? '길게 누르면 모드 변경하지 않고 열 수 있어요.'
            : '길게 누르면 모드 변경하지 않고 깃발을 꽂을 수 있어요.',
        if (zoomed) '손가락으로 밀면 판을 움직일 수 있어요.',
        '숫자만큼 깃발을 꽂았으면 나머지는 모두 안전해요.',
        '남은 지뢰와 닫힌 칸의 수가 같으면 모두 지뢰예요.',
        '막히면 나란히 있는 두 숫자를 비교해 보세요.',
        if (_autoFlags > 0 || _radars > 0) '막히면 아이템을 써 보세요.',
      ];

  /// 방금 것만 빼고 새로 뽑는다 — 판을 열거나 다시 시작할 때, 모드·확대가 바뀔 때.
  void _newTip() =>
      _tip = ((_tips..remove(_tip))..shuffle()).first;

  /// 완성 애니메이션이 끝났는지 — 끝난 뒤에 그림 이름과 버튼을 보여 준다.
  bool painted = false;

  int get _seconds => _earlier + _clock.elapsed.inSeconds;

  @override
  void initState() {
    super.initState();
    LocalStore.shared.setLastPicture(stage.id);
    _newTip();
    _view.addListener(_keepOnBoard);
    _zoomAnim = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 250))
      ..addListener(() => _view.value =
          _zoomTween.transform(Curves.easeInOut.transform(_zoomAnim.value)));
    final json = LocalStore.shared.pictureSave(stage.id);
    if (json == null) return;
    final save = jsonDecode(json) as Map<String, dynamic>;
    if (!game.restore(save)) {
      LocalStore.shared.setPictureSave(stage.id, null); // 판이 바뀌어 못 쓰는 저장
      return;
    }
    _earlier = save['seconds'] as int;
    WidgetsBinding.instance.addPostFrameCallback((_) => _askResume());
  }

  Future<void> _askResume() async {
    _clock.stop();
    final fresh = await showPopup<bool>(
      context,
      icon: const AppIcon('⏸️', 50),
      title: '이어서 풀까요?',
      message: '풀던 판이 남아 있어요.',
      actions: const [
        PopupAction('이어하기', CupertinoIcons.play_fill, false, primary: true),
        PopupAction('처음부터', CupertinoIcons.arrow_clockwise, true),
      ],
    );
    if (!mounted) return;
    fresh == true ? _restart() : _clock.start();
  }

  /// 한 수 둘 때마다 저장한다 — 앱이 갑자기 꺼져도 남는다. 끝난 판은 지운다.
  void _save() => LocalStore.shared.setPictureSave(
      stage.id,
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
        LocalStore.shared.setPictureSave(stage.id, null);
        _earlier = 0;
        _clock.reset();
        _clock.start();
        selected = _before = null;
        flagMode = true;
        painted = _focused = probing = false;
        _denied = null;
        _scanned = const [];
        _newTip();
      });

  /// 얼굴 버튼. 오래 푼 판이 실수로 날아가지 않게 손댄 판이면 한 번 묻는다.
  Future<void> _tapFace() async {
    if (LocalStore.shared.pictureSave(stage.id) != null) {
      final fresh = await showPopup<bool>(
        context,
        icon: const AppIcon('🔄', 50),
        title: '처음부터 다시 풀까요?',
        message: '지금까지 푼 것이 지워져요.',
        actions: const [
          PopupAction('계속 풀기', CupertinoIcons.play_fill, false, primary: true),
          PopupAction('다시 풀기', CupertinoIcons.arrow_clockwise, true),
        ],
      );
      if (fresh != true || !mounted) return;
    }
    _restart();
  }

  void _syncZoom() {
    final z = _view.value.getMaxScaleOnAxis() > 1.02;
    if (!mounted || z == zoomed) return;
    setState(() {
      zoomed = z;
      _newTip();
    });
  }

  /// 확대 버튼의 배율. 큰 판은 칸이 누르기 좋은 크기가 될 때까지 키운다.
  double get _zoomIn => max(2.5, 30 / _cellSize);

  void _toggleZoom() {
    final p = game.puzzle;
    setState(() {
      zoomed = !zoomed;
      _newTip();
    });
    _zoomTween = Matrix4Tween(
        begin: _view.value.clone(),
        end: zoomed
            ? _focusOn(selected ?? p.rows ~/ 2 * p.cols + p.cols ~/ 2, _zoomIn)
            : Matrix4.identity());
    _zoomAnim.forward(from: 0);
  }

  /// 숫자([PictureGame.showsNumber])는 땅이든 깃발이든 한 번 누르면 들여다보기만 하고, 한 번 더
  /// 누르면 깃발은 빼고 땅은 주변을 정리한다. 나머지는 지금 모드대로 처리한다. 들여다보는 동안
  /// 3×3 안에 깃발을 꽂거나 빼면 남은 수가 바로 바뀐다.
  void _tap(int i) {
    if (game.won || game.lost) return;
    if (probing) return _probe(i);
    if (!game.showsNumber(i)) {
      if (game.isClosed(i) || game.isFlag(i)) {
        _press(i, flag: flagMode);
      } else {
        setState(() => selected = null); // 주변에 지뢰가 없는 빈 땅
      }
    } else if (selected != i) {
      Haptics.tap();
      setState(() {
        _before = selected;
        selected = i;
      });
    } else if (game.flags.contains(i)) {
      _press(i, flag: true);
      // 깃발을 빼면 보던 숫자로 돌아가 남은 수가 바뀐 걸 보여 준다.
      final b = _before;
      setState(() => selected =
          b != null && game.showsNumber(b) && _near(b, i) ? b : null);
    } else if (!_did(game.settle(i), i)) {
      setState(() => selected = null);
    }
  }

  void _longPress(Offset at) {
    final i = _cellAt(at);
    if (i == null || game.won || game.lost) return;
    if (probing) return _probe(i);
    if (game.showsNumber(i)) {
      _did(game.settle(i), i);
    } else if (game.isClosed(i) || game.isFlag(i)) {
      _press(i, flag: !flagMode);
    }
  }

  /// 자동깃발을 [i]에 쓴다. 쓸 수 없는 칸이면 솔로처럼 그냥 해제하고 아이템은 줄지 않는다.
  void _probe(int i) {
    final move = game.autoFlag(i);
    setState(() => probing = false);
    if (move == PictureMove.flagged) {
      LocalStore.shared.consumeFlag();
      Haptics.success();
    }
    if (!_did(move, i)) Haptics.tap();
  }

  void _fireRadar() {
    final cells = game.radar();
    if (cells.isEmpty) return;
    LocalStore.shared.consumeRadar();
    Haptics.success();
    setState(() {
      _scanned = cells;
      _scans++;
    });
    _did(PictureMove.opened, cells.first);
    if (game.won || cells.any(_inView)) return;
    _zoomTween = Matrix4Tween(
        begin: _view.value.clone(),
        end: _focusOn(cells.first, _view.value.getMaxScaleOnAxis()));
    _zoomAnim.forward(from: 0);
  }

  /// [i] 칸의 가운데가 지금 화면에 보이는지.
  bool _inView(int i) {
    final p = game.puzzle;
    final at = _viewSize.center(Offset.zero) +
        Offset(i % p.cols + 0.5 - p.cols / 2, i ~/ p.cols + 0.5 - p.rows / 2) *
            _cellSize;
    return (Offset.zero & _viewSize)
        .contains(MatrixUtils.transformPoint(_view.value, at));
  }

  int? _cellAt(Offset at) {
    final p = game.puzzle;
    final r = (at.dy / _cellSize).floor(), c = (at.dx / _cellSize).floor();
    return r < 0 || r >= p.rows || c < 0 || c >= p.cols ? null : r * p.cols + c;
  }

  bool _near(int center, int i) =>
      center == i || game.puzzle.neighbors[center].contains(i);

  void _press(int i, {required bool flag}) {
    if (!_did(game.press(i, flag: flag), i)) return;
    // 보던 숫자와 상관없는 칸을 건드렸으면 그만 본다.
    final s = selected;
    if (s != null && !_near(s, i)) setState(() => selected = null);
  }

  /// [i]를 눌러서 일어난 일을 알리고 저장한다. 바뀐 것이 있으면 true.
  bool _did(PictureMove move, int i) {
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
        setState(() {
          _denied = i;
          _denials++;
        });
        return true;
    }
    setState(() {
      if (game.won) selected = null;
    });
    _save();
    if (game.won) {
      _clock.stop();
      _toast.value = null;
      LocalStore.shared.markPictureCleared(stage.id);
      _zoomAnim.stop();
      _view.value = Matrix4.identity(); // 확대를 풀어 그림 전체를 보여 준다
      _syncZoom();
    } else if (game.lost) {
      _clock.stop();
      _toast.value = null; // 앞서 뜬 '남은 목숨' 안내를 내린다
      _showLost();
    }
    return true;
  }

  Future<void> _showLost() async {
    final again = await showPopup<bool>(
      context,
      icon: const AppIcon('💔', 50),
      title: '목숨을 다 썼어요',
      message: '처음부터 다시 풀어 볼까요?',
      actions: const [
        PopupAction('다시 하기', CupertinoIcons.arrow_clockwise, true, primary: true),
        PopupAction('번호 고르기', Icons.grid_view_sharp, false),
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
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
                  child: TopBar(
                    title: '${widget.index + 1}번',
                    backLabel: '닫기',
                    onBack: () => Navigator.of(context).pop(),
                    trailing: Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: _hearts(t)),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                    child: Column(
                      children: [
                        _header(),
                        const SizedBox(height: 18),
                        Expanded(child: _board()),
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
              ],
            ),
          ),
          // 묻는 창이 떠 있거나 판이 끝나면 숨긴다. 자리는 솔로와 같다(판과 아래 안내 사이).
          if (!game.won &&
              !game.lost &&
              (ModalRoute.isCurrentOf(context) ?? true))
            SafeArea(
              right: false, // 손잡이는 화면 끝에 붙인다
              child: Stack(children: [
                ItemDock(
                  solo: true,
                  tickets: _autoFlags,
                  ticketCap: PictureGame.maxItems,
                  ticketsUsed: game.usedAutoFlags,
                  isPlaying: true,
                  probing: probing,
                  onProbingChanged: (v) => setState(() {
                    probing = v;
                    selected = _before = null;
                  }),
                  radarTickets: _radars,
                  radarCap: PictureGame.maxItems,
                  radarsUsed: game.usedRadars,
                  onRadar: _fireRadar,
                ),
              ]),
            ),
          ToastOverlay(
              controller: _toast,
              padding: const EdgeInsets.only(bottom: 64)), // 판 아래 안내 자리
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
              onTap: () => setState(() {
                    flagMode = !flagMode;
                    _newTip();
                  })),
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

  /// [at] 칸이 가운데 오도록 [zoom]배로 확대한 화면. 판 밖으로 나간 만큼은 [_keepOnBoard]가 되돌린다.
  Matrix4 _focusOn(int at, double zoom) {
    final p = game.puzzle;
    double shift(double view, int count, int at) =>
        view / 2 - zoom * (view / 2 + (at + 0.5 - count / 2) * _cellSize);
    return Matrix4.identity()
      ..translateByDouble(shift(_viewSize.width, p.cols, at % p.cols),
          shift(_viewSize.height, p.rows, at ~/ p.cols), 0, 1)
      ..scaleByDouble(zoom, zoom, 1, 1);
  }

  /// 판을 밀거나 확대할 때 판 밖의 빈 곳이 보이지 않게 잡아 둔다. 화면보다 작은 쪽은 가운데에 둔다.
  void _keepOnBoard() {
    if (_cellSize == 0) return;
    final m = _view.value, zoom = m.getMaxScaleOnAxis();
    final at = m.getTranslation();
    double keep(double shift, double view, int count) {
      final board = zoom * _cellSize * count;
      final blank = (view * zoom - board) / 2;
      final edge = board < view
          ? (view - board) / 2
          : (shift + blank).clamp(view - board, 0.0);
      return edge - blank;
    }

    final x = keep(at.x, _viewSize.width, game.puzzle.cols);
    final y = keep(at.y, _viewSize.height, game.puzzle.rows);
    if ((x - at.x).abs() < 0.01 && (y - at.y).abs() < 0.01) return;
    _view.value = m.clone()..setTranslationRaw(x, y, 0);
  }

  Widget _board() {
    final p = game.puzzle, rows = p.rows, cols = p.cols;
    final t = AppTheme.of(context);
    return LayoutBuilder(builder: (context, box) {
      final view = box.biggest;
      final size = min(view.width / cols, view.height / rows)
          .clamp(1.0, 40.0)
          .floorToDouble();
      _viewSize = view;
      _cellSize = size;
      final boardSize = Size(size * cols, size * rows);
      final board = SizedBox.fromSize(
        key: const ValueKey('board'),
        size: boardSize,
        child: Stack(clipBehavior: Clip.none, children: [
          if (!painted)
            RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              gestures: {
                TapGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                  TapGestureRecognizer.new,
                  (g) => g.onTapUp = (d) {
                    if (_cellAt(d.localPosition) case final i?) _tap(i);
                  },
                ),
                HoldGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<HoldGestureRecognizer>(
                  () => HoldGestureRecognizer(
                      duration: const Duration(milliseconds: 300)),
                  (g) => g.onLongPressStart =
                      ((d) => _longPress(d.localPosition)),
                ),
              },
              // 판을 움직이거나 시계가 갈 때 다시 그리지 않는다.
              child: RepaintBoundary(
                  child: CustomPaint(
                      size: boardSize, painter: _BoardPainter(t, game, selected))),
            ),
          if (_scanned.isNotEmpty && !game.won)
            IgnorePointer(
              key: ValueKey('scan$_scans'),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 1, end: 0),
                duration: const Duration(seconds: 2),
                curve: const Interval(0.85, 1), // 보이다가 끝에만 스르르
                onEnd: () => setState(() => _scanned = const []),
                builder: (_, v, _) => CustomPaint(
                    size: boardSize, painter: _ScanPainter(_scanned, cols, v)),
              ),
            ),
          if (_denied case final d?)
            Positioned(
              key: ValueKey('denied$_denials'),
              left: d % cols * size,
              top: d ~/ cols * size,
              width: size,
              height: size,
              child: IgnorePointer(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 1, end: 0),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeIn,
                  onEnd: () => setState(() => _denied = null),
                  builder: (_, v, _) => DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(2 * _lineScale(size)),
                      border: Border.all(
                          color: AppTheme.dangerRed.withValues(alpha: v),
                          width: 3 * _lineScale(size)),
                    ),
                  ),
                ),
              ),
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
              builder: (_, v, _) =>
                  CustomPaint(size: boardSize, painter: _ArtPainter(t, stage, v)),
            ),
        ]),
      );
      if (!_focused) {
        _focused = true;
        // 칸이 작은 큰 판은 시작 칸 둘레를 누르기 좋은 크기로 확대해서 연다.
        _view.value = _focusOn(p.open.first, size < 20 ? 30 / size : 1);
        WidgetsBinding.instance.addPostFrameCallback((_) => _syncZoom());
      }
      // 큰 판은 칸이 작아서 두 손가락으로 확대할 수 있게 한다.
      return InteractiveViewer(
        transformationController: _view,
        maxScale: max(4, 44 / size),
        onInteractionStart: (_) => _zoomAnim.stop(),
        onInteractionEnd: (_) => _syncZoom(),
        child: SizedBox.fromSize(size: view, child: Center(child: board)),
      );
    });
  }

  /// 아래 한 줄 Tip(솔로와 같은 모양). 보고 있는 숫자가 있으면 그에 맞는 것을, 아니면 뽑아 둔 것을
  /// 보여 준다.
  Widget _guide(AppTheme t) {
    if (!_tips.contains(_tip)) _newTip(); // 아이템을 다 써서 안 맞게 됐다
    final s = selected;
    final text = probing
        ? '숫자를 누르면 주변 지뢰에 깃발이 꽂혀요.'
        : s == null
            ? _tip!
            : game.remaining(s) < 0
                ? '숫자가 빨개지면 주변에 잘못 꽂은 깃발이 있어요.'
                : game.flags.contains(s)
                    ? '한 번 더 누르면 깃발이 빠져요.'
                    : '한 번 더 누르면 주변을 한꺼번에 정리해요.';
    return Container(
      alignment: Alignment.bottomCenter,
      padding: const EdgeInsets.only(bottom: 2),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SfText('Tip. $text',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: t.textSecondary,
                fontSize: 13,
                height: 16 / 13,
                fontWeight: FontWeight.w500)),
      ),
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

/// 작은 칸은 확대해서 보므로 선도 그만큼 가늘게 그린다.
double _lineScale(double cell) => min(1, cell / 25);

/// 글자 모양은 한 번만 만들어 두고 크기만 바꿔 그린다 — 큰 판을 움직일 때마다 새로 만들지 않게.
final _glyphs = <(Object, Color), TextPainter>{};

/// [what]은 숫자(int)나 아이콘(IconData).
void _drawGlyph(
    Canvas canvas, Object what, Color color, Offset center, double fontSize) {
  const base = 32.0;
  final glyph = _glyphs[(what, color)] ??= TextPainter(
    textDirection: TextDirection.ltr,
    text: what is IconData
        ? TextSpan(
            text: String.fromCharCode(what.codePoint),
            style: TextStyle(
                fontSize: base,
                height: 1,
                fontFamily: what.fontFamily,
                package: what.fontPackage,
                color: color))
        : TextSpan(
            text: '$what',
            style: TextStyle(
                fontSize: base,
                height: 1,
                fontWeight: FontWeight.w800,
                fontFamily: roundedFont,
                color: color)),
  )..layout();
  canvas
    ..save()
    ..translate(center.dx, center.dy)
    ..scale(fontSize / base);
  glyph.paint(canvas, Offset(-glyph.width / 2, -glyph.height / 2));
  canvas.restore();
}

/// 판 전체를 한 장으로 그린다 — 49×50칸을 위젯으로 만들면 한 수마다 버벅인다.
class _BoardPainter extends CustomPainter {
  const _BoardPainter(this.theme, this.game, this.selected);
  final AppTheme theme;
  final PictureGame game;
  final int? selected;

  @override
  void paint(Canvas canvas, Size size) {
    final p = game.puzzle, cell = size.width / p.cols, k = _lineScale(cell);
    final fill = Paint()..color = theme.boardLine;
    // 칸마다 테두리를 긋는 대신 선 색 바탕에 칸을 조금 작게 얹는다(그릴 것이 반으로 준다).
    canvas.drawRect(Offset.zero & size, fill);
    for (var i = 0; i < p.length; i++) {
      final box =
          Rect.fromLTWH(i % p.cols * cell, i ~/ p.cols * cell, cell, cell);
      final shape =
          RRect.fromRectAndRadius(box.deflate(0.4 * k), Radius.circular(2 * k));
      final flag = game.isFlag(i), focus = i == selected;
      final n = focus ? game.remaining(i) : p.mineCount[i];
      fill.color = focus
          ? (n < 0 ? AppTheme.dangerRed : AppTheme.gold)
          : flag
              ? theme.cellFlag
              : game.isClosed(i)
                  ? theme.cellClosed
                  : theme.cellOpen;
      // 들여다보는 숫자의 주변 3×3은 노랗게. 어두운 화면의 깃발 칸은 이미 밝아서 더 섞는다.
      if (selected case final s?
          when !focus &&
              (i % p.cols - s % p.cols).abs() <= 1 &&
              (i ~/ p.cols - s ~/ p.cols).abs() <= 1) {
        fill.color = Color.lerp(fill.color, const Color(0xFFFFE680),
            !theme.dark ? 0.3 : flag ? 0.7 : 0.2)!;
      }
      canvas.drawRRect(shape, fill);
      if (flag) {
        _drawGlyph(
            canvas,
            CupertinoIcons.flag_fill,
            focus
                ? const Color(0x33000000)
                : game.showsNumber(i)
                    ? theme.onFlag.withValues(alpha: 0.25) // 숫자가 읽히게 옅게
                    : theme.flagIcon,
            box.center,
            cell * boardFlagScale);
      }
      // 숫자가 나오는지는 showsNumber만 본다 — 지뢰인지로 가르면 틀린 깃발이 드러난다.
      if (game.showsNumber(i)) {
        _drawGlyph(
            canvas,
            n,
            focus
                ? (n < 0 ? Colors.white : Colors.black)
                : flag
                    ? theme.onFlag
                    : theme.number(n),
            box.center,
            cell * 0.58);
      }
      if (game.exploded.contains(i)) {
        canvas.drawRRect(
            shape.deflate(0.75 * k),
            Paint()
              ..style = PaintingStyle.stroke
              ..color = AppTheme.dangerRed
              ..strokeWidth = 2 * k);
      }
    }
  }

  /// [game]은 제자리에서 바뀌므로 화면이 새로 만들어질 때마다 그린다.
  @override
  bool shouldRepaint(_BoardPainter old) => true;
}

/// 레이더가 연 칸의 파란 테두리(칸 바로 바깥에 두른다).
class _ScanPainter extends CustomPainter {
  const _ScanPainter(this.cells, this.cols, this.opacity);
  final List<int> cells;
  final int cols;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / cols, k = _lineScale(cell);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * k
      ..color = AppTheme.radarSky.withValues(alpha: opacity);
    for (final i in cells) {
      final box = Rect.fromLTWH(i % cols * cell, i ~/ cols * cell, cell, cell);
      canvas.drawRRect(
          RRect.fromRectAndRadius(box.inflate(0.5 * k), Radius.circular(2 * k)),
          line);
    }
  }

  @override
  bool shouldRepaint(_ScanPainter old) =>
      old.opacity != opacity || old.cells != cells;
}

/// 완성한 그림. [progress]가 0→1로 가면 왼쪽 위부터 대각선으로 숫자가
/// 걷히고 깃발 칸과 연 칸의 두 색만 남는다. 푸는 동안 없던 칸이나 색을 더하지 않는다.
class _ArtPainter extends CustomPainter {
  const _ArtPainter(this.theme, this.stage, [this.progress = 1]);
  final AppTheme theme;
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
    final overlap = min(1, w * .15); // 작은 그림은 뭉개지지 않게 조금만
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
                width: (w + overlap) * scale,
                height: (h + overlap) * scale),
            Paint()..color = stage.art[r][c] == '#' ? theme.cellFlag : theme.cellOpen);
      }
    }
  }

  @override
  bool shouldRepaint(_ArtPainter old) =>
      old.stage != stage ||
      old.progress != progress ||
      old.theme.cellFlag != theme.cellFlag;
}
