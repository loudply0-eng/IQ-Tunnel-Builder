"""Regression gates for the app-wide Android cleartext exception.

Android's manifest flag is app-wide. OpenWrt needs HTTP for arbitrary private
LAN IPs, so a hostname-based Network Security Config cannot safely scope that
exception to every possible router address. Keep app-owned HTTP clients
enumerated and require the updater to remain HTTPS-only.
"""
from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[2]
SOURCE_ROOTS = (ROOT / "lib", ROOT / "packages")
EXPECTED_HTTP_IMPORTS = {
    "lib/main.dart",  # updater; its transport is HTTPS-only
    "lib/openwrt/openwrt_client.dart",  # explicit private-host + one-shot opt-in
}
REVIEWED_DIRECT_TRANSPORTS = {
    "lib/vpn/subscription_loader.dart",  # user-supplied HTTPS subscription only
}


class CleartextPolicyTests(unittest.TestCase):
    def test_app_owned_http_transports_are_explicitly_allowlisted(self):
        dart_files = [
            path
            for source_root in SOURCE_ROOTS
            if source_root.exists()
            for path in source_root.rglob("*.dart")
        ]
        imports = set()
        for path in dart_files:
            source = path.read_text(encoding="utf-8")
            if "package:http/http.dart" in source:
                imports.add(path.relative_to(ROOT).as_posix())

            # New direct transports need an explicit security review rather
            # than silently inheriting usesCleartextTraffic=true.
            forbidden_new_transports = (
                r"\bHttpClient\s*\(",
                r"\bDio\s*\(",
                r"\bWebView(?:Widget|Controller)?\s*\(",
                r"\b(?:RawSocket|Socket|WebSocket)\.connect\s*\(",
            )
            relative = path.relative_to(ROOT).as_posix()
            for pattern in forbidden_new_transports:
                match = re.search(pattern, source)
                if match is not None:
                    self.assertIn(
                        relative,
                        REVIEWED_DIRECT_TRANSPORTS,
                        msg=f"Unreviewed network transport in {path.relative_to(ROOT)}: {pattern}",
                    )

        self.assertEqual(imports, EXPECTED_HTTP_IMPORTS)
        direct_transports = {
            path.relative_to(ROOT).as_posix()
            for path in dart_files
            if re.search(r"\bHttpClient\s*\(", path.read_text(encoding="utf-8"))
        }
        self.assertEqual(direct_transports, REVIEWED_DIRECT_TRANSPORTS)

    def test_probe_is_only_available_through_the_owned_vpn_network(self):
        kotlin = ROOT / "packages" / "iqtunnel_xray" / "android" / "src" / "main" / "kotlin" / "com" / "iqtunnel" / "xray"
        service = (kotlin / "IqTunnelVpnService.kt").read_text(encoding="utf-8")
        probe = service.split("private fun probeOwnedVpn(", 1)[1].split(
            "private fun failStart(", 1
        )[0]
        self.assertIn("Build.VERSION_CODES.R", probe)
        self.assertIn("activeService !== this || probeSession !== expected", probe)
        self.assertIn("cm.activeNetwork != network", probe)
        self.assertIn("NetworkCapabilities.TRANSPORT_VPN", probe)
        self.assertIn("capabilities.ownerUid == android.os.Process.myUid()", probe)
        self.assertIn("network.openConnection(", probe)
        self.assertIn("https://connectivitycheck.gstatic.com/generate_204", probe)
        self.assertIn("Proxy.NO_PROXY", probe)
        self.assertIn("bound.instanceFollowRedirects = false", probe)
        self.assertIn("bound.connectTimeout = 5000", probe)
        self.assertIn("bound.readTimeout = 5000", probe)
        self.assertEqual(probe.count(".openConnection("), 1)
        self.assertNotIn("protect(", probe)
        self.assertGreaterEqual(probe.count("isCurrent()"), 4)
        self.assertIn("probeSession = null", service)
        self.assertIn("probeGeneration.get() != expected.generation", probe)
        self.assertIn("probeGeneration.get() == generation", service)
        self.assertIn("probeGeneration.incrementAndGet()", service)
        self.assertIn("mainHandler.postDelayed(timeout, 12000)", service)

    def test_reviewed_subscription_transport_is_https_only_and_bounded(self):
        subscription = (
            ROOT / "lib" / "vpn" / "subscription_loader.dart"
        ).read_text(encoding="utf-8")
        self.assertIn("uri.scheme.toLowerCase() == 'https'", subscription)
        self.assertIn("uri.userInfo.isEmpty", subscription)
        self.assertIn("static const maxBytes = 2 * 1024 * 1024", subscription)
        self.assertIn("redirects <= 3", subscription)
        self.assertIn("Duration(seconds: 25)", subscription)

    def test_update_client_rejects_http_and_downgrade_redirects(self):
        source = (ROOT / "lib" / "main.dart").read_text(encoding="utf-8")
        self.assertIn("Future<_UpdateHttpResponse> _sendHttpsGet(", source)
        self.assertIn("http.AbortableRequest(", source)
        self.assertIn("abortTrigger: abortTrigger.future", source)
        self.assertIn("abortTrigger.complete()", source)
        self.assertIn("response.stream.timeout(", source)
        self.assertRegex(
            source,
            r"if\s*\(uri\.scheme\s*!=\s*'https'",
        )
        self.assertRegex(
            source,
            r"if\s*\(nextUri\.scheme\s*!=\s*'https'",
        )
        self.assertIn("_sendHttpsGet(", source)

    def test_openwrt_is_the_only_http_client_and_requires_local_opt_in(self):
        source = (
            ROOT / "lib" / "openwrt" / "openwrt_client.dart"
        ).read_text(encoding="utf-8")
        self.assertIn("if (!_isPrivateOrLocalHost(parsed.host))", source)
        self.assertIn("if (!allowInsecureHttp)", source)
        self.assertIn("allowInsecureHttp = false", source)

    def test_release_workflow_documents_the_app_wide_cleartext_exception(self):
        workflow = (
            ROOT / ".github" / "workflows" / "android-release.yml"
        ).read_text(encoding="utf-8")
        start = workflow.index(
            "- name: Add APK installer handoff permission"
        )
        end = workflow.index(
            "- name: Configure permanent Android signing", start
        )
        manifest_step = workflow[start:end]
        self.assertIn('android:usesCleartextTraffic="true"', manifest_step)
        self.assertIn("Local OpenWrt LuCI commonly uses HTTP", manifest_step)
        self.assertIn(
            "rejects clear-text URLs outside private/local host ranges",
            manifest_step,
        )


if __name__ == "__main__":
    unittest.main()
