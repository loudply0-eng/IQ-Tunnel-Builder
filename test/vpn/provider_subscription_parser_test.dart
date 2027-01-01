import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/vpn/provider_subscription_parser.dart';

void main() {
  const link = 'vless://test-uuid@example.org:443?security=tls#Server';

  test('JSON accepts link field and ignores disabled and duplicates', () {
    final json = jsonEncode({'servers': [
      {'name': 'Primary', 'link': link},
      {'name': 'Duplicate', 'link': link},
      {'url': link.replaceAll('#Server', '#Other')},
      {'link': 'vless://disabled@example.org:443', 'enabled': false},
    ]});
    expect(ProviderSubscriptionParser.parse(json), [link, link.replaceAll('#Server', '#Other')]);
  });

  test('decodes payload envelope containing base64 JSON with link fields', () {
    final inner = jsonEncode({'servers': [
      {'name': 'A', 'link': link},
      {'name': 'B', 'link': 'vless://second@example.net:443#B'},
    ]});
    final outer = jsonEncode({'payload': base64.encode(utf8.encode(inner))});
    expect(ProviderSubscriptionParser.parse(outer), [
      link,
      'vless://second@example.net:443#B',
    ]);
  });

  test('supports plain base64 link list', () {
    final encoded = base64.encode(utf8.encode('$link\\n'));
    expect(ProviderSubscriptionParser.parse(encoded), [link]);
  });

  test('rejects invalid scheme', () {
    expect(ProviderSubscriptionParser.parse('https://example.org'), isEmpty);
  });

  test('rejects malformed payload base64', () {
    expect(() => ProviderSubscriptionParser.parse('{"payload":"%%%"}'), throwsFormatException);
  });

  test('rejects oversized subscriptions', () {
    expect(() => ProviderSubscriptionParser.parse('x' * (4 * 1024 * 1024 + 1)),
        throwsFormatException);
  });
}
