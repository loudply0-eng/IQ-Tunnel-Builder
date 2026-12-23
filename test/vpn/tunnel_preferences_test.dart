import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:iq_tunnel/vpn/tunnel_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('connection preferences round trip and reach Android metadata', () async {
    const prefs = TunnelPreferences(mtu: 1280, dns: 'quad9', routeApp: true,
        excludedPackages: ['com.example.app']);
    await prefs.save();
    final restored = await TunnelPreferences.load();
    expect(restored.toAndroidJson(), {
      'mtu': 1280,
      'dns': ['9.9.9.9', '149.112.112.112'],
      'routeApp': true,
      'excludedPackages': ['com.example.app'],
    });
  });

  test('invalid stored values fall back safely', () async {
    SharedPreferences.setMockInitialValues({
      'tunnel.mtu': 9999,
      'tunnel.dns': 'not-valid',
      'tunnel.excludedPackages': ['com.example.app', 'not valid!'],
    });
    final prefs = await TunnelPreferences.load();
    expect(prefs.mtu, 1400);
    expect(prefs.dns, 'cloudflare');
    expect(prefs.excludedPackages, ['com.example.app']);
    expect(prefs.routeApp, isFalse);
  });

  test('package list normalizes whitespace and duplicate entries', () {
    expect(TunnelPreferences.parsePackages('com.example.a, com.example.b\ncom.example.a'),
        ['com.example.a', 'com.example.b']);
    expect(TunnelPreferences.validPackage('com.example;evil'), isFalse);
  });
}
