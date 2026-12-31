import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/modes/picture_puzzle.dart';
import 'package:mine_app/modes/picture_stages.dart';

void main() {
  test('모든 판은 보이는 숫자만으로 찍지 않고 끝까지 풀리고, 푼 칸은 그림과 같다', () {
    for (final s in pictureStages) {
      final p = s.puzzle, g = PictureGame(p);
      final solver = PictureSolver(p, depth: 6);
      while (!g.won) {
        final d = solver.next([
          for (var i = 0; i < p.length; i++) !g.isClosed(i),
        ]);
        expect(d, isNotNull, reason: '${s.name}: 막힘');
        d!.cells.forEach((i, mine) {
          expect(mine, s.art.join()[i] == '#', reason: '${s.name} $i');
          if (g.isClosed(i)) g.press(i, flag: mine);
        });
      }
      expect(g.lives, PictureGame.maxLives, reason: s.name);
    }
  });

  test('깃발 칸이 곧 그림이다 — 검은 칸과 지뢰가 한 칸도 다르지 않다', () {
    for (final s in pictureStages) {
      final cells = s.art.join();
      expect(cells, matches(RegExp(r'^[#.]+$')), reason: s.name);
      expect([for (final m in s.puzzle.isMine) m ? '#' : '.'].join(), cells,
          reason: s.name);
    }
  });

  test('판 데이터: 뒤로 갈수록 크고, 넓은 배경에서 시작하고, 여는 칸은 땅이다', () {
    // 17번부터는 가정해 봐야 하는 어려운 판으로, 다시 작은 판부터 커진다.
    for (final part in [pictureStages.take(16), pictureStages.skip(16)]) {
      final sizes = [for (final s in part) s.puzzle.length];
      expect(sizes, [...sizes]..sort());
    }
    for (final s in pictureStages) {
      final p = s.puzzle;
      expect(s.open.where((i) => p.isMine[i]), isEmpty, reason: s.name);
      expect(p.mineCount[s.open.first], 0, reason: s.name);
      expect(s.numbered.every((i) => p.isMine[i]), isTrue, reason: s.name);
    }
  });

  test('첫 판은 모든 지뢰에 숫자가 나오고, 6~16번은 꼭 필요한 지뢰에만 나온다', () {
    expect(pictureStages.first.numbered.length,
        pictureStages.first.puzzle.totalMines);
    for (final s in pictureStages.take(16).skip(5)) {
      for (final i in s.numbered) {
        final p = s.puzzle..numbered.remove(i);
        expect(PictureSolver(p).grade(), isNull, reason: '${s.name} $i');
      }
    }
  });

  test('16번까지는 가정 없이 풀리고, 17번부터는 가정해 봐야 하는 자리가 많다', () {
    for (final (k, s) in pictureStages.indexed) {
      expect(PictureSolver(s.puzzle).grade(), k < 16 ? isNotNull : isNull,
          reason: s.name);
      if (k < 16) continue;
      expect(PictureSolver(s.puzzle, depth: 6).grade()!.suppose,
          greaterThanOrEqualTo(10),
          reason: s.name);
    }
  });

  // 3열 판. #=지뢰, 처음에 [start]가 열린다.
  PictureGame game(String cells, int start, {Set<int> numbered = const {}}) =>
      PictureGame(PicturePuzzle(
        rows: cells.length ~/ 3,
        cols: 3,
        isMine: [for (final c in cells.split('')) c == '#'],
        open: [start],
        numbered: numbered,
      ));

  test('풀이기는 숫자가 나오는 지뢰만 쓴다', () {
    // 갇힌 땅(7번)은 가운데 지뢰의 숫자가 있어야 알 수 있다.
    Deduction? next(Set<int> numbered) {
      final g = game('...###...', 1, numbered: numbered);
      final solved = [...g.opened]..fillRange(0, 6, true);
      return PictureSolver(g.puzzle).next(solved);
    }

    expect(next({}), isNull);
    expect(next({4})!.cells, {6: false, 7: false, 8: false});
  });

  test('연 땅에는 0만 빼고 늘 숫자가 나온다. 0은 번지고 깃발 칸은 건너뛴다', () {
    final g = game('#........', 1);
    expect(g.showsNumber(1), isTrue);
    expect(g.showsNumber(4), isFalse); // 아직 닫힘
    g.press(6, flag: true); // 맨땅에 꽂은 깃발
    g.press(8, flag: false);
    expect(g.opened[8] && !g.showsNumber(8), isTrue);
    expect(g.opened[6], isFalse);
    expect(g.won, isFalse); // 잘못 꽂은 깃발을 빼고 열어야 끝난다
    g.press(6, flag: true);
    g.press(6, flag: false);
    expect(g.won, isTrue);
  });

  test('깃발 숫자가 나오는지만 보고는 맞는 깃발인지 알 수 없다', () {
    final s = pictureStages[8], p = s.puzzle;
    double share(bool mine) {
      final cells = [
        for (var i = 0; i < p.length; i++)
          if (p.isMine[i] == mine) i
      ];
      return cells.where(p.showsFlagCount).length / cells.length;
    }

    expect(share(true), greaterThan(0));
    expect(share(false), closeTo(share(true), 0.01));
    // 틀린 깃발에도 그 자리의 실제 숫자가 나온다.
    final g = PictureGame(p);
    final wrong = [
      for (var i = 0; i < p.length; i++) i
    ].firstWhere((i) => g.isClosed(i) && !p.isMine[i] && p.showsFlagCount(i));
    g.press(wrong, flag: true);
    expect(g.showsNumber(wrong), isTrue);
    expect(g.remaining(wrong), p.mineCount[wrong]);
  });

  test('깃발 숫자로도 주변을 정리한다. 숫자가 없는 깃발은 아무 일도 없다', () {
    final g = game('...###....#.', 1, numbered: {4});
    for (final i in [3, 4, 5]) {
      g.press(i, flag: true);
    }
    expect(g.settle(3), PictureMove.none);
    expect(g.settle(4), PictureMove.opened);
    expect(g.opened.sublist(6, 9), everyElement(isTrue));
  });

  test('깃발은 맨땅에 꽂아도 목숨이 줄지 않고 알려 주지도 않는다', () {
    final g = game('##.......', 4);
    expect(g.press(0, flag: true), PictureMove.flagged);
    expect(g.press(2, flag: true), PictureMove.flagged);
    expect(g.lives, PictureGame.maxLives);
    expect(g.won, isFalse);
    // 깃발 수는 지뢰 수까지다.
    expect(g.flagsLeft, 0);
    expect(g.press(1, flag: true), PictureMove.outOfFlags);
    expect(g.press(2, flag: true), PictureMove.unflagged);
    expect(g.press(1, flag: true), PictureMove.flagged);
    expect(g.won, isTrue); // 지뢰에만 모두 꽂으면 끝
  });

  test('지뢰를 열면 목숨이 줄고 세 번이면 끝. 깃발은 열리지 않는다', () {
    final g = game('####.....', 4);
    g.press(3, flag: true);
    expect(g.press(3, flag: false), PictureMove.none);
    expect(g.isFlag(3), isTrue);
    for (var i = 0; i < 3; i++) {
      expect(g.press(i, flag: false), PictureMove.exploded);
      expect(g.lives, PictureGame.maxLives - i - 1);
    }
    expect(g.lost, isTrue);
    expect(g.won, isFalse);
  });

  test('숫자 누르기: 깃발이 숫자만큼이면 나머지를 열고, 잘못 꽂았으면 터진다', () {
    final ok = game('#........#..', 4);
    ok.press(0, flag: true);
    expect(ok.press(4, flag: false), PictureMove.opened);
    expect(ok.opened.sublist(1, 9), everyElement(isTrue));
    expect(ok.lives, PictureGame.maxLives);
    final g = game('##.......#..', 4);
    expect(g.press(4, flag: false), PictureMove.none); // 깃발이 모자람
    g.press(0, flag: true);
    g.press(2, flag: true); // 틀린 깃발
    expect(g.press(4, flag: false), PictureMove.exploded);
    expect(g.mistakes, 1);
    expect(g.exploded, {1});
  });

  test('숫자 누르기: 남은 칸이 전부 지뢰여야 하면 깃발을 꽂는다', () {
    final g = game('#####.###.##', 5);
    expect(g.puzzle.mineCount[5], 5);
    expect(g.press(5, flag: false), PictureMove.flagged);
    expect(g.flags, {1, 2, 4, 7, 8});
  });

  test('깃발에 보이는 숫자가 8이면 주변에 깃발이 꽂히고, 8끼리 이어진다', () {
    // 4번과 7번이 8이다. 맨 아래 줄은 땅.
    PictureGame eights(Set<int> numbered) =>
        game('############...', 13, numbered: numbered);
    Set<int> upTo(int n) => {for (var i = 0; i < n; i++) i};

    final chain = eights({4, 7});
    expect(chain.press(4, flag: true), PictureMove.flagged);
    expect(chain.flags, upTo(12));
    expect(chain.won, isTrue);

    // 숫자가 없는 8에서는 번지지 않는다 — 숨긴 숫자를 알려 주지 않는다.
    final hidden = eights({4});
    hidden.press(7, flag: true);
    expect(hidden.flags, {7});
    hidden.press(4, flag: true);
    expect(hidden.flags, upTo(9));
    // 뺀 깃발은 다른 곳에 꽂아도 되살아나지 않는다.
    hidden.press(0, flag: true);
    hidden.press(9, flag: true);
    expect(hidden.flags, {...upTo(10)}..remove(0));

    // 터뜨린 지뢰가 8이어도 같다.
    final hit = eights({4});
    expect(hit.press(4, flag: false), PictureMove.exploded);
    expect(hit.flags, upTo(9)..remove(4));

    // 틀린 깃발 때문에 모자라면 누른 깃발만 꽂힌다.
    final short = eights({4});
    for (final i in [12, 14, 9, 10]) {
      short.press(i, flag: true);
    }
    expect(short.press(4, flag: true), PictureMove.flagged);
    expect(short.flags, {4, 9, 10, 12, 14});
  });

  test('모든 판에서 8이 꽂는 깃발은 전부 지뢰다', () {
    for (final s in pictureStages) {
      final p = s.puzzle;
      for (var i = 0; i < p.length; i++) {
        if (p.mineCount[i] != 8) continue;
        final g = PictureGame(p);
        if (!g.isClosed(i)) continue;
        g.press(i, flag: true);
        expect(g.flags.where((f) => f != i && !p.isMine[f]), isEmpty,
            reason: '${s.name} $i');
      }
    }
  });

  test('판 이름은 겹치지 않는다(깬 기록의 키)', () {
    expect(
        {for (final s in pictureStages) s.name}.length, pictureStages.length);
  });

  test('판이 바뀌었으면 옛 저장을 쓰지 않는다', () {
    final a = game('##.......#..', 4)..press(0, flag: true);
    final same = game('##.......#..', 4), other = game('##........#.', 4);
    expect(same.restore(a.toJson()), isTrue);
    expect(same.flags, {0});
    expect(other.restore(a.toJson()), isFalse);
    expect(other.flags, isEmpty);
    // 그림이 같아도 지뢰 숫자가 다르면 다른 판이다.
    final harder = game('##.......#..', 4, numbered: {0});
    expect(harder.restore(a.toJson()), isFalse);
  });

  group('아이템', () {
    test('자동깃발: 숫자 주변의 진짜 지뢰에만 꽂고, 헛쓰면 안 줄고, 세 번까지', () {
      for (final s in pictureStages) {
        final p = s.puzzle, g = PictureGame(p);
        final cells = [for (var i = 0; i < p.length; i++) i];
        final blank = cells.firstWhere((i) => g.opened[i] && !g.showsNumber(i));
        final closed = cells.firstWhere(g.isClosed);
        for (final i in [blank, closed]) {
          expect(g.autoFlag(i), PictureMove.none);
        }
        expect(g.usedAutoFlags, 0);
        expect(g.flags, isEmpty);
        for (var n = 1; n <= 3; n++) {
          final at = cells.firstWhere((i) =>
              g.showsNumber(i) &&
              p.neighbors[i].any((x) => p.isMine[x] && g.isClosed(x)));
          expect(g.autoFlag(at), PictureMove.flagged);
          expect(g.usedAutoFlags, n);
          expect(p.neighbors[at].where((x) => p.isMine[x]).every(g.isFlag),
              isTrue);
          expect(g.flags.every((x) => p.isMine[x]), isTrue);
          expect(g.autoFlag(at), PictureMove.none); // 이미 다 꽂힌 숫자
          expect(g.usedAutoFlags, n);
        }
        final more = cells.where((i) =>
            g.showsNumber(i) &&
            p.neighbors[i].any((x) => p.isMine[x] && g.isClosed(x)));
        for (final i in more) {
          expect(g.autoFlag(i), PictureMove.none); // 세 번을 다 썼다
        }
        expect(g.lives, PictureGame.maxLives);
      }
    });

    test('틀린 깃발은 그대로 두고, 깃발이 모자라면 꽂지도 줄이지도 않는다', () {
      final p = pictureStages.first.puzzle, g = PictureGame(p);
      final cells = [for (var i = 0; i < p.length; i++) i];
      final at = cells.firstWhere(
          (i) => g.showsNumber(i) && p.mineCount[i] >= 2 && !p.isMine[i]);
      // 틀린 깃발부터 꽂아 하나만 남긴다.
      final order = cells.where((i) => !p.neighbors[at].contains(i)).toList()
        ..sort((a, b) => (p.isMine[a] ? 1 : 0) - (p.isMine[b] ? 1 : 0));
      for (final i in order) {
        if (g.flagsLeft > 1 && g.isClosed(i)) g.flags.add(i);
      }
      final wrong = g.flags.where((i) => !p.isMine[i]).toList();
      final before = {...g.flags};
      expect(wrong, isNotEmpty);
      expect(g.autoFlag(at), PictureMove.outOfFlags);
      expect(g.usedAutoFlags, 0);
      expect(g.flags, before);

      final opened = g.radar();
      expect(opened.every((i) => !p.isMine[i] && !before.contains(i)), isTrue);
      expect(g.flags, before); // 레이더도 틀린 깃발을 열거나 빼지 않는다
    });

    test('레이더: 안전한 칸 셋을 가까운 곳에서 숫자부터 열고, 지뢰는 안 연다', () {
      for (final s in pictureStages) {
        for (var seed = 0; seed < 5; seed++) {
          final p = s.puzzle, g = PictureGame(p);
          for (var n = 1; n <= 3; n++) {
            final before = [...g.opened];
            bool near(int i) => p.neighbors[i]
                .any((x) => before[x] || p.neighbors[x].any((y) => before[y]));
            final good = [
              for (var i = 0; i < p.length; i++)
                if (!before[i] && !p.isMine[i] && p.mineCount[i] > 0 && near(i))
                  i
            ];
            final opened = g.radar(Random(seed));
            expect(g.usedRadars, n);
            expect(opened, hasLength(greaterThanOrEqualTo(3)));
            expect(opened.any((i) => p.isMine[i] || before[i]), isFalse);
            if (good.length >= 3) {
              expect(opened, hasLength(3));
              expect(good, containsAll(opened), reason: s.name);
            }
          }
          expect(g.radar(), isEmpty); // 세 번을 다 썼다
          expect((g.usedRadars, g.lives), (3, PictureGame.maxLives));
        }
      }
    });

    test('레이더: 열 칸이 없으면 안 줄고, 마지막 칸을 열면 완성된다', () {
      final p = pictureStages.first.puzzle, g = PictureGame(p);
      final safe = [
        for (var i = 0; i < p.length; i++)
          if (!p.isMine[i]) i
      ];
      final last = safe.lastWhere((i) => !g.opened[i] && p.mineCount[i] > 0);
      for (final i in safe) {
        if (i != last) g.opened[i] = true;
      }
      g.flags.add(last); // 남은 땅에 틀린 깃발 — 알려 주지 않는다
      expect(g.radar(), isEmpty);
      expect((g.usedRadars, g.won), (0, false));
      g.flags.clear();
      expect(g.radar(), [last]);
      expect(g.won, isTrue);
    });

    test('쓴 수를 저장하고 되살리고, 그 값이 없는 옛 저장은 0으로 읽는다', () {
      final p = pictureStages.first.puzzle;
      final g = PictureGame(p)
        ..usedAutoFlags = 2
        ..radar();
      final json = jsonDecode(jsonEncode(g.toJson())) as Map<String, dynamic>;
      final again = PictureGame(p);
      expect(again.restore(json), isTrue);
      expect((again.usedAutoFlags, again.usedRadars), (2, 1));
      final old = PictureGame(p);
      expect(
          old.restore(json
            ..remove('usedAutoFlags')
            ..remove('usedRadars')),
          isTrue);
      expect((old.usedAutoFlags, old.usedRadars), (0, 0));
      expect(old.opened, g.opened);
    });
  });
}
