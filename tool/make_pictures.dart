// 그림 지뢰찾기 판 생성기 — `dart run tool/make_pictures.dart` → lib/modes/picture_stages.dart
//
// 그림마다 숫자를 하나씩 숨겨 보면서 "정해진 추리 단계로 끝까지 풀리는가"를 확인하고,
// 고민할 곳(비교·소거법)의 수가 목표에 드는 판만 내보낸다. 조건을 못 맞추면 실패로 끝난다.
import 'dart:io';
import 'dart:math';

import 'package:mine_app/modes/picture_puzzle.dart';

class Drawing {
  const Drawing(this.name, this.level, this.hide, this.compare, this.eliminate,
      this.bg, this.art);
  final String name;
  final LogicLevel level;
  final double hide; // 숨길 숫자 비율의 상한
  final (int, int) compare, eliminate; // 고민할 곳의 수(최소, 최대)
  final int bg;
  final List<String> art;
}

const palette = {
  'r': 0xFFE5484D, 'g': 0xFF46A758, 'b': 0xFF8B5E3C, 'w': 0xFFF7F4EC, //
  'o': 0xFFF76B15, 'y': 0xFFFFC53D, 'k': 0xFF23262B, 'a': 0xFF4CB4F0,
  'n': 0xFF3E63DD, 'p': 0xFFB9CCF5, 'c': 0xFFF1DDB5, 's': 0xFFB5B9C2,
  'd': 0xFFD9822B, 'e': 0xFF6BBF59,
};

const drawings = [
  Drawing('사과', LogicLevel.single, 0.15, (0, 0), (0, 0), 0xFFFFE8D6, [
    '.....bgg..',
    '....bggg..',
    '..rrbbrr..',
    '.rrrrrrrr.',
    'rrwrrrrrrr',
    'rwrrrrrrrr',
    'rrrrrrrrrr',
    '.rrrrrrrr.',
    '.rrrrrrrr.',
    '..rr..rr..',
  ]),
  Drawing('물고기', LogicLevel.single, 0.35, (0, 0), (0, 0), 0xFFCDEBFA, [
    '..........',
    '....oo....',
    '...oooo..o',
    '.ooyooo.oo',
    'ooyoooyooo',
    'okyoooyoo.',
    'ooyoooyooo',
    '.ooyooo.oo',
    '...oo....o',
    '..........',
  ]),
  Drawing('오리', LogicLevel.compare, 1, (3, 6), (0, 0), 0xFFD6F0FF, [
    '...yyyy.....',
    '..yyyyyy....',
    '..ykyyyy....',
    'ooyyyyyy....',
    'oooyyyyy...y',
    '...yyyy...yy',
    '..yyyyyyyyyy',
    '.yyyydddyyyy',
    '.yyyyyddyyy.',
    '.yyyyyyyyyy.',
    '..yyyyyyyy..',
    'aa.aaaa.aaa.',
  ]),
  Drawing('버섯', LogicLevel.compare, 1, (4, 8), (0, 0), 0xFFE3F4DC, [
    '....rrrr....',
    '..rrrrrwwr..',
    '.rwwrrrwwrr.',
    '.rwwrrrrrrr.',
    'rrrrrwwrrrrr',
    'rrrrrwwrrwwr',
    'rwrrrrrrrwwr',
    '.ccc.cc.ccc.',
    '....cccc....',
    '....ckck....',
    '....cccc..g.',
    '.g.cccccc.gg',
  ]),
  Drawing('집', LogicLevel.eliminate, 1, (2, 8), (2, 4), 0xFFCFE9FF, [
    '...........ss..',
    '.........sss...',
    '..........s....',
    '.....rr..bb....',
    '....rrrr.bb....',
    '...rrrrrrbb....',
    '..rrrrrrrrrr...',
    '.rrrrrrrrrrrr..',
    '..wwwwwwwwww...',
    '..w..ww..www..g',
    '..w..ww..www.gg',
    '..wwwwwddwww.gg',
    'g.wwwwwddwww..b',
    'gg.wwwwdkwww..b',
    'eeeeeeeeeeeeeee',
  ]),
  Drawing('고래', LogicLevel.eliminate, 1, (3, 10), (3, 6), 0xFFE0F4FF, [
    '....a...a......',
    '...a.a.a.a.....',
    '......a........',
    '......a.....n.n',
    '...nnnnnn...nnn',
    '..nnnnnnnnn..n.',
    '.nnnnnnnnnnn.nn',
    'nnwknnnnnnnnnn.',
    'nnkknnnnnnnnnn.',
    'nnnnnnnnnnnnn..',
    'ppppppnnnnnn...',
    '.ppppppppnn....',
    '...pppppp......',
    'aa...aaa...aaa.',
    '..aaa...aaa...a',
  ]),
];

