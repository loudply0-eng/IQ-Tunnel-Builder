import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:iqtunnel_xray/vpn/provider_subscription_parser.dart';

void main() {
  const link = 'vless://test-uuid@example.org:443?security=tls#Server';
  test('JSON ignores disabled and duplicates', () {
    final json = jsonEncode({'servers': [
      {'url': link},
      {'url': link.replaceAll('#Server', '#Other')},
      {'url': 'vless://disabled@example.org:443', 'enabled': false},
    ]});
    expect(ProviderSubscriptionParser.parse(json), [link]);
  });
  test('base64 subscription accepts links', () {
    final encoded = base64.encode(utf8.encode('$link\\n'));
    expect(ProviderSubscriptionParser.parse(encoded), [link]);
  });
  test('rejects invalid scheme', () {
    expect(ProviderSubscriptionParser.parse('https://example.org'), isEmpty);
  });
  test('rejects oversized subscriptions', () {
    expect(() => ProviderSubscriptionParser.parse('x' * (4 * 1024 * 1024 + 1)),
        throwsFormatException);
  });
}
