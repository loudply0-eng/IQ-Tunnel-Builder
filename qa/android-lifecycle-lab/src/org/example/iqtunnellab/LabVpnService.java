package org.example.iqtunnellab;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.content.Intent;
import android.net.VpnService;
import android.os.ParcelFileDescriptor;
import java.util.concurrent.CountDownLatch;

public final class LabVpnService extends VpnService {
    static final String STOP = "org.example.iqtunnellab.STOP";
    static final CountDownLatch opened = new CountDownLatch(1);
    static final CountDownLatch closed = new CountDownLatch(1);
    static volatile boolean established;
    private ParcelFileDescriptor descriptor;
    @Override public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent != null && STOP.equals(intent.getAction())) {
            closeFixture();
            stopSelf();
            return START_NOT_STICKY;
        }
        NotificationManager manager = getSystemService(NotificationManager.class);
        manager.createNotificationChannel(new NotificationChannel("lab", "Synthetic lifecycle",
                NotificationManager.IMPORTANCE_LOW));
        startForeground(1, new Notification.Builder(this, "lab")
                .setContentTitle("Synthetic lifecycle only")
                .setSmallIcon(android.R.drawable.ic_dialog_info).build());
        try {
            // No routes, DNS, sockets, gateway or traffic handling.
            descriptor = new Builder().setSession("Synthetic no-route fixture")
                    .addAddress("192.0.2.1", 32).establish();
            established = descriptor != null;
        } catch (RuntimeException error) { established = false; }
        finally { opened.countDown(); }
        return START_NOT_STICKY;
    }
    @Override public void onRevoke() { closeFixture(); stopSelf(); }
    private void closeFixture() {
        try {
            if (descriptor != null) descriptor.close();
        } catch (java.io.IOException ignored) {}
        finally {
            descriptor = null;
            established = false;
            closed.countDown();
        }
        stopForeground(true);
    }
    @Override public void onDestroy() { closeFixture(); super.onDestroy(); }
}