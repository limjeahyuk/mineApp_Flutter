import 'package:flutter/material.dart';

import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import 'notice.dart';

/// 콜드런치 공지 팝업 — Swift NoticePopupView 이식.
/// 바깥 탭/닫기 = 이번만 닫기, "오늘은 그만 보기" = 오늘 하루 이 공지 팝업 차단.
Future<void> showNoticePopup(BuildContext context, Notice notice) {
  return showAppPopup<void>(context, (_) => _NoticePopup(notice: notice),
      dismissible: true); // 바깥 탭=닫기
}

class _NoticePopup extends StatelessWidget {
  const _NoticePopup({required this.notice});
  final Notice notice;

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    Widget action(String label, bool primary, VoidCallback onTap) => Expanded(
          child: PlainButton(
            onTap: onTap,
            child: SizedBox(
              height: 52,
              child: Center(
                child: Text(label,
                    style: TextStyle(
                        color: primary ? t.accent : t.text2,
                        fontSize: 15,
                        fontWeight:
                            primary ? FontWeight.w600 : FontWeight.w500)),
              ),
            ),
          ),
        );
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 342),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
                color: t.card,
                borderRadius: BorderRadius.circular(16),
                boxShadow: t.shadow),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 420),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            const AppTag('공지', accent: true),
                            const Spacer(),
                            Text(notice.dateText,
                                style: TextStyle(
                                    color: t.text3,
                                    fontSize: 12,
                                    fontFeatures: AppText.tabular)),
                          ]),
                          const SizedBox(height: 14),
                          Text(notice.title,
                              style: TextStyle(
                                  color: t.text,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700)),
                          if (notice.body.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(notice.body,
                                style: TextStyle(
                                    color: t.text2, fontSize: 15, height: 1.55)),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                Container(height: 1, color: t.line),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      action('오늘은 그만 보기', false, () {
                        LocalStore.shared.dismissNoticeForToday(notice.id);
                        Navigator.of(context).pop();
                      }),
                      Container(width: 1, color: t.line),
                      action('닫기', true, () => Navigator.of(context).pop()),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
