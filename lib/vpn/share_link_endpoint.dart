/// Edits the endpoint of a single, already imported URI VPN profile.
/// Credentials and the existing transport/TLS options are not editable here.
class ShareLinkEndpoint {
  ShareLinkEndpoint._(this._uri);

  final Uri _uri;
  String get host => _uri.host;
  int get port => _uri.port;

  static ShareLinkEndpoint? tryParse(String original) {
    final value = original.trim();
    if (RegExp(r'\s').hasMatch(value)) return null;
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !const {'vless', 'trojan', 'vmess'}.contains(uri.scheme) ||
        !uri.hasAuthority ||
        uri.userInfo.isEmpty ||
        !uri.hasPort ||
        !_validHost(uri.host) ||
        uri.port < 1 ||
        uri.port > 65535) {
      return null;
    }
    return ShareLinkEndpoint._(uri);
  }

  String replaceEndpoint(String host, String port) {
    final cleanHost = host.trim();
    final cleanPort = port.trim();
    final number = int.tryParse(cleanPort);
    if (!_validHost(cleanHost) ||
        !RegExp(r'^[0-9]{1,5}$').hasMatch(cleanPort) ||
        number == null ||
        number < 1 ||
        number > 65535) {
      throw const FormatException('أدخل عنوان خادم صالح ومنفذ من 1 إلى 65535.');
    }
    final edited = _uri.replace(host: cleanHost, port: number);
    final checked = tryParse(edited.toString());
    if (checked == null ||
        checked._uri.scheme != _uri.scheme ||
        checked._uri.userInfo != _uri.userInfo ||
        checked._uri.path != _uri.path ||
        checked._uri.query != _uri.query ||
        checked._uri.fragment != _uri.fragment ||
        checked._uri.hasQuery != _uri.hasQuery ||
        checked._uri.hasFragment != _uri.hasFragment) {
      throw const FormatException('تعذر تعديل العنوان بدون تغيير بقية الرابط.');
    }
    return edited.toString();
  }

  static bool _validHost(String host) {
    if (host.isEmpty || host.length > 253) return false;
    if (host.contains(':')) {
      if (!RegExp(r'^[0-9A-Fa-f:.]+$').hasMatch(host)) return false;
      try {
        Uri.parseIPv6Address(host);
        return true;
      } on FormatException {
        return false;
      }
    }
    return host.split('.').every((label) => RegExp(
      r'^[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$',
    ).hasMatch(label));
  }
}
