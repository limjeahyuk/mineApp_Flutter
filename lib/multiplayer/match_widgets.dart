import 'package:flutter/material.dart' hide Title;
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../core/haptics.dart';
import '../core/icons.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../progression/title.dart';
import 'multiplayer.dart';

/// 대전·보물·협동 화면이 함께 쓰는 Swift MultiplayerView 계열 UI 조각.

/// 대전 화면 색 — Swift MultiplayerView의 meColor/oppColor/coopColor.
/// 시안: 나=포인트 파랑, 상대=주황(깃발)·회색(진행바), 협동=포인트 파랑.
const kRaceMe = AppTheme.meColor;
const kRaceOpp = AppTheme.oppColor;
const kRaceCoop = AppTheme.meColor;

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

/// 원형 아이콘 버튼(✕ 등) — 시안 `.ib`.
class CircleIconButton extends StatelessWidget {
  const CircleIconButton(
      {super.key, required this.icon, required this.onTap, this.label});
  final Ic icon;
  final VoidCallback onTap;
  final String? label;

  @override
  Widget build(BuildContext context) =>
      IconCircle(icon, onTap: onTap, semanticLabel: label ?? '나가기');
}

/// 원형 깃발 모드 토글 — 켜지면 포인트색.
class CircleFlagToggle extends StatelessWidget {
  const CircleFlagToggle({super.key, required this.on, required this.onTap});
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Semantics(
      toggled: on,
      child: IconCircle(Ic.flag,
          semanticLabel: '깃발 모드',
          background: on ? t.accentBg : null,
          color: on ? AppTheme.onAccent : null, onTap: () {
        Haptics.tap();
        onTap();
      }),
    );
  }
}

/// 시안 대전 진행 줄 — 내 이름·% · [내 바 | 상대 바] · 상대 %·이름 (40 높이).
class VersusBar extends StatelessWidget {
  const VersusBar({
    super.key,
    required this.meName,
    required this.me,
    required this.oppName,
    required this.opp,
    this.meScore,
    this.oppScore,
  });

  final String meName;
  final double me;
  final String oppName;
  final double opp;
  final int? meScore;
  final int? oppScore;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    final m = me.clamp(0.0, 1.0), o = opp.clamp(0.0, 1.0);
    TextStyle st(Color c) => TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: c,
        fontFeatures: AppText.tabular);
    Widget bar(double v, Color c, bool left) => Expanded(
          child: Container(
            height: 6,
            decoration: BoxDecoration(
              color: t.card2,
              borderRadius: BorderRadius.horizontal(
                  left: Radius.circular(left ? 3 : 0),
                  right: Radius.circular(left ? 0 : 3)),
            ),
            alignment: left ? Alignment.centerLeft : Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: v,
              child: Container(
                decoration: BoxDecoration(
                    color: c, borderRadius: BorderRadius.circular(2)),
              ),
            ),
          ),
        );
    final mePct = meScore != null ? '$meScore' : '${(m * 100).round()}%';
    final opPct = oppScore != null ? '$oppScore' : '${(o * 100).round()}%';
    return Semantics(
      label: '진행률 나 $mePct, 상대 $opPct',
      child: SizedBox(
        height: 40,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 72),
                child: Text(meName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: st(t.text)),
              ),
              const SizedBox(width: 8),
              SizedBox(width: 34, child: Text(mePct, style: st(t.accent))),
              const SizedBox(width: 8),
              bar(m, t.accent, true),
              const SizedBox(width: 3),
              Container(
                  width: 2,
                  height: 12,
                  decoration: BoxDecoration(
                      color: t.text3, borderRadius: BorderRadius.circular(1))),
              const SizedBox(width: 3),
              bar(o, t.text3, false),
              const SizedBox(width: 8),
              SizedBox(
                  width: 34,
                  child: Text(opPct,
                      textAlign: TextAlign.right, style: st(t.text2))),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 80),
                child: Text(oppName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: st(t.text2)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 보드 아래 범례 한 칸(작은 칸 견본 + 설명).
class BoardLegend extends StatelessWidget {
  const BoardLegend({super.key, required this.swatch, required this.label});
  final Widget swatch;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(width: 16, height: 16, child: swatch),
      const SizedBox(width: 6),
      Text(label, style: TextStyle(fontSize: 12, color: t.text2)),
    ]);
  }
}

