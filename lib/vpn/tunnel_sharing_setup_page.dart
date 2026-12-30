import 'package:flutter/material.dart';
import 'tunnel_share_planner.dart';
import 'tunnel_privilege_probe.dart';

/// Safe setup screen. It does not claim to activate privileged forwarding.
class TunnelSharingSetupPage extends StatefulWidget {
  const TunnelSharingSetupPage({super.key});

  @override
  State<TunnelSharingSetupPage> createState() => _TunnelSharingSetupPageState();
}

class _TunnelSharingSetupPageState extends State<TunnelSharingSetupPage> {
  TunnelShareTransport transport = TunnelShareTransport.wifiHotspot;
  TunnelShareMode mode = TunnelShareMode.proxy;
  TunnelPrivilege privilege = TunnelPrivilege.none;
  bool proxyConfigured = false;
  bool rootForwardingAvailable = false;
  bool shizukuAuthorized = false;
  String capabilityDiagnostic = 'لم يتم فحص صلاحيات الجهاز';
  bool inspecting = false;

  Future<void> inspectCapabilities() async {
    setState(() => inspecting = true);
    final status = await const TunnelPrivilegeProbe().inspect();
    if (!mounted) return;
    setState(() {
      inspecting = false;
      rootForwardingAvailable = status.forwardingAvailable;
      shizukuAuthorized = status.shizukuAuthorized;
      privilege = status.rootAvailable
          ? TunnelPrivilege.root
          : status.shizukuAuthorized
              ? TunnelPrivilege.shizuku
              : TunnelPrivilege.none;
      capabilityDiagnostic = status.diagnostic;
    });
  }

  @override
  Widget build(BuildContext context) {
    final plan = TunnelSharePlanner.evaluate(
      transport: transport,
      mode: mode,
      privilege: privilege,
      proxyClientConfigured: proxyConfigured,
      rootForwardingAvailable: rootForwardingAvailable,
      shizukuAuthorized: shizukuAuthorized,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('مشاركة النفق')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('إعدادات مشاركة اتصال VPN — فحص نظري فقط، لا يتم تغيير إعدادات النظام.'),
          DropdownButtonFormField<TunnelShareTransport>(
            value: transport,
            decoration: const InputDecoration(labelText: 'طريقة الاتصال'),
            items: TunnelShareTransport.values.map((item) =>
                DropdownMenuItem(value: item, child: Text(item.name))).toList(),
            onChanged: (value) => setState(() => transport = value ?? transport),
          ),
          DropdownButtonFormField<TunnelShareMode>(
            value: mode,
            decoration: const InputDecoration(labelText: 'نوع المشاركة'),
            items: TunnelShareMode.values.map((item) =>
                DropdownMenuItem(value: item, child: Text(item.name))).toList(),
            onChanged: (value) => setState(() => mode = value ?? mode),
          ),
          Text('الصلاحيات المكتشفة: ${privilege.name}'),
          FilledButton(
            onPressed: inspecting ? null : inspectCapabilities,
            child: Text(inspecting ? 'جاري الفحص...' : 'فحص صلاحيات الجهاز'),
          ),
          Text(capabilityDiagnostic),
          SwitchListTile(
            title: const Text('تم ضبط البروكسي على الجهاز المستلم'),
            value: proxyConfigured,
            onChanged: (value) => setState(() => proxyConfigured = value),
          ),
          const SizedBox(height: 16),
          Text(plan.supported ? 'المتطلبات النظرية متوفرة' : 'المتطلبات غير مكتملة',
              style: Theme.of(context).textTheme.titleMedium),
          Text(plan.reason),
          if (plan.requiresConsent)
            const Text('يجب الحصول على موافقة صريحة قبل أي تعديل على التوجيه.'),
          const Text('لا توجد أوامر Root أو Shizuku منفذة من هذه الصفحة.'),
        ],
      ),
    );
  }
}
