import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

class OwnedVpnProbeContract(unittest.TestCase):
    def test_only_current_owned_vpn_network_can_supply_success(self):
        service = (ROOT / "packages/iqtunnel_xray/android/src/main/kotlin/com/iqtunnel/xray/IqTunnelVpnService.kt").read_text()
        probe = service.split("private fun probeOwnedVpn(", 1)[1].split("private fun failStart(", 1)[0]
        self.assertIn("NetworkCapabilities.TRANSPORT_VPN", probe)
        self.assertIn("capabilities.ownerUid == android.os.Process.myUid()", probe)
        self.assertIn("cm.activeNetwork != network", probe)
        self.assertIn("probeGeneration.get() != expected.generation", probe)
        self.assertIn("network.openConnection(", probe)
        self.assertIn("Proxy.NO_PROXY", probe)
        self.assertEqual(probe.count(".openConnection("), 1)
        self.assertNotIn("protect(", probe)
        self.assertIn("code == 204", probe)
        self.assertNotIn("HttpClient", (ROOT / "lib/vpn/libxray_vpn_engine.dart").read_text())

if __name__ == "__main__":
    unittest.main()
