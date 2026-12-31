import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/game_model.dart';
import '../core/haptics.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../shop/rewarded_ads.dart';
import '../core/types.dart';
import '../core/ui.dart';
import '../ranking/ranking_service.dart';
import 'board_widget.dart';
import 'game_header.dart';
import 'item_dock.dart';
import 'result_popup.dart';

/// 솔로 게임 화면 — Swift ContentView 이식.
/// 상단 바(홈·난이도·⋯) + 헤더(지뢰 카운터·얼굴·확대·깃발·타이머) + 보드 + 안내문구.
/// 가로(최고급)면 얇은 헤더바 한 줄 + 꽉 찬 보드. 패배/클리어/이어하기·판 코드 시트.
class GameScreen extends StatefulWidget {
  const GameScreen({super.key, this.initialDifficulty = Difficulty.beginner});

  final Difficulty initialDifficulty;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
  final GameModel game = GameModel();
  final LocalStore _s = LocalStore.shared;
  final _coinToast = ToastController();

  bool flagMode = false; // 깃발 모드: 탭=깃발, 길게=칸 열기
  bool _opened = false; // 열린 칸이 있는지 — 첫 칸을 열면 깃발 모드로 바꾼다
  bool boardZoomed = false; // 확대 모드: 보드를 키우고 드래그로 이동(핀치와 동기화)
  bool probing = false; // 자동깃발 발동 대기
  bool sheetOpen = false; // 지뢰 밟음·클리어·이어하기 시트가 떠 있는지
  /// 클리어 시 전체 등수(오프라인이면 null) — 시트가 뜬 뒤에 도착한다.
  final winRank = ValueNotifier<({bool loading, int? rank})>(
      (loading: false, rank: null));
  bool _adCounted = false; // 이 판을 전면 광고 횟수에 셌는지
  Map<String, dynamic>? pendingResume; // 이어하기 제안 대기(앱 종료 후 복원)

  GameState _lastState = GameState.ready;
  SoloWinResult? _lastWin;
  Difficulty _lastDifficulty = Difficulty.beginner;

  static const _contentMaxWidth = 460.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    game.onSoloWin = (d, time, noItem) {
      final isBest = _s.recordSolo(d, time);
      if (isBest) {
        RankingService().submitBest(ScoreEntry(
          name: _s.nickname,
          difficulty: d.label,
          timeSec: time,
          deviceId: _s.deviceId,
          title: _s.equippedTitleName,
        ));
      }
      _s.awardClearReward(d); // 솔로 클리어 코인 보상
      // 아이템을 하나도 안 쓰고 고급·최고급을 깼으면 '무결점' 칭호 판정.
      if (noItem) _s.recordNoItemHardClear(d);
      game.soloWinResult = SoloWinResult(d, time, isBest);
    };
    // 황금지뢰를 깃발로 발견하면 코인을 지급하고 판 아래쪽에 잠깐 안내한다.
    game.onGoldenMineFound = () {
      _s.awardGoldenMine();
      Haptics.success();
      _coinToast.show('💰 황금지뢰 발견! +${LocalStore.goldenMineReward} 코인');
    };
    // 자동깃발·레이더: 보유 인벤토리에서 채우고, 쓸 때마다 인벤토리에서 영구 차감한다.
    // (startSolo가 티켓을 계산하므로 그 전에 연결)
    game.autoFlagSupplier = () => _s.ownedFlags;
    game.onConsumeAutoFlag = () => _s.consumeFlag();
    game.radarSupplier = () => _s.ownedRadars;
    game.onConsumeRadar = () => _s.consumeRadar();
    game.addListener(_onGameChanged);

