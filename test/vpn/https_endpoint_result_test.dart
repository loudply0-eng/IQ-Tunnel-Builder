import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/vpn/https_endpoint_result.dart';

void main() {
  test('204 means only the chosen endpoint responded', () {
    final result = HttpsEndpointResult.fromHttpStatus(204, 23);
    expect(result.kind, HttpsEndpointResultKind.success);
    expect(result.statusCode, 204);
    expect(result.message(arabic: false), contains('23 ms'));
    expect(result.message(arabic: false), contains('every app'));
  });

  test('other valid HTTP codes indicate a response, not a global outage', () {
    for (final code in [200, 301, 403, 503]) {
      final result = HttpsEndpointResult.fromHttpStatus(code, 10);
      expect(result.kind, HttpsEndpointResultKind.unexpectedHttpStatus);
      expect(result.message(arabic: false), contains('HTTP $code'));
      expect(result.message(), contains('جميع التطبيقات'));
    }
  });

  test('invalid status and negative elapsed time cannot become evidence', () {
    expect(HttpsEndpointResult.fromHttpStatus(0, 10).kind,
        HttpsEndpointResultKind.unknown);
    expect(HttpsEndpointResult.fromHttpStatus(600, 10).kind,
        HttpsEndpointResultKind.unknown);
    expect(HttpsEndpointResult.fromHttpStatus(204, -1).elapsedMs, isNull);
  });

  test('synthetic network errors are classified without sensitive content', () {
    final cases = <Object, HttpsEndpointResultKind>{
      TimeoutException('synthetic-secret.invalid'): HttpsEndpointResultKind.timeout,
      const HandshakeException('synthetic-secret.invalid'):
          HttpsEndpointResultKind.encryptedConnectionError,
      const SocketException('synthetic-secret.invalid'):
          HttpsEndpointResultKind.socketError,
      HttpException('synthetic-secret.invalid',
          uri: Uri.parse('https://synthetic-secret.invalid')):
          HttpsEndpointResultKind.httpError,
      StateError('synthetic-secret.invalid'): HttpsEndpointResultKind.unknown,
    };
    for (final entry in cases.entries) {
      final result = HttpsEndpointResult.fromError(entry.key);
      expect(result.kind, entry.value);
      expect(result.statusCode, isNull);
      expect(result.elapsedMs, isNull);
      expect(result.message(), isNot(contains('synthetic-secret')));
      expect(result.message(arabic: false), isNot(contains('synthetic-secret')));
    }
  });

  test('socket category does not claim a definitive DNS failure', () {
    final result = HttpsEndpointResult.fromError(
        const SocketException('mock name lookup failed'));
    expect(result.message(arabic: false), contains('name resolution'));
    expect(result.message(arabic: false), contains('cause is unknown'));
  });

  test('inconclusive and not-run states remain distinct', () {
    for (final kind in [
      HttpsEndpointResultKind.stateChanged,
      HttpsEndpointResultKind.notConnected,
      HttpsEndpointResultKind.appOutsideTunnel,
    ]) {
      final result = HttpsEndpointResult(kind);
      expect(result.statusCode, isNull);
      expect(result.message(arabic: false),
          anyOf(contains('inconclusive'), contains('did not begin')));
    }
  });
}
