import 'dart:math';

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

/// 색조(도)와 채도(OKLCH).
typedef Tone = (double hue, double chroma);

/// 코인으로 구매하는 색상 테마(스킨) — Swift `ColorTheme`. 배경·연 칸·닫힌 칸·깃발 칸의
/// 색조를 테마마다 따로 정하고, 밝기는 [AppTheme]이 모든 테마에 똑같이 준다(대비가 같아진다).
class ColorTheme {
  const ColorTheme(this.id, this.name,
      {required this.base,
      required this.open,
      required this.closed,
      required this.flag,
      required this.flagHueLight});
  final String id;
  final String name;
  final Tone base, open, closed, flag;

  /// 밝은 화면의 깃발 칸은 어두워서, 같은 색조면 탁해 보인다 — 색조만 따로 준다.
  final double flagHueLight;

  static const classic = ColorTheme('classic', '클래식',
      base: (260, .004),
      open: (260, .006),
      closed: (260, .008),
      flag: (90, .012),
      flagHueLight: 90);

  static const all = <ColorTheme>[
    classic,
    ColorTheme('ocean', '오션',
        base: (250, .035),
        open: (245, .042),
        closed: (243, .075),
        flag: (215, .095),
        flagHueLight: 225),
    ColorTheme('forest', '포레스트',
        base: (170, .022),
        open: (165, .028),
        closed: (160, .055),
        flag: (128, .115),
        flagHueLight: 155),
    ColorTheme('sunset', '선셋',
        base: (58, .026),
        open: (40, .034),
        closed: (45, .075),
        flag: (70, .130),
        flagHueLight: 42),
    ColorTheme('lavender', '라벤더',
        base: (285, .035),
        open: (288, .042),
        closed: (290, .085),
        flag: (318, .100),
        flagHueLight: 305),
    ColorTheme('rose', '로즈',
        base: (350, .030),
        open: (352, .036),
        closed: (355, .085),
        flag: (8, .110),
        flagHueLight: 5),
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

/// 밝기 [l](0~1)·채도 [c]·색조 [h](도)로 정한 색. 같은 [l]이면 색조가 달라도 밝기가 같아 보인다.
Color _oklch(double l, double c, double h) {
  final a = c * cos(h * pi / 180), b = c * sin(h * pi / 180);
  final x = pow(l + .3963377774 * a + .2158037573 * b, 3);
  final y = pow(l - .1055613458 * a - .0638541728 * b, 3);
  final z = pow(l - .0894841775 * a - 1.291485548 * b, 3);
  int channel(num v) {
    v = v.clamp(0, 1);
    return ((v <= .0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - .055) * 255)
        .round();
  }

  return Color.fromARGB(
      255,
      channel(4.0767416621 * x - 3.3077115913 * y + .2309699292 * z),
      channel(-1.2684380046 * x + 2.6097574011 * y - .3413193965 * z),
      channel(-.0041960863 * x - .7034186147 * y + 1.707614701 * z));
}

/// 화면 색 — 다크 우선 + 라이트 적응. 색조는 [ColorTheme]이, 밝기는 여기서 정한다.
class AppTheme {
  AppTheme(this.dark, [ColorTheme? theme]) : theme = theme ?? ColorTheme.active;
  final bool dark;
  final ColorTheme theme;

  static AppTheme of(BuildContext c) =>
      AppTheme(Theme.of(c).brightness == Brightness.dark);

  /// (밝기, 채도 배율) — 어두운 화면 / 밝은 화면.
  Color _tone(Tone t, (double, double) d, (double, double) l) {
    final (light, k) = dark ? d : l;
    return _oklch(light, t.$2 * k, t.$1);
  }

  // 배경 / 표면
  late final bg = _tone(theme.base, (.185, .8), (.965, .35));
  late final surface = _tone(theme.base, (.225, .9), (.995, .1));
  late final fill = _tone(theme.base, (.27, 1), (.925, .9));
  late final fillElevated = _tone(theme.base, (.35, 1.1), (.875, 1.2));
  late final border = _tone(theme.base, (.44, 1.1), (.84, .9));

  // 텍스트 (거의 무채색)
  late final text = _tone(theme.base, (.965, .2), (.235, .5));
  late final textSecondary = _tone(theme.base, (.685, .4), (.51, .6));
  late final textTertiary = _tone(theme.base, (.555, .4), (.64, .6));

  // 게임 판 — 모든 모드(그림 지뢰찾기 포함)가 같은 모양·같은 색이다.
  late final cellOpen = _tone(theme.open, (.235, 1), (.992, .12));
  late final cellClosed = _tone(theme.closed, (.42, 1), (.85, .75));
  late final boardLine = _tone(
      dark ? theme.open : theme.closed, (.31, 1), (.80, .45));
  late final cellFlag = dark
      ? _oklch(.74, theme.flag.$2, theme.flag.$1)
      : _oklch(.47, theme.flag.$2 * 1.05, theme.flagHueLight);

  /// 깃발 칸 위의 숫자. 깃발 아이콘은 이보다 옅게([flagIcon]).
  late final onFlag = dark
      ? _oklch(.24, min(.05, theme.flag.$2), theme.flag.$1)
      : Colors.white;
  late final flagIcon = onFlag.withValues(alpha: 0.55);

  /// 협동·보물의 아직 안 보이는 칸.
  late final fog = _tone(theme.closed, (.31, .7), (.70, .5));

  /// 임자가 있는 깃발(나·상대·황금)은 칸을 그 색으로 칠하고 아이콘은 이 색으로 얹는다.
  static const ownerFlagIcon = Color(0x8C000000);
  Color get cellExploded => dark
      ? const Color.fromRGBO(140, 31, 31, 1)
      : const Color.fromRGBO(245, 158, 148, 1);

  /// 솔로에서 밟고 이어한 지뢰 자리 — 옅은 빨강 칸에 빨간 깃발.
  Color get cellHitFlag => Color(dark ? 0xFF5A2320 : 0xFFF8C4BF);
  Color get hitFlagIcon => Color(dark ? 0xFFFF6B5E : 0xFFD92D20);

  /// 숫자(주변 지뢰 수) 색 — 연 칸 위.
  Color number(int n) => Color(switch (n) {
        1 => dark ? 0xFF7DBBFF : 0xFF1A44C8,
        2 => dark ? 0xFF7FDB8A : 0xFF1A7A2A,
        3 => dark ? 0xFFFF8A85 : 0xFFC41E1E,
        4 => dark ? 0xFFC3A6FF : 0xFF5A2A9C,
        5 => dark ? 0xFFFFC069 : 0xFF8C3F0D,
        6 => dark ? 0xFF6FDEDE : 0xFF0D6E7C,
        7 => dark ? 0xFFEDEDED : 0xFF1A1A1A,
        _ => dark ? 0xFFA8A8A8 : 0xFF666666,
      });

  // 강조색 (모드 카드 등, 라이트/다크 공통 — 원본과 동일 RGB)
  static const soloAccent = Color.fromRGBO(64, 140, 242, 1); // (0.25,0.55,0.95)
  static const multiAccent = Color.fromRGBO(51, 158, 128, 1); // (0.20,0.62,0.50)
  static const meColor = Color.fromRGBO(77, 166, 255, 1); // (0.30,0.65,1.00)
  static const oppColor = Color.fromRGBO(250, 128, 82, 1); // (0.98,0.50,0.32)
  static const gold = Color.fromRGBO(242, 199, 77, 1); // (0.95,0.78,0.30)
  /// 금색 글자 — 밝은 화면에선 노란 글자가 안 보여 짙은 금색으로 쓴다.
  Color get goldText => readable(gold);

  /// 밝은 색을 글자로 쓸 때 — 밝은 화면이면 읽히도록 어둡게 한다.
  Color readable(Color c) =>
      dark ? c : Color.lerp(c, const Color(0xFF000000), 0.5)!;
  static const accentBlue = Color.fromRGBO(51, 115, 217, 1); // (0.20,0.45,0.85)
  static const accentGreen = Color.fromRGBO(51, 140, 102, 1); // (0.20,0.55,0.40)
  static const dangerRed = Color.fromRGBO(230, 77, 61, 1); // (0.90,0.30,0.24)
  static const itemPurple = Color.fromRGBO(148, 107, 245, 1); // (0.58,0.42,0.96)
  static const radarSky = Color.fromRGBO(51, 173, 219, 1); // (0.20,0.68,0.86)
  static const ledRed = Color.fromRGBO(255, 59, 48, 1); // (1.0,0.23,0.19)
}

/// 코드로 그린 코인(통화) 아이콘 — 두께가 있는 금화 + 테두리 + 가운데 별.
/// 문장 속 🪙도 [SfText]가 이 그림으로 바꿔 그린다.
class CoinIcon extends StatelessWidget {
  const CoinIcon({super.key, this.size = 24});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
      width: size, height: size, child: CustomPaint(painter: _CoinPainter()));
}

class _CoinPainter extends CustomPainter {
  static const light = Color(0xFFFFE27A);
  static const gold = Color(0xFFF7BE2E);
  static const deep = Color(0xFFB87409);

