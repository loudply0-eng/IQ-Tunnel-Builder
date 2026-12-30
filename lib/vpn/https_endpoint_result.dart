import 'dart:async';
import 'dart:io';

/// Result of the existing single, user-initiated HTTPS check.
/// This is never an assessment of all apps, protocols or network routes.
enum HttpsEndpointResultKind {
  success,
  unexpectedHttpStatus,
  timeout,
  encryptedConnectionError,
  socketError,
  httpError,
  stateChanged,
  notConnected,
  appOutsideTunnel,
  unknown,
}

class HttpsEndpointResult {
  const HttpsEndpointResult(this.kind, {this.statusCode, this.elapsedMs});

  final HttpsEndpointResultKind kind;
  final int? statusCode;
  final int? elapsedMs;

  factory HttpsEndpointResult.fromHttpStatus(int code, int elapsedMs) {
    if (code < 100 || code > 599) {
      return const HttpsEndpointResult(HttpsEndpointResultKind.unknown);
    }
    return HttpsEndpointResult(
      code == 204
          ? HttpsEndpointResultKind.success
          : HttpsEndpointResultKind.unexpectedHttpStatus,
      statusCode: code,
      elapsedMs: elapsedMs < 0 ? null : elapsedMs,
    );
  }

  /// Never retain an exception message, URL, hostname, IP, or credentials.
  /// Socket errors alone cannot distinguish DNS lookup from TCP reachability.
  factory HttpsEndpointResult.fromError(Object error) {
    if (error is TimeoutException) {
      return const HttpsEndpointResult(HttpsEndpointResultKind.timeout);
    }
    if (error is TlsException) {
      return const HttpsEndpointResult(
          HttpsEndpointResultKind.encryptedConnectionError);
    }
    if (error is SocketException) {
      return const HttpsEndpointResult(HttpsEndpointResultKind.socketError);
    }
    if (error is HttpException) {
      return const HttpsEndpointResult(HttpsEndpointResultKind.httpError);
    }
    return const HttpsEndpointResult(HttpsEndpointResultKind.unknown);
  }

  String message({bool arabic = true}) {
    final prefix = arabic
        ? 'اختبار عنوان HTTPS واحد فقط: '
        : 'Single HTTPS endpoint check: ';
    final suffix = arabic
        ? ' لا تعمَّم النتيجة على جميع التطبيقات أو البروتوكولات.'
        : ' This result does not establish connectivity for every app or protocol.';
    final text = switch (kind) {
      HttpsEndpointResultKind.success => arabic
          ? 'استجاب عنوان الاختبار بالرمز 204${elapsedMs == null ? '' : ' ($elapsedMs ms)'}.'
          : 'The endpoint returned 204${elapsedMs == null ? '' : ' ($elapsedMs ms)'}.',
      HttpsEndpointResultKind.unexpectedHttpStatus => arabic
          ? 'استجاب عنوان الاختبار بالرمز HTTP $statusCode، وليس 204.'
          : 'The endpoint returned HTTP $statusCode, rather than 204.',
      HttpsEndpointResultKind.timeout => arabic
          ? 'انتهت مهلة الاتصال بعنوان الاختبار.'
          : 'The endpoint request timed out.',
      HttpsEndpointResultKind.encryptedConnectionError => arabic
          ? 'تعذر إنشاء اتصال TLS آمن بعنوان الاختبار.'
          : 'A secure TLS connection to the endpoint could not be established.',
      HttpsEndpointResultKind.socketError => arabic
          ? 'تعذر فتح اتصال الشبكة بعنوان الاختبار؛ قد يتعلق ذلك بحل الاسم أو الاتصال، ولا يحدد السبب.'
          : 'A network socket could not connect; this may involve name resolution or connection setup, but the cause is unknown.',
      HttpsEndpointResultKind.httpError => arabic
          ? 'تعذر إكمال طلب HTTPS إلى عنوان الاختبار.'
          : 'The HTTPS request to the endpoint could not complete.',
      HttpsEndpointResultKind.stateChanged => arabic
          ? 'تغيرت حالة النفق أثناء الاختبار؛ النتيجة غير حاسمة.'
          : 'The tunnel state changed during the check; the result is inconclusive.',
      HttpsEndpointResultKind.notConnected => arabic
          ? 'النفق غير مشغّل؛ لم يبدأ الاختبار.'
          : 'The tunnel is not running; the check did not begin.',
      HttpsEndpointResultKind.appOutsideTunnel => arabic
          ? 'التطبيق ليس ضمن مسار النفق؛ لم يبدأ الاختبار.'
          : 'The app is not routed through the tunnel; the check did not begin.',
      HttpsEndpointResultKind.unknown => arabic
          ? 'لم يكتمل الاختبار؛ السبب غير محدد.'
          : 'The check did not complete; the cause is unknown.',
    };
    return prefix + text + suffix;
  }
}
