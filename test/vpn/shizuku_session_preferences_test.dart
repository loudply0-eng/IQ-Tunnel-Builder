import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/vpn/shizuku_session_preferences.dart';

void main() {
  test('restoration is opt-in', () {
    expect(ShizukuRestorePolicy.decide(
      optedIn: false, serviceRunning: true, permissionGranted: true,
    ), ShizukuRestoreAction.disabled);
  });
  test('never reconnect without running service', () {
    expect(ShizukuRestorePolicy.decide(
      optedIn: true, serviceRunning: false, permissionGranted: true,
    ), ShizukuRestoreAction.serviceUnavailable);
  });
  test('never reconnect without permission', () {
    expect(ShizukuRestorePolicy.decide(
      optedIn: true, serviceRunning: true, permissionGranted: false,
    ), ShizukuRestoreAction.authorizationRequired);
  });
  test('reconnect allowed only after both checks', () {
    expect(ShizukuRestorePolicy.decide(
      optedIn: true, serviceRunning: true, permissionGranted: true,
    ), ShizukuRestoreAction.reconnectAllowed);
  });
}
