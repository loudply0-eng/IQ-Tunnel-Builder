import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Reports observations from Android, not proof of end-to-end VPN sharing.
class NetworkDiagnostics {
  const NetworkDiagnostics(this.data);
  final Map<Object?, Object?> data;

  static const channel = MethodChannel('iq_tunnel/libxray');

  static Future<NetworkDiagnostics> read() async {
    final raw = await channel.invokeMapMethod<Object?, Object?>(
      'getNetworkDiagnostics',
    );
    if (raw == null) throw StateError('No Android diagnostics');
    return NetworkDiagnostics(raw);
  }

  bool get vpnObserved => data['vpnObserved'] == true;
  // A local device snapshot cannot verify traffic from another device.
  bool get sharingVerified => false;

  List<Map<Object?, Object?>> get networks => _maps(data['networks']);
  List<Map<Object?, Object?>> get interfaces => _maps(data['interfaces']);
  bool get interfacesAvailable => data['interfaces'] is List;

  static List<Map<Object?, Object?>> _maps(Object? value) {
    if (value is! List) return const [];
    return value.whereType<Map>().map(
      (item) => Map<Object?, Object?>.from(item),
    ).toList();
  }
}

class NetworkDiagnosticsPage extends StatefulWidget {
  const NetworkDiagnosticsPage({super.key});

  @override
  State<NetworkDiagnosticsPage> createState() => _NetworkDiagnosticsPageState();
}

