import 'package:flutter/services.dart';

/// Native Android bridge for the pinned libXray AAR.
class IqTunnelXray {
  IqTunnelXray._();

  static const MethodChannel _methods = MethodChannel('iq_tunnel/libxray');
  static const EventChannel _events = EventChannel('iq_tunnel/xray_events');

  static Future<String> invoke(String requestJson) async {
    final response = await _methods.invokeMethod<String>('invoke', requestJson);
    if (response == null || response.isEmpty) {
      throw const FormatException('Native Xray returned an empty response.');
    }
    return response;
  }

  static Future<void> connect(String xrayJson) async {
    await _methods.invokeMethod<void>(
      'connect',
      <String, Object?>{'xrayJson': xrayJson},
    ).timeout(const Duration(seconds: 45));
  }

  static Future<void> disconnect() =>
      _methods.invokeMethod<void>('disconnect');

  static Future<bool> areUpdateNotificationsEnabled() async =>
      await _methods.invokeMethod<bool>('areUpdateNotificationsEnabled') ?? false;

  static Future<void> scheduleUpdateNotifications() async {
    await _methods.invokeMethod<bool>('scheduleUpdateNotifications');
  }

  static Future<bool> notifyUpdateAvailable({
    required String version,
    required int buildNumber,
    String notes = '',
  }) async =>
      await _methods.invokeMethod<bool>(
        'notifyUpdateAvailable',
        <String, Object?>{
          'version': version,
          'buildNumber': buildNumber,
          'notes': notes,
        },
      ) ??
      false;

  static Future<bool> requestUpdateNotificationsPermission() async =>
      await _methods.invokeMethod<bool>('requestUpdateNotificationsPermission') ??
      false;

  static Future<void> openUpdateNotificationSettings() async {
    await _methods.invokeMethod<void>('openUpdateNotificationSettings');
  }

  static Future<bool> isRunning() async =>
      await _methods.invokeMethod<bool>('isRunning') ?? false;

  static Stream<Map<String, Object?>> get connectionEvents =>
      _events.receiveBroadcastStream().where((event) => event is Map).map(
            (event) => Map<String, Object?>.from(event as Map),
          );
}
