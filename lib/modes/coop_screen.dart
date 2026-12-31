import 'dart:async';

import 'package:flutter/material.dart';

import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/types.dart';
import '../core/ui.dart';
import '../game/result_popup.dart';
import '../game/game_header.dart';
import '../game/item_dock.dart';
import '../multiplayer/firebase_match_service.dart';
import '../multiplayer/match_widgets.dart';
import '../multiplayer/multiplayer.dart';
import '../progression/title.dart' show TitleBadge;
import '../shop/rewarded_ads.dart' show InterstitialAdManager;
import 'coop_controller.dart';
import 'stun.dart';
import 'touch_board.dart';

/// "너에게 닿기를" 협동 화면 — Swift TouchMultiplayerView 이식.
/// 상대 검색 → 함께 길 뚫기(안개 보드) → 두 사람이 닿으면 둘 다 성공 → 결과.
class CoopScreen extends StatefulWidget {
  const CoopScreen(
      {super.key, required this.mode, @visibleForTesting this.service});
  final RaceMode mode;
  final MatchService? service;

  @override
  State<CoopScreen> createState() => _CoopScreenState();
}

class _CoopScreenState extends State<CoopScreen> {
  late final CoopController vm =
      CoopController(widget.service ?? FirebaseMatchService(kind: 'touch'));
  bool flagMode = true; // 기본 깃발 모드 — 탭=깃발, 길게=칸 열기
  bool probing = false;
  bool reviewing = false;
  final _flagKey = GlobalKey(), _drawerKey = GlobalKey();
  CoopFlow _lastFlow = CoopFlow.searching;
  bool _lastStunned = false;
  bool _closed = false;

  static const _accent = Color.fromRGBO(102, 179, 140, 1); // (0.40,0.70,0.55)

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
      if (vm.flow == CoopFlow.finished) {
        InterstitialAdManager.shared.gameFinished();
        scheduleMicrotask(_showResult);
      }
      if (vm.flow != CoopFlow.racing) probing = false;
      if (vm.flow == CoopFlow.racing) reviewing = false;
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
    if (vm.flow == CoopFlow.racing &&
        !await confirmLeaveMatch(context, '나가면 파트너의 판도 끝나요.')) {
      return;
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
                  child: vm.flow == CoopFlow.searching
                      ? _searchingView(t)
                      : _raceView(t),
                ),
                if (vm.flow == CoopFlow.racing) ...[
                  // 자리는 지뢰찾기 대전(versus_screen)과 같다.
                  SafeArea(
                    child: Align(
                      alignment: Alignment.bottomRight,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 0, 20, 12),
                        child: CircleFlagToggle(
                            key: _flagKey,
                            floating: true,
                            on: flagMode,
                            onTap: () =>
                                setState(() => flagMode = !flagMode)),
                      ),
                    ),
                  ),
                  // 깃발 버튼보다 나중에 그려, 끌어 내려 겹치면 서랍이 위로 온다.
                  SafeArea(
                    child: Stack(children: [
                      ItemDock(
                        drawerKey: _drawerKey,
                        tickets: g.autoFlagTickets,
                        ticketCap: GachaItem.flag.perGameCap,
                        ticketsUsed: g.flagsUsed,
                        isPlaying:
                            g.state == GameState.playing && !g.stunned,
                        probing: probing,
                        onProbingChanged: (v) => setState(() => probing = v),
                        drawerBottomPadding: 147, // 깃발 버튼 위
                        megaphoneTickets: g.megaphoneTickets,
                        megaphoneCap: GachaItem.megaphone.perGameCap,
                        megaphonesUsed: g.megaphonesUsed,
                        onMegaphone: g.useMegaphone,
                      ),
                    ]),
                  ),
                ],
                if (vm.flow == CoopFlow.finished && reviewing)
                  ReviewBar(color: _accent, onTap: _showResult),
                if (vm.flow == CoopFlow.racing)
                  StunBanner(
                      show: g.stunned,
                      second: g.hitDropsFlag ? '파트너 깃발 1개 삭제' : null,
                      other: vm.pings.any((p) => p.mine)
                          ? const CapsuleToast('📣 파트너에게 확성기를 울렸어요!')
                          : null),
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
      detail = const MatchDetailText('같은 파트너와 다시 시작할게요');
    } else if (widget.mode.kind == RaceModeKind.host) {
      detail = RoomCodeBlock(
        code: vm.roomCode,
        shareText: (code) =>
            '‘너에게 닿기를’ 같이 해요! 방 코드: $code\n${InviteLink.webURL('touch', code)}',
      );
    } else {
      detail = const MatchDetailText('서로 길을 뚫어 만나면 둘 다 성공이에요');
    }
    final title = vm.rematching
        ? '파트너를 기다리는 중…'
        : switch (widget.mode.kind) {
            RaceModeKind.host => '파트너 입장을 기다리는 중…',
            RaceModeKind.join => '방에 입장 중…',
            _ => '함께할 사람을 찾는 중…',
          };
    return MatchSearchingView(
        title: title,
        detail: detail,
        random: widget.mode.kind == RaceModeKind.quick,
        onCancel: _close);
  }

  // MARK: 플레이

  Widget _raceView(AppTheme t) {
    final g = vm.game;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
          child: TopBar(
              title: '너에게 닿기를', backLabel: '나가기', onBack: _tryClose),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    AppIcon('🤝', 13),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Row(children: [
                        Flexible(
                          child: Text('${withWa(vm.opponentName)} 길을 뚫어 만나기',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: t.textSecondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600)),
                        ),
                        if (vm.opponentTitle.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          TitleBadge(name: vm.opponentTitle, size: 8),
                        ],
                      ]),
                    ),
                    if (g.minesHit > 0)
                      SfText('💣 ${g.minesHit}',
                          style: const TextStyle(
                              color: kRaceOpp,
                              fontSize: 12,
                              fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: TouchBoard(
                    game: g,
                    flagMode: flagMode,
                    pings: List.of(vm.pings),
                    covers: [_flagKey, _drawerKey],
                    probing: probing,
                    onProbe: (r, c) {
                      g.useAutoFlag(r, c);
                      setState(() => probing = false);
                    },
                    reveal: reviewing,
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
    final win = r == RaceResult.win;
    final best = LocalStore.shared.touchBest;
    final again = await showMatchResult(
      context,
      won: win,
      emoji: win
          ? '🤝'
          : vm.opponentLeft
              ? '👋'
              : '🌫️',
      title: win
          ? '서로에게 닿았어요!'
          : vm.opponentLeft
              ? '게임 종료'
              : '아쉽게 끝났어요',
      note: win
          ? '걸린 시간 ${timeLabel(vm.game.elapsed)}'
              '${best == null ? '' : ' · 최고 기록 ${timeLabel(best)}'}'
          : vm.opponentLeft
              ? '파트너가 나갔어요'
              : '다시 도전해 보세요',
      coins: vm.earnedCoins,
      againLabel: '다시 하기',
    );
    if (!mounted) return;
    if (again == false) return _close();
    setState(() => again == null ? reviewing = true : flagMode = true);
    if (again != null) vm.rematch();
  }
}
