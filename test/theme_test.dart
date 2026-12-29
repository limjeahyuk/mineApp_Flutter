import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/core/theme.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
  return x > y ? x / y : y / x;
}

void main() {
  test('모든 색상 테마: 깃발 칸이 그림으로 보이고 글자·숫자가 읽힌다', () {
    for (final theme in ColorTheme.all) {
      for (final dark in [true, false]) {
        final t = AppTheme(dark, theme), why = '${theme.name} dark=$dark';
        expect(_contrast(t.cellFlag, t.cellOpen), greaterThan(6), reason: why);
        expect(_contrast(t.cellFlag, t.cellClosed), greaterThan(3.5),
            reason: why);
        expect(_contrast(t.cellClosed, t.cellOpen), greaterThan(1.4),
            reason: why);
        expect(_contrast(t.onFlag, t.cellFlag), greaterThan(4.5), reason: why);
        for (var n = 1; n <= 8; n++) {
          expect(_contrast(t.number(n), t.cellOpen), greaterThan(4.5),
              reason: '$why 숫자 $n');
        }
        for (final bg in [t.bg, t.surface, t.fill]) {
          expect(_contrast(t.text, bg), greaterThan(7), reason: why);
          expect(_contrast(t.textSecondary, bg), greaterThan(4.5), reason: why);
        }
      }
    }
  });

  test('오션 어두운 화면은 사용자가 고른 색 그대로다', () {
    final t = AppTheme(true, ColorTheme.named('ocean'));
    expect([t.bg, t.cellOpen, t.cellClosed, t.cellFlag], const [
      Color(0xFF09141F),
      Color(0xFF0B2031),
      Color(0xFF235173),
      Color(0xFF5BBAD0),
    ]);
  });
}
