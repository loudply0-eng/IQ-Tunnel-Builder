import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
PLUGIN = ROOT / "packages" / "iqtunnel_xray"
ANDROID = PLUGIN / "android"
WORKER = ANDROID / "src" / "main" / "kotlin" / "com" / "iqtunnel" / "xray" / "UpdateAvailabilityWorker.kt"
BRIDGE = ANDROID / "src" / "main" / "kotlin" / "com" / "iqtunnel" / "xray" / "IqTunnelXrayPlugin.kt"
DART_BRIDGE = PLUGIN / "lib" / "iqtunnel_xray.dart"
APP = ROOT / "lib" / "main.dart"
MANIFEST = ANDROID / "src" / "main" / "AndroidManifest.xml"
GRADLE = ANDROID / "build.gradle.kts"
KEEP_RULES = ANDROID / "consumer-rules.pro"

PUBLIC_KEY = "4eOsYpXniRBp1ZTJjq5c3HbDW8tCvWbv1fr5PLVl+sk="
MANIFEST_URL = "https://mahmoudaljuorany.store/updates/iq-tunnel/manifest.json"


class UpdateNotificationContractTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.worker = WORKER.read_text(encoding="utf-8")
        cls.bridge = BRIDGE.read_text(encoding="utf-8")
        cls.dart_bridge = DART_BRIDGE.read_text(encoding="utf-8")
        cls.app = APP.read_text(encoding="utf-8")
        cls.manifest = MANIFEST.read_text(encoding="utf-8")
        cls.gradle = GRADLE.read_text(encoding="utf-8")
        cls.keep_rules = KEEP_RULES.read_text(encoding="utf-8")

    def test_work_manager_dependency_is_pinned(self):
        self.assertIn('implementation("androidx.work:work-runtime:2.10.5")', self.gradle)

    def test_work_manager_worker_class_survives_r8_for_persisted_jobs(self):
        self.assertIn(
            "-keep class com.iqtunnel.xray.UpdateAvailabilityWorker { *; }",
            self.keep_rules,
        )

    def test_background_worker_uses_pinned_https_manifest_and_ed25519_key(self):
        self.assertIn(MANIFEST_URL, self.worker)
        self.assertIn(PUBLIC_KEY, self.worker)
        self.assertIn('Signature.getInstance("Ed25519")', self.worker)
        self.assertIn("if (!verifyEd25519(payload, signature)) return null", self.worker)
        self.assertIn("Build.VERSION_CODES.TIRAMISU", self.worker)

    def test_background_worker_rejects_non_https_redirects_and_caps_manifest(self):
        self.assertIn("connection.instanceFollowRedirects = false", self.worker)
        self.assertIn("next.scheme.equals(\"https\", ignoreCase = true)", self.worker)
        self.assertIn("MAX_MANIFEST_BYTES = 64 * 1024", self.worker)
        self.assertIn("MAX_REDIRECTS = 5", self.worker)

    def test_periodic_checks_require_network_and_run_hourly(self):
        self.assertIn("setRequiredNetworkType(NetworkType.CONNECTED)", self.worker)
        self.assertIn("UpdateAvailabilityWorker::class.java", self.worker)
        self.assertIn("1,\n                TimeUnit.HOURS", self.worker)
        self.assertIn("enqueueUniquePeriodicWork", self.worker)
        self.assertIn("ExistingPeriodicWorkPolicy.KEEP", self.worker)

    def test_notification_only_posts_for_a_new_installed_build(self):
        self.assertIn("if (update.buildNumber <= installedBuild) return Result.success()", self.worker)
        self.assertIn("if (update.buildNumber <= lastNotifiedBuild) return true", self.worker)
        self.assertIn("KEY_LAST_NOTIFIED_BUILD", self.worker)
        self.assertIn("NotificationManagerCompat.from(context).notify", self.worker)

    def test_android_notification_permission_and_activity_settings_are_wired(self):
        self.assertIn('android.permission.POST_NOTIFICATIONS', self.manifest)
        self.assertIn("PluginRegistry.RequestPermissionsResultListener", self.bridge)
        self.assertIn("addRequestPermissionsResultListener(this)", self.bridge)
        self.assertIn("onRequestPermissionsResult(", self.bridge)
        self.assertIn('"requestUpdateNotificationsPermission"', self.bridge)
        self.assertIn('"openUpdateNotificationSettings"', self.bridge)

    def test_flutter_bridge_exposes_permission_schedule_and_notification_methods(self):
        for method in (
            "areUpdateNotificationsEnabled",
            "scheduleUpdateNotifications",
            "notifyUpdateAvailable",
            "requestUpdateNotificationsPermission",
            "openUpdateNotificationSettings",
        ):
            self.assertIn(method, self.dart_bridge)
            self.assertIn(f'"{method}"', self.bridge)

    def test_release_app_requests_permission_and_schedules_notifications(self):
        self.assertIn("_initializeUpdateNotifications()", self.app)
        self.assertIn("update_notifications_permission_prompted", self.app)
        self.assertIn("_enableUpdateNotifications", self.app)
        self.assertIn("onEnableUpdateNotifications", self.app)
        self.assertIn("Icons.notifications_active_outlined", self.app)
        self.assertIn("IqTunnelXray.notifyUpdateAvailable(", self.app)
        self.assertIn("with WidgetsBindingObserver", self.app)
        self.assertIn("didChangeAppLifecycleState", self.app)
        self.assertIn("_refreshUpdateNotificationsAndCheck()", self.app)

    def test_manifest_permission_is_present_in_plugin_manifest(self):
        self.assertRegex(
            self.manifest,
            r'<uses-permission android:name="android\.permission\.POST_NOTIFICATIONS"\s*/>',
        )


if __name__ == "__main__":
    unittest.main()
