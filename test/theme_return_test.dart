import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/core/local_store.dart';

import 'prefs_helper.dart';

/// 테마를 사도 가진 테마에 저장되지 않던 버그를 겪은 사람에게, 쓰고 있는 테마를 돌려준다.
void main() {
  Future<LocalStore> start(Map<String, Object> saved) {
    mockSavedPrefs({'shop.coins': 571, ...saved});
    return LocalStore.init();
  }

  test('쓰고 있는데 가진 목록에 없는 테마는 켤 때 생기고 코인은 그대로다', () async {
    var s = await start({
      'settings.colorTheme': 'ocean',
      'shop.ownedThemes': ['classic', 'forest'],
    });
    expect(s.ownedThemeIds, {'classic', 'forest', 'ocean'});
    expect(s.coins, 571);
    s = await LocalStore.init(); // 다시 켜도 그대로
    expect(s.ownedThemeIds, {'classic', 'forest', 'ocean'});
    expect(s.coins, 571);
  });

  test('돌려준 테마까지 세어 테마 칭호가 조용히 열린다', () async {
    // '수집가'는 테마 3개 — 돌려준 것이 세 번째다.
    final s = await start({
      'settings.colorTheme': 'ocean',
      'shop.ownedThemes': ['classic', 'forest'],
    });
    expect(s.isTitleOwned('collector'), isTrue);
    expect(s.pendingUnlockToast.value, isNull);
  });

  test('클래식·없는 테마·처음 켠 사람에게는 아무것도 생기지 않는다', () async {
    for (final saved in <Map<String, Object>>[
      {'settings.colorTheme': 'classic'},
      {'settings.colorTheme': 'no-such-theme'},
      {},
    ]) {
      expect((await start(saved)).ownedThemeIds, {'classic'});
    }
  });

  test('계정 삭제로 지운 테마는 바로도, 다시 켜도 생기지 않는다', () async {
    var s = await start({
      'settings.colorTheme': 'ocean',
      'settings.themeMode': 'dark',
      'shop.ownedThemes': ['classic', 'ocean'],
    });
    await s.wipeLocalData();
    expect(s.ownedThemeIds, {'classic'});
    s = await LocalStore.init();
    expect(s.ownedThemeIds, {'classic'});
    expect(s.colorThemeId, 'classic');
    expect(s.themeMode, 'dark'); // 다른 설정은 남는다
  });
}
