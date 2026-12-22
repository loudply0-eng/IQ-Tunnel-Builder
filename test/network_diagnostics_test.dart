import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/vpn/network_diagnostics_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(NetworkDiagnostics.channel, null);
  });

  test('native snapshot does not imply VPN sharing success', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(NetworkDiagnostics.channel, (call) async {
      expect(call.method, 'getNetworkDiagnostics');
      return <String, Object?>{
        'vpnObserved': true,
        'sharingVerified': true,
        'networks': [
          {'transports': ['VPN'], 'validated': true, 'ipv4Default': true},
        ],
        'interfaces': [
          {'name': 'tun0', 'up': true},
        ],
      };
    });
    final result = await NetworkDiagnostics.read();
    expect(result.vpnObserved, isTrue);
    expect(result.sharingVerified, isFalse);
    expect(result.networks.single['validated'], isTrue);
    expect(result.interfaces.single['name'], 'tun0');
  });

  test('missing or malformed observations remain unavailable', () {
    const result = NetworkDiagnostics({
      'vpnObserved': 'true',
      'networks': ['bad', null],
      'interfaces': null,
    });
    expect(result.vpnObserved, isFalse);
    expect(result.sharingVerified, isFalse);
    expect(result.networks, isEmpty);
    expect(result.interfaces, isEmpty);
    expect(result.interfacesAvailable, isFalse);
  });

  test('missing native response is an error rather than success', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(NetworkDiagnostics.channel, (call) async => null);
    await expectLater(NetworkDiagnostics.read(), throwsStateError);
  });
}
