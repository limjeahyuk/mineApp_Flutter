import 'package:flutter/material.dart';

import '../core/haptics.dart';
import '../core/icons.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/types.dart';
import '../core/ui.dart';
import '../multiplayer/match_widgets.dart';
import '../game/item_dock.dart';
import 'treasure_board.dart';
import 'treasure_model.dart';

/// 보물찾기(혼자 연습) — Swift TreasureView 이식. 좌상단 꼭짓점에서 가운데 보물까지 길을 뚫는다.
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
            SafeArea(
              child: Column(
                children: [
                  Stack(alignment: Alignment.center, children: [
                    AppNavBar(
                      leading: [
                        CircleIconButton(
                            icon: Ic.close,
                            onTap: () => Navigator.of(context).pop())
                      ],
                      trailing: [
                        CircleFlagToggle(
                            on: flagMode,
                            onTap: () => setState(() => flagMode = !flagMode)),
                      ],
                    ),
                    ValueListenableBuilder<int>(
                      valueListenable: game.tick,
                      builder: (_, _, _) => Text(timeLabel(game.elapsed),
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
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            child: Row(children: [
                              StatBlock(
                                  icon: Ic.mine,
                                  label: '밟은 지뢰',
                                  valueSize: 16,
                                  value: '${game.minesHit}'),
                              const Spacer(),
                              Text('혼자 연습',
                                  style:
                                      TextStyle(color: t.text3, fontSize: 12)),
                              const Spacer(),
                              StatBlock(
                                  icon: Ic.flag,
                                  label: '깃발',
                                  end: true,
                                  valueSize: 16,
                                  value: '${game.flagCount}'),
                            ]),
                          ),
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
                          if (!reviewing) ...[
                            const SizedBox(height: 10),
                            Row(children: [
                              Expanded(
                                child: Text(
                                    flagMode
                                        ? '탭: 깃발 · 길게: 열기 · 가운데 보물까지'
                                        : '탭: 열기 · 길게: 깃발 · 가운데 보물까지',
                                    style: TextStyle(
                                        color: t.text3, fontSize: 12)),
                              ),
                              IconCircle(Ic.refresh, onTap: game.newGame),
                              const SizedBox(width: 8),
                              ItemButton(
                                tickets: game.autoFlagTickets,
                                isPlaying: game.state == GameState.playing,
                                probing: probing,
                                onProbingChanged: (v) =>
                                    setState(() => probing = v),
                              ),
                            ]),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (game.won && !reviewing)
              ResultOverlay(
                label: '보물찾기 · 혼자 연습',
                title: '보물 발견',
                subtitle:
                    '${timeLabel(game.elapsed)} · 지뢰 ${game.minesHit}번 밟음',
                children: [
                  FilledWideButton(
                      label: '다시',
                      onTap: () {
                        Haptics.tap();
                        game.newGame();
                      }),
                  FilledWideButton(
                      label: '보드 보기',
                      secondary: true,
                      onTap: () => setState(() => reviewing = true)),
                  TextLinkButton(
                      label: '닫기', onTap: () => Navigator.of(context).pop()),
                ],
              ),
            if (game.won && reviewing)
              SafeArea(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: AppButton('결과 보기',
                        small: true,
                        onTap: () => setState(() => reviewing = false)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
