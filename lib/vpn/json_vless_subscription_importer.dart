import 'dart:convert';

/// Imports user-provided JSON subscriptions without bundling third-party
/// credentials or trusting the metadata supplied alongside the URLs.
class JsonVlessSubscriptionImporter {
  const JsonVlessSubscriptionImporter._();

  static List<String> extractLinks(String source) {
    final Object? document = jsonDecode(source);
    if (document is! Map) {
      throw const FormatException('Subscription must be a JSON object.');
    }
    final entries = document['servers'];
    if (entries is! List) {
      throw const FormatException('Subscription must contain a servers array.');
    }
    if (entries.length > 10000) {
      throw const FormatException('Subscription contains too many entries.');
    }

    final links = <String>[];
    final seen = <String>{};
    for (final entry in entries) {
      if (entry is! Map || entry['enabled'] == false) continue;
      final raw = entry['url'];
      if (raw is! String || raw.length > 8192) continue;
      final link = raw.trim();
      final uri = Uri.tryParse(link);
      if (uri == null || uri.scheme.toLowerCase() != 'vless' ||
          uri.userInfo.isEmpty || uri.host.isEmpty ||
          uri.port < 1 || uri.port > 65535) {
        continue;
      }
      // The URL fragment is a display name, not a connection setting.
      final identity = uri.replace(fragment: '').toString();
      if (seen.add(identity)) links.add(link);
    }
    return List<String>.unmodifiable(links);
  }
}
