import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../progression/title.dart';
import '../multiplayer/multiplayer.dart' show RaceResult;
import 'board.dart';
import 'score_entry.dart';
import 'theme.dart' show ColorTheme;

/// Swift `RankingStore` 이식 — 로컬 개인 기록·닉네임·재화·아이템·칭호·통계·일일 도전과제 보관.
/// 값이 바뀌면 `notifyListeners`로 알린다(홈 코인 칩·뱃지 등이 구독).
/// deviceId는 반드시 **안정적**이어야 한다(매칭에서 "방금 나간 내 방"을 남의 방으로 오인하는 걸 막음).
class LocalStore extends ChangeNotifier {
  LocalStore._(this._prefs);
  final SharedPreferences _prefs;

  static LocalStore? _instance;
  static LocalStore get shared {
    final i = _instance;
    if (i == null) {
      throw StateError('LocalStore.init()를 main에서 먼저 호출하라.');
    }
    return i;
  }

  /// 초기화 전이면 null(테스트에서 GameModel만 쓸 때).
  static LocalStore? get maybeShared => _instance;

  static Future<LocalStore> init() async {
    // 원본 Swift 앱과 같은 UserDefaults 키를 쓰려고 'flutter.' 접두사를 뗀다(getInstance 전에만 가능).
    // 이 앱은 App Store의 Swift 앱(같은 번들 ID)을 대체하므로 업데이트한 사용자의 진행이 그대로 이어진다.
    // Data·Date·Dictionary처럼 읽을 수 없는 타입은 iOS AppDelegate가 첫 실행 때 *.json/*Ms 키로 변환해 둔다.
    try {
      SharedPreferences.setPrefix('');
    } on StateError {
      // 이미 초기화됨(테스트 재진입 등) — 그대로 쓴다.
    }
    final prefs = await SharedPreferences.getInstance();
    final store = LocalStore._(prefs);
    _instance = store;
    store._returnPaidTheme();
    store._load();
    return store;
  }

  /// 2026-10-07~12-31 빌드에서는 테마를 사도 코인만 빠지고 가진 테마에 저장되지 않았다.
  /// 그때 사서 지금 쓰고 있는 테마를 돌려준다. [wipeLocalData]도 부르는 [_load]에는 넣지 말 것.
  void _returnPaidTheme() {
    final id = colorThemeId;
    if (ownsTheme(id) || !ColorTheme.all.any((t) => t.id == id)) return;
    _prefs.setStringList(_kOwnedThemes, [...ownedThemeIds, id]);
  }

  /// 연동 계정이면 클라우드 백업을 요청하는 훅(main에서 CloudBackup에 연결). 테스트에선 null.
  static void Function()? backupHook;

  /// 닉네임·칭호가 바뀌면 온라인 랭킹에 올라간 이름도 고치는 훅(main에서 연결). 테스트에선 null.
  static void Function()? profileHook;

  /// 갓 해금한 칭호(축하 배너용). 앱 루트가 구독해 잠깐 띄우고 null로 되돌린다.
  final ValueNotifier<Title?> pendingUnlockToast = ValueNotifier(null);

  // ── 키 ──
  static const _kDeviceId = 'ranking.deviceId';
  static const _kNickname = 'ranking.nickname';
  static const _kNicknameSetByUser = 'ranking.nicknameSetByUser';
  static const _kLastSyncedDeviceId = 'ranking.lastSyncedDeviceId';
  static const _kRecords = 'ranking.localRecords.json'; // Swift Data → AppDelegate가 JSON 문자열로 변환
    static const _kOwnedFlags = 'shop.ownedFlags';
  static const _kStarterFlags = 'shop.starterFlagsGranted';
  static const _kOwnedRadars = 'shop.ownedRadars';
  static const _kStarterRadars = 'shop.starterRadarsGranted';
  static const _kOwnedMegaphones = 'shop.ownedMegaphones';
  static const _kStarterMegaphones = 'shop.starterMegaphonesGranted';
  static const _kCoins = 'shop.coins';
  static const _kAdsRemoved = 'shop.adsRemoved'; // 인앱 결제 '광고 제거'(비소모성) — StoreKit 복원으로 다시 채워짐
  static const _kStartGranted = 'shop.startGranted';
  static const _kAdRewardDay = 'shop.adRewardDay';
  static const _kAdsWatchedToday = 'shop.adsWatchedToday';
  static const _kClearedPictures = 'picture.cleared';
  static const _kOwnedThemes = 'shop.ownedThemes';
  static const _kThemeMode = 'settings.themeMode';
  static const _kColorTheme = 'settings.colorTheme';
  static const _kVersusRule = 'settings.versusRule';
  static const _kVersusDifficulty = 'settings.versusDifficulty';
  static const _kHaptics = 'settings.haptics';
  static const _kFlagHaptics = 'settings.flagHaptics';
  static const _kNoticeLastSeen = 'notice.lastSeenMs'; // Swift Date → AppDelegate가 epoch ms로 변환
  static const _kDailyDay = 'daily.day';
  static const _kDailyProgress = 'daily.progress.json'; // Swift Dictionary → AppDelegate가 JSON 문자열로 변환
  static const _kDailyClaimed = 'daily.claimed'; // [String]
  static const _kRaceWins = 'ranking.raceWins';
  static const _kRaceLosses = 'ranking.raceLosses';
  static const _kRaceDraws = 'ranking.raceDraws';
  static const _kTouchBest = 'ranking.touchBest';
  static const _kCurStreak = 'stats.currentWinStreak';
  static const _kBestStreak = 'stats.bestWinStreak';
  static const _kGachaDraws = 'stats.gachaDraws';
  static const _kJackpots = 'stats.gachaJackpots';
  static const _kGoldenMines = 'stats.goldenMinesFound';
  static const _kNoItemExpert = 'stats.noItemExpertClears';
  static const _kNoItemUltimate = 'stats.noItemUltimateClears';
  static const _kTouchClears = 'stats.touchClears';
  static const _kOwnedTitles = 'titles.unlocked';
  static const _kEquippedTitleId = 'titles.equipped'; // "" = 미착용
  static const _kBestPrefix = 'best_'; // 판 코드별 최고 기록

