// 그림 지뢰찾기 판 생성기 — `dart run tool/make_pictures.dart` → lib/modes/picture_stages.dart
//
// 처음 꽂아 둘 깃발(1~2개)을 모두 시험해, 찍지 않고 끝까지 풀리면서 고민할 곳의 수가 목표에
// 드는 것만 고른다. 그중 생각 없이 이어서 풀리는 구간이 가장 짧은 것을 쓴다. 없으면 실패로 끝난다
// — 그림에서 한두 칸을 넣거나 빼면 대개 풀린다.
import 'dart:io';

import 'package:mine_app/modes/picture_puzzle.dart';

class Drawing {
  const Drawing(this.name, this.thinking, this.bg, this.art,
      {this.easyStart = false});
  final String name;
  final (int, int) thinking; // 고민할 곳(비교·소거법)의 수(최소, 최대)
  final int bg;
  final List<String> art;

  /// 첫 깃발 주변의 안전한 칸도 열어 둔다 — 첫 수를 숫자 하나로 둘 수 있다(처음 배우는 1번용).
  final bool easyStart;
}

const palette = {
  'r': 0xFFE5484D, 'g': 0xFF46A758, 'b': 0xFF8B5E3C, 'w': 0xFFF7F4EC, //
  'o': 0xFFF76B15, 'y': 0xFFFFC53D, 'k': 0xFF23262B, 'a': 0xFF4CB4F0,
  'n': 0xFF3E63DD, 'p': 0xFFF08DB5, 'c': 0xFFF1DDB5, 's': 0xFFB5B9C2,
  'd': 0xFFD9822B, 'e': 0xFF6BBF59,
};

const drawings = [
  Drawing(
      '사과',
      (4, 9),
      0xFFFFE8D6,
      [
        '.....bgg..',
        '....bggg..',
        '..rrbbrr..',
        '.rrrrrrrr.',
        'rrwr.r.rrr',
        'rwrrrrrrrr',
        'rrrrrrrrrr',
        '.rrrrrrrr.',
        '.rrrrrrrr.',
        '..rr..rr..',
      ],
      easyStart: true),
  Drawing(
      '물고기',
      (10, 16),
      0xFFCDEBFA,
      [
        '..........',
        '....oo....',
        '...oooo..o',
        '.ooyooo.oo',
        'ooyoooyooo',
        'ok.oooyoo.',
        'ooyoooyooo',
        '.ooyoooyoo',
        '...oo....o',
        '..........',
      ]),
  Drawing(
      '아이스크림',
      (10, 20),
      0xFFD6F0FF,
      [
        '...pppp...',
        '..pppwpp..',
        '.pppppwpp.',
        '.ppppppppp',
        'pppppppppp',
        '.wwwwwwww.',
        '.db.bdbdd.',
        '..dbd.dd..',
        '...dbdbd..',
        '...dbdd...',
        '...ddd....',
        '.....d....',
      ]),
  Drawing(
      '공룡',
      (15, 26),
      0xFFFFE8D6,
      [
        '.......gggggg..',
        '......ggwkgggg.',
        '......gggggggg.',
        '......gggggggg.',
        '......gggggg...',
        '......ggggggg..',
        'g.g..ggggg.....',
        'gg..ggggggg....',
        'ggggggg.g.g....',
        'ggggggggg......',
        '.gg.gggg.......',
        '..gggggg.......',
        '...ggg.gg......',
        '..ggg..gg......',
        '...gggg.gg.....',
      ]),
  Drawing(
      '펭귄',
      (14, 30),
      0xFFCDEBFA,
      [
        '....kkkk....',
        '...kkkkkk...',
        '..kkwkkwkk..',
        '..kwwoowwk..',
        '..kk.oo.kk..',
        '.kkwwwwwwkk.',
        'kkwwwww.wwkk',
        'k.kwwwwwwk.k',
        '..kwwwwwwk..',
        '.okkwwwwkko.',
        '...kkkkkk...',
        '..ooo..ooo..',
      ]),
  Drawing(
      '우산',
      (20, 32),
      0xFFCFE9FF,
      [
        '.....rr.....',
        '...rrrrrr...',
        '..rrwrrwrr..',
        '.rrw.rrwwrr.',
        '.rwwrrrrwwr.',
        'rrwwrrrrwwrr',
        'r.rr.rr.rr.r',
        '.....bbb....',
        '.....bb.....',
        '....bbb.b...',
        '.....bbbb...',
        '......bbb...',
      ]),
];

typedef Made = ({List<int> start, int thinking, int longestEasy});

Made? make(Drawing d) {
  PictureStage stage(List<int> start) => PictureStage(
      name: d.name, thinking: 0, start: start, background: d.bg, art: d.art);
  final empty = stage(const []).puzzle;
  final flags = [
    for (var i = 0; i < empty.length; i++)
      if (empty.isPicture[i]) i,
  ];
  Made? best;
  void attempt(List<int> start) {
    final g = PictureSolver(stage(start).puzzle).grade();
    if (g == null) return;
    if (g.thinking < d.thinking.$1 || g.thinking > d.thinking.$2) return;
    if (best != null && g.longestEasy >= best!.longestEasy) return;
    best = (start: start, thinking: g.thinking, longestEasy: g.longestEasy);
  }

  for (final a in flags) {
    final first = [
      a,
      if (d.easyStart)
        for (final n in empty.neighbors[a])
          if (!empty.isPicture[n]) n,
    ];
    attempt(first);
    for (final b in flags) {
      if (d.easyStart ? b != a : b > a) attempt([...first, b]);
    }
  }
  return best;
}

void main() {
  final out = StringBuffer('''
// tool/make_pictures.dart가 만든 파일 — 직접 고치지 말고 그림을 바꾼 뒤 다시 만들 것.
import 'picture_puzzle.dart';

const pictureStages = <PictureStage>[
''');
  for (final d in drawings) {
    if (d.art.any((r) => r.length != d.art.first.length)) {
      throw '${d.name}: 줄 길이가 다름';
    }
    final made = make(d);
    if (made == null) {
      stderr.writeln('${d.name}: 조건에 맞는 판을 못 찾음');
      exit(1);
    }
    stdout.writeln('${d.name} ${d.art.length}x${d.art.first.length} · 시작 '
        '${made.start} · 이어서 풀리는 가장 긴 구간 ${made.longestEasy}칸 · 고민할 곳 ${made.thinking}');
    out.write('''
  PictureStage(
    name: '${d.name}',
    thinking: ${made.thinking},
    start: ${made.start},
    background: 0x${d.bg.toRadixString(16).toUpperCase()},
    art: [
${[for (final r in d.art) "      '$r',\n"].join()}    ],
  ),
''');
  }
  out.write('];\n\nconst picturePalette = <String, int>{\n');
  palette.forEach(
      (k, v) => out.write("  '$k': 0x${v.toRadixString(16).toUpperCase()},\n"));
  out.write('};\n');
  File('lib/modes/picture_stages.dart').writeAsStringSync(out.toString());
}
