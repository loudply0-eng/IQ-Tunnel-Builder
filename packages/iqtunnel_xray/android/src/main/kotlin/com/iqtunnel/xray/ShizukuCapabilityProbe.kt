package com.iqtunnel.xray

import android.content.pm.PackageManager
import rikka.shizuku.Shizuku

/** Read-only Shizuku state; never requests permission or changes routes. */
internal object ShizukuCapabilityProbe {
    fun snapshot(): Map<String, Any?> {
        return try {
            if (!Shizuku.pingBinder()) return mapOf("status" to "not_running")
            if (Shizuku.isPreV11()) return mapOf("status" to "unsupported")
            if (Shizuku.checkSelfPermission() != PackageManager.PERMISSION_GRANTED) {
                return mapOf("status" to "permission_required")
            }
            val uid = Shizuku.getUid()
            mapOf(
                "status" to "granted",
                "uid" to uid,
                "identity" to when (uid) {
                    0 -> "root"
                    2000 -> "shell"
                    else -> "other"
                },
                "sharingVerified" to false,
            )
        } catch (_: Throwable) {
            mapOf("status" to "unavailable")
        }
    }
}
