import 'package:flutter/material.dart';

import '../core/icons.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/types.dart';
import '../core/ui.dart';
import '../game/item_dock.dart';
import '../multiplayer/firebase_match_service.dart';
import '../multiplayer/match_widgets.dart';
import '../multiplayer/multiplayer.dart';
import 'coop_controller.dart';
import 'touch_board.dart';

/// "너에게 닿기를" 협동 화면 — Swift TouchMultiplayerView 이식.
/// 상대 검색 → 함께 길 뚫기(안개 보드) → 두 사람이 닿으면 둘 다 성공 → 결과.
class CoopScreen extends StatefulWidget {
  const CoopScreen({super.key, required this.mode});
  final RaceMode mode;

  @override
  State<CoopScreen> createState() => _CoopScreenState();
}

class _CoopScreenState extends State<CoopScreen> {
  late final CoopController vm =
      CoopController(FirebaseMatchService(kind: 'touch'));
  bool flagMode = true; // 기본 깃발 모드 — 탭=깃발, 길게=칸 열기
  bool probing = false;
  bool reviewing = false;
  CoopFlow _lastFlow = CoopFlow.searching;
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
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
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
                if (vm.flow == CoopFlow.finished &&
                    vm.result != null &&
                    !reviewing)
                  _resultOverlay(t, vm.result!),
                if (vm.flow == CoopFlow.finished && reviewing) _reviewBar(),
                if (vm.flow == CoopFlow.racing && g.stunned)
                  SafeArea(child: _stunBanner()),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _stunBanner() => Align(
        alignment: Alignment.topCenter,
        child: Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
              color: AppTheme.dangerRed,
              borderRadius: BorderRadius.circular(12)),
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            Text('지뢰! 잠깐 멈춤… (파트너 깃발 1개 떨어짐)',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.bold)),
          ]),
        ),
      );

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
        footer: '친구가 이 코드를 입력하면 함께 시작돼요',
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
    return MatchSearchingView(title: title, detail: detail, onCancel: _close);
  }

  // MARK: 플레이 — 상단(✕ · 시간 · 깃발) · 파트너 카드 · 안개 보드 · 범례/아이템

  Widget _raceView(AppTheme t) {
    final g = vm.game;
    return Column(
      children: [
        Stack(alignment: Alignment.center, children: [
          AppNavBar(
            leading: [CircleIconButton(icon: Ic.close, onTap: _close)],
            trailing: [
              CircleFlagToggle(
                  on: flagMode,
                  onTap: () => setState(() => flagMode = !flagMode)),
            ],
          ),
          ValueListenableBuilder<int>(
            valueListenable: g.tick,
            builder: (_, _, _) => Text(timeLabel(g.elapsed),
                style: TextStyle(
                    color: t.text,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppText.tabular)),
          ),
        ]),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
            child: Column(
              children: [
                AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${vm.opponentName}와 길을 뚫어 만나기',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: t.text,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600)),
                            if (vm.opponentTitle.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text('파트너 칭호 · ${vm.opponentTitle}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      TextStyle(color: t.text3, fontSize: 11)),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      StatBlock(
                          icon: Ic.mine,
                          label: '밟은 지뢰',
                          end: true,
                          valueSize: 16,
                          value: '${g.minesHit}'),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: TouchBoard(
                    game: g,
                    flagMode: flagMode,
                    pings: List.of(vm.pings),
                    probing: probing,
                    onProbe: (r, c) {
                      g.useAutoFlag(r, c);
                      setState(() => probing = false);
                    },
                    reveal: reviewing,
                  ),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  BoardLegend(
                      swatch: Container(
                          decoration: BoxDecoration(
                              color: t.cellFog,
                              borderRadius: BorderRadius.circular(3))),
                      label: '안개'),
                  const SizedBox(width: 12),
                  BoardLegend(
                      swatch: Container(
                          decoration: BoxDecoration(
                              color: t.cellClosed,
                              borderRadius: BorderRadius.circular(3),
                              border: Border.all(color: t.accent, width: 1.5))),
                      label: '열 수 있는 칸'),
                  const Spacer(),
                  if (vm.flow == CoopFlow.racing)
                    ItemButton(
                      tickets: g.autoFlagTickets,
                      isPlaying: g.state == GameState.playing && !g.stunned,
                      probing: probing,
                      onProbingChanged: (v) => setState(() => probing = v),
                      megaphoneTickets: g.megaphoneTickets,
                      onMegaphone: g.useMegaphone,
                    ),
                ]),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // MARK: 결과

  Widget _resultOverlay(AppTheme t, RaceResult r) {
    final win = r == RaceResult.win;
    final best = LocalStore.shared.touchBest;
    return ResultOverlay(
      label: '너에게 닿기를',
      title: win ? '서로에게 닿았어요' : '아쉽게 끝났어요',
      subtitle: vm.opponentLeft
          ? '상대가 나가서 함께 도달하지 못했어요'
          : (win
              ? '걸린 시간 ${timeLabel(vm.game.elapsed)}${best != null ? ' · 최고 ${timeLabel(best)}' : ''}'
              : '다시 도전해 보세요'),
      children: [
        FilledWideButton(
            label: '다시 하기',
            onTap: () {
              setState(() => flagMode = true);
              vm.rematch();
            }),
        if (win)
          FilledWideButton(
              label: '보드 보기',
              secondary: true,
              onTap: () => setState(() => reviewing = true)),
        TextLinkButton(label: '나가기', onTap: _close),
      ],
    );
  }

  Widget _reviewBar() => SafeArea(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 56),
            child: AppButton('결과 보기',
                small: true,
                onTap: () => setState(() => reviewing = false)),
          ),
        ),
      );
}
