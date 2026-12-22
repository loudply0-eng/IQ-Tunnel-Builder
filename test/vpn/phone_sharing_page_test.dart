import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:iq_tunnel/vpn/phone_sharing_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('iq_tunnel/libxray');
  final calls = <MethodCall>[];
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const openButton = Key('open-platform-sharing-settings');

  setUp(calls.clear);
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  testWidgets('opening and resuming sharing page never launches settings automatically', (tester) async {
    messenger.setMockMethodCallHandler(channel, (call) async { calls.add(call); return true; });
    await tester.pumpWidget(const MaterialApp(home: PhoneSharingPage()));
    expect(calls, isEmpty);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    expect(find.textContaining('ما متحقق إن الأجهزة المرتبطة تمر عبر VPN'), findsOneWidget);
    expect(find.textContaining('اتصال محلي بين الأجهزة'), findsOneWidget);
    await tester.ensureVisible(find.byKey(openButton));
    await tester.tap(find.byKey(openButton));
    await tester.pumpAndSettle();
    expect(calls.map((x) => x.method), ['openPhoneSharingSettings']);
    expect(calls.single.arguments, isNull);
  });

  testWidgets('unavailable settings never triggers another call or changes settings', (tester) async {
    messenger.setMockMethodCallHandler(channel, (call) async { calls.add(call); return false; });
    await tester.pumpWidget(const MaterialApp(home: PhoneSharingPage()));
    await tester.ensureVisible(find.byKey(openButton));
    await tester.tap(find.byKey(openButton));
    await tester.pumpAndSettle();
    expect(calls, hasLength(1));
    expect(find.textContaining('افتح إعدادات الهاتف'), findsOneWidget);
  });
}
