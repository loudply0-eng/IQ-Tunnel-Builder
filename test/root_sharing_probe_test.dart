import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/vpn/network_diagnostics_page.dart';

void main() {
  testWidgets('root is never requested before explicit user action',
      (tester) async {
    final calls = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      NetworkDiagnostics.channel, (MethodCall call) async {
        calls.add(call.method);
        if (call.method == 'getNetworkDiagnostics') {
          return {'vpnObserved': true, 'networks': [], 'interfaces': []};
        }
        if (call.method == 'probeRootSharing') {
          return {'status': 'granted', 'ipv4PolicyReadable': true};
        }
        throw PlatformException(code: 'unexpected');
      },
    );
    addTearDown(() => messenger.setMockMethodCallHandler(
      NetworkDiagnostics.channel, null,
    ));
    await tester.pumpWidget(const MaterialApp(home: NetworkDiagnosticsPage()));
    await tester.pumpAndSettle();
    expect(calls, ['getNetworkDiagnostics']);
    final button = find.text('فحص صلاحية Root');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(calls, ['getNetworkDiagnostics', 'probeRootSharing']);
    expect(find.text('تم الحصول على Root للفحص'), findsOneWidget);
    expect(find.textContaining('لا يثبت هذا الفحص'), findsOneWidget);
  });
}
