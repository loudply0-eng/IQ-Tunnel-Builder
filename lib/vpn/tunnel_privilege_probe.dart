import 'package:flutter/services.dart';

/// Reports capabilities from an Android host implementation when available.
/// No privilege is assumed when the native bridge is absent.
class TunnelPrivilegeStatus {
  const TunnelPrivilegeStatus({
    required this.rootAvailable,
    required this.shizukuAuthorized,
    required this.forwardingAvailable,
    required this.diagnostic,
  });
  final bool rootAvailable;
  final bool shizukuAuthorized;
  final bool forwardingAvailable;
  final String diagnostic;
}

class TunnelPrivilegeProbe {
  const TunnelPrivilegeProbe({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('iq_tunnel/tunnel_sharing');
  final MethodChannel _channel;

  Future<TunnelPrivilegeStatus> inspect() async {
    try {
      final response = await _channel.invokeMapMethod<String, dynamic>(
        'inspectCapabilities',
      );
      if (response == null) {
        return const TunnelPrivilegeStatus(
          rootAvailable: false,
          shizukuAuthorized: false,
          forwardingAvailable: false,
          diagnostic: 'Android capability response unavailable.',
        );
      }
      final root = response['rootAvailable'] == true;
      final shizuku = response['shizukuAuthorized'] == true;
      final forwarding = root && response['forwardingAvailable'] == true;
      return TunnelPrivilegeStatus(
        rootAvailable: root,
        shizukuAuthorized: shizuku,
        forwardingAvailable: forwarding,
        diagnostic: 'Capabilities reported by Android; runtime checks still required.',
      );
    } on MissingPluginException {
      return const TunnelPrivilegeStatus(
        rootAvailable: false,
        shizukuAuthorized: false,
        forwardingAvailable: false,
        diagnostic: 'Native Android bridge is not installed yet.',
      );
    } on PlatformException {
      return const TunnelPrivilegeStatus(
        rootAvailable: false,
        shizukuAuthorized: false,
        forwardingAvailable: false,
        diagnostic: 'Android capability inspection failed.',
      );
    }
  }
}
