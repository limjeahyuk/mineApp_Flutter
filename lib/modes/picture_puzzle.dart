/// 그림 지뢰찾기의 규칙과 풀이기(Flutter에 기대지 않는다 — tool/make_pictures.dart도 쓴다).
///
/// 지뢰 자리가 곧 그림이다. 숫자는 **깃발(그림) 칸에만** 나오고, 주변 8칸 중 안전한 칸의 수다.
/// 안전한 칸은 열어도 그냥 빈 칸이다. 예외는 없다.
class PicturePuzzle {
  PicturePuzzle({
    required this.rows,
    required this.cols,
    required this.isPicture,
    required this.start,
  });

  final int rows, cols;
  final List<bool> isPicture;

  /// 처음부터 공개된 칸(첫 단서) — 깃발 한두 개, 1번 판은 그 주변의 안전한 칸도.
  final List<int> start;

  int get length => rows * cols;

  late final List<List<int>> neighbors = List.generate(length, (i) {
    final r = i ~/ cols, c = i % cols;
    return [
      for (var nr = r - 1; nr <= r + 1; nr++)
        for (var nc = c - 1; nc <= c + 1; nc++)
          if (nr >= 0 && nr < rows && nc >= 0 && nc < cols)
            if (nr != r || nc != c) nr * cols + nc,
    ];
  });

  /// 주변의 안전한 칸 수(깃발에 적히는 숫자).
  late final List<int> safeCount = [
    for (final ns in neighbors) ns.where((n) => !isPicture[n]).length,
  ];

  /// 남은 칸이 전부 그림이거나 전부 빈 칸이면 끝 — 하나하나 누르지 않아도 된다.
  bool isDone(List<bool> solved) =>
      {
        for (var i = 0; i < length; i++)
          if (!solved[i]) isPicture[i],
      }.length <
      2;

  List<bool> initial() => [for (var i = 0; i < length; i++) start.contains(i)];
}

/// 추리 단계. 낮은 단계로 풀리면 높은 단계는 쓰지 않는다.
enum LogicLevel {
  single('숫자 하나만 보면 알 수 있어요'),
  compare('두 숫자를 비교하면 알 수 있어요'),
  eliminate('반대로 가정해 보면 알 수 있어요');

  const LogicLevel(this.hint);
  final String hint;
}

/// 추리로 확정되는 칸들. 정답을 보지 않고 공개된 숫자만으로 얻는다.
class Deduction {
  const Deduction(this.level, this.cells);
  final LogicLevel level;

  /// 칸 → 그림인지.
  final Map<int, bool> cells;
}

class PictureSolver {
  PictureSolver(this.p);
  final PicturePuzzle p;

  /// 소거법에서 가정을 이어 가는 최대 바퀴 수 — 사람이 머릿속으로 따라갈 만큼만.
  static const _maxChain = 3;

  /// 지금 확정할 수 있는 칸. 가장 쉬운 추리부터 찾고, 없으면 null.
  Deduction? next(List<bool> solved) {
    final cons = _constraints(solved);
    var found = _single(cons);
    if (found == null) return null; // 공개된 숫자끼리는 모순일 수 없다
    if (found.isNotEmpty) return Deduction(LogicLevel.single, found);
    found = _compare(cons);
    if (found.isNotEmpty) return Deduction(LogicLevel.compare, found);
    found = _eliminate(cons);
    return found.isEmpty ? null : Deduction(LogicLevel.eliminate, found);
  }

  /// 처음부터 추리만으로 풀어 본다. 못 풀면 null.
  /// thinking = 고민할 곳의 수(비교·소거법은 한 칸만 확정하고 다시 쉬운 추리로 돌아간다),
  /// longestEasy = 숫자 하나씩만 보고 이어서 풀리는 가장 긴 구간(칸 수).
  ({int thinking, int longestEasy})? grade() {
    final solved = p.initial();
    var thinking = 0, easy = 0, longest = 0;
    while (!p.isDone(solved)) {
      final d = next(solved);
      if (d == null) return null;
      final single = d.level == LogicLevel.single;
      final cells = single ? d.cells.keys : d.cells.keys.take(1);
      for (final i in cells) {
        solved[i] = true;
      }
      if (single) {
        easy += cells.length;
        if (easy > longest) longest = easy;
      } else {
        thinking++;
        easy = 0;
      }
    }
    return (thinking: thinking, longestEasy: longest);
  }

  List<(Set<int>, int)> _constraints(List<bool> solved) {
    final out = <(Set<int>, int)>[];
    for (var i = 0; i < p.length; i++) {
      if (!solved[i] || !p.isPicture[i]) continue;
      final hidden = <int>{};
      var need = p.neighbors[i].length - p.safeCount[i]; // 주변 그림 수
      for (final n in p.neighbors[i]) {
        if (!solved[n]) {
          hidden.add(n);
        } else if (p.isPicture[n]) {
          need--;
        }
      }
      if (hidden.isNotEmpty) out.add((hidden, need));
    }
    return out;
  }

