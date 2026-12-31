import 'package:flutter/cupertino.dart';

import '../core/board.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/ui.dart' show timeLabel;

/// 칭호(타이틀) 시스템 — Swift Title.swift 이식. 데이터 카탈로그 + 목표 평가 + 해금.
/// 보유/장착/통계는 LocalStore가, 카탈로그(이 파일)는 순수 데이터다.

enum TitleRarity {
  common('일반', Color(0xFF9EA6B3), CupertinoIcons.rosette),
  rare('레어', Color(0xFF4D9EF2), sfSeal),
  epic('에픽', Color(0xFFAB75F5), CupertinoIcons.sparkles),
  legendary('전설', Color(0xFFFAC74D), sfCrown);

  const TitleRarity(this.label, this.color, this.icon);
  final String label;
  final Color color;
  final IconData icon;
}

/// 업적 달성 조건.
sealed class Goal {
  const Goal();
}

class ClearsGoal extends Goal {
  const ClearsGoal(this.d, this.n);
  final Difficulty d;
  final int n;
}

class TotalClearsGoal extends Goal {
  const TotalClearsGoal(this.n);
  final int n;
}

class BestUnderGoal extends Goal {
  const BestUnderGoal(this.d, this.sec);
  final Difficulty d;
  final int sec;
}

class RaceWinsGoal extends Goal {
  const RaceWinsGoal(this.n);
  final int n;
}

class WinStreakGoal extends Goal {
  const WinStreakGoal(this.n);
  final int n;
}

class NoItemClearGoal extends Goal {
  const NoItemClearGoal(this.d, this.n);
  final Difficulty d;
  final int n;
}

class GoldenMinesGoal extends Goal {
  const GoldenMinesGoal(this.n);
  final int n;
}

class DrawsGoal extends Goal {
  const DrawsGoal(this.n);
  final int n;
}

class JackpotGoal extends Goal {
  const JackpotGoal(this.n);
  final int n;
}

class CoinsAtLeastGoal extends Goal {
  const CoinsAtLeastGoal(this.n);
  final int n;
}

class TouchClearsGoal extends Goal {
  const TouchClearsGoal(this.n);
  final int n;
}

class TouchUnderGoal extends Goal {
  const TouchUnderGoal(this.sec);
  final int sec;
}

class ThemesOwnedGoal extends Goal {
  const ThemesOwnedGoal(this.n);
  final int n;
}

enum TitleSourceKind { starter, achievement, purchase }

class TitleSource {
  const TitleSource.starter()
      : kind = TitleSourceKind.starter,
        goal = null,
        cost = 0;
  const TitleSource.achievement(this.goal)
      : kind = TitleSourceKind.achievement,
        cost = 0;
  const TitleSource.purchase(this.cost)
      : kind = TitleSourceKind.purchase,
        goal = null;

  final TitleSourceKind kind;
  final Goal? goal;
  final int cost;
}

class Title {
  const Title(this.id, this.name, this.rarity, this.source, this.hint,
      {this.hidden = false});
  final String id;
  final String name;
  final TitleRarity rarity;
  final TitleSource source;
  final String hint;
  final bool hidden;

  int? get purchaseCost =>
      source.kind == TitleSourceKind.purchase ? source.cost : null;

