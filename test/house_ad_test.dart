import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_app/shop/rewarded_ads.dart';

void main() {
  testWidgets('보상형 자체 광고는 5초가 지나야 닫히고 그때 한 번만 보상한다', (tester) async {
    final key = GlobalKey<NavigatorState>();
    var rewards = 0;
    await tester.pumpWidget(
        MaterialApp(navigatorKey: key, home: const SizedBox()));
    expect(HouseAd.presentRewarded(key.currentState!, () => rewards++), isTrue);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('5'));
    await key.currentState!.maybePop(); // 안드로이드 뒤로 가기
    await tester.pump(const Duration(milliseconds: 300));
    expect(rewards, 0);

    await tester.pump(const Duration(seconds: 5));
    await tester.tap(find.byIcon(CupertinoIcons.xmark));
    await tester.pumpAndSettle();
    expect(rewards, 1);
  });
}
