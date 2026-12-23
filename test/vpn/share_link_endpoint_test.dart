import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/vpn/share_link_endpoint.dart';

void main() {
  test('keeps auth, encoded path, repeated parameters, TLS and fragment', () {
    const link = 'vless://synthetic-user@old.example:443/a%2Fb'
        '?security=tls&sni=old.example&type=ws&path=%2Fa&path=%2Fb#test%20name';
    final endpoint = ShareLinkEndpoint.tryParse(link)!;
    expect(endpoint.host, 'old.example');
    expect(endpoint.port, 443);
    expect(endpoint.replaceEndpoint('new.example', '8443'),
        link.replaceFirst('old.example:443', 'new.example:8443'));
  });

  test('allows IPv6 endpoints without changing Trojan credentials', () {
    final endpoint = ShareLinkEndpoint.tryParse(
      'trojan://synthetic%40pass@example.org:443?security=tls',
    )!;
    final result = endpoint.replaceEndpoint('2001:db8::1', '9443');
    expect(result, 'trojan://synthetic%40pass@[2001:db8::1]:9443?security=tls');
  });

  test('does not offer an editor for subscriptions or unsupported formats', () {
    for (final link in [
      'https://example.org/subscription',
      'vmess://eyJhZGQiOiJleGFtcGxlLm9yZyJ9',
      'vless://credential@example.org',
      'vless://credential@example.org:443\ntrojan://other@example.org:443',
    ]) {
      expect(ShareLinkEndpoint.tryParse(link), isNull);
    }
  });

  test('rejects invalid endpoints and URI injection', () {
    final endpoint = ShareLinkEndpoint.tryParse(
      'vmess://synthetic@example.org:443',
    )!;
    for (final host in ['a@b.example', 'a.example/path', 'a.example?type=ws']) {
      expect(() => endpoint.replaceEndpoint(host, '443'), throwsFormatException);
    }
    for (final port in ['0', '65536', '+443', '4x3']) {
      expect(() => endpoint.replaceEndpoint('new.example', port),
          throwsFormatException);
    }
  });
}
