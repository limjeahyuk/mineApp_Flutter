/// 그림 지뢰찾기의 규칙과 풀이기(Flutter에 기대지 않는다 — tool/make_pictures.dart도 쓴다).
///
/// 지뢰가 그림을 이룬다. 연 칸에도 깃발 칸에도 숫자가 나오고, 모든 숫자는 주변 8칸의 지뢰 수다.
class PicturePuzzle {
  PicturePuzzle({
    required this.rows,
    required this.cols,
    required this.isMine,
    required this.start,
  });

  final int rows, cols;
  final List<bool> isMine;

  /// 처음 열어 두는 칸. 지뢰면 확정된 깃발로 보인다.
  final int start;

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

  /// 칸마다 적히는 숫자.
  late final List<int> mineCount = [
    for (final ns in neighbors) ns.where((n) => isMine[n]).length,
  ];

  late final int totalMines = isMine.where((m) => m).length;

  /// [i]를 연다. 0이면 주변으로 번지되 [flags]는 건드리지 않는다.
  void reveal(List<bool> open, int i, {Set<int> flags = const {}}) {
    final todo = [i];
    while (todo.isNotEmpty) {
      final x = todo.removeLast();
      if (open[x] || flags.contains(x)) continue;
      open[x] = true;
      if (!isMine[x] && mineCount[x] == 0) todo.addAll(neighbors[x]);
    }
  }

  /// 남은 칸이 전부 지뢰거나 전부 안전하면 끝 — 하나하나 누르지 않아도 된다.
  bool isDone(List<bool> solved) =>
      {
        for (var i = 0; i < length; i++)
          if (!solved[i]) isMine[i],
      }.length <
      2;

  List<bool> initial() {
    final open = List.filled(length, false);
    reveal(open, start);
    return open;
  }
}

/// 추리 단계. 낮은 단계로 풀리면 높은 단계는 쓰지 않는다.
enum LogicLevel {
  /// 숫자 하나만 보면 안다.
  single,

  /// 두 숫자를 비교하면 안다.
  compare,

  /// 반대로 가정해 보면 안다.
  eliminate,
}

/// 추리로 확정되는 칸들. 정답을 보지 않고 공개된 숫자만으로 얻는다.
class Deduction {
  const Deduction(this.level, this.cells);
  final LogicLevel level;

  /// 칸 → 지뢰인지.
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

  /// 처음부터 추리만으로 풀어 본다. 못 풀거나 고민할 곳이 [maxThinking]을 넘으면 null.
  /// thinking = 고민할 곳의 수(비교·소거법은 한 칸만 확정하고 다시 쉬운 추리로 돌아간다),
  /// longestEasy = 숫자 하나씩만 보고 이어서 풀리는 가장 긴 구간(칸 수).
  ({int thinking, int longestEasy, LogicLevel hardest})? grade(
      {int? maxThinking}) {
    final solved = p.initial();
    var thinking = 0, easy = 0, longest = 0;
    var hardest = LogicLevel.single;
    while (!p.isDone(solved)) {
      final d = next(solved);
      if (d == null) return null;
      final single = d.level == LogicLevel.single;
      final cells = single ? d.cells.keys : d.cells.keys.take(1);
      for (final i in cells) {
        p.reveal(solved, i);
      }
      if (d.level.index > hardest.index) hardest = d.level;
      if (single) {
        easy += cells.length;
        if (easy > longest) longest = easy;
      } else {
        if (++thinking > (maxThinking ?? thinking)) return null;
        easy = 0;
      }
    }
    return (thinking: thinking, longestEasy: longest, hardest: hardest);
  }

  List<(Set<int>, int)> _constraints(List<bool> solved) {
    final out = <(Set<int>, int)>[];
    for (var i = 0; i < p.length; i++) {
      if (!solved[i]) continue;
      final hidden = <int>{};
      var need = p.mineCount[i];
      for (final n in p.neighbors[i]) {
        if (!solved[n]) {
          hidden.add(n);
        } else if (p.isMine[n]) {
          need--;
        }
      }
      if (hidden.isNotEmpty) out.add((hidden, need));
    }
    return out;
  }

  /// 남은 칸이 전부 지뢰거나 전부 안전한 숫자. 모순이면 null.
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

  /// 소거법 — 한 칸을 지뢰(또는 안전)라 가정하고 이어 가다 모순이 나면 그 반대로 확정.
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

/// 판 하나 — 그림(글자=색, '.'=배경)과 그림 속 안전한 칸, 처음 열어 두는 칸.
class PictureStage {
  const PictureStage({
    required this.name,
    required this.thinking,
    required this.start,
    required this.safe,
    required this.background,
    required this.art,
  });

  final String name;

  /// 숫자 하나만 봐서는 안 풀리는 곳(비교·소거법)의 수 = 난이도.
  final int thinking;
  final int start;

  /// 그림 안에 있지만 지뢰가 아닌 칸 — 그림 모양만 보고 맞히지 못하게 한다. 완성되면 같이 칠해진다.
  final List<int> safe;
  final int background;
  final List<String> art;

