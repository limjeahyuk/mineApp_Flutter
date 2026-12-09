import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/game_model.dart';
import '../core/haptics.dart';
import '../core/icons.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/types.dart';
import '../core/ui.dart';
import '../ranking/ranking_service.dart';
import 'board_widget.dart';
import 'confetti.dart';

/// 솔로 게임 화면 — Swift ContentView 이식.
/// 상단 바(홈·난이도·⋯) + 헤더(지뢰 카운터·얼굴·타이머) + 보드 + 안내문구 + 떠 있는 깃발 버튼.
/// 가로(최고급)면 얇은 헤더바 한 줄 + 꽉 찬 보드. 패배/클리어/이어하기 팝업, 판 코드 시트.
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
  bool probing = false; // 자동깃발 발동 대기
  bool showLossPopup = false;
  bool showWinPopup = false;
  int? winRank; // 클리어 시 전체 등수(로딩 중·오프라인이면 null)
  bool rankLoading = false;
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
    // 황금지뢰를 깃발로 발견하면 코인을 지급하고 상단에 잠깐 안내한다.
    game.onGoldenMineFound = () {
      _s.awardGoldenMine();
      Haptics.success();
      _coinToast.show('황금지뢰 발견! +${LocalStore.goldenMineReward} 코인');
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
    _coinToast.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 백그라운드로 갈 때 진행 중 솔로 판을 저장 → 앱을 완전히 꺼도 복원 가능.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      final snap = game.makeResumeSnapshot();
      if (snap != null) _s.saveSoloResume(jsonEncode(snap));
    }
  }

  void _onGameChanged() {
    final st = game.state;
    if (st != _lastState) {
      _lastState = st;
      if (st != GameState.playing) probing = false; // 끝/리셋되면 아이템 발동 해제
      showLossPopup = st == GameState.lost;
      if (st == GameState.won) {
        Haptics.success();
        _s.clearSoloResume();
      } else if (st == GameState.lost) {
        Haptics.error();
        _s.clearSoloResume();
      }
    }
    final win = game.soloWinResult;
    if (win != null && !identical(win, _lastWin)) {
      _lastWin = win;
      // 기록되는 솔로 클리어에서만 채워진다 → 결과 팝업 + 등수 조회.
      winRank = null;
      rankLoading = true;
      showWinPopup = true;
      RankingService().onlineRank(win.difficulty).then((rank) {
        if (!mounted) return;
        setState(() {
          winRank = rank;
          rankLoading = false;
        });
      });
    } else if (win == null) {
      _lastWin = null;
    }
    if (game.difficulty != _lastDifficulty) {
      // 코드 불러오기로 난이도가 바뀌면 방향도 맞춘다.
      _lastDifficulty = game.difficulty;
      setAppOrientation(allowLandscape: game.difficulty.prefersLandscape);
    }
  }

  /// 같은 판 재시작 — 깃발 모드는 꺼진 상태로.
  void _restartGame() {
    setState(() => flagMode = false);
    game.resetCurrentGame();
  }

  /// 새 판 생성 — 깃발 모드를 끈 상태로.
  void _startNewBoard() {
    setState(() => flagMode = false);
    game.newGame();
  }

  /// 홈으로 — 진행 중 판은 버린다(이어하기는 앱 종료 후 복원용).
  void _goHome() {
    Haptics.tap();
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
                if (showLossPopup) _lossPopup(t),
                if (showWinPopup) _winPopup(t),
                if (pendingResume != null) _resumePopup(t),
                ToastOverlay(
                  controller: _coinToast,
                  alignment: Alignment.topCenter,
                  padding: const EdgeInsets.only(top: 8),
                  fontSize: 14,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // MARK: 레이아웃

  /// 고급·최고급(세로)은 촘촘한 레이아웃.
  bool get _dense => game.difficulty.index >= Difficulty.expert.index;

  Widget _standardLayout(AppTheme t) {
    final dense = _dense;
    return Column(
      children: [
        _constrained(_topBar(t)),
        Expanded(
          child: Padding(
            padding: dense
                ? const EdgeInsets.fromLTRB(10, 8, 10, 6)
                : const EdgeInsets.fromLTRB(12, 16, 12, 12),
            child: Column(
              children: [
                _constrained(_header(t)),
                SizedBox(height: dense ? 8 : 0),
                Expanded(child: _boardArea()),
                SizedBox(height: dense ? 6 : 0),
                _constrained(_statusText(t)),
                SizedBox(height: dense ? 8 : 14),
                _constrained(_actionRow(t)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _constrained(Widget child) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _contentMaxWidth),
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

  Widget _boardArea() => BoardWidget(
    game: game,
    flagMode: flagMode,
    probing: probing,
    onProbe: _handleProbe,
  );

  // MARK: 상단 바 (‹ 홈 · 난이도 · ⋯ 판 코드)

  Widget _topBar(AppTheme t) {
    return AppNavBar(
      leading: [BackTopButton(onTap: _goHome)],
      title: game.difficulty.label,
      trailing: [
        IconCircle(Ic.more, semanticLabel: '판 코드', onTap: () {
          Haptics.tap();
          _openCodeSheet();
        }),
      ],
    );
  }

  // MARK: 헤더 (남은 지뢰 / 얼굴=같은 판 다시 시작 / 시간)

  Widget _header(AppTheme t) {
    final dense = _dense;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: dense ? 30 : 8),
      child: Row(
        children: [
          SizedBox(
            width: dense ? 70 : 80,
            child: StatBlock(
                icon: Ic.mine,
                label: '남은 지뢰',
                valueSize: dense ? 18 : 22,
                value: _fmt3(game.minesRemaining)),
          ),
          const Spacer(),
          _faceButton(t, dense: dense),
          const Spacer(),
          SizedBox(
            width: dense ? 70 : 80,
            child: StatBlock(
                icon: Ic.clock,
                label: '시간',
                end: true,
                valueSize: dense ? 18 : 22,
                value: game.difficulty.formatTimer(game.elapsed)),
          ),
        ],
      ),
    );
  }

  Ic get _face => switch (game.state) {
        GameState.won => Ic.faceWin,
        GameState.lost => Ic.faceLose,
        _ => Ic.faceSmile,
      };

  static String _fmt3(int v) {
    final n = v.clamp(-99, 999);
    return n < 0
        ? '-${(-n).toString().padLeft(2, '0')}'
        : n.toString().padLeft(3, '0');
  }

  Widget _faceButton(AppTheme t, {bool dense = false}) => IconCircle(
        _face,
        semanticLabel: '같은 판 다시 시작',
        large: !dense,
        background: t.card2,
        iconSize: dense ? 24 : 28,
        onTap: () {
          Haptics.tap();
          _restartGame();
        },
      );

  // MARK: 하단 버튼 줄 — 깃발 모드 · 자동깃발 · 레이더

  Widget _actionRow(AppTheme t) {
    final playing = game.state == GameState.playing;
    final h = _dense ? 44.0 : 48.0;
    final fs = _dense ? 14.0 : 15.0;
    return Row(
      children: [
        Expanded(
          flex: 12,
          child: Semantics(
            toggled: flagMode,
            child: AppButton('깃발 모드',
                icon: Ic.flag,
                height: h,
                fontSize: fs,
                kind: flagMode ? BtnKind.primary : BtnKind.secondary,
                onTap: () {
              Haptics.tap();
              setState(() => flagMode = !flagMode);
            }),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          flex: 10,
          child: Semantics(
            label: '자동깃발 ${game.autoFlagTickets}개',
            child: AppButton('${game.autoFlagTickets}',
                icon: Ic.autoFlag,
                height: h,
                fontSize: fs,
                kind: probing ? BtnKind.primary : BtnKind.secondary,
                onTap: playing && (probing || game.autoFlagTickets > 0)
                    ? () {
                        Haptics.tap();
                        setState(() => probing = !probing);
                      }
                    : null),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          flex: 10,
          child: Semantics(
            label: '레이더 ${game.radarTickets}개',
            child: AppButton('${game.radarTickets}',
                icon: Ic.radar,
                height: h,
                fontSize: fs,
                kind: BtnKind.secondary,
                onTap: playing && game.radarTickets > 0 ? _fireRadar : null),
          ),
        ),
      ],
    );
  }

  // MARK: 얇은 헤더바 (가로 전용)

  Widget _compactBar(AppTheme t) {
    Widget value(String v) => Text(v,
        style: TextStyle(
            color: t.text,
            fontSize: 16,
            fontWeight: FontWeight.w700,
            fontFeatures: AppText.tabular));
    Widget small(Ic icon, VoidCallback? onTap,
            {bool on = false, String? badge, String? label}) =>
        Semantics(
          label: label,
          button: true,
          child: PlainButton(
            onTap: onTap,
            child: Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 9),
              decoration: BoxDecoration(
                  color: on ? t.accentBg : t.card,
                  borderRadius: BorderRadius.circular(8)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                AppIcon(icon,
                    size: 17,
                    color: on
                        ? AppTheme.onAccent
                        : (onTap == null ? t.text3 : t.text)),
                if (badge != null) ...[
                  const SizedBox(width: 4),
                  Text(badge,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: on ? AppTheme.onAccent : t.text)),
                ],
              ]),
            ),
          ),
        );
    final playing = game.state == GameState.playing;
    return Row(
      children: [
        small(Ic.back, _goHome, label: '홈'),
        const SizedBox(width: 10),
        AppIcon(Ic.mine, size: 14, color: t.text3),
        const SizedBox(width: 4),
        value(_fmt3(game.minesRemaining)),
        const Spacer(),
        small(Ic.flag, () {
          Haptics.tap();
          setState(() => flagMode = !flagMode);
        }, on: flagMode, label: '깃발 모드'),
        const SizedBox(width: 6),
        small(
            Ic.autoFlag,
            playing && (probing || game.autoFlagTickets > 0)
                ? () => setState(() => probing = !probing)
                : null,
            on: probing,
            badge: '${game.autoFlagTickets}',
            label: '자동깃발'),
        const SizedBox(width: 6),
        small(Ic.radar, playing && game.radarTickets > 0 ? _fireRadar : null,
            badge: '${game.radarTickets}', label: '레이더'),
        const SizedBox(width: 10),
        _faceButton(t, dense: true),
        const SizedBox(width: 10),
        AppIcon(Ic.clock, size: 14, color: t.text3),
        const SizedBox(width: 4),
        value(game.difficulty.formatTimer(game.elapsed)),
        const Spacer(),
        small(Ic.more, () {
          Haptics.tap();
          _openCodeSheet();
        }, label: '판 코드'),
      ],
    );
  }

  // MARK: 안내 문구

  Widget _statusText(AppTheme t) {
    String text;
    switch (game.state) {
      case GameState.won:
        final code = game.boardCode;
        if (code != null) {
          final best = game.bestTime(code) ?? game.elapsed;
          text = '${game.elapsed}초 클리어 · 이 판 최고 $best초';
        } else {
          text = '클리어! 새 게임을 시작하려면 얼굴을 누르세요.';
        }
      case GameState.lost:
        text = '지뢰를 밟았어요. 얼굴을 눌러 다시 도전!';
      default:
        if (probing) {
          text = '자동깃발 · 숫자칸을 선택하면 주변 지뢰에 깃발을 꽂아요';
        } else if (flagMode) {
          text = '탭: 깃발 꽂기 · 길게 누르기: 칸 열기 (깃발 모드)';
        } else {
          text = '숫자를 탭하면 주변 3×3이 빛나요 · 길게 누르기: 깃발';
        }
    }
    return Text(text,
        textAlign: TextAlign.center,
        style: TextStyle(color: t.text2, fontSize: _dense ? 11 : 13));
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
        onNewBoard: _startNewBoard,
        onLoad: (code) {
          final ok = game.loadCode(code);
          if (ok) setState(() => flagMode = false);
          return ok;
        },
      ),
    );
  }

  // MARK: 팝업 공통 — dim 위 가운데 카드

  Widget _popup(AppTheme t, List<Widget> children) => Container(
        color: t.dim,
        padding: const EdgeInsets.all(32),
        child: AppPopup(children: children),
      );

  Widget _buttons(List<Widget> children) => Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              children[i],
            ],
          ],
        ),
      );

  // MARK: 이어하기 팝업 (앱 종료 후 복원)

  Widget _resumePopup(AppTheme t) {
    final snap = pendingResume!;
    final diffName =
        Difficulty.fromLabel((snap['difficulty'] as String?) ?? '')?.label ??
            '';
    final secs = (snap['elapsed'] as num?)?.toInt() ?? 0;
    return _popup(t, [
      Text('이어서 할까요?', style: AppPopup.title(t)),
      const SizedBox(height: 10),
      Text('$diffName · $secs초까지 진행한 판이 있어요.',
          textAlign: TextAlign.center, style: AppPopup.body(t)),
      _buttons([
        AppButton('이어서 하기', onTap: () {
          Haptics.tap();
          setState(() => flagMode = false);
          game.restore(snap);
          setAppOrientation(allowLandscape: game.difficulty.prefersLandscape);
          _s.clearSoloResume(); // 복원으로 소비 — 다음 백그라운드에서 다시 저장된다
          setState(() => pendingResume = null);
        }),
        AppButton('새로 하기', kind: BtnKind.secondary, onTap: () {
          Haptics.tap();
          _s.clearSoloResume();
          setState(() => pendingResume = null);
          game.startSolo(widget.initialDifficulty);
        }),
      ]),
    ]);
  }

  // MARK: 패배 팝업 (재시도)

  Widget _lossPopup(AppTheme t) {
    final canContinue = game.canContinue;
    return _popup(t, [
      Text('지뢰를 밟았어요', style: AppPopup.title(t)),
      const SizedBox(height: 10),
      Text(
          canContinue
              ? '이어서 계속하거나, 새로운 판으로 다시 시작할 수 있어요.'
              : '새로운 판으로 다시 시작할까요?',
          textAlign: TextAlign.center,
          style: AppPopup.body(t)),
      _buttons([
        if (canContinue) ...[
          AppButton('이어하기', onTap: () {
            Haptics.tap();
            setState(() => showLossPopup = false);
            game.continueGame();
          }),
          Text('이어한 판은 최고기록·랭킹에 기록되지 않아요.',
              textAlign: TextAlign.center, style: AppText.cap(t)),
        ],
        Padding(
          padding: EdgeInsets.only(top: canContinue ? 4 : 0),
          child: AppButton('새 판으로 다시',
              kind: canContinue ? BtnKind.secondary : BtnKind.primary,
              onTap: () {
            Haptics.tap();
            _startNewBoard();
          }),
        ),
        AppButton('보드 보기',
            kind: BtnKind.plain,
            onTap: () => setState(() => showLossPopup = false)),
      ]),
    ]);
  }

  // MARK: 클리어 팝업 (기록 + 등수 + 다시하기/홈)

  Widget _winPopup(AppTheme t) {
    final result = game.soloWinResult;
    final best = result == null ? null : _s.soloBest(result.difficulty);
    final diff = result?.difficulty ?? game.difficulty;
    return Stack(
      children: [
        Positioned.fill(child: Container(color: t.dim)),
        const Positioned.fill(child: ConfettiView()),
        Positioned.fill(
          child: _WinCardAnimator(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: AppPopup(children: [
                Text('${diff.label} 클리어', style: AppText.label(t)),
                const SizedBox(height: 8),
                Text(timeLabel(result?.timeSec ?? game.elapsed),
                    style: TextStyle(
                        color: t.text,
                        fontSize: 44,
                        height: 1.15,
                        letterSpacing: -0.9,
                        fontWeight: FontWeight.w700,
                        fontFeatures: AppText.tabular)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: [
                    if (result?.isBest == true)
                      const AppTag('최고 기록 경신', accent: true)
                    else if (best != null)
                      AppTag('내 최고 ${timeLabel(best)}'),
                    if (rankLoading)
                      const AppTag('등수 집계 중…')
                    else if (winRank != null)
                      AppTag('전체 $winRank등')
                    else
                      const AppTag('등수는 온라인에서 표시'),
                  ],
                ),
                _buttons([
                  AppButton('한 번 더', onTap: () {
                    Haptics.tap();
                    setState(() => showWinPopup = false);
                    _startNewBoard();
                  }),
                  AppButton('홈으로', kind: BtnKind.secondary, onTap: () {
                    Haptics.tap();
                    showWinPopup = false;
                    _s.clearSoloResume();
                    setAppOrientation();
                    Navigator.of(context).pop();
                  }),
                  AppButton('결과 보기',
                      kind: BtnKind.plain,
                      onTap: () => setState(() => showWinPopup = false)),
                ]),
              ]),
            ),
          ),
        ),
      ],
    );
  }
}

