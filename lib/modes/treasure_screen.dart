import 'dart:async';

import 'package:flutter/material.dart';

import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/types.dart';
import '../game/item_dock.dart';
import '../game/result_popup.dart';
import '../multiplayer/firebase_match_service.dart';
import '../multiplayer/match_widgets.dart';
import '../multiplayer/multiplayer.dart';
import '../shop/rewarded_ads.dart' show InterstitialAdManager;
import 'stun.dart';
import 'treasure_board.dart';
import 'treasure_controller.dart';
import 'treasure_model.dart';

/// 보물찾기 온라인 레이스 — Swift TreasureMultiplayerView 이식: 상대 검색 → 같은 보드 레이스 → 결과.
class TreasureScreen extends StatefulWidget {
  const TreasureScreen(
      {super.key, required this.mode, @visibleForTesting this.service});
  final RaceMode mode;
  final MatchService? service;

  @override
  State<TreasureScreen> createState() => _TreasureScreenState();
}

class _TreasureScreenState extends State<TreasureScreen> {
  late final TreasureController vm =
      TreasureController(
          widget.service ?? FirebaseMatchService(kind: 'treasure'));
  bool flagMode = true;
  bool probing = false; // 자동깃발 아이템 발동 대기
  bool reviewing = false; // 결과 시트를 닫고 판을 보는 중
  TreasureFlow _lastFlow = TreasureFlow.searching;
  bool _lastStunned = false;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    vm.addListener(_onVm);
    vm.start(widget.mode);
  }

  @override
  void dispose() {
    vm.removeListener(_onVm);
    vm.leave();
    vm.dispose();
    super.dispose();
  }

  void _onVm() {
    if (vm.flow != _lastFlow) {
      _lastFlow = vm.flow;
      if (vm.flow == TreasureFlow.finished) {
        InterstitialAdManager.shared.gameFinished();
        scheduleMicrotask(_showResult);
      }
      if (vm.flow != TreasureFlow.racing) probing = false;
      if (vm.flow == TreasureFlow.racing) reviewing = false;
    }
    if (vm.game.stunned != _lastStunned) {
      _lastStunned = vm.game.stunned;
      if (_lastStunned) probing = false;
    }
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    InterstitialAdManager.shared.maybeShow(context);
    closeMatchScreen(context);
  }

  /// X·뒤로 가기 — 판이 끝나기 전이면 묻는다.
  Future<void> _tryClose() async {
    if (vm.flow == TreasureFlow.racing) {
      if (!await confirmLeaveMatch(context, '나가면 상대가 이겨요.')) return;
      // 묻는 사이 판이 끝났으면 결과는 이미 정해졌다.
      if (mounted && vm.flow == TreasureFlow.racing) vm.leave();
    }
    if (mounted) _close();
  }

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
            return Stack(
              fit: StackFit.expand,
              children: [
                SafeArea(
                  child: vm.flow == TreasureFlow.searching
                      ? _searchingView(t)
                      : _raceView(t),
                ),
                if (vm.flow == TreasureFlow.racing)
                  SafeArea(
                    child: Stack(children: [
                      ItemDock(
                        tickets: g.autoFlagTickets,
                        ticketCap: GachaItem.flag.perGameCap,
                        ticketsUsed: g.flagsUsed,
                        isPlaying:
                            g.state == GameState.playing && !g.stunned,
                        probing: probing,
                        onProbingChanged: (v) => setState(() => probing = v),
                        drawerBottomPadding: 100, // 보물 표시 위
                      ),
                    ]),
                  ),
                if (vm.flow == TreasureFlow.finished && reviewing)
                  ReviewBar(color: kRaceMe, onTap: _showResult),
                if (vm.flow == TreasureFlow.racing)
                  StunBanner(
                      show: g.stunned,
                      tail:
                          '(${g.minesHit}/${TreasureModel.maxMineHits})'),
              ],
            );
          },
        ),
      ),
    );
  }

  // MARK: 검색 중

  Widget _searchingView(AppTheme t) {
    final failure = vm.failure;
    if (failure != null) return MatchFailedView(error: failure, onClose: _close);
    final Widget detail;
    if (vm.rematching) {
      detail = const MatchDetailText('같은 상대와 다시 시작할게요');
    } else if (widget.mode.kind == RaceModeKind.host) {
      detail = RoomCodeBlock(
        code: vm.roomCode,
        shareText: (code) =>
            '보물찾기 대결에 들어와요! 방 코드: $code\n${InviteLink.webURL('treasure', code)}',
      );
    } else {
      detail = const MatchDetailText('같은 보드에서 먼저 가운데 💎를 여는 사람이 승');
    }
    final title = vm.rematching
        ? '상대를 기다리는 중…'
        : switch (widget.mode.kind) {
            RaceModeKind.host => '상대 입장을 기다리는 중…',
            RaceModeKind.join => '방에 입장 중…',
            _ => '상대를 찾는 중…',
          };
    return MatchSearchingView(
        title: title,
        detail: detail,
        random: widget.mode.kind == RaceModeKind.quick,
        onCancel: _close);
  }

  // MARK: 레이스

  Widget _raceView(AppTheme t) {
    final g = vm.game;
    return Column(
      children: [
        RaceTopBar(
            title: '보물찾기',
            onBack: _tryClose,
            flagMode: flagMode,
            onFlag: () => setState(() => flagMode = !flagMode)),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              children: [
                RaceProgressRow(
                    label: '나',
                    title: LocalStore.shared.equippedTitleName,
                    value: g.progress,
                    color: kRaceMe,
                    labelWidth: 74),
                const SizedBox(height: 5),
                RaceProgressRow(
                    label: vm.opponentName,
                    title: vm.opponentTitle,
                    value: vm.opponentProgress,
                    color: kRaceOpp,
                    labelWidth: 74),
                const SizedBox(height: 10),
                Expanded(
                  child: TreasureBoard(
                    game: g,
                    flagMode: flagMode,
                    // 게스트(우하단 출발)는 뒤집어 그려 '내 출발점=좌상단'으로 통일한다.
                    flipped: g.myStart != (0, 0),
                    probing: probing,
                    onProbe: (r, c) {
                      g.useAutoFlag(r, c);
                      setState(() => probing = false);
                    },
                    reviewing: reviewing,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // MARK: 결과

  Future<void> _showResult() async {
    final r = vm.result;
    if (!mounted || _closed || r == null) return;
    setState(() => reviewing = false);
    final won = r == RaceResult.win;
    final again = await showMatchResult(context,
        won: won,
        emoji: won ? '🏆' : '💥',
        title: won ? '승리!' : '패배',
        coins: vm.earnedCoins,
        againLabel: '다시 매칭');
    if (!mounted) return;
    if (again == false) return _close();
    setState(() => again == null ? reviewing = true : flagMode = true);
    if (again != null) vm.rematch();
  }
}
