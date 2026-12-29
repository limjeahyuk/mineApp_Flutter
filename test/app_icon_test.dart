import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/core/theme.dart';

/// 화면에 이모지가 그대로 나오지 않게 한다 — 코드의 이모지는 모두 [AppIcon]에 있어야 하고,
/// 이모지가 든 글은 `Text`가 아니라 [SfText]·[AppIcon]으로 그려야 한다.
void main() {
  final emoji = RegExp(
      r'[\u231A-\u23FF\u2600-\u27BF\u2B00-\u2BFF\u{1F000}-\u{1FAFF}]\uFE0F?',
      unicode: true);

  test('코드 속 이모지는 모두 아이콘으로 그려진다', () {
    final missing = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final code = lines[i].split('//').first;
        for (final m in emoji.allMatches(code)) {
          if (!AppIcon.has(m[0]!) ||
              RegExp(r"(?<!Sf|Detail)Text\('").hasMatch(code)) {
            missing.add('${f.path}:${i + 1} ${m[0]}');
          }
        }
      }
    }
    expect(missing, isEmpty);
  });
}
