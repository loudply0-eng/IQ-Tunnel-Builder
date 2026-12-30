import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/vpn/libxray_vpn_engine.dart';

void main() {
  group('VLESS configuration regression (builder CI)', () {
    test('VLESS outbound is first and fallback protocols follow', () {
      final config = jsonDecode(XrayClientConfigBuilder.fromOutbounds([
        <String, dynamic>{
          'tag': 'selected-vless',
          'protocol': 'vless',
          'settings': <String, dynamic>{'vnext': <dynamic>[]},
        },
      ])) as Map<String, dynamic>;
      final outbounds = config['outbounds'] as List<dynamic>;
      expect(outbounds.first['tag'], 'selected-vless');
      expect(outbounds.first['protocol'], 'vless');
      expect(outbounds[1]['protocol'], 'freedom');
      expect(outbounds[2]['protocol'], 'blackhole');
      expect((config['routing'] as Map<String, dynamic>)['rules'], isEmpty);
    });

    test('multiple imported nodes retain order', () {
      final config = jsonDecode(XrayClientConfigBuilder.fromOutbounds([
        <String, dynamic>{'tag': 'first-node', 'protocol': 'vless'},
        <String, dynamic>{'tag': 'second-node', 'protocol': 'trojan'},
      ])) as Map<String, dynamic>;
      final outbounds = config['outbounds'] as List<dynamic>;
      expect(outbounds.map((node) => node['tag']).toList(),
          <String>['first-node', 'second-node', 'iqt-direct', 'iqt-block']);
    });

    test('config creation alone is not a connectivity assertion', () {
      final config = jsonDecode(XrayClientConfigBuilder.fromOutbounds([
        <String, dynamic>{'protocol': 'vless'},
      ])) as Map<String, dynamic>;
      // The Android bridge supplies TUN at runtime; this test cannot prove
      // VPN socket protection, DNS resolution or end-to-end Internet access.
      expect(config.containsKey('inbounds'), isFalse);
      expect(config['outbounds'], isNotEmpty);
    });
  });
}
