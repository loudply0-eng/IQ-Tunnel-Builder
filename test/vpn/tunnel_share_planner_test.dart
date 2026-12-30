import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/vpn/tunnel_share_planner.dart';

void main() {
  test('no root cannot enable full tunnel', () {
    final plan = TunnelSharePlanner.evaluate(
      transport: TunnelShareTransport.wifiHotspot,
      mode: TunnelShareMode.fullTunnel,
      privilege: TunnelPrivilege.none,
      proxyClientConfigured: false,
      rootForwardingAvailable: false,
      shizukuAuthorized: false,
    );
    expect(plan.supported, isFalse);
  });
  test('Shizuku alone does not imply full tunnel', () {
    final plan = TunnelSharePlanner.evaluate(
      transport: TunnelShareTransport.usb,
      mode: TunnelShareMode.fullTunnel,
      privilege: TunnelPrivilege.shizuku,
      proxyClientConfigured: false,
      rootForwardingAvailable: false,
      shizukuAuthorized: true,
    );
    expect(plan.supported, isFalse);
  });
  test('verified root requires explicit consent', () {
    final plan = TunnelSharePlanner.evaluate(
      transport: TunnelShareTransport.mikrotik,
      mode: TunnelShareMode.fullTunnel,
      privilege: TunnelPrivilege.root,
      proxyClientConfigured: false,
      rootForwardingAvailable: true,
      shizukuAuthorized: false,
    );
    expect(plan.supported, isTrue);
    expect(plan.requiresConsent, isTrue);
  });
  test('proxy requires client configuration', () {
    final plan = TunnelSharePlanner.evaluate(
      transport: TunnelShareTransport.openWrt,
      mode: TunnelShareMode.proxy,
      privilege: TunnelPrivilege.none,
      proxyClientConfigured: true,
      rootForwardingAvailable: false,
      shizukuAuthorized: false,
    );
    expect(plan.supported, isTrue);
  });
}
