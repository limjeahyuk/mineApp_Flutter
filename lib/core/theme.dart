import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'local_store.dart';

/// 앱 전역 화면 테마(시스템/라이트/다크). 환경설정에서 바꾸면 즉시 반영되고
/// `LocalStore`에 저장된다. `main`이 `MaterialApp.themeMode`를 여기에 연결.
final ValueNotifier<ThemeMode> themeModeNotifier =
    ValueNotifier(_parseThemeMode(LocalStore.shared.themeMode));

ThemeMode _parseThemeMode(String s) => switch (s) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };

String themeModeName(ThemeMode m) => switch (m) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };

/// 테마를 바꾸고 저장 + 알림.
void setThemeMode(ThemeMode m) {
  LocalStore.shared.themeMode = themeModeName(m);
  themeModeNotifier.value = m;
}

/// 코인으로 구매하는 색상 테마(스킨) — Swift `ColorTheme`. 무채색 표면(배경·카드·보드 칸)에
/// 대표색을 옅게 섞어 분위기를 바꾼다. 글자색은 가독성을 위해 테마와 무관하게 무채색.
class ColorTheme {
  const ColorTheme(this.id, this.name, this.r, this.g, this.b, this.tinted);
  final String id;
  final String name;
  final double r, g, b;
  final bool tinted;

  Color get accent => Color.fromRGBO(
      (r * 255).round(), (g * 255).round(), (b * 255).round(), 1);

  /// 무채색(white) 표면에 대표색을 옅게 섞는다. 다크는 조금 더 진하게.
  Color tintedSurface(double v, bool dark) {
    int c(double x) => (x * 255).round().clamp(0, 255);
    if (!tinted) return Color.fromARGB(255, c(v), c(v), c(v));
    final mix = dark ? 0.18 : 0.14;
    return Color.fromARGB(255, c(v * (1 - mix) + r * mix),
        c(v * (1 - mix) + g * mix), c(v * (1 - mix) + b * mix));
  }

  static const classic = ColorTheme('classic', '클래식', 0.5, 0.5, 0.5, false);

  static const all = <ColorTheme>[
    classic,
    ColorTheme('ocean', '오션', 0.20, 0.55, 0.90, true),
    ColorTheme('forest', '포레스트', 0.18, 0.62, 0.50, true),
    ColorTheme('sunset', '선셋', 0.95, 0.55, 0.30, true),
    ColorTheme('lavender', '라벤더', 0.60, 0.50, 0.90, true),
    ColorTheme('rose', '로즈', 0.92, 0.45, 0.62, true),
  ];

  static ColorTheme named(String id) =>
      all.firstWhere((t) => t.id == id, orElse: () => classic);

  /// 지금 적용 중인 테마.
  static ColorTheme get active => named(colorThemeNotifier.value);
}

/// 적용 중인 색상 테마 id. 바꾸면 앱 전체가 다시 그려진다(main이 구독).
final ValueNotifier<String> colorThemeNotifier =
    ValueNotifier(LocalStore.shared.colorThemeId);

/// 보유한 테마로 전환한다(보유 확인은 호출부에서).
void selectColorTheme(String id) {
  LocalStore.shared.colorThemeId = id;
  colorThemeNotifier.value = id;
}

/// Swift `Theme`(Core/Theme.swift) 이식 — 다크 우선 + 라이트 적응, 무채색(회색조) 기반.
/// 색상 테마(틴트 스킨)는 클래식(무채색)만 이식(원본 기본값). 글자색은 항상 무채색.
class AppTheme {
  AppTheme(this.dark);
  final bool dark;

  static AppTheme of(BuildContext c) =>
      AppTheme(Theme.of(c).brightness == Brightness.dark);

  static Color _white(double v) {
    final n = (v * 255).round().clamp(0, 255);
    return Color.fromARGB(255, n, n, n);
  }

  /// 표면용(색상 테마 틴트 적용).
  Color _g(double d, double l) =>
      ColorTheme.active.tintedSurface(dark ? d : l, dark);

  /// 글자용(항상 무채색).
  Color _n(double d, double l) => _white(dark ? d : l);

  // 배경 / 표면
  Color get bg => _g(0.085, 0.96);
  Color get surface => _g(0.115, 1.0);
  Color get fill => _g(0.16, 0.90);
  Color get fillElevated => _g(0.24, 0.84);
  Color get border => _g(0.34, 0.80);

