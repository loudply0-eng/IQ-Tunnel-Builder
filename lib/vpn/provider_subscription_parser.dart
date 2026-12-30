import 'dart:convert';

/// Normalizes operator-authorized subscriptions without bundling credentials.
class ProviderSubscriptionParser {
  const ProviderSubscriptionParser._();

  static List<String> parse(String body) {
    if (body.length > 4 * 1024 * 1024) {
      throw const FormatException('Subscription exceeds size limit.');
    }
    final input = body.trim();
    if (input.isEmpty) return const [];
    String payload = input;
    if (!input.startsWith('{') && !input.contains('://')) {
      try {
        payload = utf8.decode(base64.decode(base64.normalize(input)));
      } on FormatException {
        throw const FormatException('Unsupported subscription encoding.');
      }
    }
    Iterable<dynamic> candidates;
    if (payload.trimLeft().startsWith('{')) {
      final json = jsonDecode(payload);
      if (json is! Map || json['servers'] is! List) {
        throw const FormatException('Expected servers array.');
      }
      candidates = json['servers'] as List;
    } else {
      candidates = payload.split(RegExp(r'\\r?\\n'));
    }
    if (candidates.length > 10000) {
      throw const FormatException('Too many subscription entries.');
    }
    final seen = <String>{};
    final result = <String>[];
    for (final item in candidates) {
      if (item is Map && item['enabled'] == false) continue;
      final raw = item is String ? item : item is Map ? item['url'] : null;
      if (raw is! String || raw.length > 8192) continue;
      final link = raw.trim();
      final uri = Uri.tryParse(link);
      if (uri == null ||
          !const {'vless', 'vmess', 'trojan', 'ss', 'wireguard'}
              .contains(uri.scheme.toLowerCase())) continue;
      if (uri.scheme.toLowerCase() != 'vmess' &&
          (uri.host.isEmpty || uri.port < 1 || uri.port > 65535)) continue;
      final identity = uri.replace(fragment: '').toString();
      if (seen.add(identity)) result.add(link);
    }
    return List.unmodifiable(result);
  }
}