bool within(int n, (int, int) range) => n >= range.$1 && n <= range.$2;

/// 숫자를 숨길 수 있는 만큼 숨긴 판. 목표에 못 들면 null.
(PicturePuzzle, Map<LogicLevel, int>)? make(Drawing d, int seed) {
  final rng = Random(seed);
  final rows = d.art.length, cols = d.art.first.length;
  final isPicture = [for (final row in d.art) for (final ch in row.split('')) ch != '.'];
  final clue = List.filled(rows * cols, true);
  PicturePuzzle puzzle(List<int> start) => PicturePuzzle(
      rows: rows, cols: cols, isPicture: isPicture, clue: clue, start: start);

  // 시작 칸 = 주변에 그림이 없는 빈 칸 하나(넓게 열린다).
  final zeros = [
    for (var i = 0; i < clue.length; i++)
      if (!isPicture[i] && puzzle(const []).count[i] == 0) i,
  ];
  final start = [zeros[rng.nextInt(zeros.length)]];
  Map<LogicLevel, int>? grade() =>
      PictureSolver(puzzle(start)).grade(max: d.level);
  var best = grade();
  if (best == null) return null;

  var hidden = 0;
  for (final i in List.generate(clue.length, (i) => i)..shuffle(rng)) {
    if (hidden >= clue.length * d.hide) break;
    if (start.contains(i)) continue;
    clue[i] = false;
    final g = grade();
    if (g == null ||
        g[LogicLevel.compare]! > d.compare.$2 ||
        g[LogicLevel.eliminate]! > d.eliminate.$2) {
      clue[i] = true;
    } else {
      best = g;
      hidden++;
    }
  }
  if (!within(best![LogicLevel.compare]!, d.compare) ||
      !within(best[LogicLevel.eliminate]!, d.eliminate)) {
    return null;
  }
  return (puzzle(start), best);
}

void main() {
  final out = StringBuffer('''
// tool/make_pictures.dart가 만든 파일 — 직접 고치지 말고 그림을 바꾼 뒤 다시 만들 것.
import 'picture_puzzle.dart';

const pictureStages = <PictureStage>[
''');
  for (final d in drawings) {
    final cols = d.art.first.length;
    if (d.art.any((r) => r.length != cols)) throw '${d.name}: 줄 길이가 다름';
    (PicturePuzzle, Map<LogicLevel, int>)? made;
    var seed = 0;
    while (made == null && seed < 300) {
      made = make(d, ++seed);
    }
    if (made == null) {
      stderr.writeln('${d.name}: 조건에 맞는 판을 못 찾음');
      exit(1);
    }
    final (p, g) = made;
    final shown = p.clue.where((c) => c).length;
    stdout.writeln('${d.name} ${p.rows}x$cols seed $seed · 숫자 '
        '${(shown * 100 / p.length).round()}% · 처음 열린 칸 '
        '${p.initial().where((s) => s).length} · 비교 ${g[LogicLevel.compare]} · '
        '소거법 ${g[LogicLevel.eliminate]}');
    String rowsOf(String Function(int r) f) =>
        [for (var r = 0; r < p.rows; r++) "      '${f(r)}',\n"].join();
    out.write('''
  PictureStage(
    name: '${d.name}',
    level: ${d.level},
    start: ${p.start.single},
    background: 0x${d.bg.toRadixString(16).toUpperCase()},
    art: [
${rowsOf((r) => d.art[r])}    ],
    clues: [
${rowsOf((r) => [for (var c = 0; c < cols; c++) p.clue[r * cols + c] ? '#' : '.'].join())}    ],
  ),
''');
  }
  out.write('];\n\nconst picturePalette = <String, int>{\n');
  palette.forEach((k, v) =>
      out.write("  '$k': 0x${v.toRadixString(16).toUpperCase()},\n"));
  out.write('};\n');
  File('lib/modes/picture_stages.dart').writeAsStringSync(out.toString());
}
