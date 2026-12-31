import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/haptics.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../game/game_header.dart';
import '../modes/picture_screen.dart' show showPictureTrial;
import '../shop/rewarded_ads.dart';
import 'practice.dart';

/// 가이드 화면 — Swift TutorialView 이식. 상단 탭 3개:
/// 튜토리얼(3단계·조작·버튼·아이템) / 공략(판 그림과 결론) / 멀티(대전·협동 규칙).
/// 정적 콘텐츠 + 게임별 '연습해 보기' 버튼. 스와이프로도 탭 전환.
class GuideScreen extends StatefulWidget {
  const GuideScreen({super.key});

  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends State<GuideScreen> {
  final _page = PageController();
  int _tab = 0;
  static const _tabs = ['튜토리얼', '공략', '멀티'];
  static const _accent = Color(0xFF408CF2); // (0.25,0.55,0.95)
  static const _mineRed = Color(0xFFEB5757); // (0.92,0.34,0.34)
  static const _safeGreen = Color(0xFF4DC77A); // (0.30,0.78,0.48)
  static const _gold = Color(0xFFF2C74D); // (0.95,0.78,0.30)

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  void _goTab(int i) {
    Haptics.tap();
    setState(() => _tab = i);
    _page.animateToPage(i,
        duration: const Duration(milliseconds: 200), curve: Curves.easeInOut);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return PageScaffold(
      title: '가이드',
      banner: true,
      child: Column(
        children: [
          _tabBar(t),
          Expanded(
            child: PageView(
              controller: _page,
              onPageChanged: (i) => setState(() => _tab = i),
              children: [
                _tabPage(_basicsTab(t)),
                _tabPage(_patternsTab(t)),
                _tabPage(_multiTab(t)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabBar(AppTheme t) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
        child: Row(
          children: [
            for (var i = 0; i < _tabs.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: PlainButton(
                  onTap: () => _goTab(i),
                  child: Container(
                    height: 42,
                    alignment: Alignment.center,
                    decoration: SmoothBox(
                        color: _tab == i ? _accent : t.fill,
                        borderRadius: BorderRadius.circular(11)),
                    child: Text(_tabs[i],
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: _tab == i ? Colors.white : t.textSecondary)),
                  ),
                ),
              ),
            ],
          ],
        ),
      );

  Widget _tabPage(Widget content) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            18,
            0,
            18,
            28 +
                (BannerAdSlot.enabled
                    ? 0
                    : MediaQuery.viewPaddingOf(context).bottom)),
        child: content,
      );

  // ── 튜토리얼 탭 ──

  Widget _basicsTab(AppTheme t) => Column(
        children: [
          // 버튼은 28로 보이지만 누르는 자리가 44라 줄 높이도 44다.
          Row(children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text('지뢰찾기가 처음이라면',
                    style: TextStyle(
                        color: t.text,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        fontFamily: roundedFont)),
              ),
            ),
            const SizedBox(width: 8),
            _practiceButton('솔로', OnboardKind.solo),
          ]),
          const SizedBox(height: 2),
          for (final (i, s) in _steps.indexed) ...[
            if (i > 0) const SizedBox(height: 8),
            _stepCard(t, i + 1, s),
          ],
          ..._section(t, '🕹️ 기본 조작', _controls),
          ..._section(t, '🔘 화면 버튼', _buttons),
          ..._section(t, '아이템', _items, sub: '오른쪽 손잡이를 누르면 나와요'),
          // 홈에 게임 카드가 보이는 빌드에서만.
          if (showPictureTrial)
            ..._section(
                t,
                '지뢰 그림찾기',
                const [
                  _GuideItem(_GuideIcon.number(3), '깃발에 적힌 숫자',
                      '그 깃발을 뺀 둘레 8칸의 지뢰 수예요.'),
                ],
                icon: CupertinoIcons.photo),
        ],
      );

  /// 처음 배우는 순서 하나 — 작은 판과 두 줄 설명.
  Widget _stepCard(AppTheme t, int n, _Step s) => Container(
        padding: const EdgeInsets.all(12),
        decoration:
            SmoothBox(color: t.fill, borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            SizedBox.square(
                dimension: 100, child: FittedBox(child: _TutoBoard(board: s.board))),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                      TextSpan(children: [
                        TextSpan(
                            text: '$n  ',
                            style: TextStyle(
                                color: t.dark
                                    ? _accent
                                    : const Color(0xFF2A6FD0))),
                        TextSpan(text: s.title),
                      ]),
                      style: TextStyle(
                          color: t.text,
                          fontSize: 16,
                          height: 20 / 16,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 5),
                  SfText(s.detail,
                      style: TextStyle(
                          color: Color.lerp(t.textSecondary, t.text, .37),
                          fontSize: 14,
                          height: 19 / 14)),
                ],
              ),
            ),
          ],
        ),
      );

  /// 88×28 캡슐. 누르는 자리만 세로 44로 넓다.
  Widget _practiceButton(String game, OnboardKind kind) => Semantics(
        container: true,
        button: true,
        label: '$game 연습해 보기',
        child: PlainButton(
          onTap: () {
            Haptics.tap();
            openPractice(context, kind);
          },
          child: ExcludeSemantics(
            child: SizedBox(
              width: 88,
              height: 44,
              child: Center(
                child: Container(
                  width: 88,
                  height: 28,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: SmoothBox(
                      color: _accent, borderRadius: BorderRadius.circular(100)),
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('연습해 보기',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold)),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  // ── 공략 탭 ──

  Widget _patternsTab(AppTheme t) => Column(
        children: [
          const SizedBox(height: 8),
          _legend(t),
          for (final l in _basicLessons) ...[
            const SizedBox(height: 8),
            _lessonCard(t, l)
          ],
          _sectionHeader(t, '자주 나오는 모양', sub: '닫힌 칸이 한쪽에만 있을 때'),
          for (final (i, l) in _patternLessons.indexed) ...[
            if (i > 0) const SizedBox(height: 8),
            _lessonCard(t, l)
          ],
        ],
      );

  Widget _legend(AppTheme t) => Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: SmoothBox(
            color: t.fill, borderRadius: BorderRadius.circular(12)),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _legendItem(t, _mineRed, '지뢰'),
            const SizedBox(width: 16),
            _legendItem(t, _safeGreen, '안전'),
          ],
        ),
      );

  Widget _legendItem(AppTheme t, Color color, String text) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 18,
            height: 18,
            decoration: SmoothBox(
                color: color.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: color, width: 1.5)),
          ),
          const SizedBox(width: 7),
          Text(text,
              style: TextStyle(
                  color: t.text, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      );

  Widget _lessonCard(AppTheme t, _Lesson l) => Container(
        padding: const EdgeInsets.all(14),
        decoration: SmoothBox(
            color: t.fill, borderRadius: BorderRadius.circular(16)),
        child: Row(
          spacing: 16,
          children: [
            // 402 폭에서 판 자리 166, 글 자리 156. 좁으면 판이 줄어든다.
            Expanded(
                flex: 166,
                child: FittedBox(
                    fit: BoxFit.scaleDown, child: _TutoBoard(board: l.board))),
            Expanded(
              flex: 156,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: SmoothBox(
                          color: _gold, borderRadius: BorderRadius.circular(13)),
                      child: Text(l.badge,
                          style: const TextStyle(
                              color: Colors.black,
                              fontSize: 13,
                              height: 16 / 13,
                              fontWeight: FontWeight.w800,
                              fontFamily: roundedFont)),
                    ),
                  ),
                  SfText(l.conclusion,
                      style: TextStyle(
                          color: t.text,
                          fontSize: 15,
                          height: 21 / 15,
                          fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ],
        ),
      );

  // ── 멀티 탭 ──

  Widget _multiTab(AppTheme t) => Column(
        children: [
          ..._section(t, '🚀 시작 방법', _startMethods),
          _sectionHeader(t, '🎮 게임별 규칙'),
          for (final g in _games) ...[
            if (g != _games.first) const SizedBox(height: 8),
            _multiGameCard(t, g)
          ],
        ],
      );

  Widget _multiGameCard(AppTheme t, _MultiGame game) => Container(
        padding: const EdgeInsets.all(14),
        decoration: SmoothBox(
            color: t.fill, borderRadius: BorderRadius.circular(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: game.accent.withValues(alpha: 0.18),
                      shape: BoxShape.circle),
                  child: AppIcon(game.emoji, 26, color: game.accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 좁은 화면(320)에서는 버튼에 닿지 않게 조금 줄인다.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(game.title,
                            style: TextStyle(
                                color: t.text,
                                fontSize: 18,
                                fontWeight: FontWeight.w800, fontFamily: roundedFont)),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(game.tagline,
                            style: TextStyle(
                                color: t.readable(game.accent),
                                fontSize: 12,
                                fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                _practiceButton(game.title, game.practice),
              ],
            ),
            const SizedBox(height: 12),
            for (final r in game.rules) ...[
              _guideRow(t, r, t.bg),
              if (r != game.rules.last) const SizedBox(height: 8),
            ],
          ],
        ),
      );

  // ── 공용 ──

  List<Widget> _section(AppTheme t, String title, List<_GuideItem> rows,
          {String? sub, IconData? icon}) =>
      [
        _sectionHeader(t, title, sub: sub, icon: icon),
        for (final (i, g) in rows.indexed) ...[
          if (i > 0) const SizedBox(height: 8),
          _guideRow(t, g, t.fill),
        ],
      ];

  Widget _sectionHeader(AppTheme t, String text,
          {String? sub, IconData? icon}) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.only(top: 20, bottom: 10),
        child: Wrap(
          spacing: 5,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (icon != null) SfIcon(icon, 14, t.text, bold: true),
            SfText(text,
                style: TextStyle(
                    color: t.text,
                    fontSize: 15,
                    height: 18 / 15,
                    fontWeight: FontWeight.w800,
                    fontFamily: roundedFont)),
            if (sub != null)
              SfText(sub,
                  style: TextStyle(
                      color: t.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500)),
          ],
        ),
      );

  Widget _guideRow(AppTheme t, _GuideItem item, Color bg) => Container(
        padding: const EdgeInsets.all(12),
        decoration:
            SmoothBox(color: bg, borderRadius: BorderRadius.circular(14)),
        child: Row(
          crossAxisAlignment: item.scores.isEmpty
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            _guideBadge(t, item.icon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.title,
                      style: TextStyle(
                          color: t.text,
                          fontSize: 15,
                          height: 18 / 15,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 2),
                  SfText(item.detail,
                      style: TextStyle(
                          color: t.textSecondary,
                          fontSize: 13,
                          height: 17 / 13)),
                  if (item.scores.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(height: 1, color: t.fill),
                    const SizedBox(height: 6),
                    for (final (what, point) in item.scores)
                      _scoreRow(t, what, point),
                  ],
                ],
              ),
            ),
          ],
        ),
      );

  Widget _scoreRow(AppTheme t, String what, int point) {
    final style = TextStyle(color: t.text, fontSize: 13, height: 22 / 13);
    return MergeSemantics(
      child: Row(children: [
        Expanded(child: SfText(what, style: style)),
        const SizedBox(width: 8),
        Text(point > 0 ? '+$point' : '−${-point}',
            style: style.copyWith(
                color: point > 0
                    ? (t.dark ? _safeGreen : const Color(0xFF1F7A4D))
                    : (t.dark ? _mineRed : const Color(0xFFC2382B)),
                fontWeight: FontWeight.bold)),
      ]),
    );
  }

  Widget _guideBadge(AppTheme t, _GuideIcon icon) => Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: SmoothBox(
            color: icon.number != null ? t.cellFlag : t.fillElevated,
            borderRadius: BorderRadius.circular(9)),
        child: icon.number != null
            ? Text('${icon.number}',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                    color: t.onFlag,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    fontFamily: roundedFont))
            : icon.emoji != null
                ? AppIcon(icon.emoji!, 18)
                : SfIcon(icon.iconData!, 15.5, icon.color!),
      );
}

// ── 미니보드 렌더러 ──

enum _Kind { hidden, around, empty, number, flag, mine, safe, wall }

class _TC {
  const _TC(this.kind, [this.n = 0]);
  final _Kind kind;
  final int n;
  static const hidden = _TC(_Kind.hidden);
  static const around = _TC(_Kind.around); // 숫자가 세는 둘레 칸
  static const empty = _TC(_Kind.empty);
  static const flag = _TC(_Kind.flag);
  static const mine = _TC(_Kind.mine);
  static const safe = _TC(_Kind.safe);
  static const wall = _TC(_Kind.wall);
  static _TC num(int n) => _TC(_Kind.number, n);
}

class _TutoBoard extends StatelessWidget {
  const _TutoBoard({required this.board});
  final List<List<_TC>> board;

  static const _cell = 38.0;
  static const _mineRed = Color(0xFFEB5757);
  static const _safeGreen = Color(0xFF4DC77A);

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var r = 0; r < board.length; r++) ...[
          if (r > 0) const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var c = 0; c < board[r].length; c++) ...[
                if (c > 0) const SizedBox(width: 4),
                _cellView(t, board[r][c]),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _cellView(AppTheme t, _TC cell) {
    return SizedBox(
      width: _cell,
      height: _cell,
      child: DecoratedBox(
        decoration: _bg(t, cell),
        child: Center(child: _content(t, cell)),
      ),
    );
  }

  SmoothBox _bg(AppTheme t, _TC cell) {
    switch (cell.kind) {
      case _Kind.wall:
        return SmoothBox();
      case _Kind.empty:
      case _Kind.number:
        return SmoothBox(
            color: t.cellOpen,
            borderRadius: BorderRadius.circular(2),
            border: Border.all(color: t.boardLine, width: 0.8));
      case _Kind.around:
        return SmoothBox(
            color: t.cellClosed,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: _mineBlue, width: 1.5));
      case _Kind.mine:
        return SmoothBox(
            color: _mineRed.withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: _mineRed, width: 1.5));
      case _Kind.safe:
        return SmoothBox(
            color: _safeGreen.withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: _safeGreen, width: 1.5));
      case _Kind.hidden:
      case _Kind.flag:
        return SmoothBox(
            color:
                cell.kind == _Kind.flag ? t.cellFlag : t.cellClosed,
            borderRadius: BorderRadius.circular(2),
            border: Border.all(color: t.boardLine, width: 0.8));
    }
  }

  Widget? _content(AppTheme t, _TC cell) {
    switch (cell.kind) {
      case _Kind.number:
        return Text('${cell.n}',
            style: TextStyle(
                fontSize: _cell * 0.55,
                fontWeight: FontWeight.w800, fontFamily: roundedFont,
                color: t.number(cell.n)));
      case _Kind.flag:
        return boardFlagIcon(_cell, t.flagIcon);
      case _Kind.mine:
        return MineIcon(_cell * 0.6, color: t.text);
      case _Kind.safe:
        return SfIcon(CupertinoIcons.checkmark, _cell * 0.4, _safeGreen, bold: true);
      case _Kind.empty:
      case _Kind.hidden:
      case _Kind.around:
      case _Kind.wall:
        return null;
    }
  }
}

// ── 콘텐츠 데이터 ──

class _GuideIcon {
  const _GuideIcon.emoji(this.emoji)
      : iconData = null,
        color = null,
        number = null;
  const _GuideIcon.symbol(this.iconData, this.color)
      : emoji = null,
        number = null;

  /// 깃발 칸에 적힌 숫자.
  const _GuideIcon.number(this.number)
      : emoji = null,
        iconData = null,
        color = null;
  final int? number;
  final String? emoji;
  final IconData? iconData;
  final Color? color;
}

class _GuideItem {
  const _GuideItem(this.icon, this.title, this.detail, [this.scores = const []]);
  final _GuideIcon icon;
  final String title;
  final String detail;

  /// 점수표(하는 일, 점수).
  final List<(String, int)> scores;
}

class _Step {
  const _Step(this.title, this.detail, this.board);
  final String title;
  final String detail;
  final List<List<_TC>> board;
}

class _Lesson {
  const _Lesson(this.badge, this.conclusion, this.board);
  final String badge;
  final String conclusion;
  final List<List<_TC>> board;
}

class _MultiGame {
  const _MultiGame(this.emoji, this.title, this.tagline, this.accent,
      this.practice, this.rules);
  final String emoji;
  final String title;
  final String tagline;
  final Color accent;
  final OnboardKind practice;
  final List<_GuideItem> rules;
}

const _flagRed = Color(0xFFE64C3D); // (0.90,0.30,0.24)
const _zoomBlue = Color(0xFF3373D9); // (0.20,0.45,0.85)
const _itemPurple = Color(0xFF946BF5); // (0.58,0.42,0.96)
const _mineBlue = Color(0xFF408CF2); // (0.25,0.55,0.95)
const _treasureGold = Color(0xFFF2BD3D); // (0.95,0.74,0.24)
const _touchGreen = Color(0xFF66B38C); // (0.40,0.70,0.55)

final _steps = <_Step>[
  const _Step('지뢰를 피해 열기', '지뢰가 없는 칸을 모두 열면 이겨요. 지뢰를 열면 져요.', [
    [_TC.mine, _TC.hidden, _TC.mine],
    [_TC.hidden, _TC.hidden, _TC.hidden],
    [_TC.hidden, _TC.hidden, _TC.hidden],
  ]),
  _Step('숫자는 지뢰 수', '둘레 8칸에 숨은 지뢰가 몇 개인지 알려 줘요. 2면 지뢰가 2개, 빈칸이면 없어요.', [
    [_TC.around, _TC.around, _TC.around],
    [_TC.around, _TC.num(2), _TC.around],
    [_TC.around, _TC.around, _TC.around],
  ]),
  _Step('지뢰에는 깃발', '가운데 2 둘레에 닫힌 칸이 2개뿐이면 둘\u00A0다 지뢰! 깃발로 표시해요.', [
    [_TC.flag, _TC.num(2), _TC.flag],
    [_TC.num(1), _TC.num(2), _TC.num(1)],
    [_TC.empty, _TC.empty, _TC.empty],
  ]),
];

