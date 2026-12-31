/// Explicit state machine for Shizuku service lifecycle.
/// Never infers authorization from installation or a stored preference.
enum ShizukuServiceState {
  notInstalled,
  installedStopped,
  runningUnauthorized,
  runningAuthorized,
  reconnecting,
  requiresUserAction,
}

enum ShizukuConnectionAction {
  showInstallInstructions,
  showStartInstructions,
  requestAuthorization,
  useAuthorizedService,
  waitForReconnect,
  showRecoveryInstructions,
}

class ShizukuServiceDecision {
  const ShizukuServiceDecision._();

  static ShizukuServiceState classify({
    required bool installed,
    required bool binderAlive,
    required bool permissionGranted,
    required bool reconnectInProgress,
    required bool restartRequiresUserAction,
  }) {
    if (!installed) return ShizukuServiceState.notInstalled;
    if (restartRequiresUserAction) {
      return ShizukuServiceState.requiresUserAction;
    }
    if (reconnectInProgress) return ShizukuServiceState.reconnecting;
    if (!binderAlive) return ShizukuServiceState.installedStopped;
    return permissionGranted
        ? ShizukuServiceState.runningAuthorized
        : ShizukuServiceState.runningUnauthorized;
  }

  static ShizukuConnectionAction next(ShizukuServiceState state) {
    switch (state) {
      case ShizukuServiceState.notInstalled:
        return ShizukuConnectionAction.showInstallInstructions;
      case ShizukuServiceState.installedStopped:
        return ShizukuConnectionAction.showStartInstructions;
      case ShizukuServiceState.runningUnauthorized:
        return ShizukuConnectionAction.requestAuthorization;
      case ShizukuServiceState.runningAuthorized:
        return ShizukuConnectionAction.useAuthorizedService;
      case ShizukuServiceState.reconnecting:
        return ShizukuConnectionAction.waitForReconnect;
      case ShizukuServiceState.requiresUserAction:
        return ShizukuConnectionAction.showRecoveryInstructions;
    }
  }
}
