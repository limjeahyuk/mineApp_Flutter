import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// 디자인 시안의 직접 그린 선 아이콘(24 격자, 2px 둥근 선). 색은 `color`(글자색)를 따른다.
enum Ic {
  treasure, coop, quick, bot, invite, faceSmile, faceWin, faceLose, refresh,
  flag, more, back, chevron, close, bell, gift, shop, coin, guide, trophy,
  medal, person, sliders, copy, share, autoFlag, radar, megaphone, lock,
  check, mine, clock, zoom, room, code,
}

const _paths = <Ic, String>{
  Ic.treasure: '<path d="M7 4h10l4 5.5L12 20.5 3 9.5z"/><path d="M3 9.5h18"/><path d="M9.5 4L12 9.5 14.5 4"/><path d="M12 9.5v11"/>',
  Ic.coop: '<circle cx="8.5" cy="8.5" r="3.2"/><circle cx="16.5" cy="9.5" r="2.7"/><path d="M2.8 19.5c.6-3 3-5 5.7-5s5.1 2 5.7 5"/><path d="M15 14.6c.5-.1 1-.1 1.5-.1 2.4 0 4.3 1.8 4.8 4.5"/>',
  Ic.quick: '<path d="M13.5 3L5.5 13.5h6L10.5 21l8-10.5h-6z"/>',
  Ic.bot: '<rect x="4.5" y="8" width="15" height="11.5" rx="3"/><path d="M12 8V4.5"/><circle cx="12" cy="3.8" r="1" fill="currentColor" stroke="none"/><circle cx="9" cy="13.5" r="1.3" fill="currentColor" stroke="none"/><circle cx="15" cy="13.5" r="1.3" fill="currentColor" stroke="none"/><path d="M2 12.5v3M22 12.5v3"/>',
  Ic.invite: '<circle cx="10" cy="8" r="4"/><path d="M3 20.5c.7-3.6 3.5-6 7-6 1.6 0 3 .5 4.2 1.3"/><path d="M18.5 14v6M15.5 17h6"/>',
  Ic.faceSmile: '<circle cx="12" cy="12" r="9"/><circle cx="9" cy="10" r="1.3" fill="currentColor" stroke="none"/><circle cx="15" cy="10" r="1.3" fill="currentColor" stroke="none"/><path d="M8.5 14.2a4 4 0 0 0 7 0"/>',
  Ic.faceWin: '<circle cx="12" cy="12" r="9"/><path d="M5.5 9.5h13"/><path d="M6.5 9.5h4.5v1.2a2.25 2.25 0 0 1-4.5 0z" fill="currentColor"/><path d="M13 9.5h4.5v1.2a2.25 2.25 0 0 1-4.5 0z" fill="currentColor"/><path d="M9 15.2a3.6 3.6 0 0 0 6 0"/>',
  Ic.faceLose: '<circle cx="12" cy="12" r="9"/><path d="M7.6 8.6l2.8 2.8M10.4 8.6l-2.8 2.8M13.6 8.6l2.8 2.8M16.4 8.6l-2.8 2.8"/><path d="M9 16.6a4 4 0 0 1 6 0"/>',
  Ic.refresh: '<path d="M19.5 12a7.5 7.5 0 1 1-2.2-5.3"/><path d="M19.5 4.5v4h-4"/>',
  Ic.flag: '<path d="M6 21V4"/><path d="M6 4h11l-2.5 4.5L17 13H6"/>',
  Ic.more: '<circle cx="5.5" cy="12" r="1.7" fill="currentColor" stroke="none"/><circle cx="12" cy="12" r="1.7" fill="currentColor" stroke="none"/><circle cx="18.5" cy="12" r="1.7" fill="currentColor" stroke="none"/>',
  Ic.back: '<path d="M15 5l-7 7 7 7"/>',
  Ic.chevron: '<path d="M9.5 6l6 6-6 6"/>',
  Ic.close: '<path d="M6.5 6.5l11 11M17.5 6.5l-11 11"/>',
  Ic.bell: '<path d="M6 17v-6a6 6 0 0 1 12 0v6"/><path d="M4 17h16"/><path d="M10 20.5h4"/>',
  Ic.gift: '<rect x="4" y="11" width="16" height="9.5" rx="1.5"/><rect x="3" y="7" width="18" height="4" rx="1"/><path d="M12 7v13.5"/><path d="M12 7C10.5 4 7.5 3.5 7.5 5.5S10 7 12 7c2 0 4.5 0 4.5-1.5S13.5 4 12 7z"/>',
  Ic.shop: '<path d="M5 8h14l-1.2 11.2a1.5 1.5 0 0 1-1.5 1.3H7.7a1.5 1.5 0 0 1-1.5-1.3z"/><path d="M9 10V7a3 3 0 0 1 6 0v3"/>',
  Ic.coin: '<circle cx="12" cy="12" r="8.5"/><circle cx="12" cy="12" r="4.5"/>',
  Ic.guide: '<path d="M12 6.5C10.5 5 8 4.5 4 4.5v14c4 0 6.5.5 8 2 1.5-1.5 4-2 8-2v-14c-4 0-6.5.5-8 2z"/><path d="M12 6.5v14"/>',
  Ic.trophy: '<path d="M7.5 4h9v5a4.5 4.5 0 0 1-9 0z"/><path d="M7.5 6h-3v1.5a3 3 0 0 0 3 3"/><path d="M16.5 6h3v1.5a3 3 0 0 1-3 3"/><path d="M12 13.5v7"/><path d="M8 20.5h8"/>',
  Ic.medal: '<circle cx="12" cy="15" r="5.5"/><path d="M9 10.2L6.5 3.5h3.5l2 5"/><path d="M15 10.2l2.5-6.7H14l-2 5"/>',
  Ic.person: '<circle cx="12" cy="8" r="4"/><path d="M4.5 20.5c.8-3.6 3.8-6 7.5-6s6.7 2.4 7.5 6"/>',
  Ic.sliders: '<path d="M4 7h9M18 7h2M4 17h2M11 17h9"/><circle cx="15.5" cy="7" r="2.5"/><circle cx="8.5" cy="17" r="2.5"/>',
  Ic.copy: '<rect x="8.5" y="8.5" width="11.5" height="11.5" rx="2"/><path d="M15.5 8.5V6a2 2 0 0 0-2-2H6a2 2 0 0 0-2 2v7.5a2 2 0 0 0 2 2h2.5"/>',
  Ic.share: '<path d="M12 14.5v-11"/><path d="M8 7.5l4-4 4 4"/><path d="M8.5 10.5h-2A1.5 1.5 0 0 0 5 12v7a1.5 1.5 0 0 0 1.5 1.5h11A1.5 1.5 0 0 0 19 19v-7a1.5 1.5 0 0 0-1.5-1.5h-2"/>',
  Ic.autoFlag: '<path d="M4.5 19.5L14 10"/><path d="M16.5 3v4M14.5 5h4"/><path d="M19.5 10v3M18 11.5h3"/><path d="M9.5 3.5v2M8.5 4.5h2"/>',
  Ic.radar: '<circle cx="12" cy="12" r="1.7" fill="currentColor" stroke="none"/><path d="M8.8 15.2a4.5 4.5 0 0 1 0-6.4"/><path d="M15.2 8.8a4.5 4.5 0 0 1 0 6.4"/><path d="M6 18a8.5 8.5 0 0 1 0-12"/><path d="M18 6a8.5 8.5 0 0 1 0 12"/>',
  Ic.megaphone: '<path d="M4 10v4a1 1 0 0 0 1 1h2.5l7.5 4.5v-15L7.5 9H5a1 1 0 0 0-1 1z"/><path d="M18.5 9.5a3.5 3.5 0 0 1 0 5"/>',
  Ic.lock: '<rect x="5" y="10.5" width="14" height="10" rx="2"/><path d="M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5"/>',
  Ic.check: '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
  Ic.mine: '<circle cx="12" cy="12" r="5.5"/><path d="M12 3v2.5M12 18.5V21M3 12h2.5M18.5 12H21M5.6 5.6l1.8 1.8M16.6 16.6l1.8 1.8M5.6 18.4l1.8-1.8M16.6 7.4l1.8-1.8"/>',
  Ic.clock: '<circle cx="12" cy="13.5" r="7.5"/><path d="M12 13.5v-4M9.5 2.5h5"/>',
  Ic.zoom: '<circle cx="10.5" cy="10.5" r="6.5"/><path d="M15.5 15.5l4.5 4.5M10.5 8v5M8 10.5h5"/>',
  Ic.room: '<rect x="4" y="4" width="16" height="16" rx="2"/><path d="M4 9.5h16"/><path d="M9.5 9.5V20"/>',
  Ic.code: '<path d="M4 9h16M4 15h16M10 4l-2 16M16 4l-2 16"/>',
};

/// 선 아이콘 한 개. 크기 기본 20, 색 기본은 주변 글자색.
class AppIcon extends StatelessWidget {
  const AppIcon(this.icon, {super.key, this.size = 20, this.color});
  final Ic icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFF888888);
    return SvgPicture.string(
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
      'stroke-linecap="round" stroke-linejoin="round">${_paths[icon]}</svg>',
      width: size,
      height: size,
      theme: SvgTheme(currentColor: c),
    );
  }
}
