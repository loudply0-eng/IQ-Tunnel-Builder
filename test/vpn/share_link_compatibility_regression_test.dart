import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/vpn/share_link_compatibility_parser.dart';

String legacyLink(Map<String, dynamic> config) =>
    'vmess://${base64Encode(utf8.encode(jsonEncode(config)))}';

void main() {
  const valid = <String, dynamic>{
    'add': 'vpn.example.com',
    'port': '443',
    'id': '12345678-abcd-abcd-abcd-123456789abc',
    'net': 'ws',
    'path': '/vpn',
  };

  group('Legacy VMess import validation regression', () {
    test('rejects invalid ports without silently accepting the node', () {
      for (final port in ['0', '65536', 'not-a-port']) {
        expect(
          () => ShareLinkCompatibilityParser.parseLegacyVmessLink(
            legacyLink({...valid, 'port': port}),
          ),
          throwsFormatException,
        );
      }
    });

    test('rejects unsupported transport and cipher', () {
      expect(
        () => ShareLinkCompatibilityParser.parseLegacyVmessLink(
          legacyLink({...valid, 'net': 'unknown'}),
        ),
        throwsFormatException,
      );
      expect(
        () => ShareLinkCompatibilityParser.parseLegacyVmessLink(
          legacyLink({...valid, 'scy': 'unsupported'}),
        ),
        throwsFormatException,
      );
    });

    test('does not consume modern VMess links', () {
      const modern =
          'vmess://12345678-abcd-abcd-abcd-123456789abc@vpn.example.com:443';
      final result = ShareLinkCompatibilityParser.extract(modern);
      expect(result.outbounds, isEmpty);
      expect(result.remaining, modern);
    });

    test('does not turn arbitrary Base64 text into a subscription', () {
      final arbitrary = base64Encode(utf8.encode('not a VPN subscription'));
      final result = ShareLinkCompatibilityParser.extract(arbitrary);
      expect(result.outbounds, isEmpty);
      expect(result.remaining, arbitrary);
    });
  });
}