    // 저장된 진행 판이 있으면 자동 시작하지 않고 이어/새로 선택을 받는다.
    final snapJson = _s.soloResumeJson;
    Map<String, dynamic>? snap;
    if (snapJson != null) {
      try {
        snap = jsonDecode(snapJson) as Map<String, dynamic>;
      } catch (_) {}
    }
    if (snap != null) {
      pendingResume = snap;
      sheetOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _askResume());
    } else {
      game.startSolo(widget.initialDifficulty);
    }
    _lastState = game.state;
    _lastDifficulty = game.difficulty;
    setAppOrientation(allowLandscape: game.difficulty.prefersLandscape);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    game.removeListener(_onGameChanged);
    game.dispose();
    winRank.dispose();
    _coinToast.dispose();
    setAppOrientation(); // 초대 링크로 닫혀도 가로 허용이 남지 않게
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 백그라운드로 갈 때 진행 중 솔로 판을 저장 → 앱을 완전히 꺼도 복원 가능.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      final snap = game.makeResumeSnapshot();
      if (snap != null) {
        _s.saveSoloResume(jsonEncode(snap));
      } else if (pendingResume == null) {
        _s.clearSoloResume(); // 새 판으로 바꿨으면 예전 판을 이어하라고 묻지 않는다
      }
    }
  }

  void _onGameChanged() {
    final opened = game.grid.any((row) => row.any((c) => c.isRevealed));
    if (opened != _opened) flagMode = _opened = opened;
    final st = game.state;
    if (st != _lastState) {
      _lastState = st;
      if (st != GameState.playing) probing = false; // 끝/리셋되면 아이템 발동 해제
      if (st == GameState.ready) _adCounted = false;
      if ((st == GameState.won || st == GameState.lost) && !_adCounted) {
        _adCounted = true; // 이어하기로 여러 번 져도 한 판으로 센다
        InterstitialAdManager.shared.gameFinished();
      }
      if (st == GameState.won) {
        Haptics.success();
        _s.clearSoloResume();
      } else if (st == GameState.lost) {
        Haptics.error();
        _s.clearSoloResume();
        _showLoss();
      }
    }
    final win = game.soloWinResult;
    if (win != null && !identical(win, _lastWin)) {
      _lastWin = win;
      // 기록되는 솔로 클리어에서만 채워진다 → 결과 시트 + 등수 조회.
      winRank.value = (loading: true, rank: null);
      RankingService().onlineRank(win.difficulty).then((rank) {
        if (mounted) winRank.value = (loading: false, rank: rank);
      });
      _showWin(win);
    } else if (win == null) {
      _lastWin = null;
    }
    if (game.difficulty != _lastDifficulty) {
      // 코드 불러오기로 난이도가 바뀌면 방향도 맞춘다.
      _lastDifficulty = game.difficulty;
      setAppOrientation(allowLandscape: game.difficulty.prefersLandscape);
    }
  }

  /// 새 판 생성(얼굴 버튼·시트의 새 판) — 깃발 모드를 끈 상태로.
  void _startNewBoard() {
    setState(() => flagMode = false);
    game.newGame();
    InterstitialAdManager.shared.maybeShow(context);
  }

  /// 홈으로 — 진행 중 판은 버린다(이어하기는 앱 종료 후 복원용).
  void _goHome() {
    Haptics.tap();
    InterstitialAdManager.shared.maybeShow(context);
    _s.clearSoloResume();
    setAppOrientation();
    Navigator.of(context).pop();
  }

  bool _isCompact(BuildContext c) {
    final size = MediaQuery.of(c).size;
    return size.width > size.height && size.height < 500;
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goHome();
      },
      child: Scaffold(
        backgroundColor: t.bg,
        body: ListenableBuilder(
          listenable: game,
          builder: (context, _) {
            final compact = _isCompact(context);
            return Stack(
              fit: StackFit.expand,
              children: [
                SafeArea(
                  child: compact ? _compactLayout(t) : _standardLayout(t),
                ),
                if (!sheetOpen)
                  SafeArea(
                    right: false, // 손잡이는 화면 끝에 붙인다
                    child: Stack(
                      children: [
                        ItemDock(
                          solo: true,
                          tickets: game.autoFlagTickets,
                          ticketCap: soloAutoFlagCap(game.difficulty),
                          ticketsUsed: game.flagsUsed,
                          isPlaying: game.state == GameState.playing,
                          drawerBottomPadding: compact ? 20 : 56,
                          probing: probing,
                          onProbingChanged: (v) => setState(() => probing = v),
                          radarTickets: game.radarTickets,
                          radarCap: game.difficulty.radarCap,
                          radarsUsed: game.radarsUsed,
                          onRadar: _fireRadar,
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  // MARK: 레이아웃

  bool get _dense => game.difficulty == Difficulty.expert;

  Widget _standardLayout(AppTheme t) {
    final dense = _dense;
    final gap = dense ? 6.0 : 12.0;
    return Stack(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
              dense ? 4 : 8, dense ? 4 : 10, dense ? 4 : 8, dense ? 6 : 14),
          child: Column(
            children: [
              const SizedBox(height: 32), // 위 줄 자리(아래에서 겹쳐 그린다)
              SizedBox(height: gap),
              _constrained(_header(t)),
              SizedBox(height: gap),
              Expanded(child: _boardArea()),
              SizedBox(height: gap),
              _constrained(_statusText(t)),
            ],
          ),
        ),
        // 누르는 자리(44)가 자리(32)보다 커서 여백 위에 겹친다 — 아래 것들이 밀리지 않게.
        Positioned(
          top: dense ? 0 : 4,
          left: 4,
          right: 4,
          height: 44,
          child: _constrained(_topBar(t), extra: 8),
        ),
      ],
    );
  }

  Widget _constrained(Widget child, {double extra = 0}) => Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _contentMaxWidth + extra),
          child: child,
        ),
      );

  Widget _compactLayout(AppTheme t) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: Column(
        children: [
          _compactBar(t),
          const SizedBox(height: 5),
          Expanded(child: _boardArea()),
        ],
      ),
    );
  }

  /// 판 + 황금지뢰 알림. 알림을 판 안쪽 아래에 두어 안내 문구를 가리지 않는다.
  Widget _boardArea() => Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          BoardWidget(
            game: game,
            flagMode: flagMode,
            probing: probing,
            onProbe: _handleProbe,
            zoomed: boardZoomed,
            onZoomChanged: (v) => setState(() => boardZoomed = v),
          ),
          ToastOverlay(
            controller: _coinToast,
            padding: const EdgeInsets.only(bottom: 9),
            fontSize: 14,
          ),
        ],
      );

  // MARK: 상단 바 (홈 버튼 + 난이도 + ⋯ 메뉴)

  Widget _topBar(AppTheme t) => TopBar(
        title: game.difficulty.label,
        backLabel: '홈',
        onBack: _goHome,
        trailing: TopBarButton(
          label: '지뢰찾기 시드',
          onTap: () {
            Haptics.tap();
            _openCodeSheet();
          },
          child: Center(
              child: SfIcon(CupertinoIcons.ellipsis, 27, t.textSecondary)),
        ),
      );

  // MARK: 헤더 (지뢰 카운터 / 얼굴·확대·깃발 / 타이머)

  Widget _header(AppTheme t) {
    final dense = _dense;
    return Row(
      children: [
        _counter(t, game.minesRemaining, dense: dense),
        const Spacer(),
        _zoomButton(t,
            width: dense ? 44 : 50, height: dense ? 36 : 50, pt: dense ? 16 : 20),
        SizedBox(width: dense ? 8 : 12),
        _faceButton(t, dense: dense),
        SizedBox(width: dense ? 8 : 12),
        _flagButton(t,
            width: dense ? 44 : 50,
            height: dense ? 36 : 50,
            pt: dense ? 16 : 22,
            glow: true),
        const Spacer(),
        _counter(t, game.elapsed, dense: dense, timer: true),
      ],
    );
  }

  String get _face => switch (game.state) {
        GameState.won => '😎',
        GameState.lost => '😵',
        _ => '🙂',
      };

  static String _fmt3(int v) {
    final n = v.clamp(-99, 999);
    return n < 0
        ? '-${(-n).toString().padLeft(2, '0')}'
        : n.toString().padLeft(3, '0');
  }

  Widget _counter(
    AppTheme t,
    int value, {
    bool dense = false,
    bool timer = false,
  }) =>
      LedCounter(timer ? game.difficulty.formatTimer(value) : _fmt3(value),
          dense: dense);

  Widget _faceButton(AppTheme t, {bool dense = false}) =>
      FaceButton(_face, dense: dense, onTap: _startNewBoard);

  /// 확대 버튼 — 켜면 보드를 키워서 보고, 드래그로 이동할 수 있다.
  Widget _zoomButton(AppTheme t,
          {required double width,
          required double height,
          required double pt,
          double radius = 10}) =>
      HeaderToggle(
          on: boardZoomed,
          icon: boardZoomed ? CupertinoIcons.zoom_out : CupertinoIcons.zoom_in,
          label: boardZoomed ? '확대 끄기' : '확대 보기',
          pt: pt,
          width: width,
          height: height,
          radius: radius,
          onFill: AppTheme.accentBlue,
          onStroke: const Color.fromRGBO(115, 166, 255, 1),
          onTap: () => setState(() => boardZoomed = !boardZoomed));

  /// 깃발 모드 전환 버튼 — 켜면 탭=깃발 / 길게=칸 열기.
  Widget _flagButton(AppTheme t,
          {required double width,
          required double height,
          required double pt,
          double radius = 10,
          bool glow = false}) =>
      HeaderToggle(
          on: flagMode,
          icon: CupertinoIcons.flag_fill,
          label: flagMode ? '깃발 모드 켜짐' : '깃발 모드 꺼짐',
          pt: pt,
          width: width,
          height: height,
          radius: radius,
          glow: glow,
          onFill: AppTheme.dangerRed,
          onStroke: const Color.fromRGBO(255, 140, 115, 1),
          onTap: () => setState(() => flagMode = !flagMode));

  // MARK: 얇은 헤더바 (가로 전용)

  Widget _compactBar(AppTheme t) {
    Widget smallCounter(int v, {bool timer = false}) => Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      alignment: Alignment.center,
      decoration: SmoothBox(
        color: Colors.black,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: t.fillElevated),
      ),
      child: Text(
        timer ? game.difficulty.formatTimer(v) : _fmt3(v),
        style: const TextStyle(
          color: AppTheme.ledRed,
          fontSize: 16,
          fontWeight: FontWeight.bold,
          fontFamily: monoFont,
          fontFamilyFallback: monoFallback,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
    Widget square(IconData icon, VoidCallback onTap) => PlainButton(
          onTap: onTap,
          child: Container(
            width: 34,
            height: 30,
            decoration: SmoothBox(
                color: t.fill, borderRadius: BorderRadius.circular(8)),
            child: SfIcon(icon, 14, t.textSecondary, bold: true),
          ),
        );
    return Row(
      children: [
        square(CupertinoIcons.chevron_left, _goHome),
        const SizedBox(width: 7),
        smallCounter(game.minesRemaining),
        const Spacer(),
        _zoomButton(t, width: 40, height: 32, pt: 14, radius: 8),
        const SizedBox(width: 7),
        PlainButton(
          onTap: () {
            Haptics.tap();
            _startNewBoard();
          },
          child: Container(
            width: 42,
            height: 32,
            alignment: Alignment.center,
            decoration: SmoothBox(
              color: t.fillElevated,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: t.border),
            ),
            child: AppIcon(_face, 20),
          ),
        ),
        const SizedBox(width: 7),
        _flagButton(t, width: 40, height: 32, pt: 15, radius: 8),
        const Spacer(),
        smallCounter(game.elapsed, timer: true),
        const SizedBox(width: 7),
        square(CupertinoIcons.ellipsis, () {
          Haptics.tap();
          _openCodeSheet();
        }),
      ],
    );
  }

  // MARK: 안내 문구

  Widget _statusText(AppTheme t) {
    String text;
    switch (game.state) {
      case GameState.won:
        text = game.boardCode != null
            ? '🎉 ${timeLabel(game.elapsed)} 클리어!'
            : '🎉 새 게임을 시작하려면 얼굴을 누르세요.';
      case GameState.lost:
        text = '💥 지뢰를 밟았어요';
      default:
        if (probing) {
          text = 'Tip. 주변이 확정되었을 때 숫자를 누르면 자동으로 깃발이 꽂혀요.';
        } else if (flagMode) {
          text = 'Tip. 길게 누르면 모드 변경하지 않고 열 수 있어요.';
        } else {
          text = 'Tip. 주변이 확정되었을 때 숫자를 누르면 한 번에 열 수 있어요.';
        }
    }
    // 좁은 폰에서도 늘 한 줄 — 두 줄이 되면 문구가 바뀔 때마다 판 크기가 흔들린다.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: SfText(text,
          textAlign: TextAlign.center,
          style: TextStyle(
              color: t.textSecondary,
              fontSize: _dense ? 11 : 13,
              fontWeight: FontWeight.w500)),
    );
  }

  // MARK: 아이템

  void _handleProbe(int r, int c) {
    final used = game.useAutoFlag(r, c);
    setState(() => probing = false);
    if (used) {
      Haptics.success();
    } else {
      Haptics.tap();
    }
  }

  void _fireRadar() {
    if (game.useRadar()) Haptics.success();
  }

  // MARK: 판 코드 시트

  void _openCodeSheet() {
    presentMediumSheet<void>(
      context,
      (ctx) => _BoardCodeSheet(
        code: game.boardCode,
        onLoad: (code) {
          final ok = game.loadCode(code);
          if (ok) setState(() => flagMode = _opened);
          return ok;
        },
      ),
    );
  }

  // MARK: 시트 (이어하기 · 지뢰 밟음 · 클리어)

  /// 시트의 버튼은 닫힌 뒤 할 일이다. 버튼 없이 닫으면(클리어) 판을 본다.
  Future<void> _sheet(Future<VoidCallback?> sheet) async {
    setState(() => sheetOpen = true);
    final action = await sheet;
    if (!mounted) return;
    setState(() => sheetOpen = false);
    action?.call();
  }

  /// 앱 종료 후 복원 — 이어 할지 새로 할지.
  void _askResume() {
    if (!mounted) return;
    final snap = pendingResume!;
    final diffName =
        Difficulty.fromLabel((snap['difficulty'] as String?) ?? '')?.label ??
            '';
    final secs = (snap['elapsed'] as num?)?.toInt() ?? 0;
    _sheet(showGameSheet<VoidCallback>(context,
        emoji: '⏸️',
        title: '이어서 할까요?',
        detail: SheetNote('$diffName · ${timeLabel(secs)}까지 진행한 판이 있어요.'),
        back: _goHome,
        buttons: [
          ('새로 하기', () {
            Haptics.tap();
            _s.clearSoloResume();
            setState(() => pendingResume = null);
            game.startSolo(widget.initialDifficulty);
          }),
          ('이어하기', () {
            Haptics.tap();
            setState(() => flagMode = false);
            game.restore(snap);
            setAppOrientation(
                allowLandscape: game.difficulty.prefersLandscape);
            _s.clearSoloResume(); // 복원으로 소비 — 다음 백그라운드에서 다시 저장된다
            setState(() => pendingResume = null);
          }),
        ]));
  }

  void _showLoss() {
    final canContinue = game.canContinue;
    _sheet(showGameSheet<VoidCallback>(context,
        emoji: '💥',
        title: '지뢰를 밟았어요!',
        detail: canContinue
            ? const SheetNote('이어한 판은 최고기록·랭킹에 기록되지 않아요.', size: 13)
            : null,
        back: _goHome,
        buttons: [
          ('홈', _goHome),
          ('새 판', () {
            Haptics.tap();
            _startNewBoard();
          }),
          if (canContinue)
            ('이어하기', () {
              Haptics.tap();
              game.continueGame();
            }),
        ]));
  }

  void _showWin(SoloWinResult win) {
    final best = win.isBest ? null : _s.soloBest(win.difficulty);
    _sheet(showGameSheet<VoidCallback>(context,
        won: true,
        emoji: '🎉',
        iconSize: 48,
        title: '클리어!',
        badge: win.isBest ? const _BestBadge() : null,
        gap: 0, // [_winRankLine]이 버튼까지의 간격을 포함한다
        detail: Builder(builder: (context) {
          final t = AppTheme.of(context);
          return Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(timeLabel(win.timeSec),
                  style: TextStyle(
                      color: t.text,
                      fontSize: 40,
                      height: 48 / 40,
                      fontWeight: FontWeight.w800,
                      fontFamily: roundedFont)),
            ),
            const SizedBox(height: 4),
            ValueListenableBuilder(
                valueListenable: winRank,
                builder: (_, r, _) => _winRankLine(t, best, r.loading, r.rank)),
          ]);
        }),
        buttons: [
          ('홈', _goHome),
          ('한 번 더', () {
            Haptics.tap();
            _startNewBoard();
          }),
        ]));
  }

  /// 기록 아래 한 줄 — (신기록이 아니면 내 최고 ·) 전체 등수. 등수가 도착해도 버튼이
  /// 움직이지 않게, 버튼까지의 간격(22)을 포함해 높이를 고정한다.
  Widget _winRankLine(AppTheme t, int? best, bool rankLoading, int? winRank) {
    final offline = !rankLoading && winRank == null;
    final notice = SfText('전체 등수는 온라인 연결 시 표시돼요',
        textAlign: TextAlign.center,
        style: TextStyle(color: t.textTertiary, fontSize: 12));
    final soft = TextStyle(
        color: t.textSecondary, fontSize: 14, fontWeight: FontWeight.w600);
    return SizedBox(
      height: 42,
      child: Column(children: [
        SizedBox(
          height: 20,
          child: OverflowBox(
            maxHeight: 28, // 글꼴 높이 때문이 아니라 폭이 모자랄 때만 줄인다
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (best != null) Text('내 최고 ${timeLabel(best)}', style: soft),
                if (best != null && !offline)
                  Container(
                      width: 3,
                      height: 3,
                      margin: const EdgeInsets.symmetric(horizontal: 7),
                      decoration: BoxDecoration(
                          color: t.textTertiary, shape: BoxShape.circle)),
                if (rankLoading) ...[
                  const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: AppTheme.gold)),
                  const SizedBox(width: 7),
                  Text('등수 집계 중…', style: soft),
                ] else if (winRank != null)
                  SfText('🏅 전체 $winRank등',
                      style: TextStyle(
                          color: t.goldText,
                          fontSize: 15,
                          fontWeight: FontWeight.w800, fontFamily: roundedFont))
                else if (best == null)
                  notice,
              ]),
            ),
          ),
        ),
        // 내 최고와 안내는 한 줄에 다 안 들어가 안내를 아랫줄(간격 안)에 둔다.
        if (offline && best != null) ...[
          const SizedBox(height: 1),
          Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: notice)),
        ],
      ]),
    );
  }
}

