import 'dart:convert';
import 'dart:io';

/// Downloads explicitly supplied HTTPS subscription URLs. Never log the URL
/// (it may contain a private token), redirect to HTTP, or accept an unbounded body.
class SubscriptionLoader {
  const SubscriptionLoader();

  static const maxBytes = 2 * 1024 * 1024;

  static bool isSubscriptionUrl(String input) {
    final text = input.trim();
    if (text.contains(RegExp(r'\s'))) return false;
    final uri = Uri.tryParse(text);
    return uri != null && uri.scheme.toLowerCase() == 'https' &&
        uri.host.isNotEmpty && uri.userInfo.isEmpty;
  }

  Future<String> resolve(String input) async {
    if (!isSubscriptionUrl(input)) return input;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      return await (() async {
        var url = Uri.parse(input.trim());
        for (var redirects = 0; redirects <= 3; redirects++) {
          final request = await client.getUrl(url);
          request.followRedirects = false;
          request.headers.set(HttpHeaders.acceptHeader, 'text/plain, application/octet-stream, application/json');
          final response = await request.close();
          if ([301, 302, 303, 307, 308].contains(response.statusCode)) {
            final location = response.headers.value(HttpHeaders.locationHeader);
            if (location == null || redirects == 3) break;
            final next = url.resolve(location);
            if (!isSubscriptionUrl(next.toString())) break;
            await response.drain<void>();
            url = next;
            continue;
          }
          if (response.statusCode != 200 || response.contentLength > maxBytes) break;
          final bytes = <int>[];
          await for (final chunk in response) {
            if (chunk.length > maxBytes - bytes.length) {
              throw const FormatException('Subscription is too large.');
            }
            bytes.addAll(chunk);
          }
          final result = utf8.decode(bytes).trim();
          if (result.isEmpty || isSubscriptionUrl(result)) break;
          return result;
        }
        throw const FormatException('Subscription could not be downloaded.');
      })().timeout(const Duration(seconds: 25));
    } catch (_) {
      throw const FormatException('تعذر جلب اشتراك HTTPS. تحقق من الرابط والاتصال.');
    } finally {
      client.close(force: true);
    }
  }
}
