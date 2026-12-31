# MineAppFlutter — 지뢰찾기 아레나 (Flutter 포팅)

원본 Swift/SwiftUI 앱(`../MineApp`, App Store 출시됨)을 Google Play + iOS 재출시용으로 Flutter 전면 재작성한 프로젝트. 원본은 **읽기 전용 참고**만 하고 절대 수정하지 않는다. 한국어 단일 언어.

## 핵심 제약: 결정성(Determinism)

크로스플레이(iOS↔Android)는 같은 시드로 **양쪽이 동일한 보드**를 생성하는 데 의존한다. RTDB엔 보드 전체가 아니라 `seed`(정수 하나)만 오가고, 양쪽이 각자 `lib/core/seeded_random.dart`로 같은 보드를 만든다.

- 내부는 `dart:math`의 `Random(seed)` — 플랫폼 무관 결정적이라 iOS/Android 둘 다 Flutter면 같은 seed → 같은 수열. 별도 구현 불필요.
- 난수 **소비 순서**(어떤 메서드를 몇 번 부르는지)는 여전히 보드 생성 로직에서 지켜야 한다(양쪽이 같은 코드를 도니 자동으로 맞음).
- 변경 시 `test/seeded_random_test.dart`(같은 seed → 같은 결과 재현성)로 검증.
- 참고: 예전엔 App Store의 옛 Swift 앱과도 매칭하려고 Swift stdlib 난수(SplitMix64+Lemire)를 비트단위 복제했으나, Flutter가 Swift를 완전 대체하기로 하여 걷어냄. 옛 Swift 앱과의 크로스버전 매칭은 포기(유저 거의 없음).

## Firebase

- 프로젝트 `mineapp-aabc8`. 익명 인증, named Firestore `mineappdatabase`, RTDB `boards/<id>/r<round>`.
- 매칭 스키마는 원본 `FirebaseMatchService.swift`와 정확히 일치해야 함(같은 백엔드 공유 가능).
- **비밀키 파일은 git 제외** (`.gitignore`): `lib/firebase_options.dart`, `android/app/google-services.json`, `ios/Runner/GoogleService-Info.plist`. 커밋 금지 — 과거 키 노출 이력 있음. 클론 시 `firebase_options.dart.example` 복사 또는 `flutterfire configure`.

## iOS 빌드 함정