/// "🏆 최고 기록 경신!" — '클리어!' 옆의 금색 캡슐.
class _BestBadge extends StatelessWidget {
  const _BestBadge();

  @override
  Widget build(BuildContext context) => Container(
        height: 24,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: SmoothBox(
            color: AppTheme.gold, borderRadius: BorderRadius.circular(12)),
        child: const SfText('🏆 최고 기록 경신!',
            style: TextStyle(
                color: Colors.black,
                fontSize: 12,
                fontWeight: FontWeight.bold)),
      );
}

/// 판 코드(시드) 시트 — 현재 판 코드를 복사하거나, 코드를 입력해 같은 판을 불러온다.
class _BoardCodeSheet extends StatefulWidget {
  const _BoardCodeSheet({required this.code, required this.onLoad});
  final String? code;
  final bool Function(String) onLoad;

  @override
  State<_BoardCodeSheet> createState() => _BoardCodeSheetState();
}

class _BoardCodeSheetState extends State<_BoardCodeSheet> {
  final _input = TextEditingController();
  bool _loadError = false;
  bool _copied = false;

  static const _errorColor = Color.fromRGBO(255, 115, 115, 1);

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _copy() {
    final code = widget.code;
    if (code == null) return;
    Clipboard.setData(ClipboardData(text: code));
    Haptics.tap();
    setState(() => _copied = true);
  }

