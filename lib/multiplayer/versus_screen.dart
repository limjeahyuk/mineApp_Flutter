import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/board.dart';
import '../core/haptics.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/types.dart';
import '../core/ui.dart';
import '../game/board_widget.dart';
import '../game/game_header.dart';
import '../game/item_dock.dart';
import '../game/result_popup.dart';
import '../progression/title.dart' show TitleBadge;
import '../shop/rewarded_ads.dart' show InterstitialAdManager;
import 'bot_match_service.dart';
import 'firebase_match_service.dart';
import 'match_widgets.dart';
import 'multiplayer.dart';
import 'race_controller.dart';

/// 멀티플레이(레이스) 전체 화면 — Swift MultiplayerView 이식: 상대 검색 → 카운트다운 → 레이스 → 결과.
/// 스피드·지뢰 대결·합동(공유 보드 협동) 공용. 자리비움 경고/항복, 아이템 도크 포함.
class VersusScreen extends StatefulWidget {
  const VersusScreen(
      {super.key, required this.mode, @visibleForTesting this.service});
  final RaceMode mode;
  final MatchService? service;

  @override
  State<VersusScreen> createState() => _VersusScreenState();
}

class _VersusScreenState extends State<VersusScreen>
    with WidgetsBindingObserver {
  late final RaceController vm = RaceController(widget.service ??
      (widget.mode.kind == RaceModeKind.bot
          ? BotMatchService(rule: widget.mode.rule)
          : FirebaseMatchService(kind: 'mine')));
  // 대전은 시작 시 첫 칸이 이미 열려 있으므로 깃발 모드를 기본값으로 둔다.
  bool flagMode = true;
  bool probing = false;
  bool reviewing = false; // 결과 시트를 닫고 판을 보는 중
  RaceFlow _lastFlow = RaceFlow.searching;
  Difficulty? _lastDiff;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    vm.addListener(_onVm);
    final d = widget.mode.difficulty;
    setAppOrientation(allowLandscape: d?.prefersLandscape ?? false);
    vm.start(widget.mode);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    vm.removeListener(_onVm);
    vm.leave();
    vm.dispose();
    setAppOrientation();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 백그라운드(전화·알림)에 있던 시간은 자리비움으로 세지 않는다.
    vm.setSceneActive(state == AppLifecycleState.resumed);
  }

  void _onVm() {
    if (vm.flow != _lastFlow) {
      _lastFlow = vm.flow;
      if (vm.flow == RaceFlow.finished) {
        InterstitialAdManager.shared.gameFinished();
        scheduleMicrotask(_showResult); // 나가면서 끝난 판이면 화면이 먼저 닫힌다
      }
      if (vm.flow != RaceFlow.racing) probing = false;
      if (vm.flow != RaceFlow.finished) reviewing = false;
    }
    if (vm.watching) probing = false; // 지뢰를 밟아 더 둘 수 없다
    final d = vm.match?.difficulty;
    if (d != null && d != _lastDiff) {
      _lastDiff = d;
      setAppOrientation(allowLandscape: d.prefersLandscape);
    }
    if (vm.shouldExit) _close();
  }

  /// 화면 어디든 만지면 자리에 있는 것 — 판을 밀거나 확대하기만 해도 다시 센다.
  void _touched(PointerDownEvent _) {
    if (vm.afkWarning) Haptics.tap();
    vm.stayActive();
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    InterstitialAdManager.shared.maybeShow(context);
    closeMatchScreen(context);
  }

  /// X·뒤로 가기 — 겨루는 중이면 묻고, 나가면 패배로 남긴다.
  Future<void> _tryClose() async {
    if (!vm.isRacing) return _close();
    final leave = await confirmLeaveMatch(
        context,
        _isCoop
            ? '파트너도 함께 나가져요.'
            : '지금 나가면 패배로 기록돼요.');
    if (!mounted) return;
    if (!leave) return vm.stayActive(); // 묻는 창을 누른 것도 움직인 것
    // 묻는 사이 판이 끝났으면 기록은 이미 남았다 — 그대로 닫는다.
    vm.isRacing ? vm.forfeit() : _close();
  }

  RaceRule? get _modeRule =>
      widget.mode.kind == RaceModeKind.join ? null : widget.mode.rule;
  bool get _isCoopLaunch => _modeRule == RaceRule.coop;
  bool get _isCoop => vm.match?.rule == RaceRule.coop;
  bool get _isScoreMode => vm.match?.rule == RaceRule.score;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _tryClose();
      },
      child: Scaffold(
        backgroundColor: t.bg,
        body: ListenableBuilder(
          listenable: vm,
          builder: (context, _) {
            final g = vm.game;
            return Listener(
              onPointerDown: _touched,
              child: Stack(
              fit: StackFit.expand,
              children: [
                SafeArea(
                  child: switch (vm.flow) {
                    RaceFlow.searching => _searchingView(t),
                    RaceFlow.starting => _startingView(),
                    _ => _raceView(t),
                  },
                ),
                if (vm.flow == RaceFlow.racing && !vm.watching) ...[
                  SafeArea(
                    child: Align(
                      alignment: Alignment.bottomRight,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 0, 20, 12),
                        child: CircleFlagToggle(
                            floating: true,
                            on: flagMode,
                            onTap: () =>
                                setState(() => flagMode = !flagMode)),
                      ),
                    ),
                  ),
                  // 깃발 버튼보다 나중에 그려, 끌어 내려 겹치면 서랍이 위로 온다.
                  SafeArea(
                    right: false, // 손잡이는 화면 끝에 붙인다
                    child: Stack(children: [
                      ItemDock(
                        tickets: g.autoFlagTickets,
                        ticketCap: GachaItem.flag.perGameCap,
                        ticketsUsed: g.flagsUsed,
                        isPlaying: g.state == GameState.playing,
                        probing: probing,
                        onProbingChanged: (v) => setState(() => probing = v),
                        drawerBottomPadding: 147, // 깃발 버튼 위
                        radarTickets: g.radarTickets,
                        radarCap: g.difficulty.radarCap,
                        radarsUsed: g.radarsUsed,
                        onRadar: g.useRadar,
                      ),
                    ]),
                  ),
                ],
                if (vm.flow == RaceFlow.finished && reviewing)
                  ReviewBar(
                      color: _isCoop ? kRaceCoop : kRaceMe, onTap: _showResult),
                if (vm.flow == RaceFlow.racing && vm.afkWarning)
                  SafeArea(
                    child: AfkWarningBanner(
                        remaining: vm.afkRemaining, onStay: vm.stayActive),
                  ),
              ],
            ));
          },
        ),
      ),
    );
  }

  // MARK: 상대 검색 중

  Widget _searchingView(AppTheme t) {
    final failure = vm.failure;
    if (failure != null) return MatchFailedView(error: failure, onClose: _close);
    final Widget detail;
    if (vm.rematching) {
      detail = MatchDetailText(
          _isCoop ? '같은 파트너와 다시 시작할게요' : '같은 상대와 다시 시작할게요');
    } else if (widget.mode.kind == RaceModeKind.host) {
      detail = RoomCodeBlock(
        code: vm.roomCode,
        shareText: (code) =>
            '지뢰찾기 대전에 들어와요! 방 코드: $code\n${InviteLink.webURL('mine', code)}',
      );
    } else {
      detail = MatchDetailText(
          _isCoopLaunch ? '같은 보드를 둘이서 함께 풀어요' : '같은 보드로 동시에 겨뤄요');
    }
    return MatchSearchingView(
        title: _searchingTitle,
        detail: detail,
        random: widget.mode.kind == RaceModeKind.quick,
        onCancel: _close);
  }

  String get _searchingTitle {
    if (vm.rematching) return _isCoop ? '파트너를 기다리는 중…' : '상대를 기다리는 중…';
    switch (widget.mode.kind) {
      case RaceModeKind.bot:
        return _isCoopLaunch ? '봇 파트너와 준비 중…' : '봇과 매칭 중…';
      case RaceModeKind.host:
        return _isCoopLaunch ? '파트너 입장을 기다리는 중…' : '상대 입장을 기다리는 중…';
      case RaceModeKind.join:
        return '방에 입장 중…';
      case RaceModeKind.quick:
        return _isCoopLaunch ? '함께할 파트너를 찾는 중…' : '상대를 찾는 중…';
    }
  }

  // MARK: 시작 카운트다운

  Widget _startingView() => MatchStartingView(
        headline: _isCoop ? '파트너를 만났어요!' : '상대를 만났어요!',
        opponentName: vm.match?.opponentName ?? (_isCoop ? '파트너' : '상대'),
        opponentTitle: vm.match?.opponentTitle ?? '',
        countdown: vm.startCountdown,
        footer: _isCoop ? '잠시 후 함께 시작해요' : '잠시 후 시작해요',
        numberColor: _isCoop ? kRaceCoop : kRaceMe,
      );

  // MARK: 레이스

  Widget _raceView(AppTheme t) {
    final sudden = vm.suddenLeft;
    // 남은 지뢰 — 꽂힌 깃발과 이미 터진 지뢰를 뺀 수.
    final mines = vm.game.minesRemaining - vm.game.explodedMines;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 5),
          child: TopBar(
            title: vm.game.rule.title,
            backLabel: '나가기',
            onBack: _tryClose,
            trailing: Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Semantics(
                label: '남은 지뢰 $mines개',
                excludeSemantics: true,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    MineIcon(16.5, color: t.text),
                    const SizedBox(width: 4),
                    Text('$mines',
                        style: TextStyle(
                            color: t.text,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            fontFeatures: const [
                              FontFeature.tabularFigures()
                            ])),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
            child: Column(
              children: [
                _progress(t),
                const SizedBox(height: 10),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      BoardWidget(
                        game: vm.game,
                        flagMode: flagMode,
                        probing: probing,
                        onProbe: _handleProbe,
                        locked: vm.flow == RaceFlow.finished,
                        // 깃발 버튼(64, 오른쪽 20·아래 12)이 판 자리를 덮는 만큼 + 여유 8
                        cover: const Size(84, 72),
                      ),
                      if (sudden != null)
                        Positioned(
                          left: 0,
                          right: 0,
                          top: LocalStore.shared.equippedTitleName.isEmpty
                              ? 17
                              : 2,
                          child: Center(
                              child: _SuddenCapsule(
                                  watching: vm.watching, seconds: sudden)),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _handleProbe(int r, int c) {
    final used = vm.game.useAutoFlag(r, c);
    setState(() => probing = false);
    if (used) {
      Haptics.success();
    } else {
      Haptics.tap();
    }
  }

  Widget _progress(AppTheme t) {
    return Column(
      children: [
        if (_isCoop) ...[
          // 합동: 한 보드를 공유하므로 진행바는 하나(공동 진행도) + 파트너 표시.
          RaceProgressRow(
              label: '함께', value: vm.myBarProgress, color: kRaceCoop),
          const SizedBox(height: 5),
          Row(children: [
            const SfIcon(CupertinoIcons.person_2_fill, 11, kRaceCoop),
            const SizedBox(width: 6),
            Flexible(
              child: Text('${withWa(vm.match?.opponentName ?? '파트너')} 함께 푸는 중',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: t.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500)),
            ),
            const SizedBox(width: 6),
            TitleBadge(name: vm.match?.opponentTitle ?? '', size: 8),
          ]),
        ] else ...[
          RaceProgressRow(
            label: '나',
            title: LocalStore.shared.equippedTitleName,
            value: vm.myBarProgress,
            color: kRaceMe,
            score: _isScoreMode ? vm.myShownScore : null,
          ),
          const SizedBox(height: 5),
          RaceProgressRow(
            label: vm.match?.opponentName ?? '상대',
            title: vm.match?.opponentTitle ?? '',
            value: vm.opponentBarProgress,
            color: kRaceOpp,
            score: _isScoreMode ? vm.opponentShownScore : null,
          ),
        ],
      ],
    );
  }

  // MARK: 결과

  String _resultEmoji(RaceResult r) {
    if (_isCoop) {
      if (vm.opponentLeft) return '👋';
      return r == RaceResult.win ? '🎉' : '💥';
    }
    return switch (r) {
      RaceResult.win => '🏆',
      RaceResult.lose => '💥',
      RaceResult.draw => '🤝',
    };
  }

  String _resultTitle(RaceResult r) {
    if (_isCoop) {
      if (vm.opponentLeft) return '게임 종료';
      return r == RaceResult.win ? '클리어!' : '실패';
    }
    return switch (r) {
      RaceResult.win => '승리!',
      RaceResult.lose => '패배',
      RaceResult.draw => '무승부',
    };
  }

  Future<void> _showResult() async {
    final r = vm.result;
    if (!mounted || _closed || r == null) return;
    setState(() => reviewing = false);
    final again = await showMatchResult(context,
        won: r == RaceResult.win,
        emoji: _resultEmoji(r),
        title: _resultTitle(r),
        coins: vm.earnedCoins,
        note: _isCoop && vm.opponentLeft ? '파트너가 나갔어요' : null,
        againLabel: _isCoop ? '다시 하기' : '다시 매칭');
    if (!mounted) return;
    if (again == false) return _close();
    setState(() => again == null ? reviewing = true : flagMode = true);
    if (again != null) vm.rematch();
  }
}

/// 스피드에서 한 사람이 지뢰를 밟은 뒤의 안내 — 판 위에 떠 있기만 하고 누름을 막지 않는다.
class _SuddenCapsule extends StatelessWidget {
  const _SuddenCapsule({required this.watching, required this.seconds});
  final bool watching;
  final int seconds;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Container(
            constraints: const BoxConstraints(minHeight: 24),
            padding: const EdgeInsets.fromLTRB(12, 3, 11, 3),
            decoration: SmoothBox(
                color: Colors.black.withValues(alpha: 0.82),
                borderRadius: BorderRadius.circular(100)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SfText(
                    watching
                        ? '지뢰를 밟았어요 · 상대를 지켜보는 중'
                        : '상대가 지뢰를 밟았어요 · 조금만 힘내요!',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold)),
                const SizedBox(width: 8),
                Text('$seconds초',
                    style: const TextStyle(
                        color: AppTheme.gold,
                        fontSize: 14,
                        height: 18 / 14,
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()])),
              ],
            ),
          ),
        ),
      );
}
