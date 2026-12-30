#!/usr/bin/env python3
"""Install a conservative, read-only tunnel-sharing capability bridge."""
from pathlib import Path
import re

root = Path("android/app/src/main/kotlin")
files = list(root.rglob("MainActivity.kt"))
if len(files) != 1:
    raise SystemExit(f"Expected one generated MainActivity.kt, found {len(files)}")
p = files[0]
source = p.read_text()
if "iq_tunnel/tunnel_sharing" in source:
    raise SystemExit("Tunnel bridge already installed; refusing duplicate patch")
pattern = r"class MainActivity\s*:\s*FlutterActivity\(\)"
if len(re.findall(pattern, source)) != 1:
    raise SystemExit("Unexpected MainActivity scaffold; refusing unsafe overwrite")
source = source.replace("import io.flutter.embedding.android.FlutterActivity",
    """import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File""")
replacement = """class MainActivity: FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
            "iq_tunnel/tunnel_sharing").setMethodCallHandler { call, result ->
            if (call.method != "inspectCapabilities") {
                result.notImplemented()
            } else {
                // Presence is not authorization. Never run su or alter routes here.
                val rootBinaryPresent = listOf(
                    "/system/xbin/su", "/system/bin/su",
                    "/sbin/su", "/su/bin/su"
                ).any { File(it).exists() }
                val shizukuInstalled = try {
                    packageManager.getPackageInfo("moe.shizuku.privileged.api", 0)
                    true
                } catch (_: Exception) { false }
                result.success(mapOf(
                    "rootAvailable" to false,
                    "rootBinaryPresent" to rootBinaryPresent,
                    "shizukuInstalled" to shizukuInstalled,
                    "shizukuAuthorized" to false,
                    "forwardingAvailable" to false
                ))
            }
        }
    }
}"""
source = re.sub(pattern, lambda _: replacement, source)
p.write_text(source)
print(f"Installed read-only tunnel capability bridge in {p}")