/// 이름(+칭호 배지) · 진행바 · 퍼센트 · (점수) 한 줄.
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
    return Row(
      children: [
        SizedBox(
          width: labelWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: t.text2, fontSize: 13, fontWeight: FontWeight.w600)),
              if (title.isNotEmpty) ...[
                const SizedBox(height: 2),
                TitleBadge(name: title, size: 8),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: CapsuleProgress(fraction: v, color: color, height: 6)),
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
                  fontWeight: FontWeight.w600,
                  fontFeatures: AppText.tabular)),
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
                    fontWeight: FontWeight.w700,
                    fontFeatures: AppText.tabular)),
          ),
        ],
      ],
    );
  }
}

/// 상대 검색 화면 — (방 코드) · 진행바 · 제목 · 설명 · 취소. 시안 MatchRoom.
class MatchSearchingView extends StatelessWidget {
  const MatchSearchingView({
    super.key,
    required this.title,
    required this.detail,
    required this.onCancel,
  });

  final String title;
  final Widget detail;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          const Spacer(),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                  minHeight: 4,
                  color: t.accent,
                  backgroundColor: t.card2),
            ),
          ),
          const SizedBox(height: 14),
          Text(title,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: t.text, fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          detail,
          const Spacer(),
          AppButton('취소',
              kind: BtnKind.plain, expand: false, onTap: onCancel),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

/// 검색 화면 아래 한 줄 설명.
class MatchDetailText extends StatelessWidget {
  const MatchDetailText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Text(text, textAlign: TextAlign.center, style: AppText.t2(t));
  }
}

/// 방 코드 표시 + 복사/공유 — 친구가 [코드로 참가]로 들어온다.
class RoomCodeBlock extends StatelessWidget {
  const RoomCodeBlock({
    super.key,
    required this.code,
    required this.shareText,
    this.footer = '친구가 이 코드를 입력하면 대결이 시작돼요',
  });

