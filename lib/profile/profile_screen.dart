import 'dart:io';
import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' hide Title;
import 'package:flutter/services.dart' show MaxLengthEnforcement;
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../core/account_auth.dart';
import '../core/account_deletion.dart';
import '../core/apple_auth.dart';
import '../core/board.dart';
import '../core/cloud_backup.dart';
import '../core/google_auth.dart';
import '../core/haptics.dart';
import '../core/local_store.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../game/game_header.dart';
import '../progression/title.dart';

/// 내 정보 화면 — Swift StartView.ProfileView 이식.
/// 닉네임(그 자리에서 변경) + 장착 칭호 + 보유(코인·자동깃발) + 난이도별 기록 + 계정 연동 + 계정 삭제.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen(
      {super.key, this.deleteAccount = AccountDeletion.deleteAccount});
  final Future<void> Function() deleteAccount;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final LocalStore _s = LocalStore.shared;
  bool _linking = false;
  String? _linkMessage;
  bool _deleting = false;

  /// 삭제 취소·실패 결과 — 삭제 버튼 아래 안내 문구 자리에 대신 나온다.
  String? _deleteMessage;
  final _deleteMessageKey = GlobalKey();

  static const _maxName = 16;
  final _name = TextEditingController();
  bool _editing = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTheme.of(context);
    final page = PageScaffold(
      title: '내 정보',
      child: ListenableBuilder(
        listenable: _s,
        builder: (context, _) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _nameRow(t),
              const SizedBox(height: 8),
              // 이름을 고치는 동안에는 아래 버튼이 눌리지 않는다.
              AbsorbPointer(
                absorbing: _editing,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _walletSection(t),
                    const SizedBox(height: 18),
                    _recordList(t),
                    const SizedBox(height: 18),
                    _accountSection(t),
                    const SizedBox(height: 18),
                    _dangerSection(t),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // 이름을 고치다가 다른 곳을 누르면 저장하지 않고 그만둔다.
    return GestureDetector(
      excludeFromSemantics: true,
      onTap: _editing ? () => setState(() => _editing = false) : null,
      child: page,
    );
  }

  Widget _sectionLabel(AppTheme t, String text) => Text(text,
      style: TextStyle(
          color: t.textSecondary, fontSize: 13, fontWeight: FontWeight.w600));

  // MARK: 맨 위 줄 — 닉네임 · 연필 · 장착 칭호. 누르면 그 자리에서 이름을 고친다.

  Widget _nameRow(AppTheme t) {
    final titleName = _s.equippedTitleName;
    final row = LayoutBuilder(
      builder: (_, c) => Row(children: [
        Flexible(
          child: Text(_s.nickname,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textWidthBasis: TextWidthBasis.longestLine,
              style: TextStyle(
                  color: t.text, fontSize: 20, fontWeight: FontWeight.bold)),
        ),
        const SizedBox(width: 5),
        CustomPaint(
            size: const Size.square(17),
            painter: _PencilPainter(t.textSecondary)),
        const SizedBox(width: 8),
        // 큰 글씨에서도 이름이 보일 자리는 남긴다.
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: c.maxWidth * 0.6),
          child: titleName.isEmpty
              ? Text('칭호 미착용',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: t.textSecondary, fontSize: 12))
              : TitleBadge(name: titleName, size: 12),
        ),
      ]),
    );
    return Stack(children: [
      // 고치는 동안에도 자리를 지켜 아래 내용이 움직이지 않는다.
      Visibility.maintain(
        visible: !_editing,
        child: ExcludeSemantics(
          excluding: _editing,
          child: Semantics(
            button: true,
            label: '닉네임 변경',
            child: PlainButton(
              onTap: _startEditing,
              child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44), child: row),
            ),
          ),
        ),
      ),
      if (_editing) Positioned.fill(child: _nameEditor(t)),
    ]);
  }

  void _startEditing() {
    _name.text = _s.nickname;
    setState(() => _editing = true);
  }

  Widget _nameEditor(AppTheme t) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: () {}, // 회색 ✓를 눌러도 그만두지 않게
        child: Center(
          child: SizedBox(
            height: 40,
            // 칸 높이가 정해져 있어 글씨는 그 안에 들어갈 만큼만 커진다.
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.6,
              child: ValueListenableBuilder(
                valueListenable: _name,
                builder: (_, value, _) {
                  final empty = value.text.trim().isEmpty;
                  final count =
                      math.min(value.text.characters.length, _maxName);
                  return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: CupertinoTextField(
                            controller: _name,
                            autofocus: true,
                            maxLength: _maxName,
                            // 한글을 조합하는 중에 잘라 내면 글자가 깨진다.
                            maxLengthEnforcement: MaxLengthEnforcement
                                .truncateAfterCompositionEnds,
                            textInputAction: TextInputAction.done,
                            onEditingComplete: _saveName,
                            placeholder: '닉네임',
                            placeholderStyle: TextStyle(
                                color: t.textTertiary,
                                fontWeight: FontWeight.w400),
                            style: TextStyle(
                                color: t.text,
                                fontSize: 17,
                                fontWeight: FontWeight.bold),
                            cursorColor: AppTheme.soloAccent,
                            padding: const EdgeInsets.symmetric(horizontal: 13),
                            decoration: BoxDecoration(
                                color: t.surface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: AppTheme.soloAccent, width: 1.5)),
                            suffix: Padding(
                              padding: const EdgeInsets.only(right: 13),
                              child: Text('$count/$_maxName',
                                  style: TextStyle(
                                      color: t.textSecondary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Semantics(
                          button: true,
                          enabled: !empty,
                          label: '저장',
                          excludeSemantics: true,
                          onTap: empty ? null : _saveName,
                          child: GestureDetector(
                            onTap: empty ? null : _saveName,
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: SmoothBox(
                                  color: empty ? t.fill : AppTheme.accentGreen,
                                  borderRadius: BorderRadius.circular(12)),
                              child: Icon(Icons.check,
                                  size: 22,
                                  color: empty ? t.textTertiary : Colors.white),
                            ),
                          ),
                        ),
                      ]);
                },
              ),
            ),
          ),
        ),
      );

  /// 비었으면 저장하지 않고 계속 고친다.
  void _saveName() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    _s.nickname = name.characters.take(_maxName).toString().trimRight();
    setState(() => _editing = false);
  }

  // MARK: 보유 — 코인 잔액 + 뽑기로 모은 아이템

  Widget _walletSection(AppTheme t) {
    Widget chip(Widget icon, String value, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: SmoothBox(
                color: t.fill, borderRadius: BorderRadius.circular(12)),
            child: Row(
              children: [
                icon,
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(value,
                        style: TextStyle(
                            color: t.text,
                            fontSize: 17,
                            fontWeight: FontWeight.w800, fontFamily: roundedFont)),
                    const SizedBox(height: 2),
                    Text(label,
                        style: TextStyle(
                            color: t.textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w500)),
                  ],
                ),
              ],
            ),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel(t, '보유'),
        const SizedBox(height: 10),
        Row(children: [
          chip(const CoinIcon(size: 24), formatNumber(_s.coins), '코인'),
          const SizedBox(width: 10),
          chip(const AppIcon('🚩', 22),
              '${_s.ownedFlags}', '자동깃발'),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          chip(const AppIcon('📡', 22), '${_s.ownedRadars}', '레이더'),
          const SizedBox(width: 10),
          chip(const AppIcon('📣', 22), '${_s.ownedMegaphones}', '확성기'),
        ]),
      ],
    );
  }

  // MARK: 난이도별 기록

  Widget _recordList(AppTheme t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel(t, '난이도별 기록'),
        for (final d in Difficulty.values) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: SmoothBox(
                color: t.fill, borderRadius: BorderRadius.circular(12)),
            child: Row(
              children: [
                Text(d.label,
                    style: TextStyle(
                        color: t.text,
                        fontSize: 16,
                        fontWeight: FontWeight.bold)),
                const Spacer(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (_s.soloBest(d) != null)
                      Text('최고 ${timeLabel(_s.soloBest(d)!)}',
                          style: TextStyle(
                              color: t.text,
                              fontSize: 14,
                              fontWeight: FontWeight.w600))
                    else
                      Text('기록 없음',
                          style: TextStyle(
                              color: t.textTertiary,
                              fontSize: 14,
                              fontWeight: FontWeight.w500)),
                    if (_s.soloClearCount(d) > 0) ...[
                      const SizedBox(height: 2),
                      Text('클리어 ${_s.soloClearCount(d)}회',
                          style: TextStyle(
                              color: t.textSecondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w500)),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // MARK: 계정 연동 (Apple · Google)

  String? _providerEmail(String providerId) {
    User? u;
    try {
      u = FirebaseAuth.instance.currentUser;
    } catch (_) {}
    if (u == null) return null;
    for (final p in u.providerData) {
      if (p.providerId == providerId) return p.email;
    }
    return null;
  }

  Widget _accountSection(AppTheme t) {
    final appleLinked = AppleAuth.isLinked;
    final googleLinked = GoogleAuth.isLinked;
    final showApple = Platform.isIOS || appleLinked;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionLabel(t, '계정 연동'),
        const SizedBox(height: 10),
        if (showApple) ...[
          if (appleLinked)
            _linkedRow(t, 'Apple 계정 연동됨', _providerEmail('apple.com'))
          else
            Opacity(
              opacity: _linking ? 0.6 : 1,
              child: PlainButton(
                onTap: _linking ? null : () => _runLogin(AppleAuth.signIn),
                child: Container(
                  height: 48,
                  decoration: SmoothBox(
                      color: t.dark ? Colors.white : Colors.black,
                      borderRadius: BorderRadius.circular(12)),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CustomPaint(
                          size: const Size(12, 14.5),
                          painter: AppleLogoPainter(
                              color: t.dark ? Colors.black : Colors.white)),
                      const SizedBox(width: 6),
                      Text('Apple로 계속하기',
                          style: TextStyle(
                              color: t.dark ? Colors.black : Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 10),
        ],
        if (googleLinked)
          _linkedRow(t, 'Google 계정 연동됨', _providerEmail('google.com'))
        else
          PlainButton(
            onTap: _linking ? null : () => _runLogin(GoogleAuth.signIn),
            child: Opacity(
              opacity: _linking ? 0.6 : 1,
              child: Container(
                height: 48,
                decoration: SmoothBox(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF747775))),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CustomPaint(size: Size(18, 18), painter: _GoogleLogoPainter()),
                    SizedBox(width: 8),
                    Text('Google로 계속하기',
                        style: TextStyle(
                            color: Color(0xFF1F1F1F),
                            fontSize: 17,
                            fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ),
        if (!appleLinked && !googleLinked) ...[
          const SizedBox(height: 10),
          SfText('로그인하면 코인·닉네임·기록·전적이 안전하게 보관되어, 기기를 바꿔도 그대로 복구할 수 있어요.',
              style: TextStyle(color: t.textSecondary, fontSize: 12)),
        ],
        if (_linkMessage != null) ...[
          const SizedBox(height: 10),
          SfText(_linkMessage!,
              style: TextStyle(
                  color: t.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500)),
        ],
      ],
    );
  }

  Widget _linkedRow(AppTheme t, String title, String? subtitle) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration:
          SmoothBox(color: t.fill, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          const SfIcon(CupertinoIcons.checkmark_seal_fill, 22, Colors.green),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        color: t.text,
                        fontSize: 15,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                Text(subtitle ?? '기기를 바꿔도 기록이 복구돼요',
                    style: TextStyle(color: t.textSecondary, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static const _syncLater = '연동은 됐지만 기록을 아직 불러오지 못했어요. 연결되면 자동으로 다시 시도해요.';

  /// 연동 결과(Apple·Google 공통) — 데이터 동기화(머지) + 안내 메시지.
  Future<void> _runLogin(Future<LinkOutcome> Function() login) async {
    setState(() {
      _linking = true;
      _linkMessage = null;
    });
    final outcome = await login();
    String? msg;
    switch (outcome) {
      case LinkLinked(:final uid, :final suggestedName):
        msg = await CloudBackup.syncAfterLink(uid, suggestedName)
            ? '연동 완료! 이제 기기를 바꿔도 기록이 복구돼요.'
            : _syncLater;
      case LinkSwitched(:final uid, :final suggestedName):
        msg = await CloudBackup.syncAfterLink(uid, suggestedName)
            ? '기존 계정의 기록을 불러왔어요.'
            : _syncLater;
      case LinkCancelled():
        break;
      case LinkFailed(:final error):
        msg = '연동에 실패했어요: $error';
    }
    if (!mounted) return;
    setState(() {
      _linking = false;
      _linkMessage = msg;
    });
  }

  // MARK: 계정 삭제 (회원탈퇴)

  Widget _dangerSection(AppTheme t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(
            color: t.dark ? const Color(0x99545458) : const Color(0x4A3C3C43),
            thickness: 0.33,
            height: 12.33),
        const SizedBox(height: 8),
        PlainButton(
          onTap: _deleting
              ? null
              : () {
                  Haptics.tap();
                  _confirmDelete();
                },
          child: Container(
            height: 48,
            decoration: SmoothBox(
                color: Colors.red.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_deleting)
                  const CupertinoActivityIndicator(color: Colors.red)
                else
                  const SfIcon(CupertinoIcons.trash, 15, Colors.red),
                const SizedBox(width: 8),
                Text(_deleting ? '삭제 중…' : '계정 삭제',
                    style: const TextStyle(
                        color: Colors.red,
                        fontSize: 15,
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (_deleteMessage case final message?)
          Semantics(
            key: _deleteMessageKey,
            liveRegion: true,
            child: SfText(message,
                style: TextStyle(
                    color: t.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600)),
          )
        else
          SfText('계정과 모든 기록·전적·코인·아이템이 영구 삭제되며 되돌릴 수 없어요.',
              style: TextStyle(color: t.textTertiary, fontSize: 11)),
      ],
    );
  }

  Future<void> _confirmDelete() async {
    setState(() => _deleteMessage = null);
    final t = AppTheme.of(context);
    final ok = await showAskSheet<bool>(
      context,
      gap: 23,
      bottom: 26,
      actions: const [
        SheetAction('취소', false),
        SheetAction('삭제', true, color: AppTheme.dangerRed, ink: Colors.white),
      ],
      child: Column(children: [
        const SizedBox(height: 2),
        SfText('계정을 삭제할까요?',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: t.text,
                fontSize: 20,
                height: 25 / 20,
                fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        SfText('계정과 모든 데이터(닉네임·기록·전적·코인·아이템)가\n영구 삭제돼요. 되돌릴 수 없어요.',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: t.textSecondary, fontSize: 14, height: 20 / 14)),
      ]),
    );
    if (ok != true || !mounted) return;
    setState(() => _deleting = true);
    try {
      await widget.deleteAccount();
      selectColorTheme('classic');
      if (!mounted) return;
      setState(() => _deleting = false);
      Navigator.of(context).maybePop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _deleting = false;
        _deleteMessage =
            e is DeletionCancelled ? e.toString() : '계정 삭제에 실패했어요: $e';
      });
      // 맨 아래 문구라 홈 막대에 가리거나 잘려 있을 수 있다 — 끝까지 내린다.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _deleteMessageKey.currentContext;
        if (c == null) return;
        final position = Scrollable.of(c).position;
        position.animateTo(position.maxScrollExtent,
            duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      });
    }
  }
}

/// 이름 옆 연필(선 모양) — Tabler Icons `pencil`(MIT). 24×24 좌표.
class _PencilPainter extends CustomPainter {
  const _PencilPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    canvas.drawPath(
        Path()
          ..moveTo(4, 20)
          ..lineTo(8, 20)
          ..lineTo(18.5, 9.5)
          ..arcToPoint(const Offset(14.5, 5.5),
              radius: const Radius.circular(2.828),
              largeArc: true,
              clockwise: false)
          ..lineTo(4, 16)
          ..lineTo(4, 20)
          ..moveTo(13.5, 6.5)
          ..lineTo(17.5, 10.5),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_PencilPainter old) => old.color != color;
}

/// 구글 로고(네 가지 색의 G).
class _GoogleLogoPainter extends CustomPainter {
  const _GoogleLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, stroke = w * 0.21;
    final ring = Rect.fromLTWH(0, 0, w, w).deflate(stroke / 2);
    // (시작 각도, 벌어진 각도, 색) — 0도가 오른쪽, 시계 방향.
    for (final (from, sweep, color) in const [
      (0.0, 45.0, Color(0xFF4285F4)),
      (45.0, 105.0, Color(0xFF34A853)),
      (150.0, 60.0, Color(0xFFFBBC05)),
      (210.0, 107.0, Color(0xFFEA4335)),
    ]) {
      canvas.drawArc(
          ring,
          from * math.pi / 180,
          sweep * math.pi / 180,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke
            ..color = color);
    }
    canvas.drawRect(
        Rect.fromLTRB(w * 0.5, w * 0.5 - stroke / 2, w, w * 0.5 + stroke / 2),
        Paint()..color = const Color(0xFF4285F4));
  }

  @override
  bool shouldRepaint(_GoogleLogoPainter old) => false;
}