  // 텍스트 (무채색)
  Color get text => _n(0.96, 0.12);
  Color get textSecondary => _n(0.60, 0.40);
  Color get textTertiary => _n(0.45, 0.55);

  // 게임 보드
  Color get boardFrame => _g(0.16, 0.78);
  Color get cellRevealed => _g(0.13, 0.88);
  Color get cellRevealedStroke => _g(0.22, 0.74);
  Color get cellClosedTop => _g(0.34, 0.82);
  Color get cellClosedBottom => _g(0.22, 0.70);
  Color get cellClosedStroke => _g(0.45, 0.62);
  Color get cellExploded => dark
      ? const Color.fromRGBO(140, 31, 31, 1) // (0.55,0.12,0.12)
      : const Color.fromRGBO(245, 158, 148, 1); // (0.96,0.62,0.58)

  // 강조색 (모드 카드 등, 라이트/다크 공통 — 원본과 동일 RGB)
  static const soloAccent = Color.fromRGBO(64, 140, 242, 1); // (0.25,0.55,0.95)
  static const multiAccent = Color.fromRGBO(51, 158, 128, 1); // (0.20,0.62,0.50)
  static const meColor = Color.fromRGBO(77, 166, 255, 1); // (0.30,0.65,1.00)
  static const oppColor = Color.fromRGBO(250, 128, 82, 1); // (0.98,0.50,0.32)
  static const gold = Color.fromRGBO(242, 199, 77, 1); // (0.95,0.78,0.30)
  static const accentBlue = Color.fromRGBO(51, 115, 217, 1); // (0.20,0.45,0.85)
  static const accentGreen = Color.fromRGBO(51, 140, 102, 1); // (0.20,0.55,0.40)
  static const dangerRed = Color.fromRGBO(230, 77, 61, 1); // (0.90,0.30,0.24)
  static const itemPurple = Color.fromRGBO(148, 107, 245, 1); // (0.58,0.42,0.96)
  static const radarSky = Color.fromRGBO(51, 173, 219, 1); // (0.20,0.68,0.86)
  static const ledRed = Color.fromRGBO(255, 59, 48, 1); // (1.0,0.23,0.19)
}

/// 코드로 그린 '황금 지뢰' 아이콘 — 코인(통화) 표시. Swift `GoldenMineIcon` 이식.
/// 금색 구 + 바깥으로 뻗는 스파이크 8개 + 좌상단 하이라이트.
class GoldenMineIcon extends StatelessWidget {
  const GoldenMineIcon({super.key, this.size = 24});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
      width: size, height: size, child: CustomPaint(painter: _GoldenMinePainter()));
}

class _GoldenMinePainter extends CustomPainter {
  static const highlight = Color.fromRGBO(255, 237, 148, 1);
  static const goldMid = Color.fromRGBO(245, 194, 61, 1);
  static const goldDeep = Color.fromRGBO(179, 117, 15, 1);

  @override
  void paint(Canvas canvas, Size sz) {
    final s = sz.width;
    final c = Offset(s / 2, s / 2);
    // 스파이크 8개(캡슐) — 구 뒤에서 45°씩.
    final spike = Paint()
      ..shader = const LinearGradient(
              colors: [goldMid, goldDeep],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter)
          .createShader(Rect.fromLTWH(0, 0, s, s));
    for (var i = 0; i < 8; i++) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(i * 3.141592653589793 / 4);
      final w = s * 0.11, h = s * 0.26;
      final rect = Rect.fromCenter(center: Offset(0, -s * 0.36), width: w, height: h);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(w / 2)), spike);
      canvas.restore();
    }
    // 본체 구.
    final r = s * 0.35;
    final body = Paint()
      ..shader = RadialGradient(
        colors: const [highlight, goldMid, goldDeep],
        center: const Alignment(-0.32, -0.40),
        radius: 0.40 / 0.70, // endRadius(size*0.40) / 구 지름(size*0.70)
      ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r, body);
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.02 < 0.5 ? 0.5 : s * 0.02
          ..color = goldDeep.withValues(alpha: 0.55));
    // 반짝임.
    canvas.drawCircle(
        c + Offset(-s * 0.12, -s * 0.13),
        s * 0.075,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.7)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.015 + 0.01));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 숫자(주변 지뢰 수) 색 — Swift CellView.numberColor의 dark/light 값 그대로.
