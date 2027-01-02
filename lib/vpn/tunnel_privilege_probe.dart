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

  /// Requires a direct user gesture; never requests authorization at boot.
  Future<bool> requestShizukuPermission() async {
    try {
      return await _channel.invokeMethod<bool>('requestShizukuPermission') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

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
        diagnostic: shizuku
            ? 'Shizuku service authorized; VPN forwarding still requires separate verification.'
            : 'Shizuku not authorized or service stopped; forwarding remains disabled.',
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
