import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/vpn/libxray_api.dart';
import 'package:iq_tunnel/vpn/libxray_vpn_engine.dart';

class _OrderedInvoker implements LibXrayInvoker {
  final events = StreamController<Map<String,Object?>>.broadcast();
  final conversions = <String>[];
  Map<String,dynamic>? config;
  @override Stream<Map<String,Object?>> get connectionEvents => events.stream;
  @override Future<String> invoke(String requestJson) async {
    final request = jsonDecode(requestJson) as Map<String,dynamic>;
    final text = (request['payload'] as Map)['text'] as String;
    conversions.add(text);
    final out = <Map<String,dynamic>>[];
    if (text.startsWith('{')) {
      final nodes = (jsonDecode(text) as Map)['outbounds'] as List;
      for (final node in nodes) {
        if (node is Map && node['protocol'] == 'vless') out.add(Map<String,dynamic>.from(node));
      }
    } else {
      for (final line in text.split('\n')) {
        if (line.contains('invalid')) continue;
        if (line.startsWith('vless://')) out.add({'protocol':'vless','tag':'native-vless','settings':{}});
        if (line.startsWith('trojan://')) out.add({'protocol':'trojan','tag':'native-trojan','settings':{}});
      }
    }
    return jsonEncode({'success':out.isNotEmpty,'data':out.isEmpty?null:{'outbounds':out},'error':out.isEmpty?'invalid fixture':''});
  }
  @override Future<void> connect(String xrayJson) async {config = jsonDecode(xrayJson) as Map<String,dynamic>;}
  @override Future<void> disconnect() async {}
  @override Future<bool> isRunning() async => true;
  @override Future<String> getTrafficStats() async => '{"available":true,"uploadTotal":0,"downloadTotal":0}';
}

String legacy() => 'vmess://' + base64Encode(utf8.encode(jsonEncode({
  'v':'2','ps':'legacy','add':'legacy.example.test','port':'443',
  'id':'12345678-abcd-abcd-abcd-123456789abc','aid':'0','scy':'auto','net':'tcp','type':'none',
})));
void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  test('chosen VLESS remains first across mixed legacy and native nodes',() async {
    final invoker = _OrderedInvoker();
    final engine = LibXrayVpnEngineAdapter(client:LibXrayClient(invoker));
    try {
      await engine.initialize();
      await engine.connect('# subscription header\nvless://primary@example.test:443\n${legacy()}\ntrojan://second@example.test:443\nvless://invalid@example.test:443');
      final nodes = invoker.config!['outbounds'] as List;
      expect(nodes.map((n) => n['protocol']).toList(), ['vless','vmess','trojan','freedom','blackhole']);
      expect(invoker.conversions.first, 'vless://primary@example.test:443');
      expect(invoker.conversions.last, contains('invalid'));
    } finally {await invoker.events.close();}
  });
  test('invalid selected primary does not silently choose a later compatible node',() async {
    final invoker = _OrderedInvoker();
    final engine = LibXrayVpnEngineAdapter(client:LibXrayClient(invoker));
    try {
      await engine.initialize();
      await expectLater(engine.connect('vless://invalid@example.test:443\n${legacy()}'), throwsA(anything));
      expect(invoker.config,isNull);
      expect(invoker.conversions, ['vless://invalid@example.test:443']);
    } finally {await invoker.events.close();}
  });
  test('wrapped VLESS-first mixed subscription preserves order',() async {
    final invoker = _OrderedInvoker();
    final engine = LibXrayVpnEngineAdapter(client:LibXrayClient(invoker));
    try {
      await engine.initialize();
      final payload=base64Encode(utf8.encode('vless://primary@example.test:443\n${legacy()}'));
      await engine.connect(payload);
      expect((invoker.config!['outbounds'] as List).first['protocol'],'vless');
    } finally {await invoker.events.close();}
  });
  test('invalid first JSON outbound cannot be replaced by valid later outbound',() async {
    final invoker = _OrderedInvoker();
    final engine = LibXrayVpnEngineAdapter(client:LibXrayClient(invoker));
    try {
      await engine.initialize();
      final payload=jsonEncode({'outbounds':[{'protocol':'invalid'},{'protocol':'vless','settings':{}}]});
      await expectLater(engine.connect(payload),throwsA(anything));
      expect(invoker.config,isNull);
      expect(invoker.conversions,hasLength(1));
    } finally {await invoker.events.close();}
  });
}