Color minesweeperNumberColor(int n, bool dark) {
  switch (n) {
    case 1:
      return dark ? const Color(0xFF66B3FF) : const Color(0xFF1933D9);
    case 2:
      return dark ? const Color(0xFF66D973) : const Color(0xFF1A801F);
    case 3:
      return dark ? const Color(0xFFFF7373) : const Color(0xFFCC0D0D);
    case 4:
      return dark ? const Color(0xFFB394FF) : const Color(0xFF4D1A8C);
    case 5:
      return dark ? const Color(0xFFFFB852) : const Color(0xFF8C330D);
    case 6:
      return dark ? const Color(0xFF59D9D9) : const Color(0xFF0D7380);
    case 7:
      return dark ? const Color(0xFFEBEBEB) : const Color(0xFF1A1A1A);
    default:
      return dark ? const Color(0xFF9E9E9E) : const Color(0xFF666666);
  }
}

// MARK: SwiftUI 모양·글꼴 맞춤

/// 원본의 `design: .rounded` / `.monospaced` 글꼴. iOS 시스템 글꼴이라 안드로이드에선
/// [monoFallback](또는 기본 글꼴)으로 대체된다.
const roundedFont = '.AppleSystemUIFontRounded';
const monoFont = '.AppleSystemUIFontMonospaced';
// 'Courier'는 넣지 말 것: 안드로이드가 Cutive Mono(가는 세리프)로 매핑한다.
const monoFallback = ['Menlo', 'monospace'];

/// SwiftUI `RoundedRectangle`/`Capsule` + `.stroke` — 모서리는 연속 곡률(superellipse)이고,
/// 테두리는 경계선 위에 걸쳐 그려져 크기를 늘리지 않는다. `BoxDecoration`과 같은 인자를 받는다.
class SmoothBox extends ShapeDecoration {
  SmoothBox({
    super.color,
    super.gradient,
    this.borderRadius = BorderRadius.zero,
    BoxBorder? border,
    List<BoxShadow>? boxShadow,
  }) : super(
          // SwiftUI 그림자 반경은 같은 값의 blurRadius보다 1.5배쯤 넓게 번진다(실측).
          shadows: boxShadow
              ?.map((b) => b.copyWith(blurRadius: b.blurRadius * 1.5))
              .toList(),
          shape: RoundedSuperellipseBorder(
            borderRadius: borderRadius,
            side: border == null
                ? BorderSide.none
                : border.top.copyWith(strokeAlign: BorderSide.strokeAlignCenter),
          ),
        );

  final BorderRadiusGeometry borderRadius;

  // 보간할 때 1.5배가 두 번 곱해지지 않게 되돌린 값.
  List<BoxShadow>? get _rawShadows => shadows
      ?.map((b) => b.copyWith(blurRadius: b.blurRadius / 1.5))
      .toList();

  BorderSide get _side => (shape as RoundedSuperellipseBorder).side;

  @override
  EdgeInsetsGeometry get padding => EdgeInsets.zero;

  @override
  ShapeDecoration? lerpFrom(Decoration? a, double t) {
    if (a is! SmoothBox) return super.lerpFrom(a, t);
    // 단색 ↔ 그라디언트는 섞을 수 없어 중간에서 바꾼다.
    final useGradient = (t < 0.5 ? a : this).gradient != null;
    return SmoothBox(
      color: useGradient ? null : Color.lerp(a.color ?? color, color ?? a.color, t),
      gradient: useGradient
          ? Gradient.lerp(a.gradient ?? gradient, gradient ?? a.gradient, t)
          : null,
      borderRadius:
          BorderRadiusGeometry.lerp(a.borderRadius, borderRadius, t)!,
      border: Border.fromBorderSide(BorderSide.lerp(a._side, _side, t)),
      boxShadow: BoxShadow.lerpList(a._rawShadows, _rawShadows, t),
    );
  }
}

/// SF Symbols 자리의 아이콘 — [pt]는 원본 `.font(.system(size:))` 값.
/// CupertinoIcons 글리프가 SF Symbols보다 작게 그려져 있어 1.22배로 맞춘다(실측).
/// CupertinoIcons에 없거나 굵기가 다른 트로피·씰·왕관([sfTrophy]·[sfSeal]·[sfCrown])·꺾쇠·X는 직접 그린다.
class SfIcon extends StatelessWidget {
  const SfIcon(this.icon, this.pt, this.color,
      {super.key, this.bold = false, this.shadows});
  final IconData icon;
  final double pt;
  final Color color;

