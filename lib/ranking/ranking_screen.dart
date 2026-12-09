import 'package:flutter/cupertino.dart';

import '../core/board.dart';
import '../core/haptics.dart';
import '../core/icons.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import 'ranking_service.dart';

/// 랭킹 화면 — Swift RankingView 이식.
/// [솔로 랭킹 | 대전·협동] 세그먼트. 솔로는 난이도별 내 기록(로컬) + 전체 상위 기록(온라인)을
/// 좌우 스와이프로 넘기고, 대전·협동은 승패 전적 + 협동 최고 기록·전체 등수.
class RankingScreen extends StatefulWidget {
  const RankingScreen({super.key, this.service});
  final RankingService? service;

  @override
  State<RankingScreen> createState() => _RankingScreenState();
}

class _RankingScreenState extends State<RankingScreen> {
  late final RankingService _svc = widget.service ?? RankingService();
  final LocalStore _s = LocalStore.shared;
  final PageController _pages = PageController();

  bool _soloTab = true;
  Difficulty _difficulty = Difficulty.beginner;
  final Map<Difficulty, List<ScoreEntry>> _online = {};
  final Set<Difficulty> _loading = {};
  int? _touchRank;

  @override
  void initState() {
    super.initState();
    _preloadAll();
    _svc.touchOnlineRank().then((r) {
      if (mounted) setState(() => _touchRank = r);
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  /// 처음 열릴 때 모든 난이도를 미리 불러와 스와이프가 끊기지 않게 한다(현재 난이도 우선).
  Future<void> _preloadAll() async {
    await _loadOnline(_difficulty);
    for (final d in Difficulty.values) {
      if (d != _difficulty) await _loadOnline(d);
    }
  }

  Future<void> _loadOnline(Difficulty d) async {
    setState(() => _loading.add(d));
    List<ScoreEntry> list;
    try {
      list = await _svc.top(d);
    } catch (_) {
      list = const [];
    }
    if (!mounted) return;
    setState(() {
      _online[d] = list;
      _loading.remove(d);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return SheetScaffold(
      title: '랭킹',
      background: t.bg,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: SegmentedPicker<bool>(
              value: _soloTab,
              items: const {true: '솔로 랭킹', false: '대전·협동'},
              onChanged: (v) {
                Haptics.tap();
                setState(() => _soloTab = v);
              },
            ),
          ),
          Expanded(child: _soloTab ? _soloContent(t) : _versusContent(t)),
        ],
      ),
    );
  }

  // MARK: 솔로 — 난이도 선택 + 좌우 스와이프 페이지

  Widget _soloContent(AppTheme t) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: OptionChips<Difficulty>(
            value: _difficulty,
            items: {for (final d in Difficulty.values) d: d.label},
            onChanged: (d) {
              Haptics.tap();
              setState(() => _difficulty = d);
              _pages.animateToPage(d.index,
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeInOut);
            },
          ),
        ),
        Expanded(
          child: PageView(
            controller: _pages,
            onPageChanged: (i) =>
                setState(() => _difficulty = Difficulty.values[i]),
            children: [
              for (final d in Difficulty.values)
                SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _myRecordCard(t, d),
                      const SizedBox(height: 24),
                      _onlineSection(t, d),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _myRecordCard(AppTheme t, Difficulty d) {
    final best = _s.soloBest(d);
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: Row(children: [
        Expanded(
          child: StatBlock(
              label: '내 최고 기록',
              labelSize: 12,
              valueSize: best != null ? 28 : 20,
              valueColor: best != null ? null : t.text3,
              value: best != null ? timeLabel(best) : '기록 없음'),
        ),
        Expanded(
          child: StatBlock(
              label: '클리어 횟수',
              labelSize: 12,
              end: true,
              valueSize: 28,
              value: '${_s.soloClearCount(d)}회'),
        ),
      ]),
    );
  }

  Widget _onlineSection(AppTheme t, Difficulty d) {
    final list = _online[d] ?? const [];
    final loading = _loading.contains(d);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(
            child: Text('전체 랭킹',
                style: TextStyle(
                    color: t.text, fontSize: 15, fontWeight: FontWeight.w600)),
          ),
          IconCircle(Ic.refresh,
              bare: true,
              semanticLabel: '새로고침',
              onTap: loading ? null : () => _loadOnline(d)),
        ]),
        const SizedBox(height: 8),
        if (loading && list.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CupertinoActivityIndicator(color: t.text2)),
          )
        else if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text('아직 등록된 기록이 없어요.\n클리어하면 자동으로 등록됩니다.',
                textAlign: TextAlign.center,
                style: TextStyle(color: t.text3, fontSize: 13)),
          )
        else
          AppList(children: [
            for (var i = 0; i < list.length; i++) _rankRow(t, i + 1, list[i]),
          ]),
      ],
    );
  }

  Widget _rankRow(AppTheme t, int rank, ScoreEntry e) {
    final mine = e.deviceId == _s.deviceId;
    return Container(
      color: mine ? t.accentSoft : null,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          SizedBox(
            width: 26,
            child: Text('$rank',
                style: TextStyle(
                    color: rank <= 3 ? t.text : t.text3,
                    fontSize: 15,
                    fontWeight: rank <= 3 ? FontWeight.w700 : FontWeight.w500,
                    fontFeatures: AppText.tabular)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Flexible(
                    child: Text(e.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: t.text,
                            fontSize: 15,
                            fontWeight:
                                mine ? FontWeight.w600 : FontWeight.w500)),
                  ),
                  if (mine) ...[
                    const SizedBox(width: 6),
                    const AppTag('나', accent: true),
                  ],
                ]),
                if (e.title.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(e.title,
                      style: TextStyle(color: t.text3, fontSize: 12)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(timeLabel(e.timeSec),
              style: TextStyle(
                  color: t.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  fontFeatures: AppText.tabular)),
        ],
      ),
    );
  }

  // MARK: 대전·협동

  Widget _versusContent(AppTheme t) {
    final best = _s.touchBest;
    Widget vline() => Container(width: 1, height: 44, color: t.line);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(child: Text('대전 전적', style: AppText.label(t))),
            Text('${_s.raceTotal}전',
                style: TextStyle(
                    color: t.text3,
                    fontSize: 13,
                    fontFeatures: AppText.tabular)),
          ]),
          const SizedBox(height: 8),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Row(children: [
              Expanded(
                  child: StatBlock(
                      center: true,
                      labelSize: 12,
                      label: '승',
                      value: '${_s.raceWins}')),
              vline(),
              Expanded(
                  child: StatBlock(
                      center: true,
                      labelSize: 12,
                      label: '패',
                      value: '${_s.raceLosses}')),
              if (_s.raceDraws > 0) ...[
                vline(),
                Expanded(
                    child: StatBlock(
                        center: true,
                        labelSize: 12,
                        label: '무',
                        value: '${_s.raceDraws}')),
              ],
              vline(),
              Expanded(
                  child: StatBlock(
                      center: true,
                      labelSize: 12,
                      label: '승률',
                      valueColor: t.accent,
                      value: '${_s.raceWinRate}%')),
            ]),
          ),
          const SizedBox(height: 16),
          Text('너에게 닿기를 · 협동 최고', style: AppText.label(t)),
          const SizedBox(height: 8),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Row(children: [
              Expanded(
                child: StatBlock(
                    label: '기록',
                    labelSize: 12,
                    valueColor: best != null ? null : t.text3,
                    valueSize: best != null ? 22 : 17,
                    value: best != null ? timeLabel(best) : '아직 기록 없음'),
              ),
              Expanded(
                child: StatBlock(
                    label: '전체 순위',
                    labelSize: 12,
                    end: true,
                    value: _touchRank != null ? '$_touchRank등' : '-'),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
                '대전은 레이스·지뢰 대결의 승패가, 협동은 ‘너에게 닿기를’을 함께 클리어한 기록이 쌓여요.',
                textAlign: TextAlign.center,
                style: AppText.cap(t)),
          ),
        ],
      ),
    );
  }
}
