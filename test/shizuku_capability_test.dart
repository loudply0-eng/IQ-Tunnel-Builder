import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/vpn/network_diagnostics_page.dart';

void main() {
  testWidgets('Shizuku probe runs only on explicit tap', (tester) async {
    final calls = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      NetworkDiagnostics.channel, (MethodCall call) async {
        calls.add(call.method);
        if (call.method == 'getNetworkDiagnostics') {
          return {'vpnObserved': false, 'networks': [], 'interfaces': []};
        }
        if (call.method == 'probeShizukuCapability') {
          return {'status': 'permission_required'};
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
    final button = find.text('فحص Shizuku');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(calls, ['getNetworkDiagnostics', 'probeShizukuCapability']);
    expect(find.text('صلاحية Shizuku غير ممنوحة'), findsOneWidget);
    expect(find.text('لا يثبت هذا الفحص إمكانية مشاركة VPN.'), findsOneWidget);
  });
}
