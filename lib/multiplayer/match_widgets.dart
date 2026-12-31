import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' hide Title;
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:share_plus/share_plus.dart';

import '../core/haptics.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../game/result_popup.dart';
import '../game/game_header.dart';
import '../progression/title.dart';
import '../shop/rewarded_ads.dart';
import 'multiplayer.dart';
import 'waiting_board.dart';

/// 대전·보물·협동 화면이 함께 쓰는 Swift MultiplayerView 계열 UI 조각.

/// 대전 화면 색 — Swift MultiplayerView의 meColor/oppColor/coopColor.
const kRaceMe = Color.fromRGBO(51, 140, 242, 1); // (0.20,0.55,0.95)
const kRaceOpp = Color.fromRGBO(242, 115, 77, 1); // (0.95,0.45,0.30)
const kRaceCoop = Color.fromRGBO(56, 184, 140, 1); // (0.22,0.72,0.55)

/// 초대 링크 — Swift InviteLink.webURL (Firebase Hosting 랜딩 → mineapp:// 로 앱 열기).
class InviteLink {
  static const scheme = 'mineapp';
  static const webBase = 'https://mineapp-aabc8.web.app';

  /// game: mine / treasure / touch
  static String webURL(String game, String code) => '$webBase/j?g=$game&c=$code';

  /// 들어온 URL(커스텀 스킴 또는 https)에서 (게임, 정규화된 방 코드).
  static (String game, String code)? parse(Uri uri) {
    final q = uri.queryParameters;
    final raw = q['c'] ?? q['code'];
    if (raw == null) return null;
    final code = RoomCode.normalize(raw);
    if (code.isEmpty) return null;
    final g = q['g'] ?? q['game'] ?? 'mine';
    return (const ['mine', 'treasure', 'touch'].contains(g) ? g : 'mine', code);
  }
}

/// 판이 끝나기 전에 나갈 때 묻는 시트. 나가겠다고 하면 true, 그냥 닫으면 계속하기.
Future<bool> confirmLeaveMatch(BuildContext context, String message) async =>
    await showGameSheet<bool>(context,
        emoji: '👋',
        title: '지금 나갈까요?',
        detail: SheetNote(message),
        buttons: const [('나가기', true), ('계속하기', false)]) ??
    false;

/// 묻는 창이 떠 있어도 [context]의 게임 화면까지 함께 닫는다.
void closeMatchScreen(BuildContext context) {
  final nav = Navigator.of(context), route = ModalRoute.of(context);
  nav.popUntil((r) => r == route);
  nav.pop();
}

/// 보물찾기(대전·혼자 연습)의 맨 윗줄 — 자리는 지뢰찾기 대전과 같고, 오른쪽에 깃발 버튼이 있다.
class RaceTopBar extends StatelessWidget {
  const RaceTopBar(
      {super.key,
      required this.title,
      required this.onBack,
      required this.flagMode,
      required this.onFlag});
  final String title;
  final VoidCallback onBack, onFlag;
  final bool flagMode;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
        child: TopBar(
          title: title,
          backLabel: '나가기',
          onBack: onBack,
          trailing: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: CircleFlagToggle(on: flagMode, onTap: onFlag),
          ),
        ),
      );
}

/// 원형 깃발 모드 토글 — 켜지면 빨강. [floating]이면 판 위에 떠 있는 큰 버튼.
class CircleFlagToggle extends StatelessWidget {
  const CircleFlagToggle(
      {super.key,
      required this.on,
      required this.onTap,
      this.floating = false});
  final bool on, floating;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    final size = floating ? 64.0 : 38.0;
    return Semantics(
      button: true,
      label: '깃발 모드',
      toggled: on,
      child: PlainButton(
        onTap: () {
          Haptics.tap();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: size,
          height: size,
          decoration: BoxDecoration(
              color: on ? AppTheme.dangerRed : t.fill,
              shape: BoxShape.circle,
              boxShadow: [
                if (floating)
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 9,
                      offset: const Offset(0, 3))
              ]),
          child: SfIcon(CupertinoIcons.flag_fill, floating ? 26 : 18,
              on ? Colors.white : t.textSecondary),
        ),
      ),
    );
  }
}

/// 이름 · 진행바 · 퍼센트 · (점수) 한 줄, 칭호 배지는 이름 아래.
class RaceProgressRow extends StatelessWidget {
  const RaceProgressRow({
    super.key,
    required this.label,
    this.title = '',
    required this.value,
    required this.color,
    this.score,
    this.labelWidth = 80,
  });

