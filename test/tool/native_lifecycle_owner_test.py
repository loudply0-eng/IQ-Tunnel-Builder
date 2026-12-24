from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
NATIVE = ROOT / "packages/iqtunnel_xray/android/src/main"
GATE = NATIVE / "java/com/iqtunnel/xray/NativeLifecycleGate.java"
SERVICE = NATIVE / "kotlin/com/iqtunnel/xray/IqTunnelVpnService.kt"

class NativeLifecycleContract(unittest.TestCase):
    def test_stale_service_cleanup_cannot_release_new_owner(self):
        fixture = ROOT / "test/tool/fixtures/NativeLifecycleGateProbe.java"
        with tempfile.TemporaryDirectory() as work:
            subprocess.run(["javac", "--release", "17", "-d", work, str(GATE), str(fixture)], check=True)
            result = subprocess.run(["java", "-cp", work, "com.iqtunnel.xray.NativeLifecycleGateProbe"], check=True, capture_output=True, text=True)
            self.assertIn("NATIVE_OWNER_STALE_DESTROY_PASS assertions=10000", result.stdout)

    def test_actual_service_guards_process_global_calls(self):
        source = SERVICE.read_text()
        self.assertIn("private val executor = nativeLifecycleExecutor", source)
        self.assertNotIn("executor.shutdown()", source)
        self.assertEqual(source.count("activeService = this"), 1)
        start = source.split("private fun startTunnel(", 1)[1].split("private fun stopTunnel(", 1)[0]
        self.assertLess(start.index("nativeLifecycleGate.claim(this, generation)"), start.index("builder.establish()"))
        self.assertLess(start.index("nativeLifecycleGate.claim(this, generation)"), start.index("LibXray.setTunFd"))
        cleanup = source.split("private fun stopTunnelInternal(): Boolean", 1)[1].split("private fun probeOwnedVpn", 1)[0]
        self.assertLess(cleanup.index("if (!nativeLifecycleGate.owns(lease)) return false"), cleanup.index("LibXray.resetTunFd()"))
        self.assertIn("nativeLifecycleGate.release(lease, stopped && cleaned)", cleanup)
        self.assertIn('state.optJSONObject("data")?.opt("running") == false', cleanup)
        self.assertIn("callback?.invoke(stopped)", source)

if __name__ == "__main__":
    unittest.main()
