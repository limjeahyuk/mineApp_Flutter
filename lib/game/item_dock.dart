import 'package:flutter/material.dart';

import '../core/haptics.dart';
import '../core/icons.dart';
import '../core/theme.dart';
import '../core/ui.dart';

/// 멀티(대전·보물·협동) 하단의 "아이템" 버튼 — 누르면 반높이 시트에서 자동깃발·확성기·레이더를 쓴다.
/// 자동깃발 발동 대기(`probing`) 중엔 버튼이 "자동깃발 취소"(포인트색)로 바뀐다.
/// `probing`이 켜지면 호출부의 보드가 탭을 자동깃발(onProbe)로 보낸다.
class ItemButton extends StatelessWidget {
  const ItemButton({
    super.key,
    required this.tickets,
    required this.isPlaying,
    required this.probing,
    required this.onProbingChanged,
    this.megaphoneTickets,
    this.onMegaphone,
    this.radarTickets,
    this.onRadar,
  });

  final int tickets;
  final bool isPlaying;
  final bool probing;
  final ValueChanged<bool> onProbingChanged;

  /// 확성기 남은 수 — null이면 확성기 항목 없음(협동 전용).
  final int? megaphoneTickets;
  final VoidCallback? onMegaphone;

  /// 레이더 남은 수 — null이면 레이더 항목 없음.
  final int? radarTickets;
  final VoidCallback? onRadar;

  void _open(BuildContext context) {
    Haptics.tap();
    presentMediumSheet<void>(context, (ctx) {
      final t = AppTheme.of(ctx);
      Widget row(Ic icon, String title, int count, VoidCallback? use) => AppRow(
            icon: icon,
            title: title,
            subtitle: count > 0 ? '남은 $count개' : '상점에서 충전',
            trailing: AppButton('사용',
                small: true,
                onTap: use == null || count <= 0 || !isPlaying
                    ? null
                    : () {
                        Haptics.tap();
                        Navigator.pop(ctx);
                        use();
                      }),
          );
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text('아이템',
                  style: TextStyle(
                      color: t.text,
                      fontSize: 20,
                      fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 16),
            AppList(children: [
              row(Ic.autoFlag, '자동깃발', tickets,
                  () => onProbingChanged(true)),
              if (megaphoneTickets != null)
                row(Ic.megaphone, '확성기', megaphoneTickets!, onMegaphone),
              if (radarTickets != null)
                row(Ic.radar, '레이더', radarTickets!, onRadar),
            ]),
          ],
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (probing) {
      return AppButton('자동깃발 취소',
          small: true, icon: Ic.close, onTap: () {
        Haptics.tap();
        onProbingChanged(false);
      });
    }
    return AppButton('아이템',
        small: true,
        icon: Ic.autoFlag,
        kind: BtnKind.secondary,
        onTap: () => _open(context));
  }
}
