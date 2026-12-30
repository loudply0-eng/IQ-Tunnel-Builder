import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/vpn/libxray_api.dart';
import 'package:iq_tunnel/vpn/libxray_vpn_engine.dart';
import 'package:iq_tunnel/vpn/vpn_engine.dart';

class _Invoker implements LibXrayInvoker {
  final events = StreamController<Map<String,Object?>>.broadcast();
  Map<String,dynamic>? config;
  bool failStop = false;
  @override Stream<Map<String,Object?>> get connectionEvents => events.stream;
  @override Future<String> invoke(String requestJson) async =>
    '{"success":true,"data":{"outbounds":[{"protocol":"vless","settings":{}}]},"error":""}';
  @override Future<void> connect(String xrayJson) async {config = jsonDecode(xrayJson) as Map<String,dynamic>;}
  @override Future<void> disconnect() async { if (failStop) throw PlatformException(code: "IQT_STOP_UNCONFIRMED"); }
  @override Future<bool> isRunning() async => true;
  @override Future<String> getTrafficStats() async => '{"available":true,"uploadTotal":0,"downloadTotal":0}';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('iq_tunnel/libxray');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  test('explicit app route and native owned probe are required', () async {
    final invoker = _Invoker();
    final engine = LibXrayVpnEngineAdapter(client: LibXrayClient(invoker));
    var calls = 0;
    var answer = 'unavailable';
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'probeActiveVpn');
      calls++;
      return answer;
    });
    try {
      await engine.initialize();
      await engine.connect('vless://fixture@example.test:443');
      expect(invoker.config!['iqtunnelAndroid']['routeApp'], isFalse);
      expect(await engine.checkConnectivity(), contains('فعّل'));
      expect(calls, 0);
      await engine.disconnect();
      engine.routeAppForNextConnection = true;
      await engine.connect('vless://fixture@example.test:443');
      expect(invoker.config!['iqtunnelAndroid']['routeApp'], isTrue);
      expect(await engine.checkConnectivity(), contains('ما قدرنا نثبت'));
      answer = 'failed';
      expect(await engine.checkConnectivity(), contains('ما نجح'));
      answer = 'ok';
      expect(await engine.checkConnectivity(), contains('نجح فحص'));
      expect(calls, 3);
    } finally {
      messenger.setMockMethodCallHandler(channel, null);
      await invoker.events.close();
    }
  });
  test('a prior session result cannot verify replacement session', () async {
    final invoker = _Invoker();
    final engine = LibXrayVpnEngineAdapter(client: LibXrayClient(invoker));
    final requested = Completer<void>();
    final reply = Completer<String>();
    messenger.setMockMethodCallHandler(channel, (_) {
      requested.complete();
      return reply.future;
    });
    try {
      await engine.initialize();
      engine.routeAppForNextConnection = true;
      await engine.connect('vless://fixture@example.test:443');
      final probe = engine.checkConnectivity();
      await requested.future;
      await engine.disconnect();
      await engine.connect('vless://fixture2@example.test:443');
      reply.complete('ok');
      expect(await probe, contains('تغيّرت حالة النفق'));
    } finally {
      messenger.setMockMethodCallHandler(channel, null);
      await invoker.events.close();
    }
  });
  test('uncertain managed stop prevents replacement despite running boolean', () async {
    final invoker = _Invoker();
    final engine = LibXrayVpnEngineAdapter(client: LibXrayClient(invoker));
    try {
      await engine.initialize();
      await engine.connect('vless://fixture@example.test:443');
      invoker.failStop = true;
      await expectLater(engine.disconnect(), throwsStateError);
      expect(engine.status, VpnEngineStatus.unknown);
      await expectLater(engine.connect('vless://replacement@example.test:443'), throwsStateError);
      invoker.failStop = false;
      await engine.disconnect();
      expect(engine.status, VpnEngineStatus.disconnected);
    } finally {
      await invoker.events.close();
    }
  });

}
