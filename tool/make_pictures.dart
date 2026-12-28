// 그림 지뢰찾기 판 생성기 — `dart run tool/make_pictures.dart` → lib/modes/picture_stages.dart
//
// 그림 안에 안전한 칸을 섞고 시작 칸을 바꿔 가며, 찍지 않고 끝까지 풀리면서 고민할 곳의 수가
// 목표에 드는 판을 찾는다. 그중 생각 없이 이어서 풀리는 구간이 가장 짧은 것을 쓴다. 없으면
// 실패로 끝난다 — 안전한 칸 비율이나 목표를 조금 바꾸면 대개 나온다.
import 'dart:io';
import 'dart:math';

import 'package:mine_app/modes/picture_puzzle.dart';

class Drawing {
  const Drawing(
      this.name, this.thinking, this.hardest, this.safeRate, this.bg, this.art);
  final String name;
  final (int, int) thinking; // 고민할 곳(비교·소거법)의 수(최소, 최대)
  final LogicLevel hardest; // 이보다 어려운 추리가 필요한 판은 버린다
  final double safeRate; // 그림 칸 중 안전한 칸으로 바꿀 비율
  final int bg;
  final List<String> art;
}

const palette = {
  'r': 0xFFE5484D, 'g': 0xFF46A758, 'b': 0xFF8B5E3C, 'w': 0xFFF7F4EC, //
  'o': 0xFFF76B15, 'y': 0xFFFFC53D, 'k': 0xFF23262B, 'a': 0xFF4CB4F0,
  'n': 0xFF3E63DD, 'p': 0xFFF08DB5, 'c': 0xFFF1DDB5, 's': 0xFFB5B9C2,
  'd': 0xFFD9822B, 'e': 0xFF6BBF59,
  // 대문자·숫자 = 30x30 그림의 색
  'A': 0xFF6D4534, 'B': 0xFFFFB02E, 'C': 0xFF212121, 'D': 0xFFFF822D, //
  'E': 0xFF00A6ED, 'F': 0xFF533566, 'G': 0xFFF8312F, 'H': 0xFFFF6723, //
  'I': 0xFFF70A8D, 'J': 0xFFFFDEA7, 'K': 0xFFEFD5FF, 'L': 0xFFAEDDFF, //
  'M': 0xFF5092FF, 'N': 0xFFA56953, 'O': 0xFF44911B, 'P': 0xFF321B41, //
  'Q': 0xFFFF6DC6, 'R': 0xFFF3C07B, 'S': 0xFFC790F1, 'T': 0xFF26EAFC, //
  'U': 0xFF8D65C5, 'V': 0xFFD3883E, 'W': 0xFFE6E6E6, 'X': 0xFF00D26A,
};