  @override
  void paint(Canvas canvas, Size sz) {
    final s = sz.width;
    final r = s * 0.45;
    final c = Offset(s / 2, s * 0.47);
    // 옆면(두께) → 앞면 테두리 → 안쪽 면.
    canvas.drawCircle(c + Offset(0, s * 0.06), r, Paint()..color = deep);
    canvas.drawCircle(c, r, Paint()..color = light);
    final inner = Rect.fromCircle(center: c, radius: r * 0.80);
    canvas.drawOval(
        inner,
        Paint()
          ..shader = const LinearGradient(
                  colors: [gold, Color(0xFFEBA31C)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight)
              .createShader(inner));
    final star = Path();
    for (var i = 0; i < 10; i++) {
      final a = -pi / 2 + i * pi / 5;
      final d = r * (i.isEven ? 0.56 : 0.27);
      final p = c + Offset(cos(a) * d, sin(a) * d);
      i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
    }
    star.close();
    canvas.drawPath(star, Paint()..color = deep);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 판의 깃발 — 모든 모드가 같은 아이콘을 쓴다. [cell]은 칸 크기.
Widget boardFlagIcon(double cell, Color color) =>
    Icon(CupertinoIcons.flag_fill, size: cell * boardFlagScale, color: color);
const boardFlagScale = 0.8;

/// 판의 지뢰 — 앱 아이콘의 지뢰를 작은 칸에서도 알아보게 가시를 몸통에 붙인 모양.
/// 황금지뢰는 몸통만 노랗게 칠한다(가시까지 노라면 해처럼 보인다). [size]는 가시까지 넣은 지름.
void paintMine(Canvas canvas, Offset center, double size,
    {bool golden = false, required Color color}) {
  canvas
    ..save()
    ..translate(center.dx, center.dy)
    ..scale(size / 2 / 330); // 좌표는 앱 아이콘 1024px 기준, 몸통 반지름 230
  final fill = Paint()..color = color;
  for (var i = 0; i < 8; i++) {
    canvas
      ..drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(-32, -330, 64, 330),
              const Radius.circular(32)),
          fill)
      ..rotate(pi / 4);
  }
  canvas.drawCircle(Offset.zero, 230, fill);
  if (golden) {
    canvas.drawCircle(
        Offset.zero, 192, Paint()..color = const Color(0xFFFFC928));
  }
  canvas
    ..drawCircle(
        const Offset(-78, -92),
        47,
        Paint()
          ..color = !golden && color.computeLuminance() > 0.8
              ? Colors.black38
              : Colors.white)
    ..restore();
}

const boardMineScale = 0.74;

class MineIcon extends StatelessWidget {
  const MineIcon(this.size,
      {super.key, this.golden = false, required this.color});
  final double size;
  final bool golden;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.square(size), painter: _MinePainter(golden, color));
}

class _MinePainter extends CustomPainter {
  const _MinePainter(this.golden, this.color);
  final bool golden;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) =>
      paintMine(canvas, size.center(Offset.zero), size.width,
          golden: golden, color: color);