  /// 전체 카탈로그(단일 출처) — Swift Title.all과 동일.
  static const List<Title> all = [
    // 스타터
    Title('rookie', '지뢰 입문자', TitleRarity.common, TitleSource.starter(),
        '처음부터 함께하는 칭호'),
    // 클리어형
    Title('grad_beginner', '초급 졸업', TitleRarity.common,
        TitleSource.achievement(ClearsGoal(Difficulty.beginner, 10)),
        '초급 10회 클리어'),
    Title('hunter_inter', '중급 사냥꾼', TitleRarity.rare,
        TitleSource.achievement(ClearsGoal(Difficulty.intermediate, 10)),
        '중급 10회 클리어'),
    Title('expert_pro', '고급 전문가', TitleRarity.rare,
        TitleSource.achievement(ClearsGoal(Difficulty.expert, 10)),
        '고급 10회 클리어'),
    Title('ultimate_conq', '최고급 정복자', TitleRarity.epic,
        TitleSource.achievement(ClearsGoal(Difficulty.ultimate, 5)),
        '최고급 5회 클리어'),
    Title('mine_master', '지뢰 마스터', TitleRarity.epic,
        TitleSource.achievement(TotalClearsGoal(100)), '전체 100회 클리어'),
    Title('flawless_expert', '고급 무결점', TitleRarity.epic,
        TitleSource.achievement(NoItemClearGoal(Difficulty.expert, 1)),
        '아이템 없이 고급 클리어'),
    Title('flawless_ultimate', '최고급 무결점', TitleRarity.legendary,
        TitleSource.achievement(NoItemClearGoal(Difficulty.ultimate, 1)),
        '아이템 없이 최고급 클리어'),
    // 스피드형
    Title('speedrunner', '스피드러너', TitleRarity.rare,
        TitleSource.achievement(BestUnderGoal(Difficulty.beginner, 5)),
        '초급을 5초 이내에 클리어'),
    Title('flash_inter', '전광석화', TitleRarity.epic,
        TitleSource.achievement(BestUnderGoal(Difficulty.intermediate, 40)),
        '중급을 40초 이내에 클리어'),
    // 대전형
    Title('race_rookie', '대전 새내기', TitleRarity.common,
        TitleSource.achievement(RaceWinsGoal(1)), '대전에서 1승'),
    Title('streak5', '연승가도', TitleRarity.rare,
        TitleSource.achievement(WinStreakGoal(5)), '대전 5연승'),
    Title('duelist', '승부사', TitleRarity.epic,
        TitleSource.achievement(RaceWinsGoal(50)), '대전에서 50승'),
    // 협동형
    Title('soulmate', '환상의 짝꿍', TitleRarity.rare,
        TitleSource.achievement(TouchClearsGoal(10)), '‘너에게 닿기를’ 10회 성공'),
    Title('telepathy', '텔레파시', TitleRarity.epic,
        TitleSource.achievement(TouchUnderGoal(30)), '‘너에게 닿기를’ 30초 이내 성공'),
    // 경제/뽑기형
    Title('golden_hand', '황금손', TitleRarity.rare,
        TitleSource.achievement(GoldenMinesGoal(100)), '황금지뢰 100개 발견'),
    Title('gacha_addict', '뽑기 중독', TitleRarity.rare,
        TitleSource.achievement(DrawsGoal(100)), '뽑기 100회'),
    Title('collector', '수집가', TitleRarity.rare,
        TitleSource.achievement(ThemesOwnedGoal(3)), '색상 테마 3개 보유'),
    // 히든
    Title('jackpot', '잭팟 주인공', TitleRarity.legendary,
        TitleSource.achievement(JackpotGoal(1)), '룰렛에서 잭팟 터뜨리기',
        hidden: true),
    Title('millionaire', '지뢰 백만장자', TitleRarity.epic,
        TitleSource.achievement(CoinsAtLeastGoal(9999)), '코인 9,999개 보유',
        hidden: true),
    // 구매형
    Title('supporter', '후원자', TitleRarity.rare, TitleSource.purchase(1000),
        '코인으로 구매'),
    Title('gold_member', '골드 멤버', TitleRarity.epic, TitleSource.purchase(1500),
        '코인으로 구매'),
    Title('vip', 'VIP', TitleRarity.legendary, TitleSource.purchase(5000),
        '코인으로 구매'),
  ];

  bool get isStarter => source.kind == TitleSourceKind.starter;

  /// 처음부터 보유하는 칭호 id 집합.
  static Set<String> get starterIds =>
      {for (final t in all) if (t.isStarter) t.id};

  /// 표시 이름으로 칭호를 찾는다(랭킹/멀티는 이름만 주고받으므로 희귀도 색 복원용).
  static Title? byName(String name) {
    for (final t in all) {
      if (t.name == name) return t;
    }
    return null;
  }

  static Title? byId(String id) {
    for (final t in all) {
      if (t.id == id) return t;
    }
    return null;
  }

  static List<Title> get achievements =>
      all.where((t) => t.source.kind == TitleSourceKind.achievement).toList();
  static List<Title> get purchasables =>
      all.where((t) => t.purchaseCost != null).toList();
}

