import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/haptics.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../game/game_header.dart';
import 'mail.dart';

/// 선물함 화면 — Swift MailListView 이식. 운영이 보낸 선물을 최신순으로 보여주고,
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

  static const _accent = Color.fromRGBO(242, 158, 64, 1); // 따뜻한 앰버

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
    return PageScaffold(
      title: '선물함',
      banner: true,
      child: !_loaded && _gifts.isEmpty
          ? Center(child: CupertinoActivityIndicator(color: t.textSecondary))
          : _gifts.isEmpty
              ? _empty(t)
              : ListView.separated(
                  padding: const EdgeInsets.all(20),
                  itemCount: _gifts.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, i) => _giftCard(t, _gifts[i]),
                ),
    );
  }

  // 원본은 홈 인디케이터 영역을 뺀 나머지의 가운데에 놓인다.
  Widget _empty(AppTheme t) => SafeArea(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SfIcon(CupertinoIcons.gift, 40, t.textTertiary),
            const SizedBox(height: 12),
            Text('받을 선물이 없어요',
                style: TextStyle(
                    color: t.textSecondary,
                    fontSize: 15,
                    fontWeight: FontWeight.w500)),
          ],
        ),
      ));

  Widget _giftCard(AppTheme t, MailGift g) {
    final claimed = _s.isMailClaimed(g.id);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: SmoothBox(
        color: t.fill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: claimed ? Colors.transparent : _accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const SfIcon(CupertinoIcons.gift_fill, 14, _accent),
            const SizedBox(width: 8),
            Expanded(
              child: SfText(g.title,
                  style: TextStyle(
                      color: t.text, fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ]),
          const SizedBox(height: 8),
          Text(g.dateText,
              style: TextStyle(
                  color: t.textTertiary,
                  fontSize: 11,
                  fontWeight: FontWeight.w500)),
          if (g.body.isNotEmpty) ...[
            const SizedBox(height: 10),
            SfText(g.body,
                style: TextStyle(color: t.textSecondary, fontSize: 14)),
          ],
          const SizedBox(height: 14),
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: SmoothBox(
                  color: _accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(100)),
              child: SfText(g.rewardSummary,
                  style: TextStyle(
                      color: t.text, fontSize: 14, fontWeight: FontWeight.bold)),
            ),
            const Spacer(),
            PlainButton(
              onTap: claimed ? null : () => _claim(g),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: SmoothBox(
                  color: claimed ? t.fill : _accent,
                  borderRadius: BorderRadius.circular(100),
                  border: Border.all(
                      color: claimed
                          ? t.border.withValues(alpha: 0.5)
                          : Colors.transparent),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  SfIcon(claimed ? CupertinoIcons.checkmark : CupertinoIcons.tray_arrow_down_fill, 12, claimed ? t.textTertiary : Colors.white),
                  const SizedBox(width: 5),
                  Text(claimed ? '받음' : '받기',
                      style: TextStyle(
                          color: claimed ? t.textTertiary : Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold)),
                ]),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}