- **Xcode 27 + Swift Package Manager(CocoaPods 제거)**: Xcode 27은 아카이브 중 빌드 스크립트(rsync)가 pod·Flutter 엔진의 바이너리를 여는 걸 `Operation not permitted`로 막는다(터미널에선 정상, 보안 SW 없음 — 실측). 그래서 iOS 의존성은 SPM으로 받는다: `pubspec.yaml`의 `flutter: config: enable-swift-package-manager: true`(전역 `flutter config`보다 우선). Podfile/Pods는 없음 — 다시 만들지 말 것. 네이티브 플러그인은 전부 SPM 지원(path_provider_foundation은 FFI라 네이티브 없음). 새 플러그인 추가 시 `Package.swift` 지원 여부 확인. (예전 'SPM 금지'는 Xcode 16.2 한정 문제였음)
- Flutter 엔진 dSYM 복사(release_unpack_ios)도 같은 이유로 막혔음 → Mac에서 `.../engine/ios-release/Flutter.xcframework/ios-arm64/dSYMs`를 치워 두면 그 단계를 건너뛴다(엔진 크래시 심볼만 빠짐, 업로드 경고는 무시 가능).
- **rsync가 Flutter 엔진 바이너리(`Flutter.framework/Flutter`)를 간헐적으로 못 연다**(`open (2) ... Operation not permitted`, 터미널·Homebrew rsync도 동일 — cp/cat/ditto는 항상 정상). 그래서 `ios/scripts/rsync` shim(실패 시 ditto 폴백)을 두고, scheme pre-action(prepare)과 Runner의 두 Flutter 스크립트 단계 맨 앞에서 `export PATH="$SRCROOT/scripts:$PATH"`. 지우지 말 것. flutter CLI 자체도 Runner.app을 rsync하므로 CLI 실행은 `PATH="$PWD/ios/scripts:$PATH" flutter run -d <id>`.
- **App Store 기존 앱과 맞춰야 하는 것**(어기면 ASC가 심사 제출을 막음): iPhone 전용 `TARGETED_DEVICE_FAMILY = "1"`(Swift 판과 동일 — "1,2"면 13" iPad 스크린샷 요구), Game Center 권한 `com.apple.developer.game-center`(Swift 판에 있었고 ASC에 GC가 켜져 있음, 기능은 미사용).
- **Firebase Auth엔 Keychain Sharing 필수**: `ios/Runner/Runner.entitlements`(keychain-access-groups) + pbxproj `CODE_SIGN_ENTITLEMENTS`. deployment target 15.0.
- 익명 인증/매칭은 `flutter run`으로만 동작(entitlement 임베드됨). `simctl install`한 빌드는 keychain 막혀 인증 전부 실패.

## Android

- `adb: Operation not permitted`(macOS 샌드박스) → APK를 `/tmp`로 복사 후 `adb install -r /tmp/app-debug.apk`.
- 앱 아이콘: iOS `AppIcon` 1024px에서 생성(레거시 `mipmap-*/ic_launcher.png` + 적응형 `mipmap-anydpi-v26/ic_launcher.xml`, 전경은 108dp 중 72dp에 맞춰 줄이고 둘레를 `ic_launcher_background`(#5B5BC8)로 채움). iOS 아이콘을 바꾸면 같이 다시 만들 것.
- 스플래시(iOS·Android 공통): 어두운 단색 배경(#161616) + 아이콘의 남색 지뢰에 밝은 테두리(사각 틀 없이) + "지뢰찾기 아레나". 모양을 바꾸면 `swift tool/make_splash.swift`로 이미지 다시 생성(iOS `SplashLogo.imageset`, Android `drawable-*/splash_logo.png`). Android 12+는 가운데 지름 192dp 원 밖이 잘리니 그 안에 맞출 것.
- 출시 빌드: `flutter build appbundle`(키는 `android/key.properties` → `~/mineapp-release.jks`, alias `mineapp`). 업로드 키 SHA-1 `77:DA:9A:7D:BE:FA:7A:F0:01:7C:EF:CE:48:78:9C:26:4F:21:9D:B0`.

## 아키텍처

- 상태관리: `ChangeNotifier` + `ListenableBuilder`(파라미터명 `listenable:`). provider 패키지 안 씀.
- **`LocalStore`(core/local_store.dart) = Swift `RankingStore` 이식, ChangeNotifier.** 코인·아이템·기록·칭호·통계가 바뀌면 notify(홈 코인칩/뱃지가 구독). 기록은 `ScoreEntry`(core/score_entry.dart) 리스트(난이도별 최근 50). 통계를 바꾸는 메서드(recordSolo/recordRace/awardGoldenMine/recordTouch/뽑기)가 **내부에서 일일 bump + `refreshAchievements()`**까지 처리 — 화면에서 `Daily.bump` 중복 호출 금지(뽑기만 shop_logic이 bump).
- **저장 키 = 원본 Swift UserDefaults 키 그대로**(`SharedPreferences.setPrefix('')`, LocalStore.init). 이 앱은 App Store의 Swift 앱(같은 번들 ID)을 대체하므로 업데이트 사용자의 코인·기록·칭호가 이어진다. 읽을 수 없는 타입(Data·Date·Dictionary)은 `ios/Runner/AppDelegate.swift`의 `migrateLegacyDefaults`가 첫 실행 때 `ranking.localRecords.json`·`solo.resume.snapshot.json`·`daily.progress.json`·`notice.lastSeenMs`로 변환(플래그 `migration.legacyConverted.v1`). 시작 지급도 Swift 플래그(`shop.startGranted`·`shop.starter*Granted`). 로컬 기록 date는 Swift JSONEncoder 기본(2001 기준 초, `ScoreEntry.toLocalJson`). 키를 바꾸면 기존 사용자 데이터가 끊기니 금지. prefix가 ''라 `_prefs.clear()` 금지(다른 SDK 값까지 지움) — `wipeLocalData`는 앱 키 접두사만 지운다. 테스트에서 값을 미리 채울 땐 `test/prefs_helper.dart`의 `mockSavedPrefs`. 검증: `test/legacy_test.dart`.
- 테마: `lib/core/theme.dart` `AppTheme` — 원본 `Theme.swift` 팔레트(다크 우선 grayscale) 이식. 색상 테마(스킨) `ColorTheme`(클래식+5종, 1000코인)도 이식 — 표면색에만 틴트, 글자는 무채색. `colorThemeNotifier`/`selectColorTheme`. `CoinIcon`(코인 아이콘)도 여기.
- **UI 규약(core/ui.dart)**: SwiftUI 표현을 흉내 — `presentSheet`(=.sheet, 상태바 아래부터 차는 iOS 26 모양) + `SheetScaffold`(inline 제목+우상단 "닫기"), `presentFullScreen`(=.fullScreenCover), `presentMediumSheet`(=.presentationDetents medium, 화면 가장자리에서 8pt 떠 있는 카드 — 내용은 전체 폭으로 배치한 뒤 축소), `fadeRoute`(홈↔게임 0.25초 크로스페이드), `PlainButton`(=.buttonStyle(.plain), 물결 없음), `ToastController/ToastOverlay`(검은 캡슐 토스트), `showAppAlert`/`showConfirmSheet`(Cupertino alert/action sheet), `SegmentedPicker`(캡슐형), `AppSwitch`(iOS 26 스위치), `timeLabel`/`formatNumber`. 새 화면도 이 규약을 따른다.
- **디자인 기준 = 원본 Swift 앱 스크린샷**(`../MineApp/design-screenshots/2026-12-09`, 43장, iPhone 17). 색 그라디언트·글로우도 원본 그대로 쓴다. **단, 이모지는 화면에 그대로 내지 않는다(사용자 요청 2026-12-29)** — 코드엔 이모지로 적되 `AppIcon(이모지, pt)`·`SfText`가 구글(Material) 아이콘이나 앱의 깃발·지뢰·코인 그림으로 바꿔 그린다. 새 이모지는 `theme.dart`의 `_appIcons`에 먼저 넣을 것(`test/app_icon_test.dart`가 검사). 공지·우편 글 속의 모르는 이모지만 그대로 나온다. 새 화면도 `core/theme.dart`의 도구로 맞춘다: `SfIcon(아이콘, pt, 색, bold:)`=SF Symbols 크기·굵기(없는 모양은 직접 그림), `SmoothBox`=연속 곡률 모서리 + SwiftUI 그림자 세기, `SfText`=이모지를 아이콘으로 + 한글을 띄어쓰기에서만 줄바꿈(style.fontSize 필수), `emojiSize(pt)`, `roundedFont`/`monoFont`. 팝업은 안전 영역 안에서 가운데 정렬.
- 모드: 솔로 `game_screen`, 대전(스피드/점수) `multiplayer/`, 협동 `modes/touch_model`, 보물찾기 `modes/treasure_model`.
- 명령: `flutter run -d <id>`, `flutter test`.
- **포맷 주의**: 기존 코드는 옛(short) 스타일이다. `dart format`(3.7+ tall 스타일)을 `lib` 전체나 기존 파일에 돌리면 수천 줄이 바뀐다 — 디렉터리 단위 포맷 금지. 필요하면 손댄 파일만 `dart format --language-version=3.6 <파일>`.

## 솔로 게임 화면(game_screen) — Swift ContentView 이식
- 상단바(배경 없는 < ·난이도·⋯=판 코드 시트, 누르는 자리 44) + 헤더(LED 카운터 %03d(밝은 화면은 회색 바탕에 검은 숫자, 어두운 화면만 검정에 빨강 — 그림도 같음) · 확대 버튼 · 얼굴 이모지=새 판(다른 판이 열린다, 사용자 요청 2026-12-30) · 깃발 모드 버튼(순서는 사용자 지정) · 타이머 `Difficulty.formatTimer` 3자리, 고급부터는 999초를 넘으면 4자리) + 보드 + 상태 문구. 첫 칸을 열면 자동으로 깃발 모드가 켜지고, 새 판이면 꺼진다(사용자 요청 — 멀티·그림은 첫 칸이 열려 있어 처음부터 켜짐). 떠 있는 깃발 버튼은 없다. 고급은 dense 레이아웃, 가로(최고급)는 얇은 헤더바.
- 패배 팝업(정사각형 버튼 이어하기/새 판/홈 — 이어하면 밟은 지뢰는 빨간 깃발로 남는다, `Cell.wasExploded`), 클리어 팝업(색종이·신기록 배지·전체 등수 조회·정사각형 버튼 한 번 더/결과 보기/홈), 이어하기 팝업(정사각형 버튼 이어하기/새로 하기, 앱 종료 후 복원 — `makeResumeSnapshot/restore`, 백그라운드 진입 시 저장).
- 클리어 보상 코인(`LocalStore.clearReward`), 황금지뢰 +10코인 + 판 아래쪽 토스트(안내 문구 바로 위). 판 코드별 최고기록은 `LocalStore.bestTimeForCode`.
- 셀 제스처: 탭/길게(0.3초). probing 중엔 **어떤 탭이든** onProbe(실패하면 그냥 해제). 보드 확대는 헤더의 확대 버튼(2.5배)과 핀치(최대 4배) 둘 다(`board_widget.dart`).

## 아이템(레이더·자동깃발·확성기)
- 로직은 `game_model.dart`(`useRadar`/`useAutoFlag`, 티켓=min(보유, 상한)). 상한: 레이더 `Difficulty.radarCap`(초1·중1·고2·최고3), 자동깃발 솔로 `soloAutoFlagCap`(초3·중3·고5·최고7)·타모드 3. 확성기는 협동 전용.
- 인벤토리: `LocalStore.ownedFlags/ownedRadars/ownedMegaphones`(시작지급 10/5/5).
- 배선: 솔로는 game_screen, 대전/보물/협동은 각 컨트롤러 생성자에서 LocalStore에 연결(startSolo/startShared 전에 — 거기서 티켓 계산).
- UI: `item_dock.dart` = Swift AutoFlagDock(+솔로 변형 `solo:true`). 모든 난이도·모드 우측 엣지 서랍(손잡이 드래그 이동) — 열면 파란 손잡이가 각진 상자 왼쪽에 붙어 한 덩어리로 나온다. 글은 '남은 수 / 한 판 최대'(최대값은 부르는 쪽이 넘김), 0개면 '상점에서 뽑기' — 플로팅 버튼 없음. Stack 안에 `Positioned`로 들어간다.

## 상점(코인·가챠) — 이식됨
- `shop/shop_screen.dart`(뽑기/충전 2탭, initialTab 0=뽑기 1=충전 — 홈 코인칩=충전, 가방=뽑기), `shop/shop_logic.dart`(draw/drawTriple, 균등 1/3, 잭팟=×3 전부 일치 시 전 아이템 3개씩). ×3은 슬롯 3릴 순차 정지 연출.
- 코인/광고: `LocalStore.coins`(시작 100), `drawCost 30`·`tripleDrawCost 90`, `claimRewardedAd`(+30, 하루 `dailyAdLimit 5`). 광고는 `shop/rewarded_ads.dart`(Swift RewardedAdManager 이식: 실제 AdMob 보상형, 첫 프레임 후 ATT 요청→SDK 시작, 미리 로드·지수 백오프·55분 만료). 미준비면 우리둘 자체 전면으로 폴백(`HouseAd.presentRewarded`, 5초 뒤 닫기 → 코인 지급), 그것도 없으면 안내 토스트만. iOS 앱 ID/ATT 문구/SKAdNetwork는 Info.plist, Android 앱 ID는 AndroidManifest. 광고 단위는 양 플랫폼 모두 디버그=Google 테스트, 릴리스=실제 ID.
- **인앱 결제**: `shop/purchases.dart`(`in_app_purchase`) — 광고 제거(비소모성, iOS `com.imjaehyeog.MineApp.removeads` · Android `com.imjaehyeog.mineapp.removeads`(Play는 대문자 불가) → `LocalStore.adsRemoved`) + 코인 묶음(소모성, **iOS만** `com.imjaehyeog.MineApp.coins300/1500/3000`) + 구매 복원. 충전 탭에 표시. 영수증 서버 검증 없음. 상품은 ASC·Play Console에 같은 ID로 등록해야 가격이 뜬다.
- **전면 광고**: `InterstitialAdManager`(rewarded_ads.dart) — 모든 모드에서 판이 끝나면 `gameFinished()`로 세고(저장됨, 이어하기는 한 판), 세 판이 차면 나가기·홈·새 판·재시작 때 `maybeShow`가 한 번 띄운다. 시간 간격 제한 없음. 온라인 '다시 매칭'에선 상대가 기다리므로 안 띄운다. 광고 제거 구매자 제외. 릴리스 광고 단위 ID가 비어 있으면 안 뜬다.
- **하단 배너**: `BannerAdSlot`(rewarded_ads.dart, 320x50) — 홈 하단, iOS·안드로이드, 광고 제거 구매자 제외. SDK 초기화(`RewardedAdManager.ready`) 후 로드해야 뜬다. 릴리스 ID 비어 있으면 안 뜸.
- **자체 광고(우리둘)**: `HouseAd`(rewarded_ads.dart) — AdMob 배너를 못 받으면 `HouseBanner`(a·b·c 중 무작위), 전면 차례인데 AdMob 전면이 없으면 9:16 자체 전면(a·b, 오른쪽 위 닫기). 누르면 `HouseAd.appStoreUrl/playStoreUrl`로 스토어 이동(`url_launcher`). 이미지는 `assets/house_ads/`(배너 1x/2x/3x). **스토어 주소가 비어 있으면 릴리스 빌드에선 안 뜬다** — App Store는 채움(id6839859787), Play는 우리둘 출시 후 `playStoreUrl`에 채울 것. 광고 제거 구매자 제외.
- 홈·대전메뉴 코인 칩은 `LocalStore.coins` 실값 표시. 홈 상점 아이콘/코인 칩 → ShopScreen.

## 랭킹 — 이식됨
- `ranking/ranking_screen.dart`(솔로/대전·협동 2탭), `ranking/ranking_service.dart`(Firestore `scores`, named DB `mineappdatabase`, docId `deviceId_난이도`, difficulty=`Difficulty.label`, timeSec 클라 정렬).
- 로컬 기록: `LocalStore.soloBest/soloClearCount/recordSolo`(난이도별 최고·클리어수), 대전 전적 `raceWins/Losses/Draws/recordRace*`.
- 배선: 솔로 승리 → `game.onSoloWin`에서 `recordSolo` + 신기록이면 `RankingService.submitBest`(game_screen). 대전 종료 → versus_screen 리스너가 `recordRace*` 1회. 홈 랭킹 버튼 → RankingScreen.
- **기존 Swift 앱과 같은 `scores` 컬렉션 → 크로스플랫폼 랭킹 공유**(실측 확인). 협동 랭킹 `touchScores`(docId=deviceId)도 제출/조회(`submitTouchBest/topTouch/touchOnlineRank`). 랭킹 화면 대전·협동 탭에 협동 최고·전체 등수.

## 우편함 · 업적/칭호 — 이식됨
- 우편함: `mail/mail.dart`(MailGift + Firestore `mailGifts` 읽기, named DB) + `mail/mail_screen.dart`. "받기" → `LocalStore.grantMailReward` + `markMailClaimed`(1회). 홈 선물 아이콘 → MailScreen.
- 업적/칭호: `progression/title.dart`(칭호 23종 카탈로그 + Goal 평가 + `refreshAchievements`) + `progression/achievements_screen.dart`(도전과제 진행/칭호 장착·구매 2탭). 홈 업적 → AchievementsScreen.
- 통계(LocalStore): `gachaDraws/gachaJackpots`(ShopLogic 배선), `goldenMinesFound`(game.onGoldenMineFound 배선), `bestWinStreak`(recordRaceWin/Loss), `noItemExpert/UltimateClears`(onSoloWin noItem). 칭호 보유 `ownedTitleIds`+장착 `equippedTitleId`.
- 모든 업적 목표 이식(협동 touchClears/touchUnder, 테마 themesOwned 포함). 해금 시 미착용이면 자동 장착 + 앱 상단 "새 칭호 획득!" 배너(`LocalStore.pendingUnlockToast`, main.dart의 `_UnlockBannerHost`). 칭호 배지 위젯 `TitleBadge`(title.dart).

## 협동·보물찾기 모드 — 이식됨
- 모델: `modes/touch_model.dart`(협동 안개 공유보드)·`modes/treasure_model.dart`(중앙 보물 경쟁). 둘 다 매초 시계는 `tick`(ValueNotifier)으로만 알림 — 보드 전체 rebuild 방지.
  - 협동: `coop_controller.dart`(Swift TouchRaceViewModel: 카운트다운 없음, 확성기 핑·지뢰 페널티(파트너 깃발 1개 떨어뜨림) 동기화, 성공 시 `recordTouch`+`submitTouchBest`) + `coop_screen.dart` + `touch_board.dart`(**80×80을 CustomPaint 한 장**으로 그림, 30px 셀, 2축 스크롤, 시작점 센터링, 핑 배너, 복기 시 만난 지점 마커).
  - 보물: `treasure_controller.dart`(**보드 51×51 — 원본과 동일**, 카운트다운 없음, 상대 자멸=승) + `treasure_screen.dart` + `treasure_board.dart`(30px 셀·프런티어 금테·게스트 180° 뒤집기·폭발·흔들림) + `treasure_solo_screen.dart`(혼자 연습).
- 대전 메뉴(`versus_menu_screen.dart`)는 Swift MultiplayerMenuView 그대로 — 지뢰찾기(스피드/지뢰 대결/합동 × 난이도, 랜덤/봇/방/코드), 보물찾기(랜덤/방/코드 + 혼자 연습), 너에게 닿기를(랜덤/방/코드). 게임 화면은 메뉴를 `pushReplacement`(닫으면 홈으로 — Swift와 동일).
- **연결 끊김 감지**(FirebaseMatchService `_startPresence`): RTDB `boards/<id>/presence/<uid>`=true + onDisconnect(false). 상대가 false인 채 30초(`_disconnectGrace`) 지나면 `onOpponentLeft`(=나가기와 같은 처리: 대전·보물 부전승, 협동 종료). 앱 강제종료 실측 확인. 값이 없으면(구버전 앱) 무시.
- 승패 규칙 테스트: `test/multiplayer_rules_test.dart`(두 컨트롤러를 메모리 서비스로 연결해 5개 모드 승/패/무/이탈 14케이스).
- 대전·보물·협동 공용 UI 조각: `multiplayer/match_widgets.dart`(검색/방코드+공유/실패/카운트다운/결과/자리비움 배너/진행바, `InviteLink`).

## 그림 지뢰찾기(시험판)
- **깃발(지뢰) 칸과 연 칸(안전한 숫자), 그 두 색만으로 그림이 된다**(사용자 확정, 절대 어기지 말 것). 그림 안에 지뢰가 아닌 칸을 섞거나, 완성 때 없던 칸·색을 새로 칠하지 않는다. 어려움을 만들려고 그림을 흐트러뜨리지 않는다. 완성 연출은 숫자가 걷히고 그 두 색만 남는 것뿐이다. 푸는 중의 색이 곧 완성 그림의 색이다. 색은 다른 모드의 판과 같이 `AppTheme.cellFlag`/`cellOpen`에서 오고 색상 테마를 따른다 — 밝은 화면은 어두운 깃발 칸·밝은 연 칸, 어두운 화면은 밝은 깃발 칸·어두운 연 칸.
- **검정과 흰색만으로 한눈에 무엇인지 알아볼 수 있는 그림만 넣는다**("이게 뭐지?"가 나오면 뺀다). 명화·이모지를 그대로 옮긴 것은 뭉개져서 탈락.
- **숫자 규칙(사용자 확정 2026-12-29)**: 숫자는 모두 주변 8칸의 지뢰 수. 연 땅에는 늘 나오고(0은 번진다), 지뢰는 몇몇(`PictureStage.numbered`)에만 나온다. 이 규칙 하나로 모든 판을 푼다 — 줄 합계·홀짝·`?` 표시·네모로직식 연속 숫자는 쓰지 않는다. 난이도는 지뢰 숫자를 얼마나 남기느냐로만 정한다(첫 판은 전부, 6~16번은 하나라도 빼면 막히는 것만). 모든 판은 시작 칸 하나로 찍지 않고 풀린다.
- **1~16번은 숫자 하나 보기와 두 개 비교(1-1·1-2)만으로 풀리고, 17번부터는 "여기가 지뢰라면?" 하고 숫자 3~6개를 이어 따져 봐야 풀리는 자리가 많다**(`LogicLevel.suppose`, `PictureSolver(p, depth:)`). 1~16번은 그대로 두기로 했다(사용자 결정 2026-12-30). 가는 선으로만 그린 그림은 이런 자리가 거의 안 나오니, 어려운 판의 그림은 검은 면을 20~50%로 넉넉히 둔다.
- **목숨(3개)은 지뢰를 열었을 때만 준다.** 깃발은 맨땅에 꽂아도 벌이 없고 알려 주지도 않으며 다시 눌러 뺀다(사용자 요청 — 잘못된 깃발을 스스로 찾는 재미). 틀린 깃발에도 그 자리의 실제 숫자를 똑같이 보여 줄 것 — 다르게 보이면 꽂아 보는 것만으로 정답을 알게 된다. 숫자가 나오는지로도 알 수 없게, 땅도 지뢰와 같은 비율로 골라 깃발을 꽂으면 숫자가 나오게 한다(`showsFlagCount`). 깃발 수는 지뢰 수까지 — 다 쓴 뒤 꽂으려 하면 누른 칸에 빨간 테두리만 잠깐 빛난다(`_denied`, 문구는 넣지 말 것 — 사용자 요청).
- **숫자·깃발은 한 번 누르면 보기만**(`_tap`): 주변 3×3이 옅은 노란색으로 덮이고(테두리·번지는 빛은 사용자가 싫어해서 뺌) 그 칸의 숫자가 `PictureGame.remaining`(숫자 - 주변 깃발, 음수면 빨간 칸)으로 바뀐다. 보는 동안 3×3 안에 깃발을 꽂거나 빼면 바로 바뀐다. 한 번 더 누르면 깃발은 빠지고(보던 숫자로 돌아감) 숫자는 주변 정리, 깃발을 길게 누르면 주변 정리. 숫자가 없는 깃발은 깃발 모드에서 한 번에 빠진다.
- 주변 정리(`PictureGame.settle`, 숫자가 보이는 칸만): 보이는 깃발이 숫자만큼일 땐 나머지를 열고(틀린 깃발이 있으면 터진다), 남은 칸이 전부 지뢰여야 하면 깃발을 꽂는다. 안전한 칸을 다 열거나 지뢰에만 모두 깃발을 꽂으면 완성.
- **8이면 주변 자동 깃발**(`PictureGame._fillEights`, 사용자가 웹 시안에서 해 보고 채택): 새로 나온 깃발(터진 지뢰 포함)에 보이는 숫자가 8이면 주변에 깃발을 꽂고, 거기서 또 8이 나오면 이어진다. 숫자가 없는 깃발에서는 번지지 않는다(숨긴 숫자를 알려 주게 된다). 켜고 끄는 버튼은 없다. 꽂거나 연 칸을 바로 노랗게 보여 주는 방식은 사용자가 해 보고 뺐다.
- **드래그로 여러 칸 긋기는 뺐다(사용자 요청 2026-12-29) — 다시 넣지 말 것.** 칸은 하나씩 누르고, 길게 누르면 반대 모드. 확대한 판은 손가락으로 밀어서 움직인다(`InteractiveViewer`, 판 가장자리에서 멈춘다 — `_keepOnBoard`).
- 헤더는 솔로와 같다(`game/game_header.dart` 공용: 확대·얼굴·깃발). 첫 칸이 열려 있으니 항상 깃발 모드로 시작. 얼굴은 손댄 판이면 묻고 다시 시작. 힌트는 사용자 요청으로 뺐다.
- 홈 카드는 디버그·프로필 빌드와 `--dart-define=PICTURE_TRIAL=true` 빌드에서만 보인다(스토어용 릴리스에는 없음). TestFlight 시험판은 ExportOptions `testFlightInternalTestingOnly=true`로 올려 심사에 못 넣게 한다.
- `modes/picture_puzzle.dart`(규칙·추리 풀이기, Flutter 비의존) · `picture_screen.dart`(번호 고르기·게임) · `picture_stages.dart`(**생성 파일**, 직접 고치지 말 것).
- 판 추가: `tool/make_pictures.dart`의 `drawings`에 `#`/`.` 그림을 넣고(17번부터 다시 작은 판부터) `dart run tool/make_pictures.dart`. 그림은 그대로 두고 시작 칸(가장 넓은 배경)과 지뢰 숫자 자리를 찾는다(이름과 그림이 같은 판은 다시 만들지 않는다 — 다시 만들려면 `picture_stages.dart`에서 그 판을 지우고 돌린다. 어려운 판 네 개에 약 30분, 씨앗이 고정이라 결과는 늘 같다. `test/picture_test.dart`가 풀리는지, 검은 칸 = 지뢰인지, 6~16번에 뺄 수 있는 숫자가 없는지, 17번부터 가정하는 자리가 10군데 이상인지 검증). 화면 테스트는 `test/picture_screen_test.dart`. 지금 그림 22장은 모두 직접 그린 것 — 인터넷 퍼즐·사진을 쓰려면 라이선스가 확실해야 한다.
- 칸이 20px보다 작은 판은 시작 칸을 확대해서 연다(`_focusOn`). 깬 판은 `LocalStore.clearedPictures`(키 `picture.cleared`, `PictureStage.id`로 저장 — 이름을 바꾸면 기록이 끊긴다). 클라우드 백업에는 없음.
- 이어하기: 한 수마다 `picture.save.<이름>`에 저장(`PictureGame.toJson/restore`), 다시 들어오면 이어하기/처음부터를 묻는다. 판의 생김새를 같이 적어, 업데이트로 판이 바뀌면 옛 저장은 무시하고 그 판을 열 때 지운다.

## 환경설정 · 내 정보 — 이식됨
- 환경설정: `settings/settings_screen.dart` — 화면 테마(시스템/라이트/다크) + 색상 테마 갤러리(구매/적용) + 게임 햅틱 2종 on/off(깃발 진동 기본 꺼짐) + 개인정보처리방침 링크(심사 지침상 앱 안에 필요, `InviteLink.webBase/privacy` = `../MineApp/public/privacy.html`). 테마는 `themeModeNotifier`/`colorThemeNotifier`를 `main.dart`가 구독.
- 내 정보: `profile/profile_screen.dart` — 닉네임 변경(Cupertino 알럿, 최대 16자) + 장착 칭호 배지 + 보유(코인·자동깃발) + 난이도별 솔로 기록 + **계정 섹션**(아래 참고).
- 홈 하단 내비 내 정보→ProfileScreen, 설정→SettingsScreen.

## 계정(Apple/Google 로그인) · 계정 삭제 — 이식됨
- 코드: `core/account_auth.dart`(LinkOutcome sealed + `firebaseLinkOrSignIn`=익명이면 link 승격, `credential-already-in-use`면 signIn 전환), `core/apple_auth.dart`(sign_in_with_apple, crypto nonce), `core/google_auth.dart`(google_sign_in **v7** API: `instance.initialize/authenticate`, idToken-only), `core/account_deletion.dart`(재인증+Apple revoke → 클라우드 삭제 → user.delete → 로컬 wipe → 재익명), `core/cloud_backup.dart`(users/{uid} 백업/복원). Swift Auth/* 이식.
- 백업 데이터: **Swift `UserBackupService`와 같은 users/{uid} 스키마**(`LocalStore.exportBackup/mergeBackup`) — iOS 구버전 백업도 그대로 복원. 연동/전환 모두 `CloudBackup.syncAfterLink`(머지: 기록 합집합, 같은 기기면 max·다른 기기면 합산, 칭호/테마 합집합) 후 재백업. 연동 계정이면 값 변경 시 1초 디바운스 자동 백업(`LocalStore.backupHook`). `wipeLocalData()`는 Swift처럼 **새 deviceId 발급**(설정만 유지).
- UI: ProfileScreen 계정 섹션 — 미연동이면 Apple(iOS만)·Google 버튼, 항상 "계정 삭제(회원탈퇴)"(확인 다이얼로그). 결과 토스트.
- iOS 설정: `Runner.entitlements`에 `com.apple.developer.applesignin`(Default), `Info.plist`에 Google REVERSED_CLIENT_ID URL scheme 추가. 웹 클라이언트 id는 `google_auth.dart` 상수(공개 OAuth id).
- **콘솔/수동 필요(미완)**: Firebase Auth에서 Apple·Google provider 활성화, Apple Developer의 App ID에 Sign in with Apple capability + 프로비저닝, **Android Google 로그인은 Firebase 콘솔에 릴리스/디버그 SHA-1 등록 필요**(현 google-services.json엔 type1 클라이언트 없음). iOS 번들 id 불일치 주의: firebase_options=`com.imjaehyeog.MineApp` vs Xcode=`com.imjaehyeog.mineApp`.
- 테스트: `test/backup_test.dart`(export→restore 왕복 보존).

## Firebase 보안 규칙 — 코드화(rules-as-code)
- `firestore.rules` + `firebase.json`(named DB `mineappdatabase` 타깃) + `.firebaserc`(mineapp-aabc8). 정책 A=로그인(익명 포함)만. 컬렉션: scores/touchScores/matches(+하위)=로그인 읽기·쓰기, users/{uid}=본인만, notices/mailGifts=로그인 읽기·쓰기 금지(콘솔만).
- 배포: `firebase deploy --only firestore:rules`(named DB로 나감). `--dry-run` 컴파일 확인됨. **실제 게시는 프로덕션 영향이라 사용자 확인 후 실행.** RTDB(`boards`) 규칙은 별도(미포함).

## Android 릴리스 서명 — 플러밍 이식
- `android/app/build.gradle.kts`: `key.properties`(gitignore됨) 있으면 릴리스 키, 없으면 디버그 폴백. `android/key.properties.example` 템플릿 + keytool 명령 포함. **키스토어 생성/비밀번호는 사용자 수동.**

## 가이드 — 이식됨
- `guide/guide_screen.dart` — Swift TutorialView 이식. 상단 탭 3개(튜토리얼/공략/멀티) + PageView 스와이프. 순수 정적 콘텐츠(로직 없음), 텍스트는 원본 그대로.
- 튜토리얼: 게임 목표 카드 + 기본 조작 + 화면 버튼·표시. 공략: 색 범례(지뢰=빨강·안전=초록) + 패턴 6종(①②③·1-2-1·1-2-2-1·1-1), 각 카드에 미니보드 일러스트(`_TutoBoard`, 숫자색은 `minesweeperNumberColor` 재사용). 멀티: 시작 방법 3종 + 게임별 규칙 카드 3종(지뢰찾기/보물찾기/너에게 닿기를).
- 홈 하단 내비 가이드→GuideScreen.

## 알림(공지) — 이식됨
- `notice/notice.dart`(Notice + NoticeService, Firestore `notices` 읽기, named DB, isActive==true + 클라 정렬=고정 먼저·최신순) + `notice/notice_screen.dart`(목록·고정 배지·빈 상태). Swift NoticeView/Notice 이식.
- 홈 종(bell)→NoticeScreen. 안 읽음 점: 홈 initState에서 공지 조회 후 `LocalStore.noticeLastSeen`보다 새 공지가 있으면 표시, 목록 열면 최신 시각 저장(markNoticesSeen)+점 끔.
- 콜드런치 공지 팝업(`notice_popup.dart`, "오늘은 그만 보기") 이식됨 — 홈 initState에서 1회.

## 일일 도전과제 — 이식됨
- 카탈로그: `progression/daily.dart`(DailyChallenge 풀 5종 + 결정적 `forDay`=날짜+kind FNV-1a 해시로 하루 3개, `Daily.bump/state/claim`). Swift DailyChallenge 이식.
- 저장: `LocalStore`(daily.day/progress(JSON)/claimed, 자정 롤오버 `_rollOverDailyIfNeeded`, `todayKey()` 공개=공지와 공용). 보상 수령=`addCoins`.
- 노출: 업적 화면 도전과제 탭 **상단** "오늘의 도전과제"(진행바·받기 버튼). 아래는 기존 장기 업적.
- 이벤트 배선(오늘 뽑힌 kind만 누적): 솔로 클리어→clears, 대전 승→raceWins, 황금지뢰→golden, 뽑기→draws(단일1·×3은 3), 협동 성공→touch. game_screen/versus_screen/shop_logic/coop_controller에서 `Daily.bump`.
- 테스트: `test/daily_test.dart`(forDay 결정성·회전, bump 가드, claim 1회).

## 봇과 대전 — 이식됨(지뢰찾기: 스피드·지뢰 대결·합동)
- `multiplayer/bot_match_service.dart`(MatchService 구현). Swift BotMatchService 이식.
  - 공통 두뇌 `multiplayer/bot_solver.dart`(BotSolver): 정답을 안 보고 열린 숫자만으로 추론(단일 규칙 + 부분집합 규칙=1-2-1 등), 막히면 경계 배치 열거로 가장 안전한 칸을 찍음. 테스트 `test/bot_solver_test.dart`.
  - 스피드: 봇이 같은 시드 자기 보드를 직접 풂(`_speedStep`, 생각 시간 `_speedThink`=초급4·중급3.5·고급3·최고급2.5초(×0.75~1.6) → 평균 완주 초급≈1분15초·중급≈5분30초·고급≈12분50초·최고급≈20분, 실측은 bot_solver_test가 출력). **찍을 땐 항상 안전칸(`_safeGuess`) — 스피드 봇은 탈락하지 않음**(사용자 요청). 대신 찍는 수는 7~10초 더 망설임.
  - 지뢰 대결: 봇이 같은 시드 보드의 미러(GameModel)를 직접 플레이 — BotSolver로 추론, 확정 지뢰는 flagBias 확률로 차지, 막히면 찍음(지뢰면 감점). onRemoteBoard로 사람 화면 공유 보드에 반영, 사람 동작은 pushReveal/pushFlag로 봇 미러에 반영. turnInterval+paceMultiplier(후반 감속)로 난이도 조절.
  - 합동: 봇 파트너가 확정 안전칸만 열고 확정 지뢰엔 깃발(추측 안 함).
- 배선: `RaceMode.bot(difficulty, rule)` → versus_screen이 BotMatchService 사용. race_controller 재대결 규칙은 Swift와 동일(host/join=같은 상대 핸드셰이크, quick/bot=leave 후 새로 find). 봇 칭호(`randomBotTitle`) 표시.
- race_controller에 Swift 자리비움(AFK) 항복 이식: 30초 무조작 경고 배너, 120초면 패배 기록 후 나감. 백그라운드 시간은 제외. 대전 전적·황금지뢰 보상은 컨트롤러가 기록.

## 초대 딥링크
- `mineapp://join?g=mine|treasure|touch&c=코드` (iOS CFBundleURLSchemes·Android intent-filter 등록, `app_links`). 홈이 받아 해당 방 참가 화면으로 이동. 공유 문구/링크는 `InviteLink.webURL`(Firebase Hosting `/j` 랜딩, Swift와 동일) + `share_plus`.

## 연습 보드(첫 진입 온보딩)
- `guide/practice.dart` — 게임별(솔로·지뢰찾기·보물찾기·너에게 닿기를) 단계형 연습 보드. 자동으로 띄우지 않고 홈 솔로 카드/멀티 게임 탭의 `?` 버튼(`openPractice`)으로만 연다. 게임 진입은 `pushGame`(멀티 메뉴는 `replace: true`). 테스트 `test/practice_test.dart`.

## 원본에서 아직 미이식(로드맵)

Game Center(iOS 전용).

코드는 됐고 **콘솔/수동만 남은 것**: Firebase 규칙 실제 게시(위 dry-run 통과), 릴리스 키스토어 생성, Firebase Auth provider 활성화 + Apple capability/프로비저닝 + Android SHA-1 등록.
