import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../openwrt/openwrt_page.dart';

class PhoneSharingPage extends StatefulWidget {
  const PhoneSharingPage({super.key});

  @override
  State<PhoneSharingPage> createState() => _PhoneSharingPageState();
}

class _PhoneSharingPageState extends State<PhoneSharingPage> {
  static const _channel = MethodChannel('iq_tunnel/libxray');
  bool _opening = false;
  String? _message;

  Future<void> _openSystemSettings() async {
    if (_opening) return;
    setState(() {
      _opening = true;
      _message = null;
    });
    try {
      final opened = await _channel.invokeMethod<bool>('openPhoneSharingSettings');
      if (mounted && opened != true) _showManualDirections();
    } on PlatformException {
      if (mounted) _showManualDirections();
    } on MissingPluginException {
      if (mounted) _showManualDirections();
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  void _showManualDirections() => setState(() {
    _message = 'افتح إعدادات الهاتف، وابحث عن «نقطة الاتصال» أو «مشاركة الإنترنت».';
  });

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: const Text('مشاركة اتصال الهاتف')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('هذا القسم يفتح إعدادات أندرويد فقط. ما يشغّل المشاركة تلقائياً، وما متحقق إن الأجهزة المرتبطة تمر عبر VPN.'),
          const SizedBox(height: 12),
          const Text('• نقطة اتصال Wi-Fi: من إعدادات نقطة الاتصال بالجهاز.'),
          const Text('• Bluetooth وUSB: إذا ظهرت الخيارات بإعدادات هاتفك، فعّلها من هناك.'),
          const Text('• الربط براوتر (USB أو WAN): يعتمد على دعم هاتفك والراوتر. هذا التطبيق ما يغيّر إعدادات أي راوتر.'),
          const Text('• Wi-Fi Direct: اتصال محلي بين الأجهزة، مو بديل عن مشاركة الإنترنت.'),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('open-platform-sharing-settings'),
            onPressed: _opening ? null : _openSystemSettings,
            child: const Text('افتح إعدادات الشبكة في أندرويد'),
          ),
          if (_message case final message?) Text(message),
          ListTile(
            title: const Text('افتح صفحة OpenWrt'),
            subtitle: const Text('لعرض حالة الراوتر فقط بعد ما تختار تتصل.'),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const OpenWrtPage(),
            )),
          ),
        ],
      ),
    ),
  );
}
