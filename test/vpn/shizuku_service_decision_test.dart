import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/vpn/shizuku_service_decision.dart';

void main() {
  test('installed does not mean authorized', () {
    final state = ShizukuServiceDecision.classify(
      installed: true,
      binderAlive: false,
      permissionGranted: true,
      reconnectInProgress: false,
      restartRequiresUserAction: false,
    );
    expect(state, ShizukuServiceState.installedStopped);
  });

  test('running without permission requires authorization', () {
    final state = ShizukuServiceDecision.classify(
      installed: true,
      binderAlive: true,
      permissionGranted: false,
      reconnectInProgress: false,
      restartRequiresUserAction: false,
    );
    expect(ShizukuServiceDecision.next(state),
        ShizukuConnectionAction.requestAuthorization);
  });

  test('boot recovery can require user action', () {
    final state = ShizukuServiceDecision.classify(
      installed: true,
      binderAlive: false,
      permissionGranted: false,
      reconnectInProgress: false,
      restartRequiresUserAction: true,
    );
    expect(ShizukuServiceDecision.next(state),
        ShizukuConnectionAction.showRecoveryInstructions);
  });

  test('only live binder with permission is authorized', () {
    final state = ShizukuServiceDecision.classify(
      installed: true,
      binderAlive: true,
      permissionGranted: true,
      reconnectInProgress: false,
      restartRequiresUserAction: false,
    );
    expect(state, ShizukuServiceState.runningAuthorized);
  });
}
