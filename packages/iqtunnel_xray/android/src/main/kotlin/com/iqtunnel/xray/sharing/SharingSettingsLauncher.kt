package com.iqtunnel.xray.sharing

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.provider.Settings

/** Opens a public settings screen only; never starts or changes tethering. */
internal object SharingSettingsLauncher {
    fun open(activity: Activity?): Boolean {
        if (activity == null || activity.isFinishing || activity.isDestroyed ||
            !activity.hasWindowFocus()) return false
        for (action in listOf(Settings.ACTION_WIRELESS_SETTINGS, Settings.ACTION_SETTINGS)) {
            try {
                activity.startActivity(Intent(action))
                return true
            } catch (_: ActivityNotFoundException) {
                continue
            } catch (_: SecurityException) {
                continue
            }
        }
        return false
    }
}