/// 목표 진행도 (현재값, 목표값, 달성여부). Swift RankingStore.goalProgress 이식.
({int current, int target, bool done}) goalProgress(Goal g) {
  final s = LocalStore.shared;
  int totalClears() =>
      Difficulty.values.fold(0, (a, d) => a + s.soloClearCount(d));

  switch (g) {
    case ClearsGoal(:final d, :final n):
      final c = s.soloClearCount(d);
      return (current: c.clamp(0, n), target: n, done: c >= n);
    case TotalClearsGoal(:final n):
      final c = totalClears();
      return (current: c.clamp(0, n), target: n, done: c >= n);
    case BestUnderGoal(:final d, :final sec):
      final best = s.soloBest(d);
      final done = best != null && best <= sec;
      return (current: done ? sec : 0, target: sec, done: done);
    case RaceWinsGoal(:final n):
      final c = s.raceWins;
      return (current: c.clamp(0, n), target: n, done: c >= n);
    case WinStreakGoal(:final n):
      final c = s.bestWinStreak;
      return (current: c.clamp(0, n), target: n, done: c >= n);
    case NoItemClearGoal(:final d, :final n):
      final c = d == Difficulty.expert
          ? s.noItemExpertClears
          : s.noItemUltimateClears;
      return (current: c.clamp(0, n), target: n, done: c >= n);
    case GoldenMinesGoal(:final n):
      final c = s.goldenMinesFound;
      return (current: c.clamp(0, n), target: n, done: c >= n);
    case DrawsGoal(:final n):
      final c = s.gachaDraws;
      return (current: c.clamp(0, n), target: n, done: c >= n);
    case JackpotGoal(:final n):
      final c = s.gachaJackpots;
      return (current: c.clamp(0, n), target: n, done: c >= n);
    case CoinsAtLeastGoal(:final n):
      final c = s.coins;
      return (current: c.clamp(0, n), target: n, done: c >= n);
    case TouchClearsGoal(:final n):
      final c = s.touchClears;
      return (current: c.clamp(0, n), target: n, done: c >= n);
    case TouchUnderGoal(:final sec):
      final best = s.touchBest;
      final done = best != null && best <= sec;
      return (current: done ? sec : 0, target: sec, done: done);
    case ThemesOwnedGoal(:final n):
      final c = s.ownedThemeIds.length;
      return (current: c.clamp(0, n), target: n, done: c >= n);
  }
}

/// 업적 진행도 표시 문구(업적탭용). 카운트형은 "3 / 10", 시간형은 최고기록/목표.
String goalDisplay(Goal g) {
  final s = LocalStore.shared;
  switch (g) {
    case BestUnderGoal(:final d, :final sec):
      final best = s.soloBest(d);
      return best != null ? '최고 ${timeLabel(best)} · 목표 $sec초 이내' : '기록 없음 · 목표 $sec초 이내';
    case TouchUnderGoal(:final sec):
      final best = s.touchBest;
      return best != null ? '최고 ${timeLabel(best)} · 목표 $sec초 이내' : '기록 없음 · 목표 $sec초 이내';
    default:
      final p = goalProgress(g);
      return '${p.current} / ${p.target}';
  }
}

/// 달성한 업적 칭호를 해금한다. 새로 해금된 칭호 목록 반환(LocalStore에 위임).
List<Title> refreshAchievements({bool announce = true}) =>
    LocalStore.shared.refreshAchievements(announce: announce);

/// 닉네임 아래에 작게 붙는 칭호 배지 — Swift `TitleBadgeView`. 멀티·랭킹·프로필·업적탭 공용.
/// `name`이 비어 있으면(미착용) 아무것도 그리지 않는다. 희귀도 색은 카탈로그에서 이름으로 복원한다.
class TitleBadge extends StatelessWidget {
  const TitleBadge(
      {super.key, required this.name, this.size = 10, this.removable = false});
  final String name;
  final double size;

  /// 오른쪽에 ×를 그린다(업적의 내 칭호 카드만). 누르는 자리는 쓰는 쪽이 얹는다.
  final bool removable;

  @override
  Widget build(BuildContext context) {
    if (name.isEmpty) return const SizedBox.shrink();
    final rarity = Title.byName(name)?.rarity ?? TitleRarity.common;
    final c = rarity.color;
    final fg = AppTheme.of(context).readable(c);
    return Container(
      constraints: removable ? const BoxConstraints(minHeight: 24) : null,
      padding: EdgeInsets.fromLTRB(size * 0.8, size * 0.3,
          removable ? 11 : size * 0.8, size * 0.3),
      decoration: SmoothBox(
        gradient: LinearGradient(
          colors: [c.withValues(alpha: 0.24), c.withValues(alpha: 0.10)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: c.withValues(alpha: 0.45), width: 0.8),
        boxShadow: rarity == TitleRarity.legendary
            ? [BoxShadow(color: c.withValues(alpha: 0.08), blurRadius: 4, offset: const Offset(0, 1))]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SfIcon(rarity.icon, size - 1, fg),
          const SizedBox(width: 4),
          Flexible(
            child: Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: fg, fontSize: size, fontWeight: FontWeight.w800)),
          ),
          if (removable) ...[
            const SizedBox(width: 8),
            // 9×9 안에 선 굵기 1.6
            SizedBox.square(
                dimension: 9, child: SfIcon(CupertinoIcons.xmark, 10.3, fg)),
          ],
        ],
      ),
    );
  }
}
