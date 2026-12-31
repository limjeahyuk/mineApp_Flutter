import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/core/local_store.dart';
import 'package:mine_app/guide/guide_screen.dart';
import 'package:mine_app/guide/practice.dart';

import 'prefs_helper.dart';

/// 연습 보드 스크립트대로 따라 눌렀을 때 — 반짝이는 칸이 항상 보이고/열 수 있고, 끝에 목표가 이뤄지는지.
void main() {
  bool met(PracticeBoard b) {
    for (var r = 0; r < b.s.rows; r++) {
      for (var c = 0; c < b.s.cols; c++) {
        if (!b.isMine((r, c))) continue;
        for (final q in [(r - 1, c), (r + 1, c), (r, c - 1), (r, c + 1)]) {
          if (b.inBounds(q) && b.partner.contains(q)) return true;
        }
      }
    }
    return false;
  }

  PracticeBoard play(OnboardKind kind) {
    final s = kind.script;
    final b = PracticeBoard(s);
    for (final step in s.steps) {
      final p = step.at;
      if (p == null) continue;
      expect(b.isVisible(p), isTrue, reason: '${kind.name} $p 안개에 가림');
      switch (step.kind) {
        case PKind.tap:
          if (s.frontierOnly) {
            expect(b.isFrontier(p), isTrue, reason: '${kind.name} $p 프런티어 아님');
          }
          if (b.at(p).isMine) {
            b.explode(p);
            b.resetAround(p, s.mineResetRadius!);
          } else {
            b.flood(p);
          }
          if (kind == OnboardKind.touch && step != s.steps[s.steps.length - 2]) {
            expect(met(b), isFalse, reason: '마지막 탭 전에 이미 만남');
          }
        case PKind.flag:
          expect(b.at(p).isMine, isTrue);
          b.at(p).isFlagged = true;
        case PKind.chord:
          final flags = b.neighbors(p).where((n) => b.at(n).isFlagged).length;
          expect(flags, b.at(p).adjacent, reason: '깃발 수 ≠ 숫자');
          b.chord(p);
        case PKind.info:
          break;
      }
    }
    return b;
  }

  bool allSafeOpen(PracticeBoard b) => [
        for (final row in b.grid)
          for (final c in row) c.isMine || c.isRevealed
      ].every((x) => x);

  test('솔로·대전: 숫자 탭으로 보드 클리어', () {
    expect(allSafeOpen(play(OnboardKind.solo)), isTrue);
    expect(allSafeOpen(play(OnboardKind.mine)), isTrue);
  });

  test('보물찾기: 지뢰 밟은 뒤 다시 뚫어 보물 도달', () {
    final b = play(OnboardKind.treasure);
    expect(b.at(OnboardKind.treasure.script.treasure!).isRevealed, isTrue);
  });

  test('너에게 닿기를: 마지막 탭에서 파트너와 만남', () {
    expect(met(play(OnboardKind.touch)), isTrue);
  });

  testWidgets('가이드의 연습해 보기: 맞는 연습을 열고, 닫으면 보던 자리로 돌아온다', (tester) async {
    mockSavedPrefs({});
    await LocalStore.init();
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    for (final size in const [Size(402, 874), Size(320, 568)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
          MaterialApp(key: UniqueKey(), home: const GuideScreen()));

      Future<void> check(String game, OnboardKind kind) async {
        final button = find.bySemanticsLabel('$game 연습해 보기');
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        final rect = tester.getRect(button);
        expect(rect.size, const Size(88, 44));
        // 화면 여백 18, 게임 카드는 안쪽 14 더.
        expect(rect.right, size.width - (kind == OnboardKind.solo ? 18 : 32));
        if (kind != OnboardKind.solo) {
          final title = tester.getRect(find.text(game).first);
          expect(title.right, lessThanOrEqualTo(rect.left));
          expect(title.overlaps(rect), isFalse);
        }

        await tester.tapAt(rect.topCenter + const Offset(0, 2)); // 보이는 캡슐 밖
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(
            tester.widget<PracticeScreen>(find.byType(PracticeScreen)).script.title,
            kind.script.title);
        await tester.tap(find.bySemanticsLabel('뒤로'));
        await tester.pumpAndSettle();
        expect(find.byType(PracticeScreen), findsNothing);
        expect(tester.getRect(button), rect);
      }

      await check('솔로', OnboardKind.solo);
      // 시험판 빌드(테스트 포함)에서는 튜토리얼 맨 아래에 그림찾기 카드가 있다.
      expect(find.text('깃발에 적힌 숫자'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('멀티'));
      await tester.pumpAndSettle();
      await check('지뢰찾기', OnboardKind.mine);
      await check('보물찾기', OnboardKind.treasure);
      await check('너에게 닿기를', OnboardKind.touch);
      expect(tester.takeException(), isNull);
    }
  });
}
