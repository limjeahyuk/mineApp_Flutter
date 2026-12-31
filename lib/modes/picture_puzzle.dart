import 'dart:math';

/// 그림 지뢰찾기의 규칙과 풀이기(Flutter에 기대지 않는다 — tool/make_pictures.dart도 쓴다).
///
/// 지뢰가 그림을 이룬다. 숫자는 모두 주변 8칸의 지뢰 수다. 연 땅에는 늘 나오고(0은 빼고)
/// 지뢰에는 몇몇([numbered])에만 나온다. 지뢰 숫자를 얼마나 남기느냐로 난이도를 정한다.
class PicturePuzzle {
  PicturePuzzle({
    required this.rows,
    required this.cols,
    required this.isMine,
    required this.open,
    required this.numbered,
  });

  final int rows, cols;
  final List<bool> isMine;

  /// 처음 열어 두는 땅. 첫 번째가 시작 칸.
  final List<int> open;

  /// 깃발을 꽂으면 숫자가 나오는 지뢰.
  final Set<int> numbered;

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

  /// 칸마다 주변 8칸의 지뢰 수.
  late final List<int> mineCount = [
    for (final ns in neighbors) ns.where((n) => isMine[n]).length,
  ];

  late final int totalMines = isMine.where((m) => m).length;

  /// 잘못 꽂은 깃발에도 숫자가 나오는 땅. 지뢰와 같은 비율로 골라 둔다 — 숫자가 나오는지만
  /// 보고 지뢰인지 땅인지 알 수 없게 한다.
  late final Set<int> _decoys = () {
    final land = [
      for (var i = 0; i < length; i++)
        if (!isMine[i]) i
    ]..shuffle(Random(length));
    return land
        .take((land.length * numbered.length / max(1, totalMines)).round())
        .toSet();
  }();

  /// 정답대로 드러나면(땅은 열고 지뢰는 깃발) 숫자가 나오는 칸인지.
  bool showsCount(int i) => isMine[i] ? numbered.contains(i) : mineCount[i] > 0;

  /// [i]에 깃발을 꽂으면 숫자가 나오는지. 맞는 깃발인지는 이것으로 알 수 없다.
  bool showsFlagCount(int i) => numbered.contains(i) || _decoys.contains(i);

  /// [i]를 연다. 0이면 주변으로 번지되 [flags]는 건드리지 않는다.
  void reveal(List<bool> opened, int i, {Set<int> flags = const {}}) {
    final todo = [i];
    while (todo.isNotEmpty) {
      final x = todo.removeLast();
      if (opened[x] || flags.contains(x)) continue;
      opened[x] = true;
      if (!isMine[x] && mineCount[x] == 0) todo.addAll(neighbors[x]);
    }
  }

  /// 남은 칸이 전부 지뢰거나 전부 안전하면 끝 — 땅을 다 열었거나 지뢰를 다 찾은 것이다.
  bool isDone(List<bool> solved) =>
      {
        for (var i = 0; i < length; i++)
          if (!solved[i]) isMine[i],
      }.length <
      2;

  List<bool> initial() {
    final opened = List.filled(length, false);
    for (final i in open) {
      reveal(opened, i);
    }
    return opened;
  }
}

/// 공략법. 쉬운 것으로 풀리면 어려운 것은 쓰지 않는다.
enum LogicLevel {
  /// 숫자 하나만 보면 안다.
  single,

  /// 숫자 두 개를 비교하면 안다(1-1, 1-2 같은 모양).
  compare,

  /// "여기가 지뢰라면?" 하고 숫자를 이어 가 보면 어긋나서 안다.
  suppose,
}

/// 추리로 확정되는 칸들. 정답을 보지 않고 화면에 보이는 숫자만으로 얻는다.
class Deduction {
  const Deduction(this.level, this.cells, [this.steps = 1]);
  final LogicLevel level;

  /// 칸 → 지뢰인지.
  final Map<int, bool> cells;

  /// 공략법을 쓴 횟수.
  final int steps;
}

/// 숫자 하나가 말해 주는 것 — 아직 모르는 칸들과 그 안의 지뢰 수.
typedef _Clue = ({Set<int> cells, int mines});

class PictureSolver {
  PictureSolver(this.p, {this.depth = 0});
  final PicturePuzzle p;

  /// 가정해 볼 때 이어서 살펴볼 숫자의 수. 0이면 가정하지 않는다.
  final int depth;

