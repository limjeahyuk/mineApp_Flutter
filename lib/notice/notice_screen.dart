import 'package:flutter/cupertino.dart';

import '../core/icons.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import 'notice.dart';

/// 공지사항 화면 — Swift NoticeListView 이식. 고정 공지가 위로, 나머지는 최신순.
/// 열면 가장 새 공지 시각을 읽음으로 저장해 홈 종(bell)의 점을 끈다.
class NoticeScreen extends StatefulWidget {
  const NoticeScreen({super.key});

  @override
  State<NoticeScreen> createState() => _NoticeScreenState();
}

class _NoticeScreenState extends State<NoticeScreen> {
  final NoticeService _service = NoticeService();
  List<Notice>? _notices; // null=로딩 중

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await _service.fetchActive();
      if (!mounted) return;
      setState(() => _notices = list);
      if (list.isNotEmpty) {
        final newest = list
            .map((n) => n.date)
            .reduce((a, b) => a.isAfter(b) ? a : b);
        LocalStore.shared.markNoticesSeen(newest);
      }
    } catch (_) {
      if (mounted) setState(() => _notices = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return SheetScaffold(title: '공지사항', child: _content(t));
  }

  Widget _content(AppTheme t) {
    final notices = _notices;
    if (notices == null) {
      return Center(child: CupertinoActivityIndicator(color: t.textSecondary));
    }
    if (notices.isEmpty) return _emptyState(t);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: AppList(children: [for (final n in notices) _noticeRow(t, n)]),
    );
  }

  Widget _noticeRow(AppTheme t, Notice n) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              if (n.pinned) ...[
                const AppTag('고정', accent: true),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(n.title,
                    style: TextStyle(
                        color: t.text,
                        fontSize: 16,
                        fontWeight: FontWeight.w600)),
              ),
            ]),
            const SizedBox(height: 6),
            Text(n.dateText,
                style: TextStyle(
                    color: t.text3,
                    fontSize: 12,
                    fontFeatures: AppText.tabular)),
            if (n.body.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(n.body,
                  style: TextStyle(color: t.text2, fontSize: 14, height: 1.55)),
            ],
          ],
        ),
      );

  Widget _emptyState(AppTheme t) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(Ic.bell, size: 36, color: t.text3),
            const SizedBox(height: 12),
            Text('등록된 공지가 없어요',
                style: TextStyle(
                    color: t.text2, fontSize: 15, fontWeight: FontWeight.w500)),
          ],
        ),
      );
}