/// 카드가 통통 튀며 등장(0.7 → 1 스프링 오버슈트 + 페이드).
class _WinCardAnimator extends StatefulWidget {
  const _WinCardAnimator({required this.child});
  final Widget child;

  @override
  State<_WinCardAnimator> createState() => _WinCardAnimatorState();
}

class _WinCardAnimatorState extends State<_WinCardAnimator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 550))
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = Tween(begin: 0.7, end: 1.0)
        .animate(CurvedAnimation(parent: _c, curve: Curves.elasticOut));
    return FadeTransition(
      opacity: CurvedAnimation(parent: _c, curve: const Interval(0, 0.4)),
      child: ScaleTransition(scale: scale, child: widget.child),
    );
  }
}

/// 판 코드(시드) 시트 — 현재 판 코드를 복사하거나, 코드를 입력해 같은 판을 불러온다.
class _BoardCodeSheet extends StatefulWidget {
  const _BoardCodeSheet(
      {required this.code, required this.onNewBoard, required this.onLoad});
  final String? code;
  final VoidCallback onNewBoard;
  final bool Function(String) onLoad;

  @override
  State<_BoardCodeSheet> createState() => _BoardCodeSheetState();
}

class _BoardCodeSheetState extends State<_BoardCodeSheet> {
  final _input = TextEditingController();
  bool _loadError = false;
  bool _copied = false;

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
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('판 코드',
              style: TextStyle(
                  color: t.text, fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('코드를 공유하면 상대도 같은 판을 풀 수 있어요', style: AppText.t2(t)),
          const SizedBox(height: 20),
          AppCard(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('이 판', style: AppText.label(t)),
                      const SizedBox(height: 4),
                      SelectableText(widget.code ?? '—',
                          style: TextStyle(
                              color: t.text,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.9,
                              fontFeatures: AppText.tabular)),
                    ],
                  ),
                ),
                IconCircle(_copied ? Ic.check : Ic.copy,
                    semanticLabel: '코드 복사',
                    background: t.card2,
                    color: _copied ? t.accent : null,
                    onTap: widget.code == null ? null : _copy),
                const SizedBox(width: 8),
                AppButton('새 판', small: true, onTap: () {
                  Haptics.tap();
                  widget.onNewBoard();
                  Navigator.of(context).pop();
                }),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text('다른 판 불러오기', style: AppText.label(t)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: AppField(
                  controller: _input,
                  hint: '코드 입력 (예: I-3F8A2C)',
                  textCapitalization: TextCapitalization.characters,
                  onSubmitted: (_) => _load(),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 92,
                child: AppButton('불러오기',
                    kind: BtnKind.secondary,
                    fontSize: 15,
                    onTap: empty ? null : _load),
              ),
            ],
          ),
          if (_loadError)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('코드를 인식할 수 없어요. 예: I-3F8A2C',
                  style: TextStyle(color: t.flag, fontSize: 12)),
            ),
        ],
      ),
    );
  }
}