  final String label;
  final String title;
  final double value;
  final Color color;
  final int? score;
  final double labelWidth;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    final v = value.clamp(0.0, 1.0);
    final row = Row(
      children: [
        SizedBox(
          width: labelWidth,
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: t.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600)),
        ),
        const SizedBox(width: 8),
        Expanded(child: CapsuleProgress(fraction: v, color: color, height: 10)),
        const SizedBox(width: 8),
        SizedBox(
          width: 44,
          child: Text('${(v * 100).round()}%',
              textAlign: TextAlign.right,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                  color: color,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ),
        if (score != null) ...[
          const SizedBox(width: 8),
          SizedBox(
            width: 30,
            child: Text('$score',
                textAlign: TextAlign.right,
                style: TextStyle(
                    color: color,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    fontFeatures: const [FontFeature.tabularFigures()])),
          ),
        ],
      ],
    );
    if (title.isEmpty) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [row, TitleBadge(name: title, size: 8)],
    );
  }
}

/// 상대 검색 화면(제목 + 설명/방 코드 + 움직이는 땅 또는 큰 광고 + 취소).
class MatchSearchingView extends StatefulWidget {
  const MatchSearchingView({
    super.key,
    required this.title,
    required this.detail,
    this.random = false,
    required this.onCancel,
  });

  final String title;
  final Widget detail;
  final bool random; // 랜덤 매칭 — 두 번에 한 번 땅 자리에 광고가 나온다
  final VoidCallback onCancel;

  @override
  State<MatchSearchingView> createState() => _MatchSearchingViewState();
}

class _MatchSearchingViewState extends State<MatchSearchingView> {
  BannerAd? _ad;
  bool _asked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 찾기 시작할 때 한 번만 정한다 — 도중에 바뀌면 잘못 누른다.
    if (_asked) return;
    _asked = true;
    if (widget.random) {
      _ad = SearchingAd.shared
          .take(fits: MediaQuery.sizeOf(context).height >= 500);
    }
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    final detail = widget.detail, ad = _ad;
    final hasCode = detail is RoomCodeBlock && detail.code != null;
    // 배너가 있으면 '취소'를 배너에서 띄우고, 글은 제자리에 둔다(낮은 화면은 자리가 없어 붙인다).
    final lift = hasCode &&
        BannerAdSlot.enabled &&
        MediaQuery.sizeOf(context).height >= 600;
    return BannerFrame(
      show: hasCode,
      child: Column(
        children: [
          SizedBox(height: lift ? 91 : 0),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                clipBehavior: Clip.none, // 땅 밖으로 퍼지는 불꽃이 잘리지 않게
                child: Column(children: [
                  SfText(widget.title,
                      style: TextStyle(
                          color: t.text,
                          fontSize: 18,
                          fontWeight: FontWeight.w600)),
                  SizedBox(height: hasCode ? 18 : 5),
                  detail,
                  // 방 코드가 보일 때만 움직이는 땅을 뺀다.
                  if (ad != null)
                    _bigAd(t, ad)
                  else if (!hasCode) ...const [
                    SizedBox(height: 29),
                    WaitingBoard()
                  ],
                ]),
              ),
            ),
          ),
          PlainButton(
            onTap: widget.onCancel,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
              child: Text('취소',
                  style: TextStyle(
                      color: t.textSecondary,
                      fontSize: 16,
                      fontWeight: FontWeight.w500)),
            ),
          ),
          SizedBox(height: lift ? 57 : 24),
        ],
      ),
    );
  }

  Widget _bigAd(AppTheme t, BannerAd ad) => Padding(
        padding: const EdgeInsets.only(top: 27, bottom: 19),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('광고',
                style: TextStyle(
                    color: t.textTertiary,
                    fontSize: 11,
                    fontWeight: FontWeight.w500)),
            const SizedBox(height: 4),
            SizedBox(width: 300, height: 250, child: AdWidget(ad: ad)),
          ],
        ),
      );
}

/// 검색 화면 아래 한 줄 설명.
class MatchDetailText extends StatelessWidget {
  const MatchDetailText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: SfText(text,
          textAlign: TextAlign.center,
          style: TextStyle(color: t.textSecondary, fontSize: 13)),
    );
  }
}

/// 방 코드 표시 + 복사/공유 — 친구가 [코드로 참가]로 들어온다.
class RoomCodeBlock extends StatelessWidget {
  const RoomCodeBlock({
    super.key,
    required this.code,
    required this.shareText,
  });

  final String? code;
  final String Function(String code) shareText;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    final code = this.code;
    if (code == null) {
      return Text('방을 만드는 중…',
          style: TextStyle(color: t.textSecondary, fontSize: 13));
    }
    Widget action(IconData icon, String label, VoidCallback onTap) =>
        PlainButton(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              SfIcon(icon, 14, t.text, bold: true),
              const SizedBox(width: 8),
              Text(label,
                  style: TextStyle(
                      color: t.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w600)),
            ]),
          ),
        );
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          decoration: SmoothBox(
              color: t.fill, borderRadius: BorderRadius.circular(14)),
          child: Text(code,
              style: TextStyle(
                  color: t.text,
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 6,
                  fontFamily: monoFont,
                  fontFamilyFallback: monoFallback)),
        ),
        const SizedBox(height: 12),
        Row(mainAxisSize: MainAxisSize.min, children: [
          action(CupertinoIcons.doc_on_doc, '복사', () {
            Clipboard.setData(ClipboardData(text: code));
            Haptics.tap();
          }),
          const SizedBox(width: 10),
          Builder(
            builder: (ctx) => action(CupertinoIcons.square_arrow_up, '공유', () {
              final box = ctx.findRenderObject() as RenderBox?;
              SharePlus.instance.share(ShareParams(
                text: shareText(code),
                sharePositionOrigin: box == null
                    ? null
                    : box.localToGlobal(Offset.zero) & box.size,
              ));
            }),
          ),
        ]),
        const SizedBox(height: 12),
        SfText('친구에게 코드를 전달해주세요.',
            style: TextStyle(color: t.textSecondary, fontSize: 12)),
      ],
    );
  }
}

