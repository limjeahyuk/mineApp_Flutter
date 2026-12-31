import 'package:flutter/material.dart';

import '../core/haptics.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/types.dart';
import '../core/ui.dart';
import '../game/item_dock.dart';
import '../game/result_popup.dart';
import '../multiplayer/match_widgets.dart';
import 'treasure_board.dart';
import 'treasure_model.dart';

/// 보물찾기(혼자 연습) — Swift TreasureView 이식. 좌상단 꼭짓점에서 가운데 💎까지 길을 뚫는다.
class TreasureSoloScreen extends StatefulWidget {
  const TreasureSoloScreen({super.key});

  @override
  State<TreasureSoloScreen> createState() => _TreasureSoloScreenState();
}

class _TreasureSoloScreenState extends State<TreasureSoloScreen> {
  final TreasureModel game = TreasureModel(size: 51);
  bool flagMode = true; // 보물찾기는 깃발 위주 플레이라 기본 ON
  bool probing = false;
  bool reviewing = false;
  GameState _lastState = GameState.playing;

  @override
  void initState() {
    super.initState();
    final s = LocalStore.shared;
    game.autoFlagSupplier = () => s.ownedFlags;
    game.onConsumeAutoFlag = () => s.consumeFlag();
    game.onGoldenMineFound = () {
      s.awardGoldenMine();
      Haptics.success();
    };
    game.loadAutoFlagSupply(); // 생성 시점엔 supplier가 없었으므로 다시 채운다
    _lastState = game.state;
    game.addListener(_onGame);
  }

  @override
  void dispose() {
    game.removeListener(_onGame);
    game.dispose();
    super.dispose();
  }

  void _onGame() {
    if (game.state != _lastState) {
      _lastState = game.state;
      setState(() {
        if (game.state != GameState.playing) probing = false;
        if (game.state == GameState.playing) reviewing = false;
      });
      if (game.won) _showResult();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Scaffold(
      backgroundColor: t.bg,
      body: ListenableBuilder(
        listenable: game,
        builder: (context, _) => Stack(
          fit: StackFit.expand,
          children: [
            SafeArea(child: _raceView()),
            if (game.state == GameState.playing)
              SafeArea(
                child: Stack(children: [
                  ItemDock(
                    tickets: game.autoFlagTickets,
                    ticketCap: GachaItem.flag.perGameCap,
                    ticketsUsed: game.flagsUsed,
                    isPlaying: game.state == GameState.playing,
                    probing: probing,
                    onProbingChanged: (v) => setState(() => probing = v),
                    drawerBottomPadding: 100, // 보물 표시 위
                  ),
                ]),
              ),
            if (game.won && reviewing)
              ReviewBar(color: kRaceMe, onTap: _showResult),
          ],
        ),
      ),
    );
  }

  // 위쪽 줄·막대·판의 자리는 대전(treasure_screen)과 같다. 상대 줄만 없다.
  Widget _raceView() => Column(
        children: [
          RaceTopBar(
              title: '보물찾기',
              onBack: _close,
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
                      value: game.progress,
                      color: kRaceMe,
                      labelWidth: 74),
                  const SizedBox(height: 10),
                  Expanded(
                    child: TreasureBoard(
                      game: game,
                      flagMode: flagMode,
                      probing: probing,
                      onProbe: (r, c) {
                        game.useAutoFlag(r, c);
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

  void _close() => Navigator.of(context).pop();

  Future<void> _showResult() async {
    setState(() => reviewing = false);
    final again = await showMatchResult(context,
        won: true,
        emoji: '🏆',
        title: '보물 발견!',
        note: '${timeLabel(game.elapsed)} · 지뢰 ${game.minesHit}번 밟음',
        againLabel: '한 번 더');
    if (!mounted) return;
    if (again == false) return _close();
    setState(() => again == null ? reviewing = true : flagMode = true);
    if (again != null) game.newGame();
  }
}