  /// 첫 실행 시작 지급 — Swift와 동일(코인 100, 자동깃발 10, 확성기 5, 레이더 5).
  static const startingCoins = 100;
  static const startingFlags = 10;
  static const startingMegaphones = 5;
  static const startingRadars = 5;

  /// 상점 상수 — 룰렛은 한 번에 3개, 아이템은 하나씩 산다.
  static const spinCost = 100;
  static const itemCost = 50;
  static const adRewardCoins = 30;
  static const dailyAdLimit = 5;
  static const goldenMineReward = 10;
  static const themeCost = 1000;

  /// 멀티 보상 코인 — 대전·보물찾기 승리/무승부/패배, 협동 성공. 봇 상대는 절반.
  static const multiWinReward = 20;
  static const multiDrawReward = 10;
  static const multiLoseReward = 10;
  static const coopClearReward = 30;

  List<ScoreEntry> _records = [];

  void _load() {
    if (_prefs.getString(_kDeviceId) == null) {
      _prefs.setString(_kDeviceId, _newDeviceId());
    }
    if (_prefs.getString(_kNickname) == null) {
      _prefs.setString(_kNickname, randomName());
    }
    // 시작 재화 1회 지급 — Swift와 같은 '지급 여부' 플래그로 판단(기존 Swift 사용자는 이미 true).
    if (!(_prefs.getBool(_kStartGranted) ?? false)) {
      _prefs.setInt(_kCoins, startingCoins);
      _prefs.setBool(_kStartGranted, true);
    }
    void starter(String flag, String key, int amount) {
      if (_prefs.getBool(flag) ?? false) return;
      _prefs.setInt(key, (_prefs.getInt(key) ?? 0) + amount);
      _prefs.setBool(flag, true);
    }

    starter(_kStarterFlags, _kOwnedFlags, startingFlags);
    starter(_kStarterMegaphones, _kOwnedMegaphones, startingMegaphones);
    starter(_kStarterRadars, _kOwnedRadars, startingRadars);
    _records = _decodeRecords(_prefs.getString(_kRecords));
    // 기존 통계로 이미 충족된 업적을 조용히 해금(배너 없이).
    refreshAchievements(announce: false);
  }

  static String _newDeviceId() {
    final r = Random.secure();
    String hex(int n) =>
        List.generate(n, (_) => r.nextInt(16).toRadixString(16)).join();
    return '${hex(8)}-${hex(4)}-${hex(4)}-${hex(4)}-${hex(12)}'.toUpperCase();
  }

  static String randomName() {
    const bases = ['지뢰왕', '폭탄해체가', '깃발장인', '마인스위퍼', '스피드러너', '9초컷'];
    final r = Random();
    return '${bases[r.nextInt(bases.length)]}${10 + r.nextInt(90)}';
  }

  void _changed({bool backup = true}) {
    if (backup) backupHook?.call();
    notifyListeners();
  }

  // ── 기기·닉네임 ──
  String get deviceId => _prefs.getString(_kDeviceId)!;

  String get nickname => _prefs.getString(_kNickname) ?? '';
  set nickname(String v) {
    _prefs.setString(_kNickname, v);
    _prefs.setBool(_kNicknameSetByUser, true);
    profileHook?.call();
    _changed();
  }

  bool get nicknameSetByUser => _prefs.getBool(_kNicknameSetByUser) ?? false;
  String get lastSyncedDeviceId => _prefs.getString(_kLastSyncedDeviceId) ?? '';
  set lastSyncedDeviceId(String v) => _prefs.setString(_kLastSyncedDeviceId, v);

  // ── 환경설정 ──
  String get themeMode => _prefs.getString(_kThemeMode) ?? 'system';
  set themeMode(String v) => _prefs.setString(_kThemeMode, v);

  /// 멀티 메뉴에서 마지막으로 고른 종류·난이도(enum 이름).
  String get versusRule => _prefs.getString(_kVersusRule) ?? '';
  set versusRule(String v) => _prefs.setString(_kVersusRule, v);
  String get versusDifficulty => _prefs.getString(_kVersusDifficulty) ?? '';
  set versusDifficulty(String v) => _prefs.setString(_kVersusDifficulty, v);

  /// 적용 중인 색상 테마(스킨) id. 기본 classic.
  String get colorThemeId => _prefs.getString(_kColorTheme) ?? 'classic';
  set colorThemeId(String v) => _prefs.setString(_kColorTheme, v);