const _controls = <_GuideItem>[
  _GuideItem(_GuideIcon.emoji('👆'), '칸 열기',
      '첫 칸은 탭, 그다음부터는 길게 눌러요. 첫 칸은 지뢰가 아니니 아무 데나 여세요.'),
  _GuideItem(_GuideIcon.emoji('🚩'), '깃발 꽂기', '지뢰 같은 칸을 탭해요. 다시 탭하면 빠져요.'),
  _GuideItem(_GuideIcon.symbol(sfHandTap, _itemPurple), '한꺼번에 열기',
      '깃발을 숫자만큼 꽂고 그 숫자를 탭하면 나머지 칸이 열려요.'),
];

const _buttons = <_GuideItem>[
  _GuideItem(_GuideIcon.emoji('🙂'), '얼굴', '새 판을 시작해요.'),
  _GuideItem(_GuideIcon.symbol(CupertinoIcons.flag_fill, _flagRed), '깃발',
      '탭할 때 깃발을 꽂을지, 칸을 열지 바꿔요.'),
  _GuideItem(_GuideIcon.symbol(CupertinoIcons.zoom_in, _zoomBlue), '확대',
      '판을 크게 보고, 밀어서 움직여요.'),
  _GuideItem(_GuideIcon.symbol(CupertinoIcons.ellipsis, Color(0xFF999999)),
      '지뢰찾기 시드', '친구가 이 시드를 넣으면 같은 판을 풀어요.'),
];

const _items = <_GuideItem>[
  _GuideItem(_GuideIcon.symbol(CupertinoIcons.wand_rays, _itemPurple), '자동깃발',
      '고른 숫자 둘레의 지뢰에 깃발을 꽂아요.'),
  _GuideItem(_GuideIcon.emoji('📡'), '레이더', '안전한 칸 3개를 열어요.'),
];

final _basicLessons = <_Lesson>[
  _Lesson('전부 지뢰', '닫힌 칸 수가\n숫자와 같을 때', [
    [_TC.mine, _TC.mine, _TC.mine],
    [_TC.empty, _TC.num(3), _TC.empty],
    [_TC.empty, _TC.empty, _TC.empty],
  ]),
  _Lesson('나머지는 안전', '깃발 수가\n숫자와 같을 때', [
    [_TC.flag, _TC.safe, _TC.safe],
    [_TC.empty, _TC.num(1), _TC.safe],
    [_TC.empty, _TC.empty, _TC.safe],
  ]),
];