  /// 남은 칸이 전부 그림이거나 전부 빈 칸인 숫자. 모순이면 null.
  Map<int, bool>? _single(List<(Set<int>, int)> cons,
      [Map<int, bool> assumed = const {}]) {
    final out = <int, bool>{};
    for (final (cells, total) in cons) {
      var need = total;
      final left = <int>[];
      for (final i in cells) {
        final v = assumed[i];
        if (v == null) {
          left.add(i);
        } else if (v) {
          need--;
        }
      }
      if (need < 0 || need > left.length) return null;
      if (left.isEmpty || (need != 0 && need != left.length)) continue;
      for (final i in left) {
        if ((out[i] ??= need != 0) != (need != 0)) return null;
      }
    }
    return out;
  }

  /// 겹치는 두 숫자의 차이로 확정되는 칸(1-1, 1-2 같은 모양).
  Map<int, bool> _compare(List<(Set<int>, int)> cons) {
    final out = <int, bool>{};
    for (final (a, an) in cons) {
      for (final (b, bn) in cons) {
        if (identical(a, b)) continue;
        final both = a.intersection(b).length;
        if (both == 0) continue;
        final onlyA = a.difference(b);
        if (onlyA.isEmpty) continue;
        final onlyB = b.length - both;
        final most = [both, an, bn].reduce((x, y) => x < y ? x : y);
        final least =
            [0, an - onlyA.length, bn - onlyB].reduce((x, y) => x > y ? x : y);
        if (an - most == onlyA.length) {
          for (final i in onlyA) {
            out[i] = true;
          }
        } else if (an == least) {
          for (final i in onlyA) {
            out[i] = false;
          }
        }
      }
    }
    return out;
  }

  /// 소거법 — 한 칸을 그림(또는 빈 칸)이라 가정하고 이어 가다 모순이 나면 그 반대로 확정.
  Map<int, bool> _eliminate(List<(Set<int>, int)> cons) {
    final out = <int, bool>{};
    for (final i in {for (final (cells, _) in cons) ...cells}) {
      for (final guess in const [true, false]) {
        final assumed = {i: guess};
        for (var k = 0; k <= _maxChain; k++) {
          final more = _single(cons, assumed);
          if (more == null) {
            out[i] = !guess;
            break;
          }
          if (more.isEmpty) break;
          assumed.addAll(more);
        }
      }
    }
    return out;
  }
}

/// 판 하나 — 그림(글자=색, '.'=빈 칸)과 처음 공개된 칸.
class PictureStage {
  const PictureStage({
    required this.name,
    required this.thinking,
    required this.start,
    required this.background,
    required this.art,
  });

  final String name;

  /// 숫자 하나만 봐서는 안 풀리는 곳(비교·소거법)의 수 = 난이도.
  final int thinking;
  final List<int> start;
  final int background;
  final List<String> art;

  PicturePuzzle get puzzle => PicturePuzzle(
        rows: art.length,
        cols: art.first.length,
        isPicture: [
          for (final r in art)
            for (final c in r.split('')) c != '.'
        ],
        start: start,
      );
}

/// 한 판의 진행 — 칸은 맞혀도 틀려도 정답이 공개되고, 틀리면 목숨이 하나 준다.
class PictureGame {
  PictureGame(this.puzzle) : solved = puzzle.initial();

  static const maxLives = 3;

  final PicturePuzzle puzzle;
  final List<bool> solved;
  final wrong = <int>{};

  int get lives => maxLives - wrong.length;
  bool get lost => lives <= 0;

  bool get won => !lost && puzzle.isDone(solved);

  /// [i]를 그림([picture]) 또는 빈 칸으로 정한다. 맞으면 true.
  bool mark(int i, {required bool picture}) {
    if (solved[i] || won || lost) return true;
    final ok = puzzle.isPicture[i] == picture;
    if (!ok) wrong.add(i);
    solved[i] = true;
    return ok;
  }

  /// 깃발 숫자 누르기 — 주변 지뢰에 깃발을 다 꽂았으면 나머지를 열고, 안전한 칸을 다 찾았으면
  /// 나머지를 색칠한다. 둘 다 숫자만 세면 아는 것이라 정답이 새지 않는다. 바뀐 칸이 있으면 true.
  bool finishAround(int i) {
    if (!solved[i] || !puzzle.isPicture[i] || won || lost) return false;
    final left = puzzle.neighbors[i].where((n) => !solved[n]).toList();
    if (left.map((n) => puzzle.isPicture[n]).toSet().length != 1) return false;
    for (final n in left) {
      solved[n] = true;
    }
    return true;
  }
}
