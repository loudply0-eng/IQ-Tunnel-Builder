import 'package:shared_preferences/shared_preferences.dart';

/// Local, non-secret connection preferences. Changes apply on reconnect.
class TunnelPreferences {
  const TunnelPreferences({
    this.mtu = 1400,
    this.dns = 'cloudflare',
    this.routeApp = false,
    this.excludedPackages = const [],
  });

  final int mtu;
  final String dns;
  final bool routeApp;
  final List<String> excludedPackages;

  static const mtuOptions = [1280, 1400, 1500];
  static const dnsOptions = <String, List<String>>{
    'cloudflare': ['1.1.1.1', '1.0.0.1'],
    'google': ['8.8.8.8', '8.8.4.4'],
    'quad9': ['9.9.9.9', '149.112.112.112'],
  };
  static final _packagePattern =
      RegExp(r'^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$');

  static List<String> parsePackages(String text) => text
      .split(RegExp(r'[\s,;]+'))
      .map((item) => item.trim())
      .where((item) => item.isNotEmpty)
      .toSet()
      .toList();

  static bool validPackage(String name) => _packagePattern.hasMatch(name);

  static Future<TunnelPreferences> load() async {
    final prefs = await SharedPreferences.getInstance();
    final mtu = prefs.getInt('tunnel.mtu') ?? 1400;
    final dns = prefs.getString('tunnel.dns') ?? 'cloudflare';
    return TunnelPreferences(
      mtu: mtuOptions.contains(mtu) ? mtu : 1400,
      dns: dnsOptions.containsKey(dns) ? dns : 'cloudflare',
      routeApp: prefs.getBool('tunnel.routeApp') ?? false,
      excludedPackages: (prefs.getStringList('tunnel.excludedPackages') ?? [])
          .where(validPackage).toList(),
    );
  }

  Future<void> save() async {
    if (!mtuOptions.contains(mtu) || !dnsOptions.containsKey(dns) ||
        excludedPackages.any((name) => !validPackage(name))) {
      throw const FormatException('Invalid tunnel settings.');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('tunnel.mtu', mtu);
    await prefs.setString('tunnel.dns', dns);
    await prefs.setBool('tunnel.routeApp', routeApp);
    await prefs.setStringList('tunnel.excludedPackages', excludedPackages);
  }

  Map<String, dynamic> toAndroidJson() => {
    'mtu': mtu,
    'dns': dnsOptions[dns]!,
    'routeApp': routeApp,
    'excludedPackages': excludedPackages,
  };
}