final _patternLessons = <_Lesson>[
  _Lesson('1·2·1', '1 앞은 지뢰\n2 앞은 안전', [
    [_TC.mine, _TC.safe, _TC.mine],
    [_TC.num(1), _TC.num(2), _TC.num(1)],
    [_TC.empty, _TC.empty, _TC.empty],
  ]),
  _Lesson('1·2·2·1', '2 앞은 지뢰\n1 앞은 안전', [
    [_TC.safe, _TC.mine, _TC.mine, _TC.safe],
    [_TC.num(1), _TC.num(2), _TC.num(2), _TC.num(1)],
    [_TC.empty, _TC.empty, _TC.empty, _TC.empty],
  ]),
  _Lesson('1·1', '벽에서 시작하면\n세 번째 칸은 안전', [
    [_TC.hidden, _TC.hidden, _TC.safe],
    [_TC.num(1), _TC.num(1), _TC.empty],
    [_TC.wall, _TC.wall, _TC.empty],
  ]),
];

const _startMethods = <_GuideItem>[
  _GuideItem(_GuideIcon.emoji('🎲'), '랜덤 매칭', '접속한 사람과 바로 시작해요.'),
  _GuideItem(
      _GuideIcon.emoji('🔑'), '친구와 하기', '방을 만들고 6자리 코드를 알려 주세요.'),
  _GuideItem(_GuideIcon.emoji('🤖'), '봇 · 혼자 연습', '인터넷 없이도 할 수 있어요.'),
];

const _games = <_MultiGame>[
  _MultiGame('💣', '지뢰찾기', '세 가지 방식으로 겨뤄요', _mineBlue, OnboardKind.mine, [
    _GuideItem(_GuideIcon.emoji('🏃'), '스피드',
        '먼저 다 열면 이겨요. 상대가 지뢰를 밟으면 15초 안에 더 많이 열어야 해요.'),
    _GuideItem(_GuideIcon.emoji('⚔️'), '지뢰 대결', '점수가 높으면 이겨요.', [
      ('지뢰에 깃발', 1),
      ('틀린 깃발', -1),
      ('상대의 틀린 깃발 빼기', 2),
      ('상대의 맞는 깃발 빼기', -3),
      ('상대가 지뢰를 밟으면', 1),
    ]),
    _GuideItem(_GuideIcon.emoji('🤝'), '협동',
        '둘이 함께 모두 열어요. 한 명이라도 지뢰를 밟으면 져요.'),
  ]),
  _MultiGame('💎', '보물찾기', '가운데 보물을 먼저 열면 승리', _treasureGold,
      OnboardKind.treasure, [
    _GuideItem(_GuideIcon.emoji('🧱'), '길 파기',
        '내가 연 칸 옆만 열 수 있어요. 분홍색은 상대가 지나간 길이에요.'),
    _GuideItem(_GuideIcon.emoji('💥'), '지뢰를 밟으면', '3초 멈춰요. 5번 밟으면 져요.'),
    _GuideItem(_GuideIcon.symbol(CupertinoIcons.person_fill, _treasureGold),
        '혼자 연습', '지뢰를 밟아도 지지 않고, 주변 칸만 다시 닫혀요.'),
  ]),
  _MultiGame('🤝', '너에게 닿기를', '두 사람의 길이 만나면 성공', _touchGreen,
      OnboardKind.touch, [
    _GuideItem(_GuideIcon.emoji('🌫️'), '안개', '내가 연 칸 둘레만 보여요.'),
    _GuideItem(_GuideIcon.emoji('🧱'), '길 파기', '내가 연 칸 옆만 열 수 있어요.'),
    _GuideItem(_GuideIcon.emoji('💣'), '지뢰를 밟으면', '3초 멈추고, 파트너의 깃발이 1개 빠져요.'),
    _GuideItem(_GuideIcon.emoji('📣'), '확성기',
        '파트너에게 내 방향을 알려요. 판에 숨은 것을 찾거나 아이템으로 써요.'),
  ]),
];
