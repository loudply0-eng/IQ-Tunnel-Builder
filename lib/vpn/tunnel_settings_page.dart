import 'package:flutter/material.dart';
import 'tunnel_preferences.dart';
import 'radio_observation_page.dart';
import 'phone_sharing_page.dart';
import 'network_diagnostics_page.dart';

class TunnelSettingsPage extends StatefulWidget {
  const TunnelSettingsPage({super.key});

  @override
  State<TunnelSettingsPage> createState() => _TunnelSettingsPageState();
}

class _TunnelSettingsPageState extends State<TunnelSettingsPage> {
  int mtu = 1400;
  String dns = 'cloudflare';
  bool routeApp = false;
  bool loading = true;
  bool saving = false;
  String? error;
  final packages = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final stored = await TunnelPreferences.load();
      if (!mounted) return;
      packages.text = stored.excludedPackages.join('\n');
      setState(() {
        mtu = stored.mtu;
        dns = stored.dns;
        routeApp = stored.routeApp;
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => error = 'تعذر تحميل إعدادات الاتصال.');
    }
  }

  Future<void> _save() async {
    final excluded = TunnelPreferences.parsePackages(packages.text);
    if (excluded.any((name) => !TunnelPreferences.validPackage(name))) {
      setState(() => error = 'أدخل أسماء حزم أندرويد صحيحة، مثلاً com.example.app');
      return;
    }
    setState(() { saving = true; error = null; });
    try {
      await TunnelPreferences(mtu: mtu, dns: dns, routeApp: routeApp,
          excludedPackages: excluded).save();
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(const SnackBar(
        content: Text('تم الحفظ. أعد الاتصال لتطبيق الإعدادات.'),
      ));
    } catch (_) {
      if (mounted) setState(() { saving = false; error = 'تعذر حفظ الإعدادات.'; });
    }
  }

  @override
  void dispose() {
    packages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: const Text('إعدادات اتصال VPN')),
      body: loading
        ? Center(child: error == null ? const CircularProgressIndicator() : Text(error!))
        : ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('تطبق التغييرات بعد قطع الاتصال وإعادته.'),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              value: mtu,
              decoration: const InputDecoration(labelText: 'MTU'),
              items: TunnelPreferences.mtuOptions.map((value) =>
                DropdownMenuItem(value: value, child: Text(value.toString()))).toList(),
              onChanged: saving ? null : (value) => setState(() => mtu = value!),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: dns,
              decoration: const InputDecoration(labelText: 'DNS'),
              items: TunnelPreferences.dnsOptions.entries.map((entry) =>
                DropdownMenuItem(value: entry.key, child: Text('${entry.key} • ${entry.value.first}'))).toList(),
              onChanged: saving ? null : (value) => setState(() => dns = value!),
            ),
            SwitchListTile(
              title: const Text('مرور IQ Tunnel نفسه عبر النفق'),
              subtitle: const Text('يفعّل اختبار HTTPS من داخل التطبيق ويجعل طلباته تمر عبر VPN.'),
              value: routeApp,
              onChanged: saving ? null : (value) => setState(() => routeApp = value),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: packages,
              enabled: !saving,
              minLines: 3,
              maxLines: 8,
              autocorrect: false,
              enableSuggestions: false,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'حزم التطبيقات المستثناة من VPN',
                helperText: 'التطبيقات المستثناة تستخدم اتصال الجهاز المباشر.',
                hintText: 'com.example.app',
                border: OutlineInputBorder(),
              ),
            ),
            if (error != null) Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(Icons.signal_cellular_alt),
              title: const Text('قراءة إشارة الهاتف'),
              subtitle: const Text('قراءة يدوية، بدون قفل التردد'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const RadioObservationPage(),
              )),
            ),
            ListTile(
              leading: const Icon(Icons.network_check),
              title: const Text('تشخيص الشبكة والمشاركة'),
              subtitle: const Text('حالة المسارات وDNS وMTU؛ لا تثبت تمرير VPN للأجهزة الأخرى'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const NetworkDiagnosticsPage(),
              )),
            ),
            ListTile(
              leading: const Icon(Icons.share),
              title: const Text('مشاركة اتصال الهاتف'),
              subtitle: const Text('فتح إعدادات المشاركة الأصلية في أندرويد'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const PhoneSharingPage(),
              )),
            ),
            FilledButton(onPressed: saving ? null : _save, child: Text(saving ? 'جارٍ الحفظ' : 'حفظ الإعدادات')),
          ],
        ),
    ),
  );
}
