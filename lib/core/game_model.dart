import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'board.dart';
import 'local_store.dart';
import 'seeded_random.dart';
import 'types.dart';

export 'board.dart' show Difficulty;

/// 솔로(기본)·대전(스피드/지뢰 대결)·협동(공유 보드)의 지뢰찾기 코어.
/// Swift `GameModel`(ObservableObject)을 Flutter `ChangeNotifier`로 이식.
///
/// 솔로(기본) 모드 자동깃발 한 판 상한 — 난이도별. 다른 모드는 GachaItem.flag.perGameCap(3).
int soloAutoFlagCap(Difficulty d) {
  switch (d) {
    case Difficulty.beginner:
    case Difficulty.intermediate:
      return 3;
    case Difficulty.expert:
      return 5;
    case Difficulty.ultimate:
      return 7;
  }
}

/// 한 칸의 상태
class Cell {
  Cell(this.id);
  final int id;
  bool isMine = false;
  bool isRevealed = false;
  bool isFlagged = false;
  bool exploded = false; // 밟아서 터진 지뢰
  bool wasExploded = false; // 솔로: 밟고 이어한 자리 — 깃발을 빨갛게 그린다(규칙과 무관)
  FlagOwner? explodedBy; // 공유 보드에서 이 지뢰를 터뜨린 사람
  int adjacent = 0; // 주변 지뢰 수
  FlagOwner? flagOwner; // 공유 보드에서 이 깃발을 꽂은 사람
  bool isGolden = false; // 황금지뢰
}

class SoloWinResult {
  SoloWinResult(this.difficulty, this.timeSec, this.isBest);
  final Difficulty difficulty;
  final int timeSec;
  final bool isBest; // 이번 클리어가 개인 신기록인지

  @override
  bool operator ==(Object other) =>
      other is SoloWinResult &&
      other.difficulty == difficulty &&
      other.timeSec == timeSec &&
      other.isBest == isBest;
  @override
  int get hashCode => Object.hash(difficulty, timeSec, isBest);
}

const List<List<int>> _offsets = [
  [-1, -1], [-1, 0], [-1, 1],
  [0, -1], [0, 1],
  [1, -1], [1, 0], [1, 1],
];

/// 최고 기록 저장소 — LocalStore(shared_preferences). 초기화 전(테스트)이면 인메모리.
final Map<String, int> _memBestTimes = {};

class GameModel extends ChangeNotifier {
  List<List<Cell>> grid = [];
  GameState state = GameState.ready;
  int elapsed = 0;

  Difficulty _difficulty = Difficulty.beginner;
  Difficulty get difficulty => _difficulty;
  set difficulty(Difficulty v) {
    if (_isReconfiguring || v == _difficulty) {
      _difficulty = v;
      return;
    }
    _difficulty = v;
    newGame(); // 난이도를 바꾸면 그 난이도의 새 판.
  }

  int? seed; // 현재 판 시드
  int? _start; // 솔로 판의 첫 칸(r * cols + c) — 지뢰 배치는 시드와 이 칸으로 정해진다
  bool _isReconfiguring = false;
  bool _minesPlaced = false;
  bool _isSolo = true;
  Timer? _timer;

  int get rows => difficulty.rows;
  int get cols => difficulty.cols;

  RaceRule rule = RaceRule.speed;
  bool shared = false;

  // 훅 (RaceViewModel이 연결)
  void Function(List<int> safe, List<int> exploded)? onPushReveal;
  void Function(int index, bool set)? onPushFlag;
  void Function(int index)? onPushFlagRemoval; // 지뢰 대결: 상대 깃발을 뺐다

  void Function()? onLocalAction;
  void Function(Difficulty, int timeSec, bool noItem)? onSoloWin;
  void Function()? onGoldenMineFound;
  int Function() autoFlagSupplier = () => 0;
  void Function()? onConsumeAutoFlag;
  int Function() radarSupplier = () => 0;
  void Function()? onConsumeRadar;

  final Set<int> _goldenAwarded = {};
  SoloWinResult? soloWinResult;

