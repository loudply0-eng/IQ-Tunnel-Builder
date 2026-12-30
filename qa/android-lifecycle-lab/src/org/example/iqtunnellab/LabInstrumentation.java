package org.example.iqtunnellab;

import android.app.Activity;
import android.app.Instrumentation;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.os.Bundle;
import android.view.accessibility.AccessibilityNodeInfo;
import java.util.List;
import java.util.concurrent.TimeUnit;

public final class LabInstrumentation extends Instrumentation {
    @Override public void onCreate(Bundle arguments) {
        super.onCreate(arguments);
        start();
    }
    private static void require(boolean value, String message) {
        if (!value) throw new AssertionError(message);
    }
    private void approveOnlyFixtureConsent() throws Exception {
        long deadline = android.os.SystemClock.elapsedRealtime() + 20000;
        while (LabActivity.consent.getCount() != 0 &&
                android.os.SystemClock.elapsedRealtime() < deadline) {
            AccessibilityNodeInfo root = getUiAutomation().getRootInActiveWindow();
            if (root != null) {
                try {
                    if ("com.android.vpndialogs".contentEquals(root.getPackageName())) {
                        List<AccessibilityNodeInfo> buttons =
                                root.findAccessibilityNodeInfosByViewId("android:id/button1");
                        for (AccessibilityNodeInfo b : buttons) {
                            if (b.isVisibleToUser() && b.isEnabled() &&
                                    "OK".contentEquals(b.getText())) {
                                require(b.performAction(AccessibilityNodeInfo.ACTION_CLICK),
                                        "Synthetic consent click failed");
                                break;
                            }
                        }
                    }
                } finally { root.recycle(); }
            }
            Thread.sleep(100);
        }
        require(LabActivity.consent.await(5, TimeUnit.SECONDS) && LabActivity.allowed,
                "No explicit fixture VPN consent received");
    }
    @Override public void onStart() {
        Bundle result = new Bundle();
        LabActivity activity = null;
        Context c = getTargetContext();
        Intent service = new Intent(c, LabVpnService.class);
        try {
            require(c.checkSelfPermission("android.permission.INTERNET")
                    == PackageManager.PERMISSION_DENIED, "Fixture must not have INTERNET permission");
            result.putString("no_network_permission", "PASS");
            Intent intent = new Intent(c, LabActivity.class)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            activity = (LabActivity) startActivitySync(intent);
            final LabActivity current = activity;
            runOnMainSync(current::requestConsent);
            approveOnlyFixtureConsent();
            result.putString("synthetic_android_consent", "PASS");
            c.startForegroundService(service);
            require(LabVpnService.opened.await(15, TimeUnit.SECONDS)
                    && LabVpnService.established, "No-route synthetic TUN establish failed");
            result.putString("no_route_tun_established", "PASS");
            c.startService(new Intent(c, LabVpnService.class).setAction(LabVpnService.STOP));
            require(LabVpnService.closed.await(15, TimeUnit.SECONDS)
                    && !LabVpnService.established, "Synthetic descriptor did not close");
            result.putString("synthetic_service_stop", "PASS");
            CallbackOwnershipFixture.run(result);
            result.putString("stream", "PASS: real Android no-network lifecycle and synthetic callback ownership; no VPN data path or HTTPS tested");
            finish(Activity.RESULT_OK, result);
        } catch (Throwable failure) {
            result.putString("stream", "FAIL: " + failure.getClass().getSimpleName()
                    + ": " + failure.getMessage());
            finish(Activity.RESULT_CANCELED, result);
        } finally {
            c.stopService(service);
            if (activity != null) {
                final LabActivity current = activity;
                runOnMainSync(current::finish);
            }
        }
    }
}
