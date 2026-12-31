import 'package:flutter/material.dart';

import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import 'notice.dart';

/// 콜드런치 공지 바텀 시트 — 어두운 곳·아래로 끌기·닫기 = 이번만 닫기,
/// "오늘은 그만 보기" = 오늘 하루 이 공지 차단.
Future<void> showNoticePopup(BuildContext context, Notice notice) async {
  final t = AppTheme.of(context);
  final mute = await showAskSheet<bool>(
    context,
    gap: 22,
    actions: const [
      SheetAction('오늘은 그만 보기', true),
      SheetAction('닫기', false, color: AppTheme.accentGreen, ink: Colors.white),
    ],
    head: Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 15),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ExcludeSemantics(
              child: AppIcon('📣', 28 / 1.2, color: AppTheme.soloAccent)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 1),
                SfText(notice.title,
                    style: TextStyle(
                        color: t.text,
                        fontSize: 20,
                        height: 25 / 20,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 3),
                Text(notice.dateText,
                    style: TextStyle(
                        color: t.textSecondary, fontSize: 12, height: 16 / 12)),
              ],
            ),
          ),
        ],
      ),
    ),
    child: SizedBox(
      width: double.infinity,
      child: notice.body.isEmpty
          ? null
          : SfText(notice.body,
              style: TextStyle(color: t.text, fontSize: 15, height: 22 / 15)),
    ),
  );
  if (mute == true) LocalStore.shared.dismissNoticeForToday(notice.id);
}
