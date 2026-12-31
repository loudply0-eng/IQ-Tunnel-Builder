import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/main.dart';
import 'package:iq_tunnel/vpn/vpn_engine.dart';

class _FakeUpdateService extends UpdateService {
  int checkCount = 0;

  @override
  Future<UpdateInfo?> check() async {
    checkCount++;
    return null;
  }

  @override
  void dispose() {}
}

class _FakeVpnEngine implements VpnEngine {
  @override
  VpnEngineStatus get status => VpnEngineStatus.disconnected;

  @override
  Stream<VpnEngineState> watchConnectionState() => const Stream<VpnEngineState>.empty();

  @override
  Stream<VpnTrafficStats> watchConnectionStats() => const Stream<VpnTrafficStats>.empty();

  @override
  Future<void> initialize() async {}

  @override
  Future<void> validateProfile(String payload) async {}

  @override
  Future<bool> hasNotificationPermission() async => true;

  @override
  Future<void> requestNotificationPermission() async {}

  @override
  Future<void> connect(String payload, {Duration timeout = const Duration(seconds: 120)}) async {}

  @override
  Future<void> disconnect() async {}
}

void main() {
  testWidgets('home screen exposes VPN link entry and settings updates', (tester) async {
    final fakeUpdateService = _FakeUpdateService();
    await tester.pumpWidget(IqTunnelApp(
      vpnEngine: _FakeVpnEngine(),
      updateServiceFactory: () => fakeUpdateService,
      automaticUpdateCheckEnabled: true,
    ));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('IQ Tunnel'), findsWidgets);
    expect(find.text('إضافة رابط أو اشتراك VPN'), findsOneWidget);
    expect(fakeUpdateService.checkCount, 1);

    await tester.tap(find.byTooltip('الإعدادات'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('فحص تحديثات التطبيق'),
      400,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('فحص تحديثات التطبيق'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('link import keeps name entry usable with a keyboard-sized inset',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(IqTunnelApp(
      vpnEngine: _FakeVpnEngine(),
      updateServiceFactory: () => _FakeUpdateService(),
      automaticUpdateCheckEnabled: false,
    ));
    await tester.pumpAndSettle();

    final importButton = find.text('إضافة رابط أو اشتراك VPN');
    await tester.ensureVisible(importButton);
    await tester.tap(importButton);
    await tester.pumpAndSettle();

    final dialog = find.byType(AlertDialog);
    expect(dialog, findsOneWidget);
    final nameField = find.byWidgetPredicate(
      (widget) => widget is TextField &&
          widget.decoration?.labelText == 'اسم السيرفر',
    );
    expect(nameField, findsOneWidget);
    await tester.enterText(nameField, 'QA example name');
    tester.view.viewInsets = const FakeViewPadding(bottom: 340);
    await tester.pumpAndSettle();

    final scrollArea = find.descendant(
      of: dialog,
      matching: find.byType(SingleChildScrollView),
    );
    expect(scrollArea, findsOneWidget);
    final dialogScrollable = find.descendant(
      of: scrollArea,
      matching: find.byType(Scrollable),
    ).first;
    final position = tester.state<ScrollableState>(dialogScrollable).position;
    expect(position.maxScrollExtent, greaterThan(0));

    // Drag within the dialog's left padding, not within either editable field.
    await tester.dragFrom(
      tester.getTopLeft(scrollArea) + const Offset(8, 12),
      const Offset(0, -120),
    );
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(0));

    await tester.scrollUntilVisible(
      nameField.hitTestable(),
      -80,
      scrollable: dialogScrollable,
    );
    expect(nameField.hitTestable(), findsOneWidget);
    await tester.tap(nameField.hitTestable());
    await tester.enterText(nameField, 'QA edited example name');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(nameField).controller?.text,
        'QA edited example name');
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('إلغاء').hitTestable());
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(tester.takeException(), isNull);

    // Reopen the ordinary dialog with fresh controllers, then exercise Save
    // with an empty payload. Validation rejects it before any storage or VPN.
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tester.ensureVisible(importButton);
    await tester.tap(importButton);
    await tester.pumpAndSettle();
    expect(dialog, findsOneWidget);
    expect(tester.widget<TextField>(nameField).controller?.text, isEmpty);
    await tester.enterText(nameField, 'QA save transition');
    await tester.tap(find.text('حفظ الرابط').hitTestable());
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(find.textContaining('بيانات الاتصال فارغة.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('about page describes verified updates without a license subpage', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: AboutAppPage(version: '1.0.9+10')),
    );

    expect(find.text('حول IQ Tunnel'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('حول IQ Tunnel'))),
        TextDirection.rtl);
    await tester.scrollUntilVisible(
      find.text('تحديثات موثّقة'),
      400,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('تحديثات موثّقة'), findsOneWidget);
    expect(find.text('التراخيص مفتوحة المصدر'), findsNothing);
  });

  testWidgets('about page uses English text and LTR when requested', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: AboutAppPage(version: '1.0.9+10', isArabic: false)),
    );

    final heading = find.text('About IQ Tunnel');
    expect(heading, findsOneWidget);
    expect(Directionality.of(tester.element(heading)), TextDirection.ltr);
    expect(find.text('Version 1.0.9+10'), findsOneWidget);
    expect(find.text('حول IQ Tunnel'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Verified updates'),
      400,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Verified updates'), findsOneWidget);
    expect(find.textContaining('Installation confirmation remains with the user.'),
        findsOneWidget);
  });
}