/// 매칭 실패 화면.
class MatchFailedView extends StatelessWidget {
  const MatchFailedView({super.key, required this.error, required this.onClose});
  final MatchError error;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Column(
      children: [
        const Spacer(),
        const SfIcon(CupertinoIcons.exclamationmark_triangle_fill, 40, kRaceOpp),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: SfText(error.message,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: t.text, fontSize: 17, fontWeight: FontWeight.w600)),
        ),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.fromLTRB(36, 0, 36, 24),
          child: PlainButton(
            onTap: onClose,
            child: Container(
              height: 50,
              alignment: Alignment.center,
              decoration: SmoothBox(
                  color: kRaceMe, borderRadius: BorderRadius.circular(12)),
              child: const Text('돌아가기',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      ],
    );
  }
}

/// 매칭 직후 카운트다운 인트로(상대 이름·칭호 한 줄 + 3·2·1).
class MatchStartingView extends StatelessWidget {
  const MatchStartingView({
    super.key,
    required this.headline,
    required this.opponentName,
    required this.opponentTitle,
    required this.countdown,
    required this.footer,
    required this.numberColor,
  });

  final String headline;
  final String opponentName;
  final String opponentTitle;
  final int countdown;
  final String footer;
  final Color numberColor;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Column(
      children: [
        const Spacer(),
        SfText(headline,
            style: TextStyle(
                color: t.text, fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 22),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(opponentName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: t.text,
                        fontSize: 18,
                        fontWeight: FontWeight.w600)),
              ),
              if (opponentTitle.isNotEmpty) ...[
                const SizedBox(width: 7),
                TitleBadge(name: opponentTitle, size: 9),
              ],
            ],
          ),
        ),
        const SizedBox(height: 22),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          transitionBuilder: (c, a) => FadeTransition(
              opacity: a, child: ScaleTransition(scale: a, child: c)),
          child: Text('$countdown',
              key: ValueKey(countdown),
              style: TextStyle(
                  color: numberColor,
                  fontSize: 64,
                  fontWeight: FontWeight.w800, fontFamily: roundedFont,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ),
        const SizedBox(height: 22),
        SfText(footer, style: TextStyle(color: t.textSecondary, fontSize: 14)),
        const Spacer(),
      ],
    );
  }
}

/// 자리비움 안내 — 맨 아래, 떠 있는 깃발 버튼의 왼쪽. 누르면 계속한다.
class AfkWarningBanner extends StatelessWidget {
  const AfkWarningBanner(
      {super.key, required this.remaining, required this.onStay});
  final int remaining;
  final VoidCallback onStay;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomRight,
      child: Container(
        // 깃발 버튼(오른쪽 20·아래 12·지름 64)과 12 띄우고 세로 가운데를 맞춘다.
        // 글이 길어지면 위로 커진다.
        padding: const EdgeInsets.fromLTRB(16, 0, 96, 12),
        constraints: const BoxConstraints(minHeight: 76, maxWidth: 432),
        child: Center(
          heightFactor: 1,
          child: GestureDetector(
            onTap: onStay,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 11, 12, 11),
              decoration: SmoothBox(
                color: const Color.fromRGBO(140, 64, 26, 1),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.yellow.withValues(alpha: 0.6)),
              ),
              child: Row(
                children: [
                  const SfIcon(CupertinoIcons.exclamationmark_triangle_fill, 18,
                      Colors.yellow),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SfText('자리를 비우셨나요?',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.bold)),
                        const SizedBox(height: 2),
                        SfText('$remaining초 후 자동으로 나가요 · 탭하면 계속하기',
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.9),
                                fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 판을 보는 동안 아래에 뜨는 '결과 보기' 버튼.
class ReviewBar extends StatelessWidget {
  const ReviewBar({super.key, required this.color, required this.onTap});
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 34),
          child: PlainButton(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
              decoration: SmoothBox(
                color: color,
                borderRadius: BorderRadius.circular(100),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 3))
                ],
              ),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                SfIcon(CupertinoIcons.rosette, 15, Colors.white),
                SizedBox(width: 6),
                Text('결과 보기',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),
      );
}