  /// 지금 확정할 수 있는 칸. 숫자 하나로 되는 것부터 찾고, 없으면 null.
  Deduction? next(List<bool> solved) {
    final clues = _clues(solved);
    return _single(clues) ?? _compare(clues) ?? _suppose(clues);
  }

  /// 처음부터 추리만으로 풀어 본다. 못 풀면 null. single·compare·suppose = 공략법마다 쓴
  /// 횟수, longestEasy = 숫자 하나씩만 보고 이어서 풀리는 가장 긴 구간(횟수).
  ({int single, int compare, int suppose, int longestEasy})? grade() {
    final solved = p.initial();
    var single = 0, compare = 0, suppose = 0, easy = 0, longest = 0;
    while (!p.isDone(solved)) {
      final d = next(solved);
      if (d == null) return null;
      for (final i in d.cells.keys) {
        p.reveal(solved, i);
      }
      if (d.level == LogicLevel.single) {
        single += d.steps;
        easy += d.steps;
        longest = max(longest, easy);
      } else {
        d.level == LogicLevel.compare ? compare += d.steps : suppose += d.steps;
        easy = 0;
      }
    }
    return (
      single: single,
      compare: compare,
      suppose: suppose,
      longestEasy: longest
    );
  }

  List<_Clue> _clues(List<bool> solved) {
    final out = <_Clue>[];
    for (var i = 0; i < p.length; i++) {
      if (!solved[i] || !p.showsCount(i)) continue;
      final left = <int>{};
      var mines = p.mineCount[i];
      for (final n in p.neighbors[i]) {
        if (!solved[n]) {
          left.add(n);
        } else if (p.isMine[n]) {
          mines--;
        }
      }
      if (left.isNotEmpty) out.add((cells: left, mines: mines));
    }
    return out;
  }

  /// 남은 칸이 전부 지뢰거나 전부 안전한 숫자.
  Deduction? _single(List<_Clue> clues) {
    final out = <int, bool>{};
    var steps = 0;
    for (final c in clues) {
      if (c.mines != 0 && c.mines != c.cells.length) continue;
      final before = out.length;
      for (final i in c.cells) {
        out[i] = c.mines != 0;
      }
      if (out.length > before) steps++;
    }
    return out.isEmpty ? null : Deduction(LogicLevel.single, out, steps);
  }

  /// 겹치는 두 숫자의 차이로 확정되는 칸.
  Deduction? _compare(List<_Clue> clues) {
    final byCell = <int, List<int>>{}; // 칸 → 그 칸이 들어 있는 숫자들의 번호
    for (var k = 0; k < clues.length; k++) {
      for (final i in clues[k].cells) {
        (byCell[i] ??= []).add(k);
      }
    }
    for (var k = 0; k < clues.length; k++) {
      final a = clues[k];
      final shared = <int, int>{}; // 겹치는 숫자 → 겹치는 칸 수
      for (final i in a.cells) {
        for (final j in byCell[i]!) {
          if (j != k) shared[j] = (shared[j] ?? 0) + 1;
        }
      }
      for (final MapEntry(key: j, value: both) in shared.entries) {
        final b = clues[j];
        final onlyA = a.cells.length - both, onlyB = b.cells.length - both;
        if (onlyA == 0) continue;
        final most = min(both, min(a.mines, b.mines));
        final least = max(0, max(a.mines - onlyA, b.mines - onlyB));
        final mine = a.mines - most == onlyA;
        if (!mine && a.mines != least) continue;
        return Deduction(LogicLevel.compare, {
          for (final i in a.cells)
            if (!b.cells.contains(i)) i: mine,
        });
      }
    }
    return null;
  }

  /// 지뢰라고(또는 땅이라고) 치면 숫자가 어긋나는 칸. 가장 짧게 따져서 알 수 있는 것.
  Deduction? _suppose(List<_Clue> clues) {
    final byCell = <int, List<int>>{};
    for (var k = 0; k < clues.length; k++) {
      for (final i in clues[k].cells) {
        (byCell[i] ??= []).add(k);
      }
    }
    Map<int, bool>? found;
    var limit = depth;
    for (final i in byCell.keys) {
      for (final mine in [true, false]) {
        final n = _clash(clues, byCell, i, mine, limit);
        if (n == null) continue;
        found = {i: !mine};
        limit = n - 1; // 더 짧은 것만 더 찾는다
      }
    }
    return found == null ? null : Deduction(LogicLevel.suppose, found);
  }

  /// [cell]이 [mine]이라고 치고 숫자 하나짜리 풀이만 이어 간다. 어긋날 때까지 본 숫자의 수를
  /// 돌려주고, [limit]개 안에 어긋나지 않으면 null.
  int? _clash(List<_Clue> clues, Map<int, List<int>> byCell, int cell,
      bool mine, int limit) {
    final guess = {cell: mine};
    final todo = [...byCell[cell]!], used = <int>{};
    for (var q = 0; q < todo.length && used.length < limit; q++) {
      final c = clues[todo[q]];
      final free = c.cells.where((i) => !guess.containsKey(i)).toList();
      final mines = c.mines - c.cells.where((i) => guess[i] ?? false).length;
      if (mines < 0 || mines > free.length) return used.length + 1;
      if (free.isEmpty || (mines != 0 && mines != free.length)) continue;
      used.add(todo[q]);
      for (final i in free) {
        guess[i] = mines != 0;
        todo.addAll(byCell[i]!);
      }
    }
    return null;
  }
}

/// 판 하나 — 그림('#'=깃발 칸=지뢰, '.'=연 칸)과 시작 칸, 숫자가 나오는 지뢰.
/// 깃발이 곧 그림이다.
class PictureStage {
  const PictureStage(
      {required this.name,
      required this.open,
      required this.numbered,
      required this.art});

  final String name;

  /// 처음 열어 두는 땅. 첫 번째가 시작 칸.
  final List<int> open;

  /// 깃발을 꽂으면 숫자가 나오는 지뢰.
  final List<int> numbered;

  /// 진행·깬 기록에 쓰는 이름. 같은 이름의 옛 색깔 판(빌드 15까지) 기록과 섞이지 않게 한다.
  String get id => '$name.bw';

  final List<String> art;

  PicturePuzzle get puzzle => PicturePuzzle(
        rows: art.length,
        cols: art.first.length,
        isMine: [for (final c in art.join().split('')) c == '#'],
        open: open,
        numbered: numbered.toSet(),
      );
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

  /// 한 그림에 쓸 수 있는 자동깃발·레이더 수(판 크기와 상관없이 각각)와, 이 판에서 쓴 수.
  static const maxItems = 3;
  int usedAutoFlags = 0, usedRadars = 0;

  int get lives => maxLives - mistakes;
  bool get lost => lives <= 0;

  /// 판의 생김새 — 앱을 업데이트하면서 판이 바뀌었으면 옛 저장을 쓰지 않으려고 같이 적는다.
  String get _board => [
        puzzle.open.join(','),
        puzzle.numbered.join(','),
        puzzle.isMine.map((m) => m ? 1 : 0).join(),
      ].join('/');

  Map<String, Object?> toJson() => {
        'board': _board,
        'opened': [
          for (var i = 0; i < puzzle.length; i++)
            if (opened[i]) i
        ],
        'flags': [...flags],
        'exploded': [...exploded],
        'mistakes': mistakes,
        'usedAutoFlags': usedAutoFlags,
        'usedRadars': usedRadars,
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
    // 아이템이 생기기 전의 저장에는 없다.
    usedAutoFlags = json['usedAutoFlags'] as int? ?? 0;
    usedRadars = json['usedRadars'] as int? ?? 0;
    return true;
  }

  /// 깃발로 보이는 칸인지(드러난 지뢰 포함).
  bool isFlag(int i) => flags.contains(i) || (opened[i] && puzzle.isMine[i]);

  /// 열지도 깃발을 꽂지도 않은 칸인지.
  bool isClosed(int i) => !opened[i] && !flags.contains(i);

  /// 숫자가 보이는 칸인지. 깃발은 맞든 틀리든 그 자리의 실제 숫자를 보여 준다.
  bool showsNumber(int i) =>
      isFlag(i) ? puzzle.showsFlagCount(i) : opened[i] && puzzle.showsCount(i);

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

  /// [i]를 누른다. 닫힌 칸은 열거나([flag]면) 깃발을 꽂고, 깃발은 깃발 모드에서만 빠진다.
  /// 숫자를 누르면 주변을 정리한다.
  PictureMove press(int i, {required bool flag}) {
    if (won || lost) return PictureMove.none;
    if (opened[i]) return settle(i);
    if (flags.contains(i)) {
      if (!flag) return PictureMove.none; // 깃발은 열리지 않는다
      flags.remove(i);
      return PictureMove.unflagged;
    }
    return flag ? _flag([i]) : _open([i]);
  }

  /// 숫자 [i]의 주변을 정리한다. 남은 지뢰가 없으면 나머지를 열고, 닫힌 칸이 전부 지뢰여야
  /// 하면 깃발을 꽂는다. 보이는 깃발만 세므로 잘못 꽂은 깃발이 있으면 지뢰가 터질 수 있다.
  /// 숫자가 보이지 않으면 아무 일도 없다.
  PictureMove settle(int i) {
    if (won || lost || !showsNumber(i)) return PictureMove.none;
    final need = remaining(i);
    final closed = puzzle.neighbors[i].where(isClosed).toList();
    if (closed.isEmpty) return PictureMove.none;
    if (need == 0) return _open(closed);
    if (need == closed.length) return _flag(closed);
    return PictureMove.none;
  }

  PictureMove _flag(List<int> cells) {
    if (cells.length > flagsLeft) return PictureMove.outOfFlags;
    flags.addAll(cells);
    _fillEights(cells);
    return PictureMove.flagged;
  }

  /// 자동깃발: 숫자 [i] 주변의 아직 깃발 없는 진짜 지뢰에 깃발을 꽂는다. 꽂았을 때만 쓴 것으로
  /// 센다. 틀린 깃발은 빼 주지도 알려 주지도 않는다 — 그래서 깃발이 모자라면 꽂지 않는다.
  PictureMove autoFlag(int i) {
    if (won || lost || usedAutoFlags >= maxItems || !showsNumber(i)) {
      return PictureMove.none;
    }
    final mines = puzzle.neighbors[i]
        .where((n) => puzzle.isMine[n] && isClosed(n))
        .toList();
    if (mines.isEmpty) return PictureMove.none;
    final move = _flag(mines);
    if (move == PictureMove.flagged) usedAutoFlags++;
    return move;
  }

  /// 레이더: 안전한 칸 셋을 연다. 이미 연 칸에서 두 칸 안을 먼저, 모자라면 가까운 순서로,
  /// 거리가 같으면 숫자가 있는 칸부터 고른다. 깃발이 꽂힌 칸은 건드리지 않는다.
  /// 새로 열린 칸들을 돌려준다(없으면 쓴 것으로 세지 않는다).
  List<int> radar([Random? random]) {
    if (won || lost || usedRadars >= maxItems) return const [];
    final before = [...opened];
    // 연 칸에서 몇 칸 떨어졌는지.
    final far = [for (final o in opened) o ? 0 : -1];
    final queue = [
      for (var i = 0; i < puzzle.length; i++)
        if (opened[i]) i
    ];
    for (var k = 0; k < queue.length; k++) {
      for (final n in puzzle.neighbors[queue[k]]) {
        if (far[n] >= 0) continue;
        far[n] = far[queue[k]] + 1;
        queue.add(n);
      }
    }
    int order(int i) => max(2, far[i]) * 2 + (puzzle.showsCount(i) ? 0 : 1);
    final safe = [
      for (var i = 0; i < puzzle.length; i++)
        if (!puzzle.isMine[i] && isClosed(i)) i
    ]
      ..shuffle(random)
      ..sort((a, b) => order(a) - order(b));
    var left = 3;
    for (final i in safe) {
      if (left == 0) break;
      if (opened[i]) continue; // 앞서 연 빈칸에서 번져 이미 열렸다
      puzzle.reveal(opened, i, flags: flags);
      left--;
    }
    if (left < 3) usedRadars++;
    return [
      for (var i = 0; i < puzzle.length; i++)
        if (opened[i] && !before[i]) i
    ];
  }

  /// 새로 나온 깃발에 8이 보이면 주변이 모두 지뢰이므로 깃발을 꽂아 준다. 거기서 또 8이 나오면
  /// 이어진다(땅의 0이 번지는 것과 같다). 숫자가 없는 깃발에서 번지면 숨긴 숫자를 알려 주게 되므로
  /// 보이는 8에서만 번진다. 깃발이 모자라면 그 8은 그냥 둔다.
  void _fillEights(Iterable<int> cells) {
    final todo = [...cells];
    while (todo.isNotEmpty) {
      final i = todo.removeLast();
      if (puzzle.mineCount[i] != 8 || !showsNumber(i)) continue;
      final closed = puzzle.neighbors[i].where(isClosed).toList();
      if (closed.length > flagsLeft) continue;
      flags.addAll(closed);
      todo.addAll(closed);
    }
  }

  PictureMove _open(List<int> cells) {
    for (final i in cells) {
      puzzle.reveal(opened, i, flags: flags);
    }
    final hit = cells.where((i) => puzzle.isMine[i]);
    if (hit.isEmpty) return PictureMove.opened;
    exploded.addAll(hit);
    mistakes++;
    if (!lost) _fillEights(hit);
    return PictureMove.exploded;
  }
}