  final String? code;
  final String Function(String code) shareText;
  final String footer;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    final code = this.code;
    if (code == null) {
      return Text('방을 만드는 중…', style: AppText.t2(t));
    }
    return Column(
      children: [
        Text(footer, textAlign: TextAlign.center, style: AppText.t2(t)),
        const SizedBox(height: 36),
        Text('방 코드', style: AppText.label(t)),
        const SizedBox(height: 12),
        Text(code,
            style: TextStyle(
                color: t.text,
                fontSize: 40,
                fontWeight: FontWeight.w700,
                letterSpacing: 5.6,
                fontFeatures: AppText.tabular)),
        const SizedBox(height: 20),
        Row(mainAxisSize: MainAxisSize.min, children: [
          AppButton('복사',
              small: true,
              icon: Ic.copy,
              kind: BtnKind.secondary, onTap: () {
            Clipboard.setData(ClipboardData(text: code));
            Haptics.tap();
          }),
          const SizedBox(width: 8),
          Builder(
            builder: (ctx) => AppButton('공유',
                small: true,
                icon: Ic.share,
                kind: BtnKind.secondary, onTap: () {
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          const Spacer(),
          Text(error.message,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: t.text, fontSize: 17, fontWeight: FontWeight.w600)),
          const Spacer(),
          AppButton('돌아가기', onTap: onClose),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

/// 매칭 직후 카운트다운 인트로(상대 + 3·2·1).
class MatchStartingView extends StatelessWidget {
  const MatchStartingView({
    super.key,
    required this.headline,
    required this.opponentName,
    required this.opponentTitle,
    required this.countdown,
    required this.footer,
    this.icon = Ic.person,
  });

  final String headline;
  final String opponentName;
  final String opponentTitle;
  final int countdown;
  final String footer;
  final Ic icon;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Column(
      children: [
        const Spacer(),
        Text(headline, style: AppText.label(t)),
        const SizedBox(height: 22),
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(color: t.card, shape: BoxShape.circle),
          child: Center(child: AppIcon(icon, size: 30, color: t.text2)),
        ),
        const SizedBox(height: 10),
        Text(opponentName,
            style: TextStyle(
                color: t.text, fontSize: 18, fontWeight: FontWeight.w600)),
        if (opponentTitle.isNotEmpty) ...[
          const SizedBox(height: 8),
          TitleBadge(name: opponentTitle, size: 9),
        ],
        const SizedBox(height: 22),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          transitionBuilder: (c, a) => FadeTransition(
              opacity: a, child: ScaleTransition(scale: a, child: c)),
          child: Text('$countdown',
              key: ValueKey(countdown),
              style: TextStyle(
                  color: t.accent,
                  fontSize: 64,
                  fontWeight: FontWeight.w700,
                  fontFeatures: AppText.tabular)),
        ),
        const SizedBox(height: 22),
        Text(footer, style: AppText.t2(t)),
        const Spacer(),
      ],
    );
  }
}

/// 결과 팝업 — 작은 라벨(모드·난이도) · 큰 제목(승리/패배) · 설명 · 버튼들.
class ResultOverlay extends StatelessWidget {
  const ResultOverlay({
    super.key,
    this.label,
    required this.title,
    required this.subtitle,
    required this.children,
  });

  final String? label;
  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Container(
      color: t.dim,
      padding: const EdgeInsets.all(32),
      child: AppPopup(children: [
        if (label != null) ...[
          Text(label!, style: AppText.label(t)),
          const SizedBox(height: 8),
        ],
        Text(title,
            style: TextStyle(
                color: t.text, fontSize: 32, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text(subtitle, textAlign: TextAlign.center, style: AppPopup.body(t)),
        const SizedBox(height: 24),
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          children[i],
        ],
      ]),
    );
  }
}

/// 결과 카드용 꽉 찬 버튼(primary).
class FilledWideButton extends StatelessWidget {
  const FilledWideButton(
      {super.key, required this.label, required this.onTap, this.secondary = false});
  final String label;
  final VoidCallback onTap;
  final bool secondary;

  @override
  Widget build(BuildContext context) => AppButton(label,
      kind: secondary ? BtnKind.secondary : BtnKind.primary, onTap: () {
        Haptics.tap();
        onTap();
      });
}

/// 결과 카드용 텍스트 버튼(나가기).
class TextLinkButton extends StatelessWidget {
  const TextLinkButton({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      AppButton(label, kind: BtnKind.plain, onTap: onTap);
}

/// 자리비움 경고 배너 — 탭하면 계속하기.
class AfkWarningBanner extends StatelessWidget {
  const AfkWarningBanner(
      {super.key, required this.remaining, required this.onStay});
  final int remaining;
  final VoidCallback onStay;

  static String _time(int s) {
    if (s >= 60) {
      final m = s ~/ 60, r = s % 60;
      return r > 0 ? '$m분 $r초' : '$m분';
    }
    return '$s초';
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: GestureDetector(
          onTap: () {
            Haptics.tap();
            onStay();
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
                color: t.card,
                borderRadius: BorderRadius.circular(12),
                boxShadow: t.shadow),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('자리를 비우셨나요?', style: AppText.t1(t)),
                      const SizedBox(height: 2),
                      Text('${_time(remaining)} 후 항복 · 탭하면 계속하기',
                          style: AppText.t2(t)),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Text('계속하기',
                    style: TextStyle(
                        color: t.accent,
                        fontSize: 14,
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