  int autoFlagTickets = 0;
  int radarTickets = 0;
  int flagsUsed = 0, radarsUsed = 0; // 이 판에서 쓴 횟수 — 이어하기 때 상한에서 빼고, 서랍 표시에도 쓴다
  bool usedAutoFlagThisGame = false;

  final List<int> _pendingSafe = [];
  final List<int> _pendingExploded = [];

  final List<int> _gameOverRevealed = [];
  final List<int> _reviveExploded = [];
  bool _didContinue = false;

  bool get canContinue => state == GameState.lost && _reviveExploded.isNotEmpty;

  int _count(bool Function(Cell) test) {
    var n = 0;
    for (final row in grid) {
      for (final c in row) {
        if (test(c)) n++;
      }
    }
    return n;
  }

  int get minesRemaining =>
      difficulty.mineCount - _count((c) => c.isFlagged);
  int get correctFlags => _count((c) => c.isFlagged && c.isMine);
  int get wrongFlags => _count((c) => c.isFlagged && !c.isMine);
  int get explodedMines => _count((c) => c.exploded);
  int get score => correctFlags - wrongFlags - explodedMines;

  int get myMineFlags =>
      _count((c) => c.isMine && c.flagOwner == FlagOwner.me);
  int get oppMineFlags =>
      _count((c) => c.isMine && c.flagOwner == FlagOwner.opponent);
  int get myWrongFlags => _count(
      (c) => c.isFlagged && !c.isMine && c.flagOwner == FlagOwner.me);
  int get oppWrongFlags => _count(
      (c) => c.isFlagged && !c.isMine && c.flagOwner == FlagOwner.opponent);

  /// 지뢰 대결: 지뢰를 터뜨리면 상대가 1점을 받는다.
  int get myBonus => _count((c) => c.explodedBy == FlagOwner.opponent);
  int get oppBonus => _count((c) => c.explodedBy == FlagOwner.me);

  /// 지뢰 대결: 서로 뺀 상대 깃발의 칸(같은 칸도 뺄 때마다 쌓인다).
  List<int> _myRemoved = [], _oppRemoved = [];
  List<int> get myRemoved => _myRemoved;
  List<int> get oppRemoved => _oppRemoved;

  /// 상대 깃발을 빼면 받는 점수 — 틀린 깃발이면 +2, 맞는 깃발이면 −3.
  int _removalPoints(int idx) =>
      grid[idx ~/ cols][idx % cols].isMine ? -3 : 2;
  int get myRemovalScore =>
      _myRemoved.fold(0, (sum, i) => sum + _removalPoints(i));
  int get oppRemovalScore =>
      _oppRemoved.fold(0, (sum, i) => sum + _removalPoints(i));

  int get myDuelScore =>
      myMineFlags - myWrongFlags + myBonus + myRemovalScore;

  /// 지뢰 대결 중에 보여 주는 수 — 맞고 틀림을 알 수 없게 꽂은 깃발만 센다.
  int get myFlagCount =>
      _count((c) => c.isFlagged && c.flagOwner == FlagOwner.me);
  int get oppFlagCount =>
      _count((c) => c.isFlagged && c.flagOwner == FlagOwner.opponent);
  int get oppDuelScore =>
      oppMineFlags - oppWrongFlags + oppBonus + oppRemovalScore;
  int get _resolvedMines =>
      _count((c) => c.isMine && (c.isFlagged || c.exploded));

  /// 판 코드 — 첫 칸을 열어 지뢰가 정해진 뒤에만 있다.
  String? get boardCode => seed == null || _start == null
      ? null
      : makeCode(difficulty, seed!, _start);

  GameModel() {
    newGame();
  }

  @override
  void dispose() {
    _stopTimer();
    super.dispose();
  }

  static int _randomSeed() => Random().nextInt(1 << 32);

  // MARK: - 게임 시작 / 리셋

  void newGame() => startSeeded(_randomSeed());

  void startSolo(Difficulty newDifficulty) {
    _isReconfiguring = true;
    difficulty = newDifficulty;
    _isReconfiguring = false;
    newGame();
  }