  @override
  bool shouldRepaint(_MinePainter o) => o.golden != golden || o.color != color;
}

/// 앱 아이콘·스플래시의 지뢰를 제 색 그대로 그린다(홈 타이틀용). 좌표와 색은
/// `tool/make_splash.swift`의 drawMine과 같다 — 모양을 바꾸면 같이 고칠 것.
class AppMineIcon extends StatelessWidget {
  const AppMineIcon(this.size, {super.key});
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.square(size), painter: const _AppMinePainter());
}

class _AppMinePainter extends CustomPainter {
  const _AppMinePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..scale(size.width / 2 / 361); // 361 = 중심에서 심지 불꽃 위 끝까지
    const spark = Offset(166, -306);
    void circle(Offset c, double r, int color) =>
        canvas.drawCircle(c, r, Paint()..color = Color(color));
    // 어두운 배경에 묻히지 않게 조금 큰 밝은 모양을 먼저 깔고 그 위에 남색을 그린다.
    for (final (edge, color) in const [(11.0, 0xFFE8E8EC), (0.0, 0xFF0A142B)]) {
      final paint = Paint()..color = Color(color);
      for (var i = 0; i < 8; i++) {
        canvas
          ..drawRRect(
              RRect.fromRectAndRadius(
                  const Rect.fromLTWH(-28, -330, 56, 85).inflate(edge),
                  Radius.circular(28 + edge)),
              paint)
          ..rotate(pi / 4);
      }
      canvas.drawLine(
          const Offset(70, -205), spark, paint..strokeWidth = 40 + 2 * edge);
      circle(Offset.zero, 230 + edge, color);
    }
    circle(spark, 55, 0xFFFF8C2E);
    circle(spark, 28, 0xFFF7E060);
    circle(const Offset(-82, -102), 47, 0xFFDADCE0);
  }

  @override
  bool shouldRepaint(_AppMinePainter o) => false;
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
      {super.key, this.bold = false, this.stroke = 0.165, this.shadows});
  final IconData icon;
  final double pt;
  final Color color;

  /// 선으로 된 기호(화살표·X·체크 등)를 `.bold`처럼 굵게.
  final bool bold;

  /// 왼쪽·오른쪽 꺾쇠의 선 굵기(글꼴 크기 1 기준).
  final double stroke;
  final List<Shadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final size = pt * 1.22;
    if (icon == sfTrophy ||
        icon == sfSeal ||
        icon == sfCrown ||
        icon == sfFlagCheckered ||
        icon == sfMyLocation) {
      return CustomPaint(
          size: Size.square(size), painter: _SfPainter(icon, pt, color));
    }
    if (icon == CupertinoIcons.chevron_left ||
        icon == CupertinoIcons.chevron_right) {
      return CustomPaint(
          size: Size(pt * 0.79, pt * 1.05),
          painter: _SfPainter(icon, pt, color, stroke));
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
/// 구글 Material Symbols `my_location`(내 자리로) — 직접 그림.
const sfMyLocation = Icons.my_location;
/// SF `hand.tap.fill` 자리(모양이 가장 비슷한 Material 글리프를 키워 씀).
const sfHandTap = Icons.touch_app;

/// 좌표는 글꼴 크기 1 기준(가운데가 원점).
class _SfPainter extends CustomPainter {
  _SfPainter(this.icon, this.pt, this.color, [this.stroke = 0.165]);
  final IconData icon;
  final double pt, stroke;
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
            ..strokeWidth = stroke * pt
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round);
      return;
    }
    canvas.translate(size.width / 2, size.height / 2);
    if (icon == sfMyLocation) {
      canvas.scale(size.width / 24); // 원래 그림의 24×24 좌표
      canvas.translate(-12, -12);
      final line = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      const c = Offset(12, 12);
      canvas.drawCircle(c, 7.95, line);
      canvas.drawCircle(c, 3, line);
      for (final d in const [Offset(0, 1), Offset(0, -1), Offset(1, 0), Offset(-1, 0)]) {
        canvas.drawLine(c + d * 8.9, c + d * 10.95, line);
      }
      return;
    }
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
      o.icon != icon || o.pt != pt || o.color != color || o.stroke != stroke;
}

/// iOS 시스템 글꼴 안의 이모지는 작은 크기에서 글자보다 크게 그려진다(원본 실측:
/// 16pt까지 1.25배, 24pt부터 1배). Flutter는 항상 1배라 보정한다.
double emojiSize(double pt) {
  if (defaultTargetPlatform != TargetPlatform.iOS || pt >= 24) return pt;
  return pt <= 16 ? pt * 1.25 : 20 + (pt - 16) / 2;
}

/// 코드 속 이모지는 화면에 이모지로 나오지 않고 이 구글 아이콘으로 그려진다(색은 홀로 쓸 때의 기본색,
/// null이면 글자색). 동전·깃발·지뢰는 판과 같은 그림을 쓴다. 새 이모지를 쓰려면 여기에 먼저 넣을 것
/// — 빠지면 `test/app_icon_test.dart`가 알려 준다.
const _appIcons = <String, (IconData, Color?)>{
  '🚩': (CupertinoIcons.flag_fill, AppTheme.dangerRed),
  '📣': (Icons.campaign_rounded, AppTheme.oppColor),
  '📢': (Icons.campaign_rounded, AppTheme.oppColor),
  '📡': (CupertinoIcons.dot_radiowaves_left_right, AppTheme.radarSky),
  '🙂': (Icons.sentiment_satisfied_alt_rounded, null),
  '😎': (Icons.sentiment_very_satisfied_rounded, AppTheme.multiAccent),
  '😵': (Icons.sentiment_very_dissatisfied_rounded, AppTheme.dangerRed),
  '🎉': (Icons.celebration_rounded, AppTheme.gold),
  '✨': (Icons.auto_awesome_rounded, AppTheme.gold),
  '🏆': (Icons.emoji_events_rounded, AppTheme.gold),
  '🏅': (Icons.workspace_premium_rounded, AppTheme.gold),
  '🥇': (Icons.workspace_premium_rounded, AppTheme.gold),
  '🥈': (Icons.workspace_premium_rounded, Color(0xFFA3ABB5)),
  '🥉': (Icons.workspace_premium_rounded, Color(0xFFC4824A)),
  '🎲': (Icons.casino_rounded, AppTheme.multiAccent),
  '💎': (Icons.diamond_rounded, AppTheme.radarSky),
  '🤝': (Icons.handshake_rounded, Color(0xFF66B38C)),
  '👋': (Icons.waving_hand_rounded, AppTheme.gold),
  '⏸': (Icons.pause_circle_rounded, AppTheme.soloAccent),
  '⏱': (Icons.timer_rounded, AppTheme.soloAccent),
  '🎯': (Icons.gps_fixed_rounded, AppTheme.soloAccent),
  '🏁': (Icons.sports_score_rounded, AppTheme.multiAccent),
  '🖼': (Icons.image_rounded, AppTheme.itemPurple),
  '👆': (Icons.touch_app_rounded, AppTheme.soloAccent),
  '🔢': (Icons.pin_rounded, AppTheme.soloAccent),
  '🕹': (Icons.gamepad_rounded, null),
  '🔘': (Icons.radio_button_checked_rounded, null),
  '🧠': (Icons.psychology_rounded, null),
  '🚀': (Icons.rocket_launch_rounded, null),
  '🎮': (Icons.sports_esports_rounded, null),
  '🔑': (Icons.key_rounded, AppTheme.gold),
  '🤖': (Icons.smart_toy_rounded, AppTheme.soloAccent),
  '🏃': (Icons.directions_run_rounded, AppTheme.soloAccent),
  '🧭': (Icons.explore_rounded, AppTheme.soloAccent),
  '🧱': (Icons.route_rounded, AppTheme.multiAccent),
  '🌶': (Icons.local_fire_department_rounded, AppTheme.dangerRed),
  '🌫': (Icons.foggy, Color(0xFF7488A8)),
  '❌': (Icons.close_rounded, AppTheme.dangerRed),
  '🔄': (CupertinoIcons.arrow_clockwise, AppTheme.soloAccent),
  '💔': (Icons.heart_broken, AppTheme.dangerRed),
  '🔗': (Icons.link, AppTheme.soloAccent),
  '✏': (Icons.edit, AppTheme.soloAccent),
  '🗑': (Icons.delete, AppTheme.dangerRed),
  '⚠': (Icons.warning_rounded, AppTheme.oppColor),
};