  bool get hapticsEnabled => _prefs.getBool(_kHaptics) ?? true;
  set hapticsEnabled(bool v) => _prefs.setBool(_kHaptics, v);

  /// 깃발 진동은 기본 꺼짐(Swift와 동일).
  bool get flagHapticsEnabled => _prefs.getBool(_kFlagHaptics) ?? false;
  set flagHapticsEnabled(bool v) => _prefs.setBool(_kFlagHaptics, v);

  // ── 공지 ──
  DateTime get noticeLastSeen =>
      DateTime.fromMillisecondsSinceEpoch(_prefs.getInt(_kNoticeLastSeen) ?? 0);
  void markNoticesSeen(DateTime newest) =>
      _prefs.setInt(_kNoticeLastSeen, newest.millisecondsSinceEpoch);

  /// 기기 로컬 시간 기준 오늘 날짜 키("yyyy-MM-dd"). 공지·일일·광고 롤오버 공용.
  static String todayKey() {
    final n = DateTime.now();
    return '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }

  bool isNoticeDismissedToday(String id) =>
      _prefs.getString('notice.dismissedToday.$id') == todayKey();
  void dismissNoticeForToday(String id) =>
      _prefs.setString('notice.dismissedToday.$id', todayKey());

  // ── 일일 도전과제(저장만; 카탈로그는 progression/daily.dart) ──
  void _rollOverDailyIfNeeded() {
    if (_prefs.getString(_kDailyDay) == todayKey()) return;
    _prefs.setString(_kDailyDay, todayKey());
    _prefs.remove(_kDailyProgress);
    _prefs.remove(_kDailyClaimed);
  }

  Map<String, int> _dailyProgressMap() {
    final s = _prefs.getString(_kDailyProgress);
    if (s == null || s.isEmpty) return {};
    try {
      final m = jsonDecode(s) as Map<String, dynamic>;
      return m.map((k, v) => MapEntry(k, (v as num).toInt()));
    } catch (_) {
      return {};
    }
  }

  int dailyProgress(String kind) {
    _rollOverDailyIfNeeded();
    return _dailyProgressMap()[kind] ?? 0;
  }

  void bumpDaily(String kind, int amount) {
    _rollOverDailyIfNeeded();
    final m = _dailyProgressMap();
    m[kind] = (m[kind] ?? 0) + amount;
    _prefs.setString(_kDailyProgress, jsonEncode(m));
    _changed(backup: false);
  }

  Set<String> _dailyClaimedSet() =>
      {...?_prefs.getStringList(_kDailyClaimed)};

  bool isDailyClaimed(String kind) {
    _rollOverDailyIfNeeded();
    return _dailyClaimedSet().contains(kind);
  }

  void markDailyClaimed(String kind) {
    _rollOverDailyIfNeeded();
    final set = _dailyClaimedSet()..add(kind);
    _prefs.setStringList(_kDailyClaimed, set.toList());
    _changed(backup: false);
  }

  // ── 아이템 인벤토리 ──
  int get ownedFlags => _prefs.getInt(_kOwnedFlags) ?? 0;
  int get ownedRadars => _prefs.getInt(_kOwnedRadars) ?? 0;
  int get ownedMegaphones => _prefs.getInt(_kOwnedMegaphones) ?? 0;

  bool _consume(String key) {
    final v = _prefs.getInt(key) ?? 0;
    if (v <= 0) return false;
    _prefs.setInt(key, v - 1);
    _changed();
    return true;
  }

  bool consumeFlag() => _consume(_kOwnedFlags);
  bool consumeRadar() => _consume(_kOwnedRadars);
  bool consumeMegaphone() => _consume(_kOwnedMegaphones);

  void _add(String key, int n, {bool notify = true}) {
    if (n <= 0) return;
    _prefs.setInt(key, (_prefs.getInt(key) ?? 0) + n);
    if (notify) _changed();
  }

  void addFlags(int n) => _add(_kOwnedFlags, n);
  void addRadars(int n) => _add(_kOwnedRadars, n);
  void addMegaphones(int n) => _add(_kOwnedMegaphones, n);

  // ── 코인 ──
  int get coins => _prefs.getInt(_kCoins) ?? 0;

  /// 코인을 쓴다. 잔액 부족이면 false(차감 안 함).
  bool spendCoins(int amount) {
    if (amount <= 0 || coins < amount) return false;
    _prefs.setInt(_kCoins, coins - amount);
    _changed();
    return true;
  }

  void addCoins(int amount) {
    if (amount <= 0) return;
    _prefs.setInt(_kCoins, coins + amount);
    refreshAchievements(); // 코인 보유 칭호
    _changed();
  }

  /// 마지막 전면 광고 뒤로 끝난 판 수.
  int get gamesSinceAd => _prefs.getInt('ads.gamesSinceAd') ?? 0;
  set gamesSinceAd(int v) => _prefs.setInt('ads.gamesSinceAd', v);

  /// '광고 제거' 구매 여부 — 배너·전면 광고를 끈다(보상형 광고는 사용자가 고르는 것이라 그대로).
  bool get adsRemoved => _prefs.getBool(_kAdsRemoved) ?? false;
  set adsRemoved(bool v) {
    if (v == adsRemoved) return;
    _prefs.setBool(_kAdsRemoved, v);
    _changed();
  }

  /// 솔로 클리어 보상(난이도별 코인).
  static int clearReward(Difficulty d) => switch (d) {
        Difficulty.beginner => 5,
        Difficulty.intermediate => 15,
        Difficulty.expert => 30,
        Difficulty.ultimate => 60,
      };

  /// 솔로 클리어 보상 지급 — 지급한 코인 수를 돌려준다.
  int awardClearReward(Difficulty d) {
    final reward = clearReward(d);
    addCoins(reward);
    return reward;
  }

  /// 황금지뢰 1개 발견 보상 지급(+ 누적 카운터·일일·업적 갱신).
  void awardGoldenMine() {
    _prefs.setInt(_kCoins, coins + goldenMineReward);
    _prefs.setInt(_kGoldenMines, goldenMinesFound + 1);
    _bumpDailyKind('golden');
    refreshAchievements();
    _changed();
  }

  // ── 광고 보상(하루 한도) ──
  int get adsWatchedToday {
    if (_prefs.getString(_kAdRewardDay) != todayKey()) return 0;
    return _prefs.getInt(_kAdsWatchedToday) ?? 0;
  }

  int get remainingRewardedAds => max(0, dailyAdLimit - adsWatchedToday);

  /// 보상형 광고 1회 시청분 지급. 한도 소진이면 null.
  int? claimRewardedAd() {
    final watched = adsWatchedToday; // 날짜 리셋 반영된 값
    if (watched >= dailyAdLimit) return null;
    _prefs.setString(_kAdRewardDay, todayKey());
    _prefs.setInt(_kAdsWatchedToday, watched + 1);
    addCoins(adRewardCoins);
    return adRewardCoins;
  }

  // ── 솔로 기록(난이도별 최근 50개) ──
  List<ScoreEntry> get localRecords => List.unmodifiable(_records);

  static List<ScoreEntry> _decodeRecords(String? s) {
    if (s == null || s.isEmpty) return [];
    try {
      final list = jsonDecode(s) as List;
      return [
        for (final m in list)
          if (m is Map<String, dynamic>) ?ScoreEntry.fromLocalJson(m),
      ];
    } catch (_) {
      return [];
    }
  }

  void _persistRecords() => _prefs.setString(
      _kRecords, jsonEncode([for (final e in _records) e.toLocalJson()]));

  void _trim() {
    final kept = <ScoreEntry>[];
    for (final d in Difficulty.values) {
      final list = _records.where((e) => e.difficulty == d.label).toList()
        ..sort((a, b) => b.date.compareTo(a.date));
      final recent = list.take(50).toList();
      kept.addAll(recent);
      // 최고 기록은 50판이 지나도 남긴다(사라지면 더 느린 기록이 신기록으로 랭킹에 올라간다).
      if (list.length > 50) {
        final best = list.reduce((a, b) => b.timeSec < a.timeSec ? b : a);
        if (!recent.contains(best)) kept.add(best);
      }
    }
    _records = kept;
  }

  /// 난이도별 내 최고 기록(초). 없으면 null.
  int? soloBest(Difficulty d) {
    int? best;
    for (final e in _records) {
      if (e.difficulty == d.label && (best == null || e.timeSec < best)) {
        best = e.timeSec;
      }
    }
    return best;
  }

  /// 난이도별 내 클리어 횟수. 기록은 최근 50개만 남으므로 누적 카운터를 따로 둔다
  /// (카운터가 없던 예전 데이터는 남아 있는 기록 수에서 이어 센다).
  int soloClearCount(Difficulty d) => max(
      _prefs.getInt(_soloClearsKey(d)) ?? 0,
      _records.where((e) => e.difficulty == d.label).length);
  static String _soloClearsKey(Difficulty d) => 'stats.soloClears.${d.code}';

  /// 난이도별 내 최근 기록(최신순).
  List<ScoreEntry> recentLocal(Difficulty d, {int limit = 10}) {
    final list = _records.where((e) => e.difficulty == d.label).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return list.take(limit).toList();
  }

  /// 솔로 클리어 1건 기록. 개인 신기록이면 true.
  /// (온라인 제출은 호출부에서 신기록일 때만 — RankingService 의존을 피하려고 분리)
  bool recordSolo(Difficulty d, int timeSec) {
    final prev = soloBest(d);
    final isBest = prev == null || timeSec < prev;
    _prefs.setInt(_soloClearsKey(d), soloClearCount(d) + 1);
    _records.add(ScoreEntry(
        name: nickname,
        difficulty: d.label,
        timeSec: timeSec,
        deviceId: deviceId,
        title: equippedTitleName));
    _trim();
    _persistRecords();
    _bumpDailyKind('clears');
    refreshAchievements();
    _changed();
    return isBest;
  }

  /// 아이템 없이 고급/최고급 솔로 클리어 — 무결점 칭호 판정용 카운터.
  void recordNoItemHardClear(Difficulty d) {
    if (d == Difficulty.expert) {
      _prefs.setInt(_kNoItemExpert, noItemExpertClears + 1);
    } else if (d == Difficulty.ultimate) {
      _prefs.setInt(_kNoItemUltimate, noItemUltimateClears + 1);
    } else {
      return;
    }
    refreshAchievements();
    _changed();
  }

  // ── 판 코드별 최고 기록(같은 판 재도전용) ──
  int? bestTimeForCode(String code) {
    final v = _prefs.getInt('$_kBestPrefix$code') ?? 0;
    return v > 0 ? v : null;
  }

  void recordCodeBest(String code, int sec) {
    final prev = _prefs.getInt('$_kBestPrefix$code') ?? 0;
    if (prev == 0 || sec < prev) _prefs.setInt('$_kBestPrefix$code', sec);
  }

  // ── 솔로 이어하기 스냅샷 ──
  static const _kResume = 'solo.resume.snapshot.json'; // Swift Data → AppDelegate가 JSON 문자열로 변환
  String? get soloResumeJson => _prefs.getString(_kResume);
  void saveSoloResume(String json) => _prefs.setString(_kResume, json);
  void clearSoloResume() => _prefs.remove(_kResume);

  // ── 대전 전적 ──
  int get raceWins => _prefs.getInt(_kRaceWins) ?? 0;
  int get raceLosses => _prefs.getInt(_kRaceLosses) ?? 0;
  int get raceDraws => _prefs.getInt(_kRaceDraws) ?? 0;
  int get raceTotal => raceWins + raceLosses + raceDraws;
  int get raceWinRate {
    final decided = raceWins + raceLosses;
    if (decided == 0) return 0;
    return (raceWins / decided * 100).round();
  }

  /// 대전 한 판 결과 기록. 승리는 연승을 올리고 최고 연승을 갱신(패배는 연승 리셋, 무승부는 유지).
  void recordRace(RaceResult r) {
    switch (r) {
      case RaceResult.win:
        _prefs.setInt(_kRaceWins, raceWins + 1);
        final streak = currentWinStreak + 1;
        _prefs.setInt(_kCurStreak, streak);
        if (streak > bestWinStreak) _prefs.setInt(_kBestStreak, streak);
        _bumpDailyKind('raceWins');
      case RaceResult.lose:
        _prefs.setInt(_kRaceLosses, raceLosses + 1);
        _prefs.setInt(_kCurStreak, 0);
      case RaceResult.draw:
        _prefs.setInt(_kRaceDraws, raceDraws + 1);
    }
    refreshAchievements();
    _changed();
  }

  /// 멀티 한 판 보상 지급 — 지급한 코인 수를 돌려준다(협동 실패는 0).
  int awardMultiReward(RaceResult r, {bool coop = false, bool bot = false}) {
    final base = switch (r) {
      RaceResult.win => coop ? coopClearReward : multiWinReward,
      RaceResult.draw => multiDrawReward,
      RaceResult.lose => coop ? 0 : multiLoseReward,
    };
    final reward = bot ? base ~/ 2 : base;
    if (reward > 0) addCoins(reward);
    return reward;
  }

  void recordRaceWin() => recordRace(RaceResult.win);
  void recordRaceLoss() => recordRace(RaceResult.lose);
  void recordRaceDraw() => recordRace(RaceResult.draw);

  // ── 협동("너에게 닿기를") 기록 ──
  int? get touchBest {
    final v = _prefs.getInt(_kTouchBest) ?? 0;
    return v > 0 ? v : null;
  }

  int get touchClears => _prefs.getInt(_kTouchClears) ?? 0;

  /// 협동 한 판 성공 기록 — 성공 횟수 누적 + 로컬 최고 갱신. 새 최고면 true.
  bool recordTouch(int timeSec) {
    if (timeSec <= 0) return false;
    _prefs.setInt(_kTouchClears, touchClears + 1);
    _bumpDailyKind('touch');
    final best = touchBest;
    final isBest = best == null || timeSec < best;
    if (isBest) _prefs.setInt(_kTouchBest, timeSec);
    refreshAchievements();
    _changed();
    return isBest;
  }

  // ── 업적용 통계 ──
  int get currentWinStreak => _prefs.getInt(_kCurStreak) ?? 0;
  int get bestWinStreak => _prefs.getInt(_kBestStreak) ?? 0;
  int get gachaDraws => _prefs.getInt(_kGachaDraws) ?? 0;
  int get gachaJackpots => _prefs.getInt(_kJackpots) ?? 0;
  int get goldenMinesFound => _prefs.getInt(_kGoldenMines) ?? 0;
  int get noItemExpertClears => _prefs.getInt(_kNoItemExpert) ?? 0;
  int get noItemUltimateClears => _prefs.getInt(_kNoItemUltimate) ?? 0;

  void addGachaDraws(int n) {
    _prefs.setInt(_kGachaDraws, gachaDraws + n);
    _changed();
  }

  void addJackpot() {
    _prefs.setInt(_kJackpots, gachaJackpots + 1);
    _changed();
  }

  void _bumpDailyKind(String kind, [int by = 1]) {
    // 순환 import를 피하려고 progression/daily.dart의 forDay를 여기서 직접 부르지 않는다.
    final today = DailyPool.forDayKinds(todayKey());
    if (!today.contains(kind)) return;
    bumpDaily(kind, by);
  }

  // ── 우편(수령 여부) ──
  bool isMailClaimed(String id) => _prefs.getBool('mail.claimed.$id') ?? false;
  void markMailClaimed(String id) {
    _prefs.setBool('mail.claimed.$id', true);
    notifyListeners();
  }

  /// 우편 보상 일괄 지급(하나라도 지급되면 마지막에 한 번만 알림/백업).
  void grantMailReward(
      {int coins = 0, int flags = 0, int megaphones = 0, int radars = 0}) {
    var changed = false;
    if (coins > 0) {
      _prefs.setInt(_kCoins, this.coins + coins);
      changed = true;
    }
    if (flags > 0) {
      _add(_kOwnedFlags, flags, notify: false);
      changed = true;
    }
    if (megaphones > 0) {
      _add(_kOwnedMegaphones, megaphones, notify: false);
      changed = true;
    }
    if (radars > 0) {
      _add(_kOwnedRadars, radars, notify: false);
      changed = true;
    }
    if (changed) _changed();
  }

  // ── 색상 테마(스킨) 보유 ──
  Set<String> get ownedThemeIds =>
      {'classic', ...(_prefs.getStringList(_kOwnedThemes) ?? const [])};
  bool ownsTheme(String id) => ownedThemeIds.contains(id);

  /// 색상 테마 구매 — 이미 보유/잔액 부족이면 false(차감 없음).
  bool purchaseTheme(String id) {
    if (ownsTheme(id)) return false;
    if (coins < themeCost) return false;
    _prefs.setInt(_kCoins, coins - themeCost);
    _prefs.setStringList(_kOwnedThemes, [...ownedThemeIds, id]);
    refreshAchievements();
    _changed();
    return true;
  }

  // ── 그림 지뢰찾기 ──
  /// 그림 지뢰찾기에서 깬 판의 이름(번호는 판을 더 넣으면 바뀔 수 있어 쓰지 않는다).
  Set<String> get clearedPictures =>
      {...?_prefs.getStringList(_kClearedPictures)};

  void markPictureCleared(String name) => _prefs
      .setStringList(_kClearedPictures, [...clearedPictures..add(name)]);

  /// 마지막으로 연 그림 — 번호 고르기가 이 번호를 고른 채 열린다.
  String? get lastPicture => _prefs.getString('picture.last');
  void setLastPicture(String name) => _prefs.setString('picture.last', name);

  /// 풀던 그림 지뢰찾기 판(JSON). 없으면 null.
  String? pictureSave(String name) => _prefs.getString('picture.save.$name');

  void setPictureSave(String name, String? json) => json == null
      ? _prefs.remove('picture.save.$name')
      : _prefs.setString('picture.save.$name', json);

  // ── 칭호(보유/장착) ──
  Set<String> get ownedTitleIds {
    final list = _prefs.getStringList(_kOwnedTitles) ?? const [];
    return {...Title.starterIds, ...list}; // 스타터는 항상 보유
  }

  bool isTitleOwned(String id) => ownedTitleIds.contains(id);

  /// 칭호 해금(중복 무시). 새로 해금됐으면 true.
  bool unlockTitle(String id) {
    if (isTitleOwned(id)) return false;
    final list = _prefs.getStringList(_kOwnedTitles) ?? <String>[];
    list.add(id);
    _prefs.setStringList(_kOwnedTitles, list);
    return true;
  }

  /// 장착 칭호 id(보유 중일 때만). 미착용이면 null.
  String? get equippedTitleId {
    final id = _prefs.getString(_kEquippedTitleId) ?? '';
    if (id.isEmpty || !isTitleOwned(id)) return null;
    return id;
  }

  Title? get equippedTitle {
    final id = equippedTitleId;
    return id == null ? null : Title.byId(id);
  }

  /// 멀티/랭킹으로 전송할 장착 칭호 이름. 미착용이면 "".
  String get equippedTitleName => equippedTitle?.name ?? '';

  /// 칭호 장착(null이면 해제). 보유하지 않은 칭호는 무시.
  void equip(String? id) {
    if (id != null && !isTitleOwned(id)) return;
    _prefs.setString(_kEquippedTitleId, id ?? '');
    profileHook?.call();
    _changed();
  }

  /// (호환) 칭호 장착 — 이름은 카탈로그에서 복원하므로 무시한다.
  void equipTitle(String id, [String? _]) => equip(id);

  /// 구매형 칭호를 코인으로 산다. 사면 곧바로 장착. 불가면 false(차감 없음).
  bool purchaseTitle(String id) {
    final t = Title.byId(id);
    final cost = t?.purchaseCost;
    if (t == null || cost == null || isTitleOwned(id)) return false;
    if (coins < cost) return false;
    _prefs.setInt(_kCoins, coins - cost);
    unlockTitle(id);
    equip(id);
    return true;
  }

  /// 업적형 칭호를 전부 재평가해 새로 충족된 것을 해금한다. 새로 해금한 칭호 목록을 돌려준다.
  /// - announce: true면 가장 높은 희귀도 1개를 `pendingUnlockToast`에 실어 축하 배너를 띄운다.
  List<Title> refreshAchievements({bool announce = true}) {
    final newly = <Title>[];
    for (final t in Title.achievements) {
      if (isTitleOwned(t.id)) continue;
      final g = t.source.goal;
      if (g != null && goalProgress(g).done) {
        unlockTitle(t.id);
        newly.add(t);
      }
    }
    if (newly.isEmpty) return const [];
    // 미착용 상태면 갓 얻은 칭호를 자동 장착(첫 보람).
    if ((_prefs.getString(_kEquippedTitleId) ?? '').isEmpty) {
      _prefs.setString(_kEquippedTitleId, newly.first.id);
      profileHook?.call();
    }
    if (announce) announceUnlocks(newly);
    _changed();
    return newly;
  }

  /// 새로 얻은 칭호 가운데 가장 귀한 것 하나를 축하 배너로 알린다.
  void announceUnlocks(List<Title> titles) {
    if (titles.isEmpty) return;
    pendingUnlockToast.value =
        titles.reduce((a, b) => b.rarity.index > a.rarity.index ? b : a);
  }

  // ── 인앱 결제 지급 내역 ──
  /// 이미 지급한 거래면 false. StoreKit은 완료 처리 전 종료·환불 때 같은 거래를 다시 보내므로
  /// 거래 ID로 한 번만 지급한다. 계정 삭제 후에도 유지(wipe 대상 접두사 아님).
  bool markPurchaseDelivered(String id) {
    final done = _prefs.getStringList('iap.delivered') ?? const [];
    if (done.contains(id)) return false;
    _prefs.setStringList('iap.delivered', [...done, id]);
    return true;
  }

  /// 지금까지의 지급이 기기에 저장될 때까지 기다린다(쓰기는 순서대로 끝난다). 저장 못 했으면 false.
  Future<bool> flushCoins() => _prefs.setInt(_kCoins, coins);

  /// 연동했지만 클라우드 기록을 아직 못 읽어 온 상태 — 이때 백업하면 클라우드 기록을 덮어쓴다.
  bool get mergePending => _prefs.getBool('ranking.mergePending') ?? false;
  set mergePending(bool v) => _prefs.setBool('ranking.mergePending', v);

  // ── 클라우드 백업/복원 (Swift UserBackupService 스키마) ──

  /// users/{uid}에 저장할 페이로드 — Swift `UserBackupService.save`와 같은 필드.
  Map<String, Object> exportBackup() {
    lastSyncedDeviceId = deviceId;
    return {
      'nickname': nickname,
      'nicknameSetByUser': nicknameSetByUser,
      'records': [
        for (final e in _records)
          {
            'id': e.id,
            'name': e.name,
            'difficulty': e.difficulty,
            'timeSec': e.timeSec,
            'date': e.date.millisecondsSinceEpoch / 1000.0,
          }
      ],
      'soloClears': {for (final d in Difficulty.values) d.label: soloClearCount(d)},
      'raceWins': raceWins,
      'raceLosses': raceLosses,
      'raceDraws': raceDraws,
      'coins': coins,
      'ownedFlags': ownedFlags,
      'ownedMegaphones': ownedMegaphones,
      'ownedRadars': ownedRadars,
      'ownedThemeIDs': ownedThemeIds.toList(),
      'touchBest': touchBest ?? 0,
      'unlockedTitleIDs': ownedTitleIds.toList(),
      'equippedTitleID': equippedTitleId ?? '',
      'goldenMinesFound': goldenMinesFound,
      'gachaDraws': gachaDraws,
      'gachaJackpots': gachaJackpots,
      'bestWinStreak': bestWinStreak,
      'touchClears': touchClears,
      'noItemExpertClears': noItemExpertClears,
      'noItemUltimateClears': noItemUltimateClears,
      'lastSyncedDeviceId': deviceId,
      'schemaVersion': 1,
    };
  }

  /// 클라우드 백업을 로컬과 머지한다(Swift `RankingStore.merge` — 어느 기록도 잃지 않는 방향).
  /// - 기록: 합집합(난이도·시간·날짜초로 중복 제거)
  /// - 전적·재화·통계: 같은 기기 재로그인이면 max, 다른 기기면 합산. 최고 연승은 max.
  /// - 테마·칭호: 합집합. 협동 최고: 더 빠른 쪽. 닉네임: 사용자가 정한 쪽 우선.
  void mergeBackup(Map<String, dynamic> d, {String? suggestedName}) {
    int i(String k) => (d[k] as num?)?.toInt() ?? 0;
    List<String> strs(String k) =>
        (d[k] as List?)?.map((e) => e.toString()).toList() ?? const [];

    // 기록
    final remote = <ScoreEntry>[];
    for (final r in (d['records'] as List?) ?? const []) {
      if (r is Map) {
        final e = ScoreEntry.fromJson(Map<String, dynamic>.from(r));
        if (e != null) remote.add(e);
      }
    }
    String key(ScoreEntry e) =>
        '${e.difficulty}|${e.timeSec}|${e.date.millisecondsSinceEpoch ~/ 1000}';
    final sameDevice = (d['lastSyncedDeviceId'] as String?) == deviceId;
    final clears = d['soloClears'] as Map?;
    for (final diff in Difficulty.values) {
      final local = soloClearCount(diff);
      final cloud = (clears?[diff.label] as num?)?.toInt() ??
          remote.where((e) => e.difficulty == diff.label).length;
      _prefs.setInt(
          _soloClearsKey(diff), sameDevice ? max(local, cloud) : local + cloud);
    }
    final seen = <String>{};
    _records = [
      for (final e in [..._records, ...remote])
        if (seen.add(key(e))) e,
    ];
    _trim();
    _persistRecords();

    int m(int local, String k) => sameDevice ? max(local, i(k)) : local + i(k);
    _prefs.setInt(_kRaceWins, m(raceWins, 'raceWins'));
    _prefs.setInt(_kRaceLosses, m(raceLosses, 'raceLosses'));
    _prefs.setInt(_kRaceDraws, m(raceDraws, 'raceDraws'));
    _prefs.setInt(_kCoins, m(coins, 'coins'));
    _prefs.setInt(_kOwnedFlags, m(ownedFlags, 'ownedFlags'));
    _prefs.setInt(_kOwnedMegaphones, m(ownedMegaphones, 'ownedMegaphones'));
    _prefs.setInt(_kOwnedRadars, m(ownedRadars, 'ownedRadars'));
    _prefs.setInt(_kGoldenMines, m(goldenMinesFound, 'goldenMinesFound'));
    _prefs.setInt(_kGachaDraws, m(gachaDraws, 'gachaDraws'));
    _prefs.setInt(_kJackpots, m(gachaJackpots, 'gachaJackpots'));
    _prefs.setInt(_kTouchClears, m(touchClears, 'touchClears'));
    _prefs.setInt(_kNoItemExpert, m(noItemExpertClears, 'noItemExpertClears'));
    _prefs.setInt(
        _kNoItemUltimate, m(noItemUltimateClears, 'noItemUltimateClears'));
    _prefs.setInt(_kBestStreak, max(bestWinStreak, i('bestWinStreak')));

    _prefs.setStringList(
        _kOwnedThemes, {...ownedThemeIds, ...strs('ownedThemeIDs')}.toList());
    _prefs.setStringList(_kOwnedTitles,
        {...ownedTitleIds, ...strs('unlockedTitleIDs')}.toList());
    final rid = (d['equippedTitleID'] as String?) ?? '';
    if (equippedTitleId == null && rid.isNotEmpty && isTitleOwned(rid)) {
      _prefs.setString(_kEquippedTitleId, rid);
    }

    final rt = i('touchBest');
    if (rt > 0) _prefs.setInt(_kTouchBest, min(touchBest ?? rt, rt));

    final rName = (d['nickname'] as String?) ?? '';
    if (!nicknameSetByUser &&
        (d['nicknameSetByUser'] as bool? ?? false) &&
        rName.isNotEmpty) {
      _prefs.setString(_kNickname, rName);
      _prefs.setBool(_kNicknameSetByUser, true);
    }
    _applySuggestedName(suggestedName);
    refreshAchievements(announce: false);
    _changed(backup: false);
  }

  /// 로그인 제공자 이름을 닉네임으로 1회 반영(사용자가 아직 직접 정하지 않았을 때만).
  void _applySuggestedName(String? name) {
    if (name == null || name.trim().isEmpty || nicknameSetByUser) return;
    final n = name.trim();
    _prefs.setString(_kNickname, n.length > 16 ? n.substring(0, 16) : n);
    _prefs.setBool(_kNicknameSetByUser, true);
  }

  /// 클라우드 문서가 없을 때(첫 연동) — 제안 이름만 반영.
  void applySuggestedName(String? name) {
    _applySuggestedName(name);
    _changed(backup: false);
  }

  /// 계정 삭제 시 — 로컬의 모든 개인 데이터를 지우고 첫 실행(새 사용자) 상태로 되돌린다.
  /// 새 기기 ID를 발급해 이전 랭킹 기록과 완전히 분리한다(Swift와 동일). 설정(테마·햅틱)은 유지.
  Future<void> wipeLocalData() async {
    // prefix가 ''라 clear()는 다른 SDK가 같은 저장소에 둔 값까지 지운다 — 앱 데이터 키만 골라 지운다.
    // 설정(settings.*)·공지 읽음·연습 완료·옛 앱 변환 플래그(migration.*)는 유지한다.
    const wipe = [
      'ranking.', 'shop.', 'titles.', 'stats.', //
      'daily.', 'solo.', 'mail.', 'best_', 'picture.',
    ];
    for (final k in _prefs.getKeys().toList()) {
      if (wipe.any(k.startsWith)) await _prefs.remove(k);
    }
    // 산 테마도 지워졌으니 쓰던 테마도 되돌린다 — 남겨 두면 다음에 켤 때 [_returnPaidTheme]가 돌려준다.
    await _prefs.remove(_kColorTheme);
    _records = [];
    _load();
    notifyListeners();
  }

}

/// 일일 도전과제 풀의 kind 목록과 결정적 선택 — progression/daily.dart와 같은 규칙.
/// (LocalStore → daily.dart 순환 의존 없이 오늘 미션 여부를 판단하려고 둔 최소 복제)
class DailyPool {
  static const kinds = ['clears', 'raceWins', 'golden', 'draws', 'touch'];
  static const dailyCount = 3;

  static List<String> forDayKinds(String dayKey) {
    final ordered = [...kinds]
      ..sort((a, b) => hash(dayKey + a).compareTo(hash(dayKey + b)));
    return ordered.take(dailyCount).toList();
  }

  /// FNV-1a 32bit (UTF-8 바이트 기준 — Swift `s.utf8`과 동일).
  static int hash(String s) {
    var h = 2166136261;
    for (final b in utf8.encode(s)) {
      h = (h ^ b) & 0xFFFFFFFF;
      h = (h * 16777619) & 0xFFFFFFFF;
    }
    return h;
  }
}
