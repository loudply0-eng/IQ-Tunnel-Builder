package org.example.iqtunnellab;

import android.app.Activity;
import android.content.Intent;
import android.net.VpnService;
import java.util.concurrent.CountDownLatch;

public final class LabActivity extends Activity {
    static final CountDownLatch consent = new CountDownLatch(1);
    static volatile boolean allowed;
    void requestConsent() {
        Intent request = VpnService.prepare(this);
        if (request == null) { allowed = true; consent.countDown(); }
        else startActivityForResult(request, 42);
    }
    @Override protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode == 42) {
            allowed = resultCode == RESULT_OK;
            consent.countDown();
        }
    }
}