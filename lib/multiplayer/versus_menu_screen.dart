import 'package:flutter/material.dart';

import '../core/board.dart';
import '../core/haptics.dart';
import '../core/icons.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../guide/practice.dart';
import '../modes/coop_screen.dart';
import '../modes/treasure_screen.dart';
import '../modes/treasure_solo_screen.dart';
import '../shop/shop_screen.dart';
import 'multiplayer.dart';
import 'versus_screen.dart';

/// 어떤 게임으로 대전할지.
enum GameType {
  mine(Ic.mine, '지뢰찾기', OnboardKind.mine),
  treasure(Ic.treasure, '보물찾기', OnboardKind.treasure),
  coop(Ic.coop, '너에게 닿기를', OnboardKind.touch);

  const GameType(this.icon, this.title, this.practice);
  final Ic icon;
  final String title;
  final OnboardKind practice; // 연습 보드
}

/// 멀티 플레이 페이지(홈에서 풀스크린) — 시안: 게임 → (지뢰찾기면) 방식 → 난이도 → 상대를
/// 차례로 고른다. 앞 단계를 바꾸면 뒤 단계는 처음부터. 맨 아래 초대 코드로 참가.
class VersusMenuScreen extends StatefulWidget {
  const VersusMenuScreen({super.key});

  @override
  State<VersusMenuScreen> createState() => _VersusMenuScreenState();
}

class _VersusMenuScreenState extends State<VersusMenuScreen> {
  GameType? game;
  RaceRule? rule;
  Difficulty? difficulty;
  final TextEditingController _codeCtrl = TextEditingController();

  static const _contentMaxWidth = 460.0;
  static const _rules = {
    RaceRule.speed: ('스피드', '같은 보드를 각자 풀어, 안전한 칸을 먼저 다 연 사람이 승리'),
    RaceRule.score: ('지뢰 대결', '한 보드를 함께 보며, 깃발로 지뢰를 더 많이 맞힌 사람이 승리'),
    RaceRule.coop: ('합동', '둘이 함께 풀어 모두 열면 승리 · 한 명이라도 밟으면 함께 패배'),
  };

  String get _normalizedCode => RoomCode.normalize(_codeCtrl.text);

  @override
  void initState() {
    super.initState();
    _codeCtrl.addListener(() {
      final n = RoomCode.normalize(_codeCtrl.text);
      if (n != _codeCtrl.text) {
        _codeCtrl.value = TextEditingValue(
            text: n, selection: TextSelection.collapsed(offset: n.length));
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  /// 메뉴를 게임으로 바꿔 넣는다(닫으면 홈으로).
  void _open(Widget screen) {
    Haptics.tap();
    pushGame(context, () => screen, replace: true);
  }

  /// 초대 코드 참가 — 고른 게임의 방으로(아직 안 골랐으면 지뢰찾기).
  void _join() {
    final code = _normalizedCode;
    if (code.isEmpty) return;
    final mode = RaceMode.join(code);
    _open(switch (game) {
      GameType.treasure => TreasureScreen(mode: mode),
      GameType.coop => CoopScreen(mode: mode),
      _ => VersusScreen(mode: mode),
    });
  }

  bool get _showOpponents =>
      game == GameType.treasure ||
      game == GameType.coop ||
      (game == GameType.mine && rule != null && difficulty != null);

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Scaffold(
      backgroundColor: t.bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _contentMaxWidth),
            child: Column(
              children: [
                _navBar(t),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, c) => SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                      child: ConstrainedBox(
                        constraints:
                            BoxConstraints(minHeight: c.maxHeight - 36),
                        child: IntrinsicHeight(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _section(t, '어떤 게임을 할까요?', _gameGrid(t)),
                              if (game == GameType.mine) ...[
                                const SizedBox(height: 24),
                                _section(t, '어떻게 겨룰까요?', _ruleStep(t)),
                              ],
                              if (game == GameType.mine && rule != null) ...[
                                const SizedBox(height: 24),
                                _section(t, '난이도', _levelStep(t)),
                              ],
                              if (_showOpponents) ...[
                                const SizedBox(height: 24),
                                _section(t, '누구와 할까요?', _opponentStep(t)),
                              ],
                              const Spacer(),
                              const SizedBox(height: 24),
                              _joinRow(t),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _navBar(AppTheme t) => AppNavBar(
        leading: [
          IconCircle(Ic.back, semanticLabel: '뒤로', onTap: () {
            Haptics.tap();
            Navigator.of(context).pop();
          }),
        ],
        title: '멀티 플레이',
        trailing: [
          ListenableBuilder(
            listenable: LocalStore.shared,
            builder: (_, _) => TopButton(
              onTap: () {
                Haptics.tap();
                presentSheet(context, (_) => const ShopScreen(initialTab: 1));
              },
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                AppIcon(Ic.coin, size: 18, color: t.text2),
                const SizedBox(width: 6),
                Text(formatNumber(LocalStore.shared.coins),
                    style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontFeatures: AppText.tabular)),
              ]),
            ),
          ),
        ],
      );

  Widget _section(AppTheme t, String title, Widget body) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(title,
                style: TextStyle(
                    color: t.text, fontSize: 15, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 10),
          body,
        ],
      );

  /// 92 높이 정사각형 타일(아이콘 + 이름). `selected`=테두리 강조, `primary`=포인트 채움.
  Widget _tile(AppTheme t,
      {required Ic icon,
      required String label,
      required VoidCallback onTap,
      bool selected = false,
      bool primary = false}) {
    final fg = primary ? AppTheme.onAccent : t.text;
    return PlainButton(
      onTap: onTap,
      child: Container(
        height: 92,
        decoration: BoxDecoration(
          color: primary
              ? t.accentBg
              : (selected ? t.accentSoft : t.card),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: selected ? t.accent : Colors.transparent, width: 1.5),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AppIcon(icon,
                size: 26,
                color: primary ? fg : (selected ? t.accent : t.text2)),
            const SizedBox(height: 8),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: fg, fontSize: 14, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  Widget _grid(List<Widget> tiles) => Row(
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: tiles[i]),
          ],
        ],
      );

  Widget _gameGrid(AppTheme t) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _grid([
            for (final g in GameType.values)
              Semantics(
                selected: game == g,
                child: _tile(t,
                    icon: g.icon,
                    label: g.title,
                    selected: game == g, onTap: () {
                  Haptics.tap();
                  setState(() {
                    game = g;
                    rule = null;
                    difficulty = null;
                  });
                }),
              ),
          ]),
          if (game != null)
            PlainButton(
              onTap: () => openPractice(context, game!.practice),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                child: Text('처음이라면 연습 보드부터',
                    style: TextStyle(
                        color: t.accent,
                        fontSize: 14,
                        fontWeight: FontWeight.w500)),
              ),
            ),
        ],
      );

  Widget _ruleStep(AppTheme t) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OptionChips<RaceRule>(
            value: rule,
            items: {for (final e in _rules.entries) e.key: e.value.$1},
            onChanged: (r) {
              Haptics.tap();
              setState(() {
                rule = r;
                difficulty = null;
              });
            },
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(rule == null ? '방식을 고르면 설명이 보여요' : _rules[rule]!.$2,
                style: TextStyle(color: t.text2, fontSize: 13)),
          ),
        ],
      );

  Widget _levelStep(AppTheme t) => Row(
        children: [
          for (final (i, d) in Difficulty.values.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: PlainButton(
                onTap: () {
                  Haptics.tap();
                  setState(() => difficulty = d);
                },
                child: Container(
                  height: 52,
                  decoration: BoxDecoration(
                      color: d == difficulty ? t.accentBg : t.card2,
                      borderRadius: BorderRadius.circular(10)),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(d.label,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: d == difficulty
                                  ? AppTheme.onAccent
                                  : t.text2)),
                      const SizedBox(height: 2),
                      Opacity(
                        opacity: .75,
                        child: Text('${d.rows}×${d.cols}',
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                fontFeatures: AppText.tabular,
                                color: d == difficulty
                                    ? AppTheme.onAccent
                                    : t.text2)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      );

  Widget _opponentStep(AppTheme t) {
    switch (game!) {
      case GameType.mine:
        final d = difficulty!, r = rule!;
        return _grid([
          _tile(t,
              icon: Ic.quick,
              label: '랜덤 매칭',
              primary: true,
              onTap: () => _open(VersusScreen(mode: RaceMode.quick(d, r)))),
          _tile(t,
              icon: Ic.bot,
              label: '봇과 대전',
              onTap: () => _open(VersusScreen(mode: RaceMode.bot(d, r)))),
          _tile(t,
              icon: Ic.invite,
              label: '친구와 하기',
              onTap: () => _open(VersusScreen(mode: RaceMode.host(d, r)))),
        ]);
      case GameType.treasure:
        return _grid([
          _tile(t,
              icon: Ic.quick,
              label: '랜덤 매칭',
              primary: true,
              onTap: () => _open(TreasureScreen(
                  mode: RaceMode.quick(Difficulty.intermediate, RaceRule.speed)))),
          _tile(t,
              icon: Ic.person,
              label: '혼자 연습',
              onTap: () => _open(const TreasureSoloScreen())),
          _tile(t,
              icon: Ic.invite,
              label: '친구와 하기',
              onTap: () => _open(TreasureScreen(
                  mode: RaceMode.host(Difficulty.intermediate, RaceRule.speed)))),
        ]);
      case GameType.coop:
        return _grid([
          _tile(t,
              icon: Ic.quick,
              label: '랜덤 매칭',
              primary: true,
              onTap: () => _open(CoopScreen(
                  mode: RaceMode.quick(Difficulty.intermediate, RaceRule.coop)))),
          _tile(t,
              icon: Ic.invite,
              label: '친구와 하기',
              onTap: () => _open(CoopScreen(
                  mode: RaceMode.host(Difficulty.intermediate, RaceRule.coop)))),
        ]);
    }
  }

  Widget _joinRow(AppTheme t) => Row(
        children: [
          Expanded(
            child: AppField(
              controller: _codeCtrl,
              hint: '초대 코드로 참가 (예: ABC234)',
              textCapitalization: TextCapitalization.characters,
              onSubmitted: (_) => _join(),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 76,
            child: AppButton('참가',
                onTap: _normalizedCode.length >= 4 ? _join : null),
          ),
        ],
      );
}
