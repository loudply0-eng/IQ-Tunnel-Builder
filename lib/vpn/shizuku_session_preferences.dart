import 'package:shared_preferences/shared_preferences.dart';

/// Persist only user preferences, never ADB credentials or privilege tokens.
class ShizukuSessionPreferences {
  const ShizukuSessionPreferences._();

  static const _restoreKey = 'shizuku_auto_restore_enabled';
  static const _sharingKey = 'shizuku_resume_sharing_after_reboot';

  static Future<bool> restoreEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_restoreKey) ?? false;
  }

  static Future<void> setRestoreEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_restoreKey, enabled);
    if (!enabled) await prefs.setBool(_sharingKey, false);
  }

  static Future<bool> resumeSharingEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_sharingKey) ?? false;
  }

  static Future<void> setResumeSharingEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_sharingKey, enabled);
  }
}

/// A reconnect decision must be based on fresh Android runtime checks.
enum ShizukuRestoreAction {
  disabled,
  serviceUnavailable,
  authorizationRequired,
  reconnectAllowed,
}

class ShizukuRestorePolicy {
  const ShizukuRestorePolicy._();

  static ShizukuRestoreAction decide({
    required bool optedIn,
    required bool serviceRunning,
    required bool permissionGranted,
  }) {
    if (!optedIn) return ShizukuRestoreAction.disabled;
    if (!serviceRunning) return ShizukuRestoreAction.serviceUnavailable;
    if (!permissionGranted) return ShizukuRestoreAction.authorizationRequired;
    return ShizukuRestoreAction.reconnectAllowed;
  }
}
