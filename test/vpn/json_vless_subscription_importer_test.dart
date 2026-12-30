import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/vpn/json_vless_subscription_importer.dart';

void main() {
  test('imports enabled VLESS nodes and deduplicates renamed links', () {
    final data = jsonEncode({
      'servers': [
        {'enabled': true, 'url': 'vless://1234@example.com:443?security=tls#A'},
        {'enabled': true, 'url': 'vless://1234@example.com:443?security=tls#B'},
        {'enabled': false, 'url': 'vless://5678@example.org:443#disabled'},
        {'enabled': true, 'url': 'https://example.com/unsafe'},
      ],
    });
    expect(JsonVlessSubscriptionImporter.extractLinks(data),
        ['vless://1234@example.com:443?security=tls#A']);
  });

  test('rejects malformed subscription structure', () {
    expect(() => JsonVlessSubscriptionImporter.extractLinks('{}'),
        throwsFormatException);
    expect(() => JsonVlessSubscriptionImporter.extractLinks('[]'),
        throwsFormatException);
  });

  test('does not trust entry metadata as an outbound URL', () {
    final data = jsonEncode({
      'servers': [
        {'type': 'vless', 'host': 'example.com', 'port': '443'},
        {'url': 'vless://missing-host'},
      ],
    });
    expect(JsonVlessSubscriptionImporter.extractLinks(data), isEmpty);
  });
}