class _NetworkDiagnosticsPageState extends State<NetworkDiagnosticsPage>
    with WidgetsBindingObserver {
  NetworkDiagnostics? snapshot;
  bool loading = false;
  bool probingRoot = false;
  bool probingShizuku = false;
  Map<Object?, Object?>? shizukuObservation;
  Map<Object?, Object?>? rootObservation;
  DateTime? rootObservedAt;
  String? error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    if (loading) return;
    setState(() {
      loading = true;
      snapshot = null;
      error = null;
    });
    try {
      final result = await NetworkDiagnostics.read();
      if (mounted) setState(() => snapshot = result);
    } catch (_) {
      if (mounted) setState(() => error = 'تعذر قراءة حالة الشبكة من أندرويد.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _openSharingSettings() async {
    try {
      await NetworkDiagnostics.channel.invokeMethod<String>(
        'openTetherSettings',
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('تعذر فتح إعدادات مشاركة الإنترنت في أندرويد.'),
      ));
    }
  }

  Future<void> _probeRoot() async {
    if (probingRoot) return;
    setState(() {
      probingRoot = true;
      rootObservation = null;
      rootObservedAt = null;
    });
    try {
      final result = await NetworkDiagnostics.channel
          .invokeMapMethod<Object?, Object?>('probeRootSharing');
      if (mounted) setState(() {
        rootObservation = result ?? {'status': 'unavailable'};
        rootObservedAt = DateTime.now();
      });
    } catch (_) {
      if (mounted) setState(() {
        rootObservation = {'status': 'unavailable'};
        rootObservedAt = DateTime.now();
      });
    } finally {
      if (mounted) setState(() => probingRoot = false);
    }
  }

  Future<void> _probeShizuku() async {
    if (probingShizuku) return;
    setState(() {
      probingShizuku = true;
      shizukuObservation = null;
    });
    try {
      final result = await NetworkDiagnostics.channel
          .invokeMapMethod<Object?, Object?>('probeShizukuCapability');
      if (mounted) setState(() =>
          shizukuObservation = result ?? {'status': 'unavailable'});
    } catch (_) {
      if (mounted) setState(() =>
          shizukuObservation = {'status': 'unavailable'});
    } finally {
      if (mounted) setState(() => probingShizuku = false);
    }
  }

  String _shizukuStatus(Object? status) => switch (status) {
    'granted' => 'Shizuku متاح للفحص',
    'not_running' => 'Shizuku غير مشغّل',
    'permission_required' => 'صلاحية Shizuku غير ممنوحة',
    'unsupported' => 'إصدار Shizuku غير مدعوم',
    _ => 'تعذر فحص Shizuku',
  };

  String _rootStatus(Object? status) => switch (status) {
    'granted' => 'تم الحصول على Root للفحص',
    'not_granted' => 'لم يتم الحصول على Root',
    'timeout' => 'انتهت مهلة طلب Root',
    'unsupported' => 'يتطلب Android 8 أو أحدث',
    _ => 'تعذر التحقق من Root',
  };

  String _flag(Object? value) =>
      value == true ? 'نعم' : value == false ? 'لا' : 'غير متاح';

  @override
  Widget build(BuildContext context) {
    final current = snapshot;
    final root = rootObservation;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('تشخيص الشبكة والمشاركة'),
          actions: [
            IconButton(
              tooltip: 'تحديث التشخيص',
              onPressed: loading ? null : _refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'مشاركة VPN غير متحققة. وجود نفق VPN أو تشغيل نقطة الاتصال '
              'لا يثبت أن الأجهزة المتصلة تستخدم النفق.',
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: _openSharingSettings,
              icon: const Icon(Icons.settings),
              label: const Text('فتح إعدادات المشاركة في أندرويد'),
            ),
            const Text(
              'خيارات Wi-Fi وUSB والبلوتوث والإيثرنت تختلف حسب الجهاز. '
              'هذا الزر يفتح إعدادات النظام فقط ولا يغير مسارات الشبكة.',
            ),
            const Divider(),
            const Text(
              'فحص Root اختياري: قد يطلب مدير Root إذنك. '
              'لا يغير إعدادات التوجيه أو الجدار الناري.',
            ),
            OutlinedButton.icon(
              onPressed: probingRoot ? null : _probeRoot,
              icon: const Icon(Icons.admin_panel_settings),
              label: Text(probingRoot ? 'جارٍ الفحص' : 'فحص صلاحية Root'),
            ),
            if (root != null) ...[
              ListTile(
                title: Text(_rootStatus(root['status'])),
                subtitle: Text('وقت الفحص: ${rootObservedAt?.toLocal() ?? ''}'),
              ),
              if (root['status'] == 'granted')
                Text([
                  'قراءة قواعد IPv4: ${_flag(root['ipv4PolicyReadable'])}',
                  'قراءة قواعد IPv6: ${_flag(root['ipv6PolicyReadable'])}',
                  'أداة iptables: ${_flag(root['iptablesExecutable'])}',
                  'أداة ip6tables: ${_flag(root['ip6tablesExecutable'])}',
                  'تمرير IPv4 في النظام: ${_flag(root['ipv4Forwarding'])}',
                  'تمرير IPv6 في النظام: ${_flag(root['ipv6Forwarding'])}',
                  'لا يثبت هذا الفحص مرور أجهزة المشاركة عبر VPN.',
                ].join('\n')),
            ],
            const Divider(),
            const Text(
              'فحص Shizuku يقرأ حالة الخدمة والصلاحية فقط. '
              'لا يطلب الصلاحية ولا يفعّل مشاركة VPN.',
            ),
            OutlinedButton.icon(
              onPressed: probingShizuku ? null : _probeShizuku,
              icon: const Icon(Icons.security),
              label: Text(probingShizuku ? 'جارٍ الفحص' : 'فحص Shizuku'),
            ),
            if (shizukuObservation != null) ...[
              ListTile(
                title: Text(_shizukuStatus(shizukuObservation!['status'])),
                subtitle: Text(
                  'الهوية: ${shizukuObservation!['identity'] ?? 'غير متاحة'}',
                ),
              ),
              const Text('لا يثبت هذا الفحص إمكانية مشاركة VPN.'),
            ],
            if (loading) const LinearProgressIndicator(),
            if (error != null) Text(error!),
            if (current != null) ...[
              const Divider(),
              ListTile(
                title: const Text('رصد شبكة VPN'),
                subtitle: Text(_flag(current.vpnObserved)),
              ),
              ListTile(
                title: const Text('إصدار Android SDK'),
                subtitle: Text(current.data['androidSdk']?.toString() ?? 'غير متاح'),
              ),
              const Text('الشبكات المرئية للتطبيق'),
              if (current.networks.isEmpty) const Text('لم تُرصد شبكات.'),
              for (final network in current.networks)
                Card(
                  child: ListTile(
                    title: Text(
                      (network['transports'] is List)
                          ? (network['transports'] as List).join(' / ')
                          : 'غير معروف',
                    ),
                    subtitle: Text([
                      'الواجهة: ${network['interface'] ?? 'غير متاح'}',
                      'الشبكة الافتراضية للتطبيق: ${_flag(network['active'])}',
                      'إمكانية الإنترنت: ${_flag(network['internetCapability'])}',
                      'تحقق أندرويد من الإنترنت: ${_flag(network['validated'])}',
                      'MTU: ${network['mtu'] ?? 'غير متاح'}',
                      if (network['linkPropertiesAvailable'] == true) ...[
                        'مسار IPv4 افتراضي: ${_flag(network['ipv4Default'])}',
                        'مسار IPv6 افتراضي: ${_flag(network['ipv6Default'])}',
                        'عدد DNS IPv4: ${network['ipv4DnsCount']}',
                        'عدد DNS IPv6: ${network['ipv6DnsCount']}',
                      ] else 'خصائص المسارات غير متاحة',
                    ].join('\n')),
                  ),
                ),
              const Divider(),
              const Text('واجهات الشبكة المرئية (لا تثبت المشاركة)'),
              if (!current.interfacesAvailable) const Text('غير متاحة'),
              if (current.interfacesAvailable && current.interfaces.isEmpty)
                const Text('لم تُرصد واجهات.'),
              for (final iface in current.interfaces)
                ListTile(
                  dense: true,
                  title: Text(iface['name']?.toString() ?? 'غير معروف'),
                  subtitle: Text(
                    'نشطة: ${_flag(iface['up'])} • Loopback: ${_flag(iface['loopback'])}',
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
