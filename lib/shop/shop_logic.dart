import 'dart:math';

import '../core/local_store.dart';
import '../core/types.dart';
import '../progression/daily.dart';
import '../progression/title.dart';

/// 상점 로직 — 룰렛(한 번에 3개)과 아이템 구매.
/// 코인 차감·아이템 지급은 LocalStore에 위임. 확률은 균등(각 1/3).
class ShopLogic {
  ShopLogic({Random? rng}) : _rng = rng ?? Random();
  final Random _rng;

  LocalStore get _s => LocalStore.shared;

  GachaItem _weightedRandom() {
    final items = GachaItem.values;
    final total = items.fold<double>(0, (a, b) => a + b.drawPercent);
    var r = _rng.nextDouble() * total;
    for (final it in items) {
      if (r < it.drawPercent) return it;
      r -= it.drawPercent;
    }
    return items.last;
  }

  void _grant(GachaItem item, {int count = 1}) {
    switch (item) {
      case GachaItem.flag:
        _s.addFlags(count);
      case GachaItem.megaphone:
        _s.addMegaphones(count);
      case GachaItem.radar:
        _s.addRadars(count);
    }
  }

  /// 아이템 하나를 산다. 코인 부족이면 false. 뽑기 횟수·도전과제에는 세지 않는다.
  bool buy(GachaItem item) {
    if (!_s.spendCoins(LocalStore.itemCost)) return false;
    _grant(item);
    return true;
  }

  /// 룰렛 — 3개를 뽑고, 셋이 같으면(잭팟) 대신 모든 아이템을 3개씩 준다. 코인 부족이면 null.
  /// 코인·아이템·기록은 여기서 바로 저장된다(도는 중에 나가도 받은 것은 남는다).
  SpinResult? spin() {
    if (!_s.spendCoins(LocalStore.spinCost)) return null;
    final reels = [_weightedRandom(), _weightedRandom(), _weightedRandom()];
    final result = SpinResult(reels);
    result.gained.forEach((item, n) => _grant(item, count: n));
    if (result.jackpot) _s.addJackpot();
    _s.addGachaDraws(3);
    Daily.bump(DailyKind.draws, by: 3);
    // 칭호 배너는 화면이 다 멈춘 뒤에 띄운다 — 먼저 뜨면 잭팟인지 미리 보인다.
    result.unlocked = _s.refreshAchievements(announce: false);
    return result;
  }
}

class SpinResult {
  SpinResult(this.reels);
  final List<GachaItem> reels;
  List<Title> unlocked = const [];

  bool get jackpot => reels.every((r) => r == reels.first);

  /// 실제로 받은 개수.
  Map<GachaItem, int> get gained => {
        for (final item in GachaItem.values)
          if (jackpot)
            item: 3
          else if (reels.contains(item))
            item: reels.where((r) => r == item).length
      };
}
