#!/usr/bin/env python3
"""Wire official Shizuku API to the generated Flutter Android activity.

No privileged commands, background ADB pairing or network rule mutations.
"""
from pathlib import Path
import re

root = Path("android/app/src/main")
activities = list((root / "kotlin").rglob("MainActivity.kt"))
if len(activities) != 1:
    raise SystemExit("Expected exactly one generated MainActivity.kt")
activity = activities[0]
s = activity.read_text()
if "iq_tunnel/tunnel_sharing" in s:
    raise SystemExit("Bridge already installed")
marker = r"class MainActivity\s*:\s*FlutterActivity\(\)"
if len(re.findall(marker, s)) != 1:
    raise SystemExit("Unexpected FlutterActivity template")
s = s.replace("import io.flutter.embedding.android.FlutterActivity", """import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.content.pm.PackageManager
import android.os.Build
import rikka.shizuku.Shizuku
import java.io.File""")
replacement = """class MainActivity: FlutterActivity() {
    private val permissionRequestCode = 2019
    private var pendingPermissionResult: MethodChannel.Result? = null

    private val permissionListener = Shizuku.OnRequestPermissionResultListener { code, grantResult ->
        if (code == permissionRequestCode) {
            val pending = pendingPermissionResult
            pendingPermissionResult = null
            pending?.success(grantResult == PackageManager.PERMISSION_GRANTED)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        Shizuku.addRequestPermissionResultListener(permissionListener)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
            "iq_tunnel/tunnel_sharing").setMethodCallHandler { call, result ->
            when (call.method) {
                "inspectCapabilities" -> result.success(inspectCapabilities())
                "requestShizukuPermission" -> {
                    if (!Shizuku.pingBinder()) {
                        result.error("SERVICE_STOPPED", "Start Shizuku before requesting permission", null)
                    } else if (Shizuku.checkSelfPermission() == PackageManager.PERMISSION_GRANTED) {
                        result.success(true)
                    } else if (pendingPermissionResult != null) {
                        result.error("REQUEST_PENDING", "Permission request already in progress", null)
                    } else {
                        pendingPermissionResult = result
                        try {
                            Shizuku.requestPermission(permissionRequestCode)
                        } catch (error: Exception) {
                            pendingPermissionResult = null
                            result.error("PERMISSION_REQUEST_FAILED", error.javaClass.simpleName, null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun inspectCapabilities(): Map<String, Any> {
        val rootBinaryPresent = listOf(
            "/system/xbin/su", "/system/bin/su", "/sbin/su", "/su/bin/su"
        ).any { File(it).exists() }
        val shizukuInstalled = try {
            if (Build.VERSION.SDK_INT >= 33) {
                packageManager.getPackageInfo("moe.shizuku.privileged.api",
                    PackageManager.PackageInfoFlags.of(0))
            } else {
                @Suppress("DEPRECATION")
                packageManager.getPackageInfo("moe.shizuku.privileged.api", 0)
            }
            true
        } catch (_: PackageManager.NameNotFoundException) { false }
        val binderAlive = try { Shizuku.pingBinder() } catch (_: Exception) { false }
        val authorized = binderAlive && try {
            Shizuku.checkSelfPermission() == PackageManager.PERMISSION_GRANTED
        } catch (_: Exception) { false }
        return mapOf(
            "rootAvailable" to false,
            "rootBinaryPresent" to rootBinaryPresent,
            "shizukuInstalled" to shizukuInstalled,
            "shizukuServiceRunning" to binderAlive,
            "shizukuAuthorized" to authorized,
            "forwardingAvailable" to false
        )
    }

    override fun onDestroy() {
        Shizuku.removeRequestPermissionResultListener(permissionListener)
        pendingPermissionResult?.error("ACTIVITY_CLOSED", "Permission screen closed", null)
        pendingPermissionResult = null
        super.onDestroy()
    }
}"""
activity.write_text(re.sub(marker, lambda _: replacement, s))
gradle = root.parent.parent / "build.gradle.kts"
g = gradle.read_text()
if "dev.rikka.shizuku:api:" in g:
    raise SystemExit("Shizuku dependencies already configured")
g = g.replace("dependencies {", """dependencies {
    implementation("dev.rikka.shizuku:api:13.1.5")
    implementation("dev.rikka.shizuku:provider:13.1.5")""", 1)
if "dev.rikka.shizuku:api:" not in g:
    g += """
dependencies {
    implementation("dev.rikka.shizuku:api:13.1.5")
    implementation("dev.rikka.shizuku:provider:13.1.5")
}
"""
gradle.write_text(g)
settings = root.parent.parent.parent / "settings.gradle.kts"
if settings.exists():
    settings_text = settings.read_text()
    marker = "dependencyResolutionManagement {"
    if "repo.rikka.dev" not in settings_text:
        if marker in settings_text:
            management_index = settings_text.find(marker)
            repositories_index = settings_text.find("repositories {", management_index)
            if repositories_index >= 0:
                insert_at = repositories_index + len("repositories {")
                settings_text = (
                    settings_text[:insert_at]
                    + '\n        maven { url = uri("https://repo.rikka.dev") }'
                    + settings_text[insert_at:]
                )
            else:
                insert_at = management_index + len(marker)
                settings_text = (
                    settings_text[:insert_at]
                    + '\n    repositories { google(); mavenCentral(); maven { url = uri("https://repo.rikka.dev") } }'
                    + settings_text[insert_at:]
                )
        else:
            settings_text += """

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
        maven { url = uri("https://repo.rikka.dev") }
    }
}
"""
    settings.write_text(settings_text)
else:
    raise SystemExit("Generated Android settings.gradle.kts is missing")

manifest = root / "AndroidManifest.xml"
m = manifest.read_text()
m = m.replace("<application", """<uses-permission android:name="moe.shizuku.manager.permission.API_V23" />
    <queries><package android:name="moe.shizuku.privileged.api" /></queries>
    <application""", 1)
manifest.write_text(m)
print("Installed official Shizuku binder and permission bridge (no privileged actions).")