/// 구글 아이콘에 없어 직접 그린 모양 — 좌표는 구글 아이콘과 같은 24×24 칸.
/// 뽑기: 창이 셋인 슬롯머신(×3 뽑기와 같은 모양).
final _slotMachine = () {
  final p = Path()
    ..fillType = PathFillType.evenOdd
    ..addRRect(RRect.fromLTRBR(1.5, 4.5, 18.5, 19.5, const Radius.circular(3)));
  for (final x in const [3.6, 8.2, 12.8]) {
    p
      ..addRRect(RRect.fromLTRBR(x, 7.5, x + 3.6, 16.5, const Radius.circular(.9)))
      ..addOval(Rect.fromCircle(center: Offset(x + 1.8, 12), radius: 1.2));
  }
  final lever = Path()
    ..addRRect(RRect.fromLTRBR(17.5, 12, 21.9, 13.8, const Radius.circular(.9)))
    ..addRRect(RRect.fromLTRBR(20.1, 6, 21.9, 13.8, const Radius.circular(.9)))
    ..addOval(Rect.fromCircle(center: const Offset(21, 5.6), radius: 2.1));
  return Path.combine(PathOperation.union, p, lever);
}();

/// 지뢰 대결: 엇갈린 두 칼. 겹치는 곳은 뒤 칼을 조금 끊어 두 자루로 보이게 한다.
final _swords = () {
  Path turned(Path p, double angle) => p.transform((Matrix4.identity()
        ..translateByDouble(12, 12, 0, 1)
        ..rotateZ(angle))
      .storage);
  final sword = Path()
    ..addPolygon(const [
      Offset(0, -13.6),
      Offset(1.6, -11.4),
      Offset(1.6, 5),
      Offset(-1.6, 5),
      Offset(-1.6, -11.4),
    ], true)
    ..addRRect(RRect.fromLTRBR(-4.4, 5, 4.4, 7.2, const Radius.circular(1.1)))
    ..addRRect(RRect.fromLTRBR(-1.1, 6, 1.1, 12.6, const Radius.circular(1.1)));
  final gap = Path()..addRect(const Rect.fromLTRB(-2.6, -12, 2.6, 4));
  return Path.combine(
      PathOperation.union,
      Path.combine(
          PathOperation.difference, turned(sword, -pi / 4), turned(gap, pi / 4)),
      turned(sword, pi / 4));
}();

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.path, this.color);
  final Path path;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..scale(size.width / 24)
    ..drawPath(path, Paint()..color = color);

  @override
  bool shouldRepaint(_GlyphPainter o) => o.path != path || o.color != color;
}

