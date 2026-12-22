package com.iqtunnel.xray.radio

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.telephony.CellInfo
import android.telephony.TelephonyManager
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodChannel

/** UI-only one shot; all methods and callbacks run on the main thread. */
internal class RadioSnapshotRequest {
    private val handler = Handler(Looper.getMainLooper())
    private var permissionResult: MethodChannel.Result? = null
    private var pending: MethodChannel.Result? = null
    private var timeout: Runnable? = null
    private var lastRequestAt: Long? = null

    private fun payload(status: String) = mapOf("status" to status)
    private fun foreground(a: Activity?) =
        a != null && !a.isFinishing && !a.isDestroyed && a.hasWindowFocus()
    private fun precise(context: Context) = ContextCompat.checkSelfPermission(
        context, Manifest.permission.ACCESS_FINE_LOCATION,
    ) == PackageManager.PERMISSION_GRANTED

    fun start(activity: Activity?, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || activity == null ||
            !activity.packageManager.hasSystemFeature(PackageManager.FEATURE_TELEPHONY)) {
            result.success(payload("unsupported"))
            return
        }
        if (!foreground(activity)) {
            result.success(payload("notForeground"))
            return
        }
        if (permissionResult != null || pending != null) {
            result.success(payload("busy"))
            return
        }
        if (!precise(activity)) {
            permissionResult = result
            try {
                val permissions = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)
                } else arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
                activity.requestPermissions(permissions, REQUEST)
            } catch (_: RuntimeException) {
                permissionResult = null
                result.success(payload("unavailable"))
            }
            return
        }
        val now = SystemClock.elapsedRealtime()
        val previous = lastRequestAt
        if (previous != null && now - previous < 30_000L) {
            result.success(payload("cooldown"))
            return
        }
        val telephony = activity.getSystemService(TelephonyManager::class.java)
        if (telephony == null) {
            result.success(payload("unsupported"))
            return
        }
        lastRequestAt = now
        pending = result
        val limit = Runnable { complete(result, payload("timeout")) }
        timeout = limit
        handler.postDelayed(limit, 5_000L)
        try {
            telephony.requestCellInfoUpdate(activity.mainExecutor,
                object : TelephonyManager.CellInfoCallback() {
                    override fun onCellInfo(info: MutableList<CellInfo>) {
                        if (pending !== result) return
                        if (!foreground(activity) || !precise(activity)) {
                            complete(result, payload("unavailable"))
                            return
                        }
                        try {
                            val rows = RadioObservation.fromCells(info)
                            complete(result, mapOf("status" to "observed", "cells" to rows))
                        } catch (_: RuntimeException) {
                            complete(result, payload("unavailable"))
                        }
                    }
                    override fun onError(errorCode: Int, detail: Throwable?) {
                        complete(result, payload("unavailable"))
                    }
                })
        } catch (_: SecurityException) {
            complete(result, payload("permission"))
        } catch (_: RuntimeException) {
            complete(result, payload("unavailable"))
        }
    }

    private fun complete(result: MethodChannel.Result, value: Map<String, Any>) {
        if (pending !== result) return
        pending = null
        timeout?.let { handler.removeCallbacks(it) }
        timeout = null
        result.success(value)
    }

    fun onPermissionResult(requestCode: Int, activity: Activity?): Boolean {
        if (requestCode != REQUEST) return false
        val result = permissionResult
        permissionResult = null
        // Explicit second tap after the permission dialog; no sample on callback.
        result?.success(payload(if (activity != null && precise(activity)) "ready" else "permission"))
        return true
    }

    fun cancel() {
        permissionResult?.success(payload("notForeground"))
        permissionResult = null
        pending?.let { complete(it, payload("notForeground")) }
    }

    companion object { private const val REQUEST = 49177 }
}