  /// 선으로 된 기호(화살표·X·체크 등)를 `.bold`처럼 굵게.
  final bool bold;
  final List<Shadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final size = pt * 1.22;
    if (icon == sfTrophy ||
        icon == sfSeal ||
        icon == sfCrown ||
        icon == sfFlagCheckered) {
      return CustomPaint(
          size: Size.square(size), painter: _SfPainter(icon, pt, color));
    }
    if (icon == CupertinoIcons.chevron_left ||
        icon == CupertinoIcons.chevron_right) {
      return CustomPaint(
          size: Size(pt * 0.79, pt * 1.05),
          painter: _SfPainter(icon, pt, color));
    }
    if (icon == CupertinoIcons.xmark) {
      return CustomPaint(
          size: Size.square(pt * 1.05), painter: _SfPainter(icon, pt, color));
    }
    if (icon == CupertinoIcons.person_badge_plus) {
      // SF Symbols는 + 배지가 오른쪽에 있다.
      return Transform.flip(flipX: true, child: Icon(icon, size: size, color: color));
    }
    return Icon(icon,
        // Material 글리프는 여백이 커서 SF Symbols보다 작아 보인다.
        size: icon == sfHandTap ? size * 1.18 : size,
        color: color,
        fontWeight: bold || icon == CupertinoIcons.rosette ? FontWeight.w900 : null,
        shadows: shadows);
  }
}

const sfTrophy = Icons.emoji_events;
const sfSeal = Icons.new_releases;
const sfCrown = Icons.military_tech;
/// SF `flag.checkered` — 직접 그림.
const sfFlagCheckered = Icons.sports_score;
/// SF `hand.tap.fill` 자리(모양이 가장 비슷한 Material 글리프를 키워 씀).
const sfHandTap = Icons.touch_app;

/// 좌표는 글꼴 크기 1 기준(가운데가 원점).
class _SfPainter extends CustomPainter {
  _SfPainter(this.icon, this.pt, this.color);
  final IconData icon;
  final double pt;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (icon == CupertinoIcons.xmark) {
      final c = size.center(Offset.zero);
      final d = 0.34 * pt;
      final line = Paint()
        ..color = color
        ..strokeWidth = 0.155 * pt
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(c - Offset(d, d), c + Offset(d, d), line);
      canvas.drawLine(c + Offset(d, -d), c + Offset(-d, d), line);
      return;
    }
    if (icon == CupertinoIcons.chevron_left ||
        icon == CupertinoIcons.chevron_right) {
      final dx = icon == CupertinoIcons.chevron_right ? 0.19 * pt : -0.19 * pt;
      final c = size.center(Offset.zero);
      canvas.drawPath(
          Path()
            ..moveTo(c.dx - dx, c.dy - 0.375 * pt)
            ..lineTo(c.dx + dx, c.dy)
            ..lineTo(c.dx - dx, c.dy + 0.375 * pt),
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.165 * pt
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round);
      return;
    }
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(pt);
    final p = Paint()..color = color;
    RRect box(double l, double t, double r, double b, double radius) =>
        RRect.fromLTRBR(l, t, r, b, Radius.circular(radius));
    if (icon == sfSeal) {
      // 둥근 사각형 둘을 45° 겹친 8각 씰
      final r = box(-.435, -.435, .435, .435, .1);
      canvas.drawRRect(r, p);
      canvas.rotate(.7853981634);
      canvas.drawRRect(r, p);
    } else if (icon == sfFlagCheckered) {
      // 깃대 + 물결 깃발, 칸은 하나 걸러 채운 체크무늬
      canvas.drawLine(
          const Offset(-.36, -.44),
          const Offset(-.36, .5),
          Paint()
            ..color = color
            ..strokeWidth = .1
            ..strokeCap = StrokeCap.round);
      final flag = Path()
        ..moveTo(-.36, -.42)
        ..cubicTo(-.1, -.52, .1, -.3, .44, -.4)
        ..lineTo(.44, .1)
        ..cubicTo(.1, .2, -.1, -.02, -.36, .08)
        ..close();
      canvas.drawPath(
          flag,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = .08
            ..strokeJoin = StrokeJoin.round);
      canvas.save();
      canvas.clipPath(flag);
      for (var r = 0; r < 4; r++) {
        for (var c = 0; c < 4; c++) {
          if ((r + c).isEven) {
            canvas.drawRect(Rect.fromLTWH(-.36 + c * .2, -.54 + r * .19, .2, .19), p);
          }
        }
      }
      canvas.restore();
    } else if (icon == sfCrown) {
      canvas.drawPath(
          Path()
            ..moveTo(-.58, -.2)
            ..lineTo(-.27, .04)
            ..lineTo(0, -.36)
            ..lineTo(.27, .04)
            ..lineTo(.58, -.2)
            ..lineTo(.46, .42)
            ..lineTo(-.46, .42)
            ..close(),
          p);
      for (final o in const [Offset(-.58, -.2), Offset(0, -.38), Offset(.58, -.2)]) {
        canvas.drawCircle(o, .09, p);
      }
    } else {
      // 컵 몸통
      canvas.drawPath(
          Path()
            ..moveTo(-.24, -.56)
            ..lineTo(.24, -.56)
            ..quadraticBezierTo(.31, -.56, .31, -.48)
            ..cubicTo(.31, -.14, .24, .02, .095, .13)
            ..lineTo(-.095, .13)
            ..cubicTo(-.24, .02, -.31, -.14, -.31, -.48)
            ..quadraticBezierTo(-.31, -.56, -.24, -.56),
          p);
      // 손잡이
      final handle = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = .095
        ..strokeJoin = StrokeJoin.round;
      for (final x in const [1.0, -1.0]) {
        canvas.drawPath(
            Path()
              ..moveTo(.28 * x, -.43)
              ..lineTo(.40 * x, -.43)
              ..quadraticBezierTo(.455 * x, -.43, .455 * x, -.37)
              ..cubicTo(.455 * x, -.16, .34 * x, -.04, .16 * x, .02),
            handle);
      }
      // 기둥·받침
      canvas.drawRect(const Rect.fromLTRB(-.095, .1, .095, .34), p);
      canvas.drawRRect(
          RRect.fromLTRBAndCorners(-.29, .3, .29, .55,
              topLeft: const Radius.circular(.1),
              topRight: const Radius.circular(.1),
              bottomLeft: const Radius.circular(.05),
              bottomRight: const Radius.circular(.05)),
          p);
    }
  }

  @override
  bool shouldRepaint(_SfPainter o) =>
      o.icon != icon || o.pt != pt || o.color != color;
}

