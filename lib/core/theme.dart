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

  /// 시안 표면색에 대표색을 옅게 섞는다. 다크는 조금 더 진하게.
  Color tint(Color base, bool dark) =>
      tinted ? Color.lerp(base, accent, dark ? 0.10 : 0.08)! : base;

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

/// 디자인 시안(app.css) 팔레트 — 다크 우선 grayscale + 포인트 파랑 1색, 다크/라이트 두 벌.
/// 표면색(배경·카드·보드)에만 색상 테마(스킨) 틴트가 들어가고 글자색은 무채색.
class AppTheme {
  AppTheme(this.dark);
  final bool dark;

  static AppTheme of(BuildContext c) =>
      AppTheme(Theme.of(c).brightness == Brightness.dark);

  /// 표면용(색상 테마 틴트 적용).
  Color _g(int d, int l) => ColorTheme.active.tint(Color(dark ? d : l), dark);
  Color _c(int d, int l) => Color(dark ? d : l);

  // 배경 / 표면 (--bg --surface --card --card2 --seg-on --line)
  Color get bg => _g(0xFF121314, 0xFFF4F4F5);
  Color get surface => _g(0xFF18191B, 0xFFF4F4F5);
  Color get card => _g(0xFF202124, 0xFFFFFFFF);
  Color get card2 => _g(0xFF2B2C2F, 0xFFEAEAEC);
  Color get segOn => _g(0xFF3D3E42, 0xFFFFFFFF);
  Color get line => _g(0xFF2F3033, 0xFFE4E4E7);
  Color get peek => _c(0xFF070708, 0xFFD6D6DA);
  Color get dim => dark ? const Color(0x8C000000) : const Color(0x52000000);
  List<BoxShadow> get shadow => [
        BoxShadow(
            color: Colors.black.withValues(alpha: dark ? .35 : .10),
            blurRadius: 24,
            offset: const Offset(0, 8))
      ];

  // 예전 이름(화면 코드 호환): fill=카드, fillElevated=카드2, border=선.
  Color get fill => card;
  Color get fillElevated => card2;
  Color get border => line;

  // 텍스트 (무채색)
  Color get text => _c(0xFFECECED, 0xFF17181A);
  Color get text2 => _c(0xFFA3A5AA, 0xFF55585E);
  Color get text3 => _c(0xFF8B8E94, 0xFF6B6E75);
  Color get textSecondary => text2;
  Color get textTertiary => text3;

  // 포인트(파랑)
  Color get accent => _c(0xFF6C9EF8, 0xFF1F5FD1);
  Color get accentBg => _c(0xFF2F6BD6, 0xFF1F5FD1);
  static const onAccent = Colors.white;
  Color get accentSoft =>
      dark ? const Color(0x246C9EF8) : const Color(0xFFE7EEFB);
  Color get glow => dark ? const Color(0x596C9EF8) : const Color(0x381F5FD1);

  // 게임 보드
  Color get boardFrame => _g(0xFF27282B, 0xFFD8D9DC);
  Color get cellClosed => _g(0xFF45474D, 0xFFC5C8CE);
  Color get cellRevealed => _g(0xFF1B1C1E, 0xFFFBFBFC);
  Color get cellFog => _g(0xFF2F3034, 0xFFE6E7E9);
  Color get cellHi => dark ? const Color(0x1AFFFFFF) : const Color(0xBFFFFFFF);
  Color get cellLo => dark ? const Color(0x59000000) : const Color(0x29000000);
  Color get cellExploded => const Color(0xFFE5484D);
  Color get flag => _c(0xFFFF5A4F, 0xFFD92D20);
  Color get opp => _c(0xFFFF9A4D, 0xFFC4620A);
  Color get mine => _c(0xFFECECED, 0xFF1B1C1F);
  // 예전 이름 호환
  Color get cellClosedTop => cellClosed;
  Color get cellClosedBottom => cellClosed;
  Color get cellClosedStroke => cellLo;
  Color get cellRevealedStroke => boardFrame;

  // 강조색 — 시안은 포인트 1색이라 대부분 accent로 모은다. 상대(주황)·위험(빨강)만 따로.
  static const soloAccent = Color(0xFF2F6BD6);
  static const multiAccent = Color(0xFF2F6BD6);
  static const meColor = Color(0xFF6C9EF8);
  static const oppColor = Color(0xFFFF9A4D);
  static const gold = Color(0xFFF2C74D);
  static const accentBlue = Color(0xFF2F6BD6);
  static const accentGreen = Color(0xFF2F6BD6);
  static const dangerRed = Color(0xFFE5484D);
  static const itemPurple = Color(0xFF6C9EF8);
  static const radarSky = Color(0xFF6C9EF8);
  static const ledRed = Color(0xFFE5484D);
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

/// 숫자(주변 지뢰 수) 색 — 시안 --n1..--n8.
Color minesweeperNumberColor(int n, bool dark) {
  const d = [0xFF6AAAFF, 0xFF5CD27A, 0xFFFF6B6B, 0xFFB78CFF, 0xFFFFB547, 0xFF4FD6D6, 0xFFECECED, 0xFFA3A5AA];
  const l = [0xFF1D5FD6, 0xFF198038, 0xFFD42C2C, 0xFF6A3FD0, 0xFFA85700, 0xFF0B7F80, 0xFF26282C, 0xFF6B6E75];
  final i = (n.clamp(1, 8)) - 1;
  return Color(dark ? d[i] : l[i]);
}