/// 기기에서 움직임 줄이기를 켰는지. iOS의 '동작 줄이기'는 disableAnimations에 들어오지 않아 따로 본다.
bool reduceMotionOf(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
    View.of(context).platformDispatcher.accessibilityFeatures.reduceMotion;

/// 이모지 자리의 아이콘 — [pt]는 이모지였을 때의 글꼴 크기. [color]를 주면 그 색 하나로 그린다.
class AppIcon extends StatelessWidget {
  const AppIcon(this.emoji, this.pt, {super.key, this.color});
  final String emoji;
  final double pt;
  final Color? color;

  static String _key(String emoji) => emoji.replaceAll('\uFE0F', '');

  static bool has(String emoji) =>
      const {'🪙', '💣', '💰', '💥', '🎰', '⚔'}.contains(_key(emoji)) ||
      _appIcons.containsKey(_key(emoji));

  @override
  Widget build(BuildContext context) {
    final ink = color ?? AppTheme.of(context).text;
    return Semantics(
      label: emoji,
      // 그림마다 크기가 조금 달라도 줄과 줄이 어긋나지 않게 같은 칸에 넣는다.
      child: SizedBox.square(
        dimension: pt * 1.2,
        child: Center(
          child: switch (_key(emoji)) {
            '🪙' => CoinIcon(size: pt * 1.1),
            '💣' => MineIcon(pt * 1.1, color: ink),
            '💰' => MineIcon(pt * 1.1, golden: true, color: ink),
            '💥' => MineIcon(pt * 1.1, color: color ?? AppTheme.dangerRed),
            '🎰' => CustomPaint(
                size: Size.square(pt * 1.2),
                painter: _GlyphPainter(_slotMachine, color ?? AppTheme.gold)),
            '⚔' => CustomPaint(
                size: Size.square(pt * 1.2),
                painter: _GlyphPainter(_swords, color ?? AppTheme.dangerRed)),
            _ => Icon(_appIcons[_key(emoji)]!.$1,
                size: pt * 1.2,
                color: color ?? _appIcons[_key(emoji)]!.$2 ?? ink),
          },
        ),
      ),
    );
  }
}

/// 원본(SwiftUI)처럼 보이는 문장 — 이모지는 [AppIcon]으로 바꿔 그리고, 한글은 글자 중간이 아니라
/// 띄어쓰기에서만 줄을 바꾼다(글자 사이에 보이지 않는 줄바꿈 금지 문자를 넣음).
/// 아이콘은 글자색을 따르되 깃발·메달은 제 색을 지킨다. [AppIcon]에 없는 이모지(공지·우편에
/// 적힌 것)는 [emojiSize]로 키워 그대로 보여 준다.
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
    final color = style.color ?? DefaultTextStyle.of(context).style.color!;
    final spans = <InlineSpan>[];
    text.splitMapJoin(_emoji, onMatch: (m) {
      final emoji = m[0]!;
      spans.add(AppIcon.has(emoji)
          ? WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: AppIcon(emoji, pt,
                  color: const {'🚩', '🥇', '🥈', '🥉'}.contains(emoji)
                      ? null
                      : color))
          : TextSpan(text: emoji, style: big));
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