const drawings = [
  Drawing(
      '하트',
      (0, 0),
      LogicLevel.single,
      0.12,
      0xFFFFE3EC,
      [
        '.rr..rr.',
        'rwrrrrrr',
        'rwrrrrrr',
        'rrrrrrrr',
        '.rrrrrr.',
        '..rrrr..',
        '...rr...',
        '........',
      ]),
  Drawing(
      '사과',
      (0, 0),
      LogicLevel.single,
      0.18,
      0xFFFFE8D6,
      [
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
  Drawing(
      '버섯',
      (0, 0),
      LogicLevel.single,
      0.22,
      0xFFDDF1D6,
      [
        '...rrrr...',
        '.rrrwwrrr.',
        '.rwrwwrrr.',
        'rwwwrrrwrr',
        'rrwrrrwwwr',
        'rrrrrrrwrr',
        '..cccccc..',
        '..ckcckc..',
        '..cccccc..',
        '...cccc...',
      ]),
  Drawing(
      '오리',
      (1, 2),
      LogicLevel.compare,
      0.2,
      0xFFCDEBFA,
      [
        '...yyyy...',
        '..yyyyyy..',
        '..ykyyyy..',
        'ooyyyyyy..',
        '.ooyyyy...',
        '...yyyy..y',
        '..yyyyyyyy',
        '.yyyddyyyy',
        '.yyyyddyy.',
        '..yyyyyy..',
      ]),
  Drawing(
      '물고기',
      (2, 3),
      LogicLevel.compare,
      0.2,
      0xFFCDEBFA,
      [
        '....oooo....',
        '...oooooo..o',
        '..oowoowoooo',
        '.ooowoowooo.',
        'okooowoowoo.',
        'oooowoowooo.',
        '.oowoowooooo',
        '..oooooo...o',
        '....ooo.....',
      ]),
  Drawing(
      '아이스크림',
      (3, 4),
      LogicLevel.compare,
      0.22,
      0xFFD6F0FF,
      [
        '...pppp...',
        '..pppwpp..',
        '.pppppwpp.',
        '.pppppppp.',
        'pppppppppp',
        '.wwwwwwww.',
        '.dbdbdbdb.',
        '..dbdbdb..',
        '..bdbdbd..',
        '...dbdb...',
        '...bdbd...',
        '....db....',
      ]),
  Drawing(
      '튤립',
      (4, 5),
      LogicLevel.compare,
      0.24,
      0xFFFFF1CC,
      [
        '...r..r..r..',
        '...rr.rr.rr.',
        '...rrrrrrrr.',
        '...rrprrprr.',
        '...rrprrprr.',
        '....rrrrrr..',
        '......gg....',
        '.g....gg...g',
        '.gg...gg..gg',
        '.ggg..gg.ggg',
        '..gggggggggg',
        '....gggggg..',
      ]),
  Drawing(
      '고양이',
      (5, 6),
      LogicLevel.compare,
      0.24,
      0xFFBFE3F7,
      [
        '............',
        '..o......o..',
        '..oo....oo..',
        '..oooooooo..',
        '..owwoowwoo.',
        '.ookwoowkoo.',
        '.ooooppoooo.',
        '..owwwwwwo..',
        '..owwkkwwo..',
        '...owwwwo...',
        '.....oo.....',
        '............',
      ]),
  Drawing(
      '펭귄',
      (6, 8),
      LogicLevel.eliminate,
      0.28,
      0xFFCDEBFA,
      [
        '....kkkk....',
        '...kkkkkk...',
        '..kkwkkwkk..',
        '..kwwoowwk..',
        '..kkwoowkk..',
        '.kkwwwwwwkk.',
        'kkwwwwwwwwkk',
        'k.kwwwwwwk.k',
        '..kwwwwwwk..',
        '..kkwwwwkk..',
        '...kkkkkk...',
        '..ooo..ooo..',
      ]),
  Drawing(
      '우산',
      (8, 9),
      LogicLevel.eliminate,
      0.28,
      0xFFCFE9FF,
      [
        '......rr......',
        '....rrrrrr....',
        '...rrwrrwrr...',
        '..rrwwrrwwrr..',
        '..rwwrrrrwwr..',
        '.rrwwrrrrwwrr.',
        '.rrrrrrrrrrrr.',
        '.r..rr..rr..r.',
        '......bb......',
        '......bb......',
        '......bb......',
        '......bb.bb...',
        '......bbbb....',
        '.......bb.....',
      ]),
  Drawing(
      '게',
      (9, 11),
      LogicLevel.eliminate,
      0.28,
      0xFFFFE3BF,
      [
        '.rr........rr.',
        'rr..........rr',
        'rr.r......r.rr',
        '.rrr.k..k.rrr.',
        '..rr.r..r.rr..',
        '...rrrrrrrr...',
        '..rrrrrrrrrr..',
        '.rrrwrrrrwrrr.',
        '.rrrrrrrrrrrr.',
        '..rrrrkkrrrr..',
        '.r.rrrrrrrr.r.',
        'r..r.rrrr.r..r',
        '..r..r..r..r..',
        '.....r..r.....',
      ]),
  Drawing(
      '로켓',
      (11, 12),
      LogicLevel.eliminate,
      0.3,
      0xFF2B3A67,
      [
        '.......w.......',
        '......www......',
        '.....wwwww.....',
        '.....wrrrw.....',
        '....wwaaaww....',
        '....wwaaaww....',
        '....wwwwwww....',
        '....wwrrrww....',
        '...rwwwwwwwr...',
        '..rrwwwwwwwrr..',
        '.rrrwwwwwwwrrr.',
        '.rr..sssss..rr.',
        '.....oyyyo.....',
        '......oyo......',
        '.......o.......',
      ]),
  Drawing(
      '공룡',
      (12, 14),
      LogicLevel.eliminate,
      0.3,
      0xFFFFE8D6,
      [
        '.......gggggg..',
        '......ggwkgggg.',
        '......gggggggg.',
        '......gggggggg.',
        '......ggggg....',
        '......ggggggg..',
        'g....ggggg.....',
        'gg..ggggggg....',
        'ggggggggg.g....',
        'ggggggggg......',
        '.ggggggg.......',
        '..gggggg.......',
        '...ggg.gg......',
        '...gg...g......',
        '...ggg..gg.....',
      ]),
  Drawing(
      '강아지',
      (14, 17),
      LogicLevel.eliminate,
      0.32,
      0xFFCFEBC4,
      [
        '.bb.......bb...',
        'bbbbdddddbbbb..',
        'bbbdddddddbbb..',
        'bbdddddddddbb..',
        'bbddkdddkddbb..',
        'bb.ddddddd.bb..',
        '.b.dwwkwwd.b...',
        '...dwwwwwd.....',
        '....dwrwd....d.',
        '....ddddd...dd.',
        '...rrryrrr.dd..',
        '...ddddddddd...',
        '...dddddddd....',
        '...dd.dd.dd....',
        '...ww.ww.ww....',
      ]),
  Drawing(
      '부엉이',
      (17, 20),
      LogicLevel.eliminate,
      0.32,
      0xFF3B3F6B,
      [
        '..bb........bb..',
        '..bbb......bbb..',
        '..bbbbbbbbbbbb..',
        '.bbbbbbbbbbbbbb.',
        '.bbwwwbbbbwwwbb.',
        '.bwwwwwbbwwwwwb.',
        '.bwwkkwyywkkwwb.',
        '.bwwkkwyywkkwwb.',
        '.bbwwwbyybwwwbb.',
        'bbbbbbccccbbbbbb',
        'bbbbccccccccbbbb',
        'bdbbcdccdccdbbdb',
        'bddbccdccdccbddb',
        '.ddbccccccccbdd.',
        '..dbbccccccbbd..',
        '....yy....yy....',
      ]),
  Drawing(
      '성',
      (20, 28),
      LogicLevel.eliminate,
      0.3,
      0xFFBFE3F7,
      [
        '...r............r...',
        '...rr...........rr..',
        '...rrr..........rrr.',
        '...k............k...',
        's.sss.s......s.sss.s',
        'sssssss......sssssss',
        'sssssss.s..s.sssssss',
        'ssskkssssssssssskkss',
        'ssskkssssssssssskkss',
        'ssssssssssssssssssss',
        'ssssssssssssssssssss',
        '.sssssskksskkssssss.',
        '.sssssskksskkssssss.',
        '.ssssssssssssssssss.',
        '.sskssssbbbbssssksss',
        '.sskssssbbbbssssksss',
        '.ssssssbbbbbbssssss.',
        '.ssssssbbbbbbssssss.',
        'gsssgssbbybbbssgsssg',
        'gggggggbbbbbbggggggg',
      ]),
  // 아래 30x30 그림은 Microsoft Fluent Emoji(MIT, assets/licenses/fluent_emoji.txt)를 칸으로 옮긴 것.
  Drawing(
      '여우',
      (28, 34),
      LogicLevel.eliminate,
      0.3,
      0xFFCFEBC4,
      [
        '........CC..........CC........',
        '.......CCCC........CCCC.......',
        '......CCCCCC......CCCCCC......',
        '......CCCCCC......CCCCCC......',
        '.....DDHHHHDD....DDHHHHDD.....',
        '.....DDHHHHHD....DHHHHHDD.....',
        '.....DHHHHHHDDDDDDHHHHHHD.....',
        '....DDHHHHDDDDDDDDDDHHHHDD....',
        '....DDHHHDDDDDDDDDDDDHHHDD....',
        '....DDHDDDDDDDDDDDDDDDHHDD....',
        '....DDHDDDDDDDDDDDDDDDDHDD....',
        '....DDDDDDDDDDDDDDDDDDDDDD....',
        '....DDDDDDDDDDDDDDDDDDDDDD....',
        '....DDDDDDDDDDDDDDDDDDDDDD....',
        '....DDDDDDDDDDDDDDDDDDDDDD....',
        '....DDDDDDDDDDDDDDDDDDDDDD....',
        '....DDDDDDCCDDDDDDCDDDDDDD....',
        '....DDDDDDCCDDDDDDCCDDDDDD....',
        '.DDDDDDDDDCCDDDDDDCCDDDDDDDDD.',
        '.DDDDDDDDDDDDDDDDDDDDDDDDDDDD.',
        '.JJJJJJJJDDDDCCCCDDDDJJJJJJJJ.',
        '.JJJJJJJJJJJDCCCCDJJJJJJJJJJJ.',
        '..JJJJJJJJJJJJCCJJJJJJJJJJJJ..',
        '...JJJJJJJJJJJCCJJJJJJJJJJJ...',
        '...JJJJJJJJJJJCCJJJJJJJJJJJ...',
        '....JJJJJJJJJCCCCJJJJJJJJJ....',
        '.....JJJJJJJCCJJCCJJJJJJJ.....',
        '.......JJJJJJJJJJJJJJJJ.......',
        '........JJJJJJJJJJJJJJ........',
        '...........JJJJJJJJ...........',
      ]),
  Drawing(
      '고래',
      (32, 38),
      LogicLevel.eliminate,
      0.3,
      0xFFFFF1CC,
      [
        '.......TT..TT....TT....E......',
        '......TTTTTTTTT.TTT...EEE.....',
        '.....TTTTTTTTTT..T...EEEE.....',
        '.....TTTTTTTTTT......EEEE.....',
        '.....TTT.TT.TTT......EEE......',
        '......T..TT..T....EEEEEE......',
        '..TT......T......EEEEEEEEE....',
        '..T.......T......EEEE.EEEE....',
        '.......................EEEE...',
        '....EEEEEEEEEEEEE......EEEEE..',
        '...EEEEEEEEEEEEEEE......EEEE..',
        '..EEEEEEEEEEEEEEEEE.....EEEEE.',
        '.EEEEEEEEEEEEECCEEEE....EEEEE.',
        '.EEEEEEEEEEEEECCEEEE.....EEEE.',
        '.EEEEEEEEEEEEEEEEEEE.....EEEE.',
        '.LLLLLLLLLLLEEEEEEEE.....EEEE.',
        '.LLLLLLLLLLLLLEEEEEEE...EEEEE.',
        '.LLLLLLLLLLLLLLEEEEEEE..EEEEE.',
        '.LLLLLLLLLLLLLLLEEEEEEEEEEEEE.',
        '..LLLLLLLLLLLLLLEEEEEEEEEEEEE.',
        '..LLLLLLLLLLLLLLEEEEEEEEEEEEE.',
        '..LLLLLLLLLLLLLLEEEEEEEEEEEEE.',
        '...LLLLLLLLLLLLLEEEEEEEEEEEE..',
        '...LLLLLLLLLLLLLEEEEEEEEEEEE..',
        '....LLLLLLLLLLLLLEEEEEEEEEE...',
        '.....LLLLLLLLLLLLEEEEEEEEEE...',
        '....EELLLLLLLLLLLLEEEEEEEE....',
        '...EEEELLLLLLLLLLLLEEEEEEEEE..',
        '..EEEEEE.LLLLLLLLLLLLLEEEEEE..',
        '...........LLLLLLLL...........',
      ]),
  Drawing(
      '앵무새',
      (36, 42),
      LogicLevel.eliminate,
      0.3,
      0xFFD6F0FF,
      [
        '........IIII..................',
        '......IIIIIIII................',
        '.....IIIIWWIIII...............',
        '.....IIIWWWWIII...............',
        '...BBBIIWCCWIII...............',
        '..BBBBBIWCCWIIII..............',
        '..BBBBDIWWWWIIII..............',
        '...BDDDIIIIIIIII..............',
        '.....IIIIIIIIIII..............',
        '....IIIIIIIIIIII..............',
        '....IIIIIIIBBBBII.............',
        '...IIIIIIIBBBBBBI.............',
        '...IIIIIIBBBBBBBB.............',
        '...IIIIIIBBBBBBBB.............',
        '..IIIIIIIBBBBBBBBB............',
        '..IIIIIIIEBBBBBBBB............',
        '..IIIIIIIEBBBBBBBB............',
        '..IIIIIIIEBBBBBBBB............',
        '..IIIIIIIEEBBBBBBB............',
        '...IIIIIIIEEBBBBBBB...........',
        '...IIIIIIIEEEBBBBBB.......I...',
        '....IIIIIIIEEEBBBBBIIIIIIIII..',
        '....IIIIIIIIEEEEBBBIIIIIIIII..',
        '.....IIIIIIIEEEEEEEIIIIIIIII..',
        '......IIIIIIIIEEEEEEIIIIIIII..',
        '........IIIIIIIEEEEEIIIIIII...',
        '..........IIIIIIIEEEIIIIII....',
        '..........DD..BB..............',
        '.......DDDDBBBBBBB............',
        '.......DDDDBBBBBBB............',
      ]),
  Drawing(
      '수탉',
      (40, 46),
      LogicLevel.eliminate,
      0.3,
      0xFFFFE8D6,
      [
        '......GG......................',
        '...GGGGGG.....................',
        '...GBBBGGGGG..................',
        '...BBBBBGGGG.........OOOO.....',
        '...BGGBBBGGG.......OOOOOOOO...',
        '...GCGGBBBG.......OOOOOOOOOO..',
        '..DGCGGBBB.......OOOOOOOOOOOO.',
        '.DDGGGGBBBB......OOOOOOOOO.OO.',
        '..GGGGBBBBB......OOOOOOOOOO...',
        '.GGBBBBBBBBB.....OOOOOOOOOOO..',
        '.GGBBBBBBBBB.....OOOOOOOOO.OO.',
        '.GGAAAAAAAAAA....OOOOOOOOOO...',
        '.GGAAAAAAAAAAA..AOOOOOOOOOOO..',
        '...AAAAAAAAAAAAAAOOOOOOOOO.OO.',
        '...AAAAAAAAAAAAAAAOOOOOOOOO...',
        '...AANNNNNNNNNNNNNNNNNNNOOOO..',
        '...AANNNNNNNNNNNNNNNNNNNAA....',
        '...AAANNNNNNNNNNNNNNNNNAAA....',
        '....AANNNNNNNNNNNNNNNNNAA.....',
        '....AAANNNNNNNNNNNNNNNAAA.....',
        '.....AANNNNNNNNNNNNNNNAA......',
        '.....AAAANNNNNNNNNNNAAA.......',
        '......AAAANNNNNNNNNAAAA.......',
        '........AAAAANNNAAAAA.........',
        '.........AAAAAAAAAAA..........',
        '...........HAAAAA.............',
        '...........HH..DD.............',
        '...........H...DD.............',
        '.........HHHHDDDDD............',
        '........HHHHDDDDDDD...........',
      ]),
  Drawing(
      '무당벌레',
      (44, 50),
      LogicLevel.eliminate,
      0.3,
      0xFFDDF1D6,
      [
        '.................C............',
        '............C....C............',
        '............CC..C.............',
        '.............CCCC.............',
        '...........CCCCCCCC...........',
        '....CC....CCCCCCCCCC....CC....',
        '....CC...CCCCCCCCCCCC...CC....',
        '....CC..CCCCCCCCCCCCCC..CC....',
        '....CC..CCCCCCCCCCCCCC..CC....',
        '.....CCGGGGGGGCCGGGGGGGCC.....',
        '......GGGGGGGGCCGGGGGGGG......',
        '.....CGGGGGGCCCCCCGGGGGGC.....',
        '....CCCGGGGCCCCCCCCGGGGCCC....',
        '.CCCCCCCGGGCCCCCCCCGGGCCCCCCC.',
        'CCCCCCCCGGGCCCCCCCCGGGCCCCCCCC',
        'CC.CCCCCGGGCCCCCCCCGGGCCCCC.CC',
        '...CCCCGGGGCCCCCCCCGGGGCCCC...',
        '...GGGGGGGGGCCCCCCGGGGGGGGG...',
        '...GGGGGGGGGGGCCGGGGGGGGGGG...',
        '...GGGGGCCGGGGCCGGGGCCGGGGG...',
        '...GGGGCCCCGGGCCGGGCCCCGGGG...',
        '....GGCCCCCCGGCCGGCCCCCCGG....',
        '....GGCCCCCCGGCCGGCCCCCCGG....',
        '....GGCCCCCGGGCCGGGCCCCCGG....',
        '...CCGGCCCGGGGCCGGGGCCCGGCC...',
        '..CC..GGGGGGGGCCGGGGGGGG..CC..',
        '..CC...GGGGGGCCCCGGGGGG...CC..',
        '..CC....GGGGGGCCGGGGGG....CC..',
        '..CC.....GGGGGCCGGGGG.....CC..',
        '..CC........GGCCGG........CC..',
      ]),
  Drawing(
      '나비',
      (48, 56),
      LogicLevel.eliminate,
      0.3,
      0xFFCDEBFA,
      [
        '.FFF.......C......C.......FFF.',
        'FFFFF.......C....C.......FFFFF',
        'FFFFFFF.....CC..CC.....FFFFFFF',
        'FFFHFFFF.....C..C.....FFFFHFFF',
        'FFHHHFFFF....C..C....FFFFHHHFF',
        'FFHHHHFFFF....PP....FFFFHHHHFF',
        'FFHHHHHHFFF..PPPP..FFFFHHHHHFF',
        'FFFHHHHHHFFFFPPPPFFFFHHHHHHHFF',
        'FFFHHHHHHHFFFPPPPFFFHHHHHHHFFF',
        'FFFFFHHHHHHFFFPPFFFHHHHHHFFFFF',
        'FFDDDFFHHHHHHPPPPFHHHHHFFDDDFF',
        'FFDDDDDFFHHHHPPPPHHHHHFFDDDDFF',
        'FFDDDDDDFFHHHPPPPHHHFFDDDDDDFF',
        'FFDDDDDDDFFFHPPPPHFFFDDDDDDDFF',
        'FFFDDDDDFFDDFPPPPFFDFFDDDDDFFF',
        '.FFFDDDFFDDDDPPPPDDDDFFDDDFFF.',
        '..FFFFFFFFFFFPPPPFFFFFFFFFFF..',
        '....FFFFFFFFFPPPPFFFFFFFFF....',
        '..FFFFFFFFFFFPPPPFFFFFFFFFFF..',
        '.FFFHHFFHHHHHPPPPHHHHHFFHHFFF.',
        '.FFHHHHFHHHHHPPPPHHHHHFHHHHFF.',
        'FFHHHHHHFHHHHPPPPFHHHFHHHHHHFF',
        'FFHHHHHHHFHHFPPPPFHHFHHHHHHHFF',
        'FFHHFFHHHHFFF....FFFHHHHFFHHFF',
        'FFHFFFFHHHHFF....FFHHHHFFFFHFF',
        'FFHFFFFHHHHFF....FFHHHHFFFFHFF',
        '.FFHFFHHHHFF......FFHHHHFFHFF.',
        '.FFFHHHHHFFF......FFFHHHHHFFF.',
        '..FFFFFFFFF........FFFFFFFFF..',
        '....FFFFF............FFFFF....',
      ]),
  Drawing(
      '유니콘',
      (54, 62),
      LogicLevel.eliminate,
      0.3,
      0xFFFFF1CC,
      [
        '..B...........................',
        '..BB..........................',
        '...XX......KK.................',
        '....XXM....KKKMMMM............',
        '.....XMM..MMKKKMMMMM..........',
        '......MMUMMMKKKKMMMMM.........',
        '......MUUMMMKKKKSSMMMM........',
        '.......UMMMKKKKSSSMMMMU.......',
        '.....MMMMMKKKKKKSSSMMMMSS.....',
        '.....MMMMKKKKKKKKSSMMMMUSS....',
        '.......MKKKKKKKKKKSMMMMUSS....',
        '.......KKCCKKKKKKKSMMMMUSSU...',
        '......KKKCCKKKKKKKSMMMMUSSSQQ.',
        '.....KKKKKCKKKKKKKSMMMMUSSSQQ.',
        '....KKKKKKKKKKKKKKSMMMMUSSSQQQ',
        '....KKKKKKKKKKKKKKSMMMMUSSSQQQ',
        '...KKKKKKKKKKKKKKSMMMMUSSSUQQQ',
        '..KKKKKKKKKKKKKKSSMMMMUSSSUQQQ',
        '.KKKKKKKKKKKKKKKSMMMMUUSSSQQQQ',
        'KKCKKKKKKKKKKKKSKMMMMUSSSUQQQQ',
        'KKKKKKCKKKKKKKKKMMMMMUSSSUQQQQ',
        '.KKKKKCKKK...KKKMMMMUUSSSUQQQQ',
        '..KKK.......KKKMMMMMUUSSUUQQQQ',
        '...........KKKKMMMMMUUSSUUQQQQ',
        '...........KKKKMMMMMUSSSUUQQQQ',
        '..........KKKKKMMMMMUSSSUUQQQQ',
        '..........KKKKKMMMMMUUSSUUQQQQ',
        '..........KKKKKMMMMMUUSSUUQQQQ',
        '.........KKKKKKMMMMMUUSSUUQQQQ',
        '.........KKKKKKMMMMMUUSSSUQQQ.',
      ]),
  Drawing(
      '사자',
      (60, 75),
      LogicLevel.eliminate,
      0.3,
      0xFFBFE3F7,
      [
        '....AAAAAAAAA....AAAAAAAAA....',
        '....AAAAAAAAAA..AAAAAAAAAA....',
        '....AAAABBAAAAAAAAAABBAAAA....',
        '..AAAABBVVBBAAAAAABBVVBBAAAA..',
        '.AAAAABVVVBBBAAAABBBVVVBAAAAA.',
        'AAAAAABVVBBBBBBBBBBBBVVBAAAAAA',
        'AAAAAABVBBBBBBBBBBBBBBVBAAAAAA',
        'AAAAAAABBBBBBBBBBBBBBBBAAAAAAA',
        'AAAAAABBBBBBBBBBBBBBBBBBAAAAAA',
        'AAAAAABBBBBBBBBBBBBBBBBBAAAAAA',
        'AAAAABBBBBBBBBBBBBBBBBBBBAAAAA',
        '..AABBBBBBBBBBBBBBBBBBBBBBAA..',
        '.AAABBBBBBCCBBBBBBCCBBBBBBAAA.',
        'AAABBBBBBBCCBBJJBBCCBBBBBBBAAA',
        'AAABBBBBBBCCBJJJJBCCBBBBBBBAAA',
        'AAABBBBBBBBBJJJJJJBBBBBBBBBAAA',
        'AAABBBBBBBJJCCCCCCJJBBBBBBBAAA',
        'AAAABBBBBJJJJCCCCJJJJBBBBBAAAA',
        'AAAABBBBBJJJJJCCJJJJJBBBBBAAAA',
        'AAAAABBBBJJJJJJJJJJJJBBBBAAAAA',
        'AAAAAABBBJJJJJJJJJJJJBBBAAAAAA',
        'AAAAAAAAARRRRRRRRRRRRAAAAAAAAA',
        'AAAAAAAAARRRRRRRRRRRRAAAAAAAAA',
        '.AAAAAAAARRRRRRRRRRRRAAAAAAAA.',
        '.AAAAAAAAARRRRRRRRRRAAAAAAAAA.',
        '..AAAAAAAAARRRRRRRRAAAAAAAAA..',
        '...AAAAAAAAAARRRRAAAAAAAAAA...',
        '......AAAAAAAAAAAAAAAAAA......',
        '..........AAAAAAAAAA..........',
        '.............AAAA.............',
      ]),
];

/// 판마다 만들어 볼 횟수와, 조건에 맞는 판을 몇 개 찾으면 멈출지.
const _tries = 20000, _enough = 40;

/// 소거법이 없는 쉬운 판은 처음에 이만큼은 열려 있어야 한다 — 첫 수가 막막하지 않게.
const _easyOpen = 10;

/// 큰 판을 다듬는 최대 횟수.
const _climbs = 60000;

/// 큰 판은 무작위로는 거의 다 쉽게 나온다 — 안전한 칸을 몇 개씩 뒤집어 보며 고민할 곳이 줄지
/// 않는 쪽으로만 옮겨 가서 목표까지 어렵게 만든다. 배경이 처음부터 다 열리지 않게 그림 안에서 시작한다.
PictureStage? climb(Drawing d) {
  final random = Random(d.name.codeUnits.fold<int>(7, (a, b) => a * 31 + b));
  final cells = d.art.join();
  final picture = [
    for (var i = 0; i < cells.length; i++)
      if (cells[i] != '.') i,
  ];
  int pick() => picture[random.nextInt(picture.length)];
  PictureStage stage(Set<int> safe, int start, int thinking) => PictureStage(
      name: d.name,
      thinking: thinking,
      start: start,
      safe: safe.toList()..sort(),
      background: d.bg,
      art: d.art);
  PictureStage? best;
  for (var n = 0; n < _climbs; n++) {
    final Set<int> safe;
    var start = best?.start ?? pick();
    if (best == null) {
      safe = {
        for (final i in picture)
          if (random.nextDouble() < d.safeRate) i,
      };
    } else {
      safe = {...best.safe};
      for (var k = random.nextInt(4); k >= 0; k--) {
        final i = pick();
        if (!safe.remove(i)) safe.add(i);
      }
      if (random.nextInt(20) == 0) start = pick();
    }
    final g = PictureSolver(stage(safe, start, 0).puzzle)
        .grade(maxThinking: d.thinking.$2);
    if (g == null || g.thinking < (best?.thinking ?? 0)) continue;
    best = stage(safe, start, g.thinking);
    if (g.thinking >= d.thinking.$1) return best;
  }
  stderr.writeln('${d.name}: 고민할 곳 ${best?.thinking}에서 멈춤');
  return null;
}

PictureStage? make(Drawing d) {
  final random = Random(d.name.codeUnits.fold<int>(7, (a, b) => a * 31 + b));
  final cells = d.art.join();
  PictureStage? best;
  var found = 0, longest = 0;
  for (var n = 0; n < _tries && found < _enough; n++) {
    final safe = [
      for (var i = 0; i < cells.length; i++)
        if (cells[i] != '.' && random.nextDouble() < d.safeRate) i,
    ];
    PictureStage stage(int thinking, int start) => PictureStage(
        name: d.name,
        thinking: thinking,
        start: start,
        safe: safe,
        background: d.bg,
        art: d.art);
    final start = random.nextInt(cells.length);
    final p = stage(0, start).puzzle;
    if (d.hardest != LogicLevel.eliminate &&
        p.initial().where((o) => o).length < _easyOpen) {
      continue;
    }
    final g = PictureSolver(p).grade(maxThinking: d.thinking.$2);
    if (g == null || g.thinking < d.thinking.$1) continue;
    if (g.hardest.index > d.hardest.index) continue;
    found++;
    if (best != null && g.longestEasy >= longest) continue;
    best = stage(g.thinking, start);
    longest = g.longestEasy;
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
    final made = d.art.length < 30 ? make(d) : climb(d);
    if (made == null) {
      stderr.writeln('${d.name}: 조건에 맞는 판을 못 찾음');
      exit(1);
    }
    final p = made.puzzle;
    stdout.writeln('${d.name} ${p.rows}x${p.cols} · 지뢰 ${p.totalMines} · '
        '처음 열린 칸 ${p.initial().where((o) => o).length} · '
        '고민할 곳 ${made.thinking}');
    out.write('''
  PictureStage(
    name: '${d.name}',
    thinking: ${made.thinking},
    start: ${made.start},
    safe: ${made.safe},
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