  void _load() {
    final trimmed = _input.text.trim();
    if (trimmed.isEmpty) return;
    if (widget.onLoad(trimmed)) {
      Haptics.tap();
      Navigator.of(context).pop();
    } else {
      setState(() => _loadError = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    final empty = _input.text.trim().isEmpty;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Column(
        children: [
          Text('지뢰찾기 시드',
              style: TextStyle(
                  color: t.text, fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          SfText('코드를 공유하면 상대도 같은 판을 풀 수 있어요',
              textAlign: TextAlign.center,
              style: TextStyle(color: t.textSecondary, fontSize: 12)),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: SmoothBox(
                color: t.fill, borderRadius: BorderRadius.circular(12)),
            child: Row(
              children: [
                Expanded(
                  child: widget.code == null
                      ? Text('첫 칸을 열면 코드가 나와요',
                          style: TextStyle(
                              color: t.textTertiary,
                              fontSize: 17.7, // 시트가 0.96배로 줄어 화면에서는 17
                              fontWeight: FontWeight.w600))
                      : SelectableText(widget.code!,
                          style: TextStyle(
                              color: t.text,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              fontFamily: monoFont,
                              fontFamilyFallback: monoFallback)),
                ),
                PlainButton(
                  onTap: widget.code == null ? null : _copy,
                  child: Container(
                    width: 44,
                    height: 38,
                    decoration: SmoothBox(
                      color: _copied
                          ? const Color.fromRGBO(51, 166, 89, 1)
                          : t.fillElevated,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: SfIcon(_copied ? CupertinoIcons.checkmark : CupertinoIcons.doc_on_doc, 15, t.text, bold: true),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: TextField(
                    controller: _input,
                    autocorrect: false,
                    // 영문·숫자 코드 — 한글 자판이 먼저 뜨지 않게(대전 메뉴 코드 칸과 같음).
                    keyboardType: TextInputType.visiblePassword,
                    textCapitalization: TextCapitalization.characters,
                    onSubmitted: (_) => _load(),
                    style: TextStyle(
                        color: t.text,
                        fontSize: 15,
                        fontFamily: monoFont,
                        fontFamilyFallback: monoFallback),
                    decoration: InputDecoration(
                      hintText: '코드 입력 (예: I-3F8A2C)',
                      hintStyle: TextStyle(color: t.textTertiary),
                      filled: true,
                      fillColor: t.bg,
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 8),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                            color: _loadError ? _errorColor : t.fillElevated),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                            color: _loadError ? _errorColor : t.fillElevated),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 78,
                height: 44,
                decoration: SmoothBox(
                    color: t.fillElevated,
                    borderRadius: BorderRadius.circular(10)),
                child: PlainButton(
                  onTap: empty ? null : _load,
                  child: Center(
                    child: Text('불러오기',
                        style: TextStyle(
                            color: t.text,
                            fontSize: 14,
                            fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
            ],
          ),
          if (_loadError)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('코드를 인식할 수 없어요. 예: I-3F8A2C',
                    style: const TextStyle(color: _errorColor, fontSize: 11)),
              ),
            ),
        ],
      ),
    );
  }
}
