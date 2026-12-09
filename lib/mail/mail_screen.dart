import 'package:flutter/cupertino.dart';

import '../core/haptics.dart';
import '../core/icons.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import 'mail.dart';

/// 선물함 시트 — Swift MailListView 이식. 운영이 보낸 선물을 최신순으로 보여주고,
/// "받기"로 코인·아이템을 지급한다(로컬에 수령 표시 → 1회만).
class MailScreen extends StatefulWidget {
  const MailScreen({super.key, this.service});
  final MailService? service;

  @override
  State<MailScreen> createState() => _MailScreenState();
}

class _MailScreenState extends State<MailScreen> {
  final LocalStore _s = LocalStore.shared;
  List<MailGift> _gifts = [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final list = await (widget.service ?? MailService()).fetchActive();
      if (mounted) setState(() => _gifts = list);
    } catch (_) {/* 기존 목록 유지 */}
    if (mounted) setState(() => _loaded = true);
  }

  void _claim(MailGift g) {
    if (_s.isMailClaimed(g.id)) return;
    Haptics.tap();
    _s.grantMailReward(
        coins: g.coins, flags: g.flags, megaphones: g.megaphones, radars: g.radars);
    _s.markMailClaimed(g.id);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    return SheetScaffold(
      title: '선물함',
      child: !_loaded && _gifts.isEmpty
          ? Center(child: CupertinoActivityIndicator(color: t.textSecondary))
          : _gifts.isEmpty
              ? _empty(t)
              : SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  child: AppList(
                      children: [for (final g in _gifts) _giftCard(t, g)]),
                ),
    );
  }

  Widget _empty(AppTheme t) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(Ic.gift, size: 36, color: t.text3),
            const SizedBox(height: 12),
            Text('받을 선물이 없어요',
                style: TextStyle(
                    color: t.text2, fontSize: 15, fontWeight: FontWeight.w500)),
          ],
        ),
      );

  Widget _giftCard(AppTheme t, MailGift g) {
    final claimed = _s.isMailClaimed(g.id);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(g.title,
              style: TextStyle(
                  color: t.text, fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(g.dateText,
              style: TextStyle(
                  color: t.text3, fontSize: 12, fontFeatures: AppText.tabular)),
          if (g.body.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(g.body,
                style: TextStyle(color: t.text2, fontSize: 14, height: 1.55)),
          ],
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: Text(g.rewardSummary,
                  style: TextStyle(
                      color: t.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      fontFeatures: AppText.tabular)),
            ),
            const SizedBox(width: 8),
            claimed
                ? const AppButton('받음', small: true, icon: Ic.check)
                : AppButton('받기', small: true, onTap: () => _claim(g)),
          ]),
        ],
      ),
    );
  }
}