  PicturePuzzle get puzzle {
    final cells = art.join();
    return PicturePuzzle(
      rows: art.length,
      cols: art.first.length,
      isMine: [
        for (var i = 0; i < cells.length; i++)
          cells[i] != '.' && !safe.contains(i)
      ],
      start: start,
    );
  }
}

/// 한 번 눌러서 일어난 일.
enum PictureMove { none, opened, flagged, unflagged, exploded, outOfFlags }

/// 한 판의 진행. 목숨은 지뢰를 열었을 때만 준다. 깃발은 틀려도 알려 주지 않고 언제든 뺄 수 있다.
class PictureGame {
  PictureGame(this.puzzle) : opened = puzzle.initial();

  static const maxLives = 3;

  final PicturePuzzle puzzle;

  /// 확정된 칸 — 연 안전한 칸과 드러난 지뢰.
  final List<bool> opened;

  /// 꽂아 둔 깃발. 맞는지는 모른다.
  final flags = <int>{};
  final exploded = <int>{};

  /// 지뢰를 터뜨린 횟수. 한 번에 여러 개가 터져도 한 번으로 센다.
  int mistakes = 0;

  int get lives => maxLives - mistakes;
  bool get lost => lives <= 0;

  /// 판의 생김새 — 앱을 업데이트하면서 판이 바뀌었으면 옛 저장을 쓰지 않으려고 같이 적는다.
  String get _board =>
      '${puzzle.start}/${puzzle.isMine.map((m) => m ? 1 : 0).join()}';

  Map<String, Object?> toJson() => {
        'board': _board,
        'opened': [
          for (var i = 0; i < puzzle.length; i++)
            if (opened[i]) i
        ],
        'flags': [...flags],
        'exploded': [...exploded],
        'mistakes': mistakes,
      };

  /// 저장해 둔 진행을 되살린다. 다른 판의 저장이면 그대로 두고 false.
  bool restore(Map<String, dynamic> json) {
    if (json['board'] != _board) return false;
    for (final i in (json['opened'] as List).cast<int>()) {
      opened[i] = true;
    }
    flags.addAll((json['flags'] as List).cast<int>());
    exploded.addAll((json['exploded'] as List).cast<int>());
    mistakes = json['mistakes'] as int;
    return true;
  }

  /// 깃발로 보이는 칸인지(드러난 지뢰 포함).
  bool isFlag(int i) => flags.contains(i) || (opened[i] && puzzle.isMine[i]);

  /// 숫자가 보이는 칸인지. 깃발에는 맞든 틀리든 그 자리의 숫자가 나온다 — 틀렸을 때만 다르게
  /// 보이면 꽂아 보는 것만으로 정답을 알게 된다.
  bool showsNumber(int i) => opened[i] || flags.contains(i);

  /// 숫자에서 주변 깃발을 뺀 값 = 아직 찾을 지뢰 수. 깃발을 너무 많이 꽂았으면 음수다.
  int remaining(int i) =>
      puzzle.mineCount[i] - puzzle.neighbors[i].where(isFlag).length;

  int get flagsLeft =>
      puzzle.totalMines -
      [
        for (var i = 0; i < puzzle.length; i++)
          if (isFlag(i)) i
      ].length;

  bool get won {
    if (lost) return false;
    var safeOpen = true, flagsRight = true;
    for (var i = 0; i < puzzle.length; i++) {
      if (!puzzle.isMine[i] && !opened[i]) safeOpen = false;
      if (puzzle.isMine[i] != isFlag(i)) flagsRight = false;
    }
    return safeOpen || flagsRight;
  }

  /// [i]를 누른다. [flag]면 깃발을 꽂거나 빼고, 아니면 연다. 숫자를 누르면 주변을 정리한다.
  PictureMove press(int i, {required bool flag}) {
    if (won || lost) return PictureMove.none;
    if (opened[i]) return _around(i);
    if (flags.contains(i)) {
      if (!flag) return _around(i); // 깃발은 열리지 않는다
      flags.remove(i);
      return PictureMove.unflagged;
    }
    return flag ? _flag([i]) : _open([i]);
  }

  /// 주변 깃발이 숫자만큼이면 나머지를 열고, 남은 칸이 전부 지뢰여야 하면 깃발을 꽂는다.
  /// 보이는 깃발만 세므로 잘못 꽂은 깃발이 있으면 지뢰가 터질 수 있다.
  PictureMove _around(int i) {
    final near = puzzle.neighbors[i];
    final hidden = near.where((n) => !showsNumber(n)).toList();
    final need = remaining(i);
    if (hidden.isEmpty) return PictureMove.none;
    if (need == 0) return _open(hidden);
    if (need == hidden.length) return _flag(hidden);
    return PictureMove.none;
  }

  PictureMove _flag(List<int> cells) {
    if (cells.length > flagsLeft) return PictureMove.outOfFlags;
    flags.addAll(cells);
    return PictureMove.flagged;
  }

  PictureMove _open(List<int> cells) {
    for (final i in cells) {
      puzzle.reveal(opened, i, flags: flags);
    }
    final hit = cells.where((i) => puzzle.isMine[i]);
    if (hit.isEmpty) return PictureMove.opened;
    exploded.addAll(hit);
    mistakes++;
    return PictureMove.exploded;
  }
}
