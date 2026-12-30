/// Capability-aware planning for sharing an existing VPN tunnel.
///
/// This layer does not execute privileged commands. Platform adapters must
/// request consent, verify privileges and implement rollback independently.
enum TunnelShareTransport { wifiHotspot, usb, bluetooth, wifiLan, mikrotik, openWrt }
enum TunnelShareMode { proxy, fullTunnel }
enum TunnelPrivilege { none, shizuku, root }

class TunnelSharePlan {
  const TunnelSharePlan({
    required this.transport,
    required this.mode,
    required this.privilege,
    required this.supported,
    required this.reason,
    required this.requiresConsent,
  });

  final TunnelShareTransport transport;
  final TunnelShareMode mode;
  final TunnelPrivilege privilege;
  final bool supported;
  final String reason;
  final bool requiresConsent;
}

class TunnelSharePlanner {
  const TunnelSharePlanner._();

  static TunnelSharePlan evaluate({
    required TunnelShareTransport transport,
    required TunnelShareMode mode,
    required TunnelPrivilege privilege,
    required bool proxyClientConfigured,
    required bool rootForwardingAvailable,
    required bool shizukuAuthorized,
  }) {
    if (mode == TunnelShareMode.proxy) {
      final ready = proxyClientConfigured;
      return TunnelSharePlan(
        transport: transport,
        mode: mode,
        privilege: privilege,
        supported: ready,
        reason: ready
            ? 'Proxy client configured; UDP and non-proxy apps may bypass it.'
            : 'Configure the client or router to use the VPN proxy.',
        requiresConsent: false,
      );
    }
    if (privilege == TunnelPrivilege.root && rootForwardingAvailable) {
      return TunnelSharePlan(
        transport: transport,
        mode: mode,
        privilege: privilege,
        supported: true,
        reason: 'Root forwarding available; runtime routing and rollback checks required.',
        requiresConsent: true,
      );
    }
    return TunnelSharePlan(
      transport: transport,
      mode: mode,
      privilege: privilege,
      supported: false,
      reason: privilege == TunnelPrivilege.shizuku
          ? shizukuAuthorized
              ? 'Shizuku permission alone does not grant kernel forwarding privileges.'
              : 'Shizuku permission has not been granted.'
          : 'Full-tunnel sharing requires verified forwarding privileges.',
      requiresConsent: true,
    );
  }
}
