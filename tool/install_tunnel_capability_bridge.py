#!/usr/bin/env python3
"""Wire official Shizuku API to the generated Flutter Android activity.

No privileged commands, background ADB pairing or network rule mutations.
This proposal is intended to run from the project root after Flutter generation.
"""
from pathlib import Path
import re
import xml.etree.ElementTree as ET

root = Path("android/app/src/main")
activities = list((root / "kotlin").rglob("MainActivity.kt"))
if len(activities) != 1:
    raise SystemExit("Expected exactly one generated MainActivity.kt")
activity = activities[0]
s = activity.read_text()
if "iq_tunnel/tunnel_sharing" in s:
    raise SystemExit("Bridge already installed")
flutter_import = "import io.flutter.embedding.android.FlutterActivity"
package_match = re.match(r"package ([A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)*)\n\n", s)
if package_match is None:
    raise SystemExit("Unexpected FlutterActivity template")
expected_activity = (
    f"package {package_match.group(1)}\n\n"
    f"{flutter_import}\n\n"
    "class MainActivity : FlutterActivity()\n"
)
if s != expected_activity:
    raise SystemExit("Unexpected FlutterActivity template")
marker = r"class MainActivity : FlutterActivity\(\)"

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
activity_text = s.replace(flutter_import, """import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.content.pm.PackageManager
import android.os.Build
import rikka.shizuku.Shizuku
import java.io.File""", 1)
activity_text, replacements = re.subn(marker, lambda _: replacement, activity_text)
if replacements != 1:
    raise SystemExit("Could not safely update generated MainActivity.kt")

# root is android/app/src/main. The module Gradle file is android/app/build.gradle.kts;
# the Flutter settings and root Gradle files live under android/.
app_gradle = root.parent.parent / "build.gradle.kts"
android_root = root.parents[2]
settings = android_root / "settings.gradle.kts"
root_gradle = android_root / "build.gradle.kts"
manifest = root / "AndroidManifest.xml"
for path, description in (
    (app_gradle, "Android app build.gradle.kts"),
    (settings, "Android settings.gradle.kts"),
    (root_gradle, "Android root build.gradle.kts"),
    (manifest, "AndroidManifest.xml"),
):
    if not path.is_file():
        raise SystemExit(f"Generated {description} is missing: {path}")

g = app_gradle.read_text()
if "dev.rikka.shizuku:api:" in g or "dev.rikka.shizuku:provider:" in g:
    raise SystemExit("Shizuku dependencies already configured")

root_text = root_gradle.read_text()
# Fail closed unless this matches the simple allprojects.repositories shape in the
# pinned Flutter 3.50.0 root template and contains both expected repositories.
allprojects_openings = list(re.finditer(r"(?m)^allprojects[ \t]*\{[ \t]*$", root_text))
if len(allprojects_openings) != 1:
    raise SystemExit("Expected exactly one allprojects block in android/build.gradle.kts")
outer_close = re.search(r"(?m)^\}[ \t]*$", root_text[allprojects_openings[0].end():])
if outer_close is None:
    raise SystemExit("Unexpected allprojects block in android/build.gradle.kts")
outer_body = root_text[
    allprojects_openings[0].end():
    allprojects_openings[0].end() + outer_close.start()
]
repositories_openings = list(re.finditer(r"(?m)^    repositories[ \t]*\{[ \t]*$", outer_body))
if len(repositories_openings) != 1:
    raise SystemExit("Expected exactly one allprojects.repositories block in android/build.gradle.kts")
repositories_close = re.search(r"(?m)^    \}[ \t]*$", outer_body[repositories_openings[0].end():])
if repositories_close is None:
    raise SystemExit("Unexpected allprojects.repositories block in android/build.gradle.kts")
repositories_body = outer_body[
    repositories_openings[0].end():
    repositories_openings[0].end() + repositories_close.start()
]
if "{" in repositories_body or "}" in repositories_body:
    raise SystemExit("Unexpected nested block in allprojects.repositories")
repository_entries = [line.strip() for line in repositories_body.splitlines() if line.strip()]
if repository_entries != ["google()", "mavenCentral()"]:
    raise SystemExit(
        "Expected generated allprojects.repositories to contain google() and mavenCentral() in order"
    )

settings_text = settings.read_text()
if 'include(":app")' not in settings_text and "include(':app')" not in settings_text:
    raise SystemExit("Unexpected generated Android settings.gradle.kts")

m = manifest.read_text()
try:
    ET.fromstring(m)
except ET.ParseError as error:
    raise SystemExit(f"AndroidManifest.xml is not valid XML: {error}")
if m.count("<application") != 1:
    raise SystemExit("Expected exactly one <application> element in AndroidManifest.xml")

# Prepare and validate every replacement before the first filesystem write.
dependency_lines = '''\n    implementation("dev.rikka.shizuku:api:13.1.5")\n    implementation("dev.rikka.shizuku:provider:13.1.5")'''
dependency_blocks = list(re.finditer(r"(?m)^[ \t]*dependencies[ \t]*\{[ \t]*$", g))
if len(dependency_blocks) > 1:
    raise SystemExit("Unexpected multiple dependencies blocks in android/app/build.gradle.kts")
if dependency_blocks:
    insertion = dependency_blocks[0].end()
    g = g[:insertion] + dependency_lines + g[insertion:]
else:
    g += "\ndependencies {" + dependency_lines + "\n}\n"
manifest_text = m.replace(
    "<application",
    '''<uses-permission android:name="moe.shizuku.manager.permission.API_V23" />
    <queries><package android:name="moe.shizuku.privileged.api" /></queries>
    <application''',
    1,
)
try:
    ET.fromstring(manifest_text)
except ET.ParseError as error:
    raise SystemExit(f"Proposed AndroidManifest.xml is not valid XML: {error}")

# Maven Central is already in the verified Flutter 3.50.0 project repository block;
# no extra Maven endpoint or settings.gradle.kts edit is necessary.
activity.write_text(activity_text)
app_gradle.write_text(g)
manifest.write_text(manifest_text)
print("Installed official Shizuku binder and permission bridge (no privileged actions).")
