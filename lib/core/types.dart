// 세 게임 모델이 공유하는 값 타입들. Swift의 흩어진 enum/struct를 한곳에 모았다.

/// 게임 진행 상태
enum GameState { ready, playing, won, lost }

/// 깃발/칸 소유자 — 공유 보드에서 누가 꽂았는지/열었는지 구분.
enum FlagOwner { me, opponent }

/// 대전 승리 규칙.
enum RaceRule {
  speed, // 같은 보드를 더 빨리 클리어한 사람 승 (기본)
  score, // 보드가 끝났을 때 점수가 높은 사람 승 (지뢰 대결)
  coop, // 둘이 함께 풀어 클리어. 누구든 지뢰를 밟으면 함께 패배.
}

/// 서버(공유 보드)의 최신 상태 조각 — 상대 동작 수신용.
class SharedBoardState {
  // 기본값을 const []로 두면 수정 불가 리스트가 되어 .add에서 터진다(RTDB 수신부가 add로 채움).
  SharedBoardState({
    List<int>? revealed,
    List<int>? exploded,
    List<int>? myExploded,
    List<int>? myFlags,
    List<int>? oppFlags,
    List<int>? myRemoved,
    List<int>? oppRemoved,
  }) : revealed = revealed ?? [],
       exploded = exploded ?? [],
       myExploded = myExploded ?? [],
       myFlags = myFlags ?? [],
       oppFlags = oppFlags ?? [],
       myRemoved = myRemoved ?? [],
       oppRemoved = oppRemoved ?? [];
  final List<int> revealed; // 열린 안전 칸(공유)
  final List<int> exploded; // 실수로 열린 지뢰 칸(공유)
  final List<int> myExploded; // 그중 내가 터뜨린 칸(나머지는 상대가 터뜨림)
  final List<int> myFlags; // 내가 꽂은 깃발
  final List<int> oppFlags; // 상대가 꽂은 깃발
  final List<int> myRemoved; // 내가 뺀 상대 깃발(지뢰 대결) — 뺄 때마다 하나씩 쌓인다
  final List<int> oppRemoved; // 상대가 뺀 내 깃발
}

/// 가챠 아이템 — 한 판 상한(perGameCap) + 상점 표시용 메타.
enum GachaItem {
  flag(3, '자동깃발', '🚩', '숫자 주변 지뢰에 깃발을 꽂아요'),
  megaphone(2, '확성기', '📣', '너에게 닿기를에서 내 위치를 알려요'),
  radar(3, '레이더', '📡', '솔로·지뢰찾기 대전에서 숫자칸 3개를 열어요');

  const GachaItem(this.perGameCap, this.itemName, this.emoji, this.blurb);
  final int perGameCap;
  final String itemName;
  final String emoji;
  final String blurb;

  /// 균등 분포 뽑기 확률(%). 합이 100이 되도록 case 수로 나눈다.
  double get drawPercent => 100.0 / GachaItem.values.length;
}

/// 지뢰를 밟고 멈춘 시간 — 보물찾기 대전·너에게 닿기를 공통. 문구의 '3초'와 같아야 한다.
const stunDuration = Duration(seconds: 3);