  /// 솔로 판: 빈 보드로 시작하고 지뢰는 첫 클릭 때 배치(첫 클릭 안전).
  /// [start]를 주면(판 코드) 그 칸을 연 채로 시작해 지뢰 배치까지 똑같다.
  void startSeeded(int seed, {int? start}) {
    _stopTimer();
    _isSolo = true;
    elapsed = 0;
    this.seed = seed;
    shared = false;
    _start = start;
    _minesPlaced = start != null;
    if (start != null) {
      _buildSeededBoard(seed, start ~/ cols, start % cols);
    } else {
      _buildEmptyGrid();
    }
    _resetReviveState();
    autoFlagTickets = min(autoFlagSupplier(), soloAutoFlagCap(difficulty));
    radarTickets = min(radarSupplier(), difficulty.radarCap);
    soloWinResult = null;
    state = GameState.ready;
    notifyListeners();
  }

  void _resetReviveState() {
    _gameOverRevealed.clear();
    _reviveExploded.clear();
    _goldenAwarded.clear();
    _myRemoved = [];
    _oppRemoved = [];
    _didContinue = false;
    usedAutoFlagThisGame = false;
    flagsUsed = radarsUsed = 0;
  }

  /// 이어하기: 밟은 지뢰는 빨간 깃발로, 게임오버로 드러난 지뢰는 다시 가리고 이어서 진행.
  void continueGame() {
    if (state != GameState.lost || _reviveExploded.isEmpty) return;
    for (final idx in _gameOverRevealed) {
      final r = idx ~/ cols, c = idx % cols;
      if (_inBounds(r, c)) grid[r][c].isRevealed = false;
    }
    for (final idx in _reviveExploded) {
      final r = idx ~/ cols, c = idx % cols;
      if (!_inBounds(r, c)) continue;
      grid[r][c].isRevealed = false;
      grid[r][c].exploded = false;
      grid[r][c].wasExploded = true;
      grid[r][c].isFlagged = true;
    }
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        if (grid[r][c].isFlagged && !grid[r][c].isMine) {
          grid[r][c].isFlagged = false;
        }
      }
    }
    _gameOverRevealed.clear();
    _reviveExploded.clear();
    _didContinue = true;
    state = GameState.playing;
    _startTimer();
    notifyListeners();
  }

  /// 멀티 레이스 시작: 공유 시드 + 지정 안전 칸으로 양쪽 동일 보드. 즉시 시작.
  void startSeededGame(
    int seed, {
    required int safeR,
    required int safeC,
    RaceRule rule = RaceRule.speed,
    bool shared = false,
  }) {
    _stopTimer();
    _isSolo = false;
    elapsed = 0;
    this.rule = rule;
    this.shared = shared;
    this.seed = seed;
    _start = null;
    _buildSeededBoard(seed, safeR, safeC);
    _resetReviveState();
    _minesPlaced = true;
    autoFlagTickets = min(autoFlagSupplier(), GachaItem.flag.perGameCap);
    radarTickets = min(radarSupplier(), difficulty.radarCap);
    state = GameState.playing;
    _startTimer();
    notifyListeners();
  }

  bool loadCode(String code) {
    final parsed = parse(code);
    if (parsed == null) return false;
    _isReconfiguring = true;
    difficulty = parsed.$1;
    _isReconfiguring = false;
    startSeeded(parsed.$2, start: parsed.$3);
    return true;
  }

  // MARK: - 사용자 동작

  void reveal(int r, int c) {
    if (state != GameState.ready && state != GameState.playing) return;
    onLocalAction?.call();
    if (!_inBounds(r, c)) return;
    if (grid[r][c].isFlagged) {
      _removeOppFlag(r, c);
      return;
    }

    if (shared) {
      _pendingSafe.clear();
      _pendingExploded.clear();
    }

    if (!_minesPlaced) {
      _placeSeededMines(r, c);
      _minesPlaced = true;
      _start = r * cols + c;
    }
    if (state == GameState.ready) {
      state = GameState.playing;
      _startTimer();
    }

    if (grid[r][c].isRevealed) {
      _chord(r, c);
      if (shared) _flushPendingReveals();
      notifyListeners();
      return;
    }

    if (grid[r][c].isMine) {
      grid[r][c].isRevealed = true;
      grid[r][c].exploded = true;
      if (shared) {
        grid[r][c].explodedBy = FlagOwner.me;
        _pendingExploded.add(r * cols + c);
        if (rule == RaceRule.coop) {
          _coopGameOver();
        } else {
          _clearMyFlagsAround(r, c);
          _checkClaimEnd();
        }
      } else if (rule == RaceRule.speed) {
        _reviveExploded.add(r * cols + c);
        _gameOver();
      } else {
        _checkWin();
      }
      if (shared) _flushPendingReveals();
      notifyListeners();
      return;
    }

    _floodReveal(r, c);
    if (!(shared && rule == RaceRule.score)) _checkWin();
    if (shared) _flushPendingReveals();
    notifyListeners();
  }

  void toggleFlag(int r, int c) {
    if (state != GameState.ready && state != GameState.playing) return;
    onLocalAction?.call();
    if (!_inBounds(r, c) || grid[r][c].isRevealed) return;

    if (shared) {
      final idx = r * cols + c;
      switch (grid[r][c].flagOwner) {
        case FlagOwner.opponent:
          if (rule == RaceRule.coop) {
            grid[r][c].isFlagged = false;
            grid[r][c].flagOwner = null;
            onPushFlag?.call(idx, false);
            notifyListeners();
          } else {
            _removeOppFlag(r, c);
          }
          return;
        case FlagOwner.me:
          grid[r][c].isFlagged = false;
          grid[r][c].flagOwner = null;
          onPushFlag?.call(idx, false);
        case null:
          grid[r][c].isFlagged = true;
          grid[r][c].flagOwner = FlagOwner.me;
          onPushFlag?.call(idx, true);
          if (rule == RaceRule.score) _checkClaimEnd();
      }
      notifyListeners();
      return;
    }

    if (state == GameState.ready) {
      state = GameState.playing;
      _startTimer();
    }
    grid[r][c].isFlagged = !grid[r][c].isFlagged;
    if (grid[r][c].isFlagged) _claimGoldenIfNeeded(r, c);
    notifyListeners();
  }

  /// 지뢰 대결: 상대 깃발을 빼고 [_removalPoints]만큼 받는다. 칸은 비어 누구나 다시 쓸 수 있다.
  void _removeOppFlag(int r, int c) {
    final cell = grid[r][c];
    if (!shared || rule != RaceRule.score) return;
    if (cell.flagOwner != FlagOwner.opponent) return;
    final idx = r * cols + c;
    cell.isFlagged = false;
    cell.flagOwner = null;
    _myRemoved.add(idx);
    onPushFlagRemoval?.call(idx);
    notifyListeners();
  }

  void _claimGoldenIfNeeded(int r, int c) {
    if (!_inBounds(r, c)) return;
    final cell = grid[r][c];
    if (!cell.isMine || !cell.isFlagged || !cell.isGolden) return;
    if (!_goldenAwarded.add(r * cols + c)) return; // 이미 보상한 칸
    onGoldenMineFound?.call();
  }

  // MARK: - 자동깃발(아이템)

  bool useAutoFlag(int r, int c) {
    if (state != GameState.playing) return false;
    if (autoFlagTickets <= 0) return false;
    if (!_inBounds(r, c)) return false;
    final cell = grid[r][c];
    if (!cell.isRevealed || cell.isMine || cell.adjacent <= 0) return false;

    final toFlag = <List<int>>[];
    for (final o in _offsets) {
      final nr = r + o[0], nc = c + o[1];
      if (!_inBounds(nr, nc)) continue;
      final n = grid[nr][nc];
      if (n.isMine && !n.isFlagged && !n.isRevealed) toFlag.add([nr, nc]);
    }
    if (toFlag.isEmpty) return false;

    onLocalAction?.call();
    autoFlagTickets -= 1;
    flagsUsed += 1;
    usedAutoFlagThisGame = true;
    onConsumeAutoFlag?.call();

    for (final p in toFlag) {
      grid[p[0]][p[1]].isFlagged = true;
      _claimGoldenIfNeeded(p[0], p[1]);
      if (shared) {
        grid[p[0]][p[1]].flagOwner = FlagOwner.me;
        onPushFlag?.call(p[0] * cols + p[1], true);
      }
    }
    if (shared && rule == RaceRule.score) _checkClaimEnd();
    notifyListeners();
    return true;
  }

  // MARK: - 레이더(아이템)

  bool useRadar() {
    if (state != GameState.playing || radarTickets <= 0) return false;

    final candidates = <List<int>>[];
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final cell = grid[r][c];
        if (!cell.isRevealed &&
            !cell.isMine &&
            !cell.isFlagged &&
            cell.adjacent > 0) {
          candidates.add([r, c]);
        }
      }
    }
    if (candidates.isEmpty) return false;

    onLocalAction?.call();
    radarTickets -= 1;
    radarsUsed += 1;
    usedAutoFlagThisGame = true;
    onConsumeRadar?.call();

    if (shared) {
      _pendingSafe.clear();
      _pendingExploded.clear();
    }
    candidates.shuffle(); // 비시드(로컬) — 공유 보드는 pendingSafe로 상대에 동기화
    for (final p in candidates.take(3)) {
      grid[p[0]][p[1]].isRevealed = true;
      if (shared) _pendingSafe.add(p[0] * cols + p[1]);
    }
    if (shared) _flushPendingReveals();

    if (shared && rule == RaceRule.score) {
      _checkClaimEnd();
    } else {
      _checkWin();
    }
    notifyListeners();
    return true;
  }

  // MARK: - 내부 로직

  void _placeSeededMines(int safeR, int safeC) {
    final rng = SeededGenerator(seed ?? _randomSeed());
    _placeMines(safeR, safeC, rng);
  }

  void _placeMines(int safeR, int safeC, SeededGenerator rng) {
    final forbidden = <int>{safeR * cols + safeC};
    for (final o in _offsets) {
      final nr = safeR + o[0], nc = safeC + o[1];
      if (_inBounds(nr, nc)) forbidden.add(nr * cols + nc);
    }
    final candidates = [
      for (var i = 0; i < rows * cols; i++)
        if (!forbidden.contains(i)) i,
    ];
    rng.shuffle(candidates);
    final minePositions = candidates.take(difficulty.mineCount).toList();
    for (final p in minePositions) {
      grid[p ~/ cols][p % cols].isMine = true;
    }

    // 황금지뢰 1~2개 (min이라도 random은 항상 소비 — Swift와 동일)
    final roll = rng.intInClosed(1, 2);
    final goldenCount = min(minePositions.length, roll);
    for (final p in rng.shuffled(minePositions).take(goldenCount)) {
      grid[p ~/ cols][p % cols].isGolden = true;
    }

    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        if (grid[r][c].isMine) continue;
        var count = 0;
        for (final o in _offsets) {
          final nr = r + o[0], nc = c + o[1];
          if (_inBounds(nr, nc) && grid[nr][nc].isMine) count++;
        }
        grid[r][c].adjacent = count;
      }
    }
  }

  void _buildEmptyGrid() {
    var id = 0;
    grid = [
      for (var r = 0; r < rows; r++)
        [for (var c = 0; c < cols; c++) Cell(id++)],
    ];
  }

  void _buildSeededBoard(int seed, int safeR, int safeC) {
    _buildEmptyGrid();
    final rng = SeededGenerator(seed);
    _placeMines(safeR, safeC, rng);
    _floodReveal(safeR, safeC);
  }

  void _floodReveal(int sr, int sc) {
    final stack = [
      [sr, sc]
    ];
    while (stack.isNotEmpty) {
      final p = stack.removeLast();
      final r = p[0], c = p[1];
      if (!_inBounds(r, c)) continue;
      final cell = grid[r][c];
      if (cell.isRevealed || cell.isFlagged || cell.isMine) continue;
      cell.isRevealed = true;
      if (shared) _pendingSafe.add(r * cols + c);
      if (cell.adjacent == 0) {
        for (final o in _offsets) {
          stack.add([r + o[0], c + o[1]]);
        }
      }
    }
  }

  void _chord(int r, int c) {
    final cell = grid[r][c];
    if (!cell.isRevealed || cell.adjacent <= 0) return;

    var accounted = 0;
    for (final o in _offsets) {
      final nr = r + o[0], nc = c + o[1];
      if (!_inBounds(nr, nc)) continue;
      if (grid[nr][nc].isFlagged || grid[nr][nc].exploded) accounted++;
    }
    if (accounted != cell.adjacent) return;

    var detonated = false;
    for (final o in _offsets) {
      final nr = r + o[0], nc = c + o[1];
      if (!_inBounds(nr, nc)) continue;
      final n = grid[nr][nc];
      if (n.isFlagged || n.isRevealed) continue;
      if (n.isMine) {
        n.isRevealed = true;
        n.exploded = true;
        if (shared) {
          n.explodedBy = FlagOwner.me;
          _pendingExploded.add(nr * cols + nc);
          if (rule == RaceRule.coop) {
            _coopGameOver();
            return;
          }
          detonated = true;
          continue;
        }
        if (rule == RaceRule.speed) {
          _reviveExploded.add(nr * cols + nc);
          _gameOver();
          return;
        }
        detonated = true;
        continue;
      }
      _floodReveal(nr, nc);
    }
    if (rule == RaceRule.score && detonated) _clearMyFlagsAround(r, c);
    if (shared && rule == RaceRule.score) {
      _checkClaimEnd();
    } else {
      _checkWin();
    }
  }

  void _clearMyFlagsAround(int r, int c) {
    for (final o in _offsets) {
      final nr = r + o[0], nc = c + o[1];
      if (!_inBounds(nr, nc)) continue;
      final n = grid[nr][nc];
      if (!n.isFlagged || n.flagOwner == FlagOwner.opponent) continue;
      n.isFlagged = false;
      n.flagOwner = null;
      onPushFlag?.call(nr * cols + nc, false);
    }
  }

  void _gameOver() {
    state = GameState.lost;
    _stopTimer();
    _gameOverRevealed.clear();
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        if (grid[r][c].isMine && !grid[r][c].isRevealed) {
          grid[r][c].isRevealed = true;
          _gameOverRevealed.add(r * cols + c);
        }
      }
    }
  }

  void _coopGameOver() {
    if (state != GameState.playing) return;
    state = GameState.lost;
    _stopTimer();
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        if (grid[r][c].isMine && !grid[r][c].isRevealed) {
          grid[r][c].isRevealed = true;
        }
      }
    }
  }

  void _checkWin() {
    for (final row in grid) {
      for (final cell in row) {
        if (!cell.isMine && !cell.isRevealed) return;
      }
    }
    state = GameState.won;
    _stopTimer();
    if (rule != RaceRule.speed) return;
    // 대전 판은 안전 칸이 달라 같은 코드라도 다른 보드 — 판 코드 기록은 솔로만 남긴다.
    if (!_didContinue && _isSolo) {
      _recordWin();
      onSoloWin?.call(difficulty, elapsed, !usedAutoFlagThisGame);
    }
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        if (grid[r][c].isMine) grid[r][c].isFlagged = true;
      }
    }
  }

  void _checkClaimEnd() {
    if (!shared || state != GameState.playing) return;
    if (_resolvedMines >= difficulty.mineCount) {
      state = GameState.won;
      _stopTimer();
    }
  }

  void _flushPendingReveals() {
    if (_pendingSafe.isEmpty && _pendingExploded.isEmpty) return;
    onPushReveal?.call(List.of(_pendingSafe), List.of(_pendingExploded));
    _pendingSafe.clear();
    _pendingExploded.clear();
  }

  /// 서버(공유 보드)의 최신 상태를 로컬 보드에 반영.
  void applySharedState(SharedBoardState s) {
    if (!shared) return;
    for (final idx in s.revealed) {
      _revealIndex(idx, asMine: false);
    }
    for (final idx in s.exploded) {
      _revealIndex(idx, asMine: true);
      if (_inBounds(idx ~/ cols, idx % cols)) {
        grid[idx ~/ cols][idx % cols].explodedBy = s.myExploded.contains(idx)
            ? FlagOwner.me
            : FlagOwner.opponent;
      }
    }
    // 방금 뺀 깃발을 아직 모르는 늦은 상태면, 되살리지 않는다(두 번 빼지 않게).
    final justRemoved = _myRemoved.skip(s.myRemoved.length).toSet();
    if (justRemoved.isEmpty) _myRemoved = List.of(s.myRemoved);
    _oppRemoved = List.of(s.oppRemoved);
    final opp = s.oppFlags.toSet().difference(justRemoved),
        mine = s.myFlags.toSet();
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        if (grid[r][c].isRevealed) continue;
        final idx = r * cols + c;
        if (opp.contains(idx)) {
          grid[r][c].isFlagged = true;
          grid[r][c].flagOwner = FlagOwner.opponent;
        } else if (mine.contains(idx)) {
          grid[r][c].isFlagged = true;
          grid[r][c].flagOwner = FlagOwner.me;
        } else {
          grid[r][c].isFlagged = false;
          grid[r][c].flagOwner = null;
        }
      }
    }
    if (rule == RaceRule.coop) {
      if (explodedMines > 0) {
        _coopGameOver();
      } else {
        _checkWin();
      }
    } else {
      if (state == GameState.won && _resolvedMines < difficulty.mineCount) {
        // 다 찾은 줄 알았는데 그 사이 상대가 깃발을 뺐다 — 다시 이어 간다.
        state = GameState.playing;
        _startTimer();
      }
      _checkClaimEnd();
    }
    notifyListeners();
  }

  void _revealIndex(int idx, {required bool asMine}) {
    final r = idx ~/ cols, c = idx % cols;
    if (!_inBounds(r, c)) return;
    grid[r][c].isRevealed = true;
    if (asMine) grid[r][c].exploded = true;
    grid[r][c].isFlagged = false;
    grid[r][c].flagOwner = null;
  }

  // MARK: - 판 코드 / 최고 기록

  /// 코드 숫자 = 아래 32비트는 시드, 그 위는 첫 칸 + 1(없으면 0 — 예전 코드).
  static String makeCode(Difficulty difficulty, int seed, [int? start]) {
    final n = (seed & 0xFFFFFFFF) + ((start ?? -1) + 1) * 0x100000000;
    return '${difficulty.code}-${n.toRadixString(36).toUpperCase()}';
  }

  /// (난이도, 시드, 첫 칸). 첫 칸이 없는 예전 코드면 null — 첫 칸을 직접 연다.
  static (Difficulty, int, int?)? parse(String code) {
    final cleaned = code
        .toUpperCase()
        .split('')
        .where((ch) => RegExp(r'[A-Z0-9]').hasMatch(ch))
        .join();
    if (cleaned.isEmpty) return null;
    final diff = Difficulty.fromCode(cleaned[0]);
    if (diff == null) return null;
    final seedPart = cleaned.substring(1);
    if (seedPart.isEmpty) return null;
    final n = int.tryParse(seedPart, radix: 36);
    if (n == null) return null;
    final start = n ~/ 0x100000000 - 1;
    return (
      diff,
      n & 0xFFFFFFFF,
      start >= 0 && start < diff.rows * diff.cols ? start : null,
    );
  }

  int? bestTime(String code) {
    final store = LocalStore.maybeShared;
    if (store != null) return store.bestTimeForCode(code);
    final v = _memBestTimes[code];
    return (v != null && v > 0) ? v : null;
  }

  void _recordWin() {
    final code = boardCode;
    if (code == null) return;
    final store = LocalStore.maybeShared;
    if (store != null) {
      store.recordCodeBest(code, elapsed);
      return;
    }
    final prev = _memBestTimes[code] ?? 0;
    if (prev == 0 || elapsed < prev) _memBestTimes[code] = elapsed;
  }

  // MARK: - 이어하기 (앱 종료/백그라운드 후 솔로 판 복원)

  /// 진행 중인 솔로 판을 저장용 스냅샷(JSON 맵)으로. 솔로 + 스피드 + 진행 중일 때만.
  Map<String, Object>? makeResumeSnapshot() {
    if (!_isSolo || rule != RaceRule.speed || shared) return null;
    if (state != GameState.playing || seed == null) return null;
    return {
      'difficulty': difficulty.label,
      'seed': seed!,
      'elapsed': elapsed,
      'didContinue': _didContinue,
      'usedItem': usedAutoFlagThisGame,
      'start': ?_start,
      'flagsUsed': flagsUsed,
      'radarsUsed': radarsUsed,
      'cells': [
        for (final row in grid)
          for (final c in row)
            // Swift SoloSnapshot.CellData와 같은 모양(옛 앱이 남긴 스냅샷도 그대로 읽힌다).
            {
              'm': c.isMine,
              'r': c.isRevealed,
              'f': c.isFlagged,
              'x': c.exploded,
              'a': c.adjacent,
              'g': c.isGolden,
              if (c.wasExploded) 'w': true,
            },
      ],
    };
  }

  /// 저장된 스냅샷으로 솔로 판을 그대로 복원하고 즉시 이어서 진행한다(.playing + 타이머).
  /// 데이터가 깨졌으면(난이도/칸 수 불일치) 새 판으로 시작한다.
  void restore(Map<String, dynamic> s) {
    final diff = Difficulty.fromLabel((s['difficulty'] as String?) ?? '');
    final cells = s['cells'] as List?;
    if (diff == null ||
        cells == null ||
        cells.length != diff.rows * diff.cols ||
        s['seed'] is! num) {
      newGame();
      return;
    }
    _stopTimer();
    _isReconfiguring = true;
    difficulty = diff;
    _isReconfiguring = false;
    _isSolo = true;
    rule = RaceRule.speed;
    shared = false;
    seed = (s['seed'] as num).toInt();
    elapsed = (s['elapsed'] as num?)?.toInt() ?? 0;
    _minesPlaced = true;
    _resetReviveState();
    _didContinue = s['didContinue'] as bool? ?? false;
    usedAutoFlagThisGame = s['usedItem'] as bool? ?? true;
    _start = (s['start'] as num?)?.toInt(); // 예전 저장에는 없다 → 코드 없음
    flagsUsed = (s['flagsUsed'] as num?)?.toInt() ?? 0;
    radarsUsed = (s['radarsUsed'] as num?)?.toInt() ?? 0;
    autoFlagTickets = max(
        0, min(autoFlagSupplier(), soloAutoFlagCap(difficulty) - flagsUsed));
    radarTickets =
        max(0, min(radarSupplier(), difficulty.radarCap - radarsUsed));
    soloWinResult = null;
    try {
      grid = _restoredGrid(diff, cells);
    } catch (_) {
      newGame(); // 깨진 스냅샷 — 새 판
      return;
    }
    for (final row in grid) {
      for (final cell in row) {
        if (cell.isGolden && cell.isFlagged) _goldenAwarded.add(cell.id);
      }
    }
    state = GameState.playing;
    _startTimer();
    notifyListeners();
  }

  static List<List<Cell>> _restoredGrid(Difficulty diff, List cells) {
    final c = diff.cols;
    return [
      for (var r = 0; r < diff.rows; r++)
        [
          for (var col = 0; col < c; col++)
            () {
              final d = cells[r * c + col] as Map;
              return Cell(r * c + col)
                ..isMine = d['m'] == true
                ..isRevealed = d['r'] == true
                ..isFlagged = d['f'] == true
                ..exploded = d['x'] == true
                ..adjacent = (d['a'] as num?)?.toInt() ?? 0
                ..isGolden = d['g'] == true // 구버전 스냅샷엔 없음 → false
                ..wasExploded = d['w'] == true; // 위와 같음
            }(),
        ],
    ];
  }

  // MARK: - 타이머

  void _startTimer() {
    _stopTimer();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (state == GameState.playing && elapsed < difficulty.timerMax) {
        elapsed += 1;
        notifyListeners();
      }
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  bool _inBounds(int r, int c) => r >= 0 && r < rows && c >= 0 && c < cols;
}