/// iOS 시스템 글꼴 안의 이모지는 작은 크기에서 글자보다 크게 그려진다(원본 실측:
/// 16pt까지 1.25배, 24pt부터 1배). Flutter는 항상 1배라 보정한다.
double emojiSize(double pt) {
  if (defaultTargetPlatform != TargetPlatform.iOS || pt >= 24) return pt;
  return pt <= 16 ? pt * 1.25 : 20 + (pt - 16) / 2;
}

/// 원본(SwiftUI)처럼 보이는 문장 — 이모지만 [emojiSize]로 키우고, 한글은 글자 중간이 아니라
/// 띄어쓰기에서만 줄을 바꾼다(글자 사이에 보이지 않는 줄바꿈 금지 문자를 넣음).
class SfText extends StatelessWidget {
  const SfText(this.text,
      {super.key,
      required this.style,
      this.textAlign,
      this.maxLines,
      this.overflow});
  final String text;
  final TextStyle style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  static final _emoji = RegExp(
      r'[\u231A-\u23FF\u2600-\u27BF\u{1F000}-\u{1FAFF}\uFE0F\u200D]+',
      unicode: true);
  static final _inHangulWord = RegExp(r'(?<=\S)(?=[가-힣])|(?<=[가-힣])(?=\S)');

  @override
  Widget build(BuildContext context) {
    final pt = style.fontSize!;
    // 이모지를 키워도 줄 높이는 글자와 같게 둔다.
    final big =
        TextStyle(fontSize: emojiSize(pt), height: 1.193 * pt / emojiSize(pt));
    final spans = <InlineSpan>[];
    text.splitMapJoin(_emoji, onMatch: (m) {
      spans.add(TextSpan(text: m[0], style: big));
      return '';
    }, onNonMatch: (s) {
      if (s.isNotEmpty) {
        spans.add(TextSpan(text: s.replaceAll(_inHangulWord, '\u2060')));
      }
      return '';
    });
    return Text.rich(TextSpan(children: spans),
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
        semanticsLabel: text);
  }
}
