package com.iqtunnel.xray.radio

import android.os.Build
import android.os.SystemClock
import android.telephony.CellInfo
import android.telephony.CellInfoLte
import android.telephony.CellInfoNr

/**
 * Converts an already-authorized platform snapshot. No permission prompts,
 * telephony requests, persistence, network calls, or modem operations.
 */
internal object RadioObservation {
    fun fromCells(cells: List<CellInfo>, elapsedMillis: Long = SystemClock.elapsedRealtime()): List<Map<String, Any?>> =
        cells.mapNotNull { cell ->
            val role = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                when (cell.cellConnectionStatus) {
                    CellInfo.CONNECTION_PRIMARY_SERVING -> "primary"
                    CellInfo.CONNECTION_SECONDARY_SERVING -> "secondary"
                    else -> if (cell.isRegistered) "registered" else null
                }
            } else if (cell.isRegistered) "registered" else null
            role ?: return@mapNotNull null
            val time = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                cell.timestampMillis
            } else {
                @Suppress("DEPRECATION")
                val nanos = cell.timeStamp
                if (nanos == Long.MAX_VALUE || nanos <= 0) -1 else nanos / 1_000_000
            }
            val age = if (time > 0 && time <= elapsedMillis) elapsedMillis - time else null

            if (cell is CellInfoLte) {
                val strength = cell.cellSignalStrength
                val bands = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R)
                    cell.cellIdentity.bands.toList() else emptyList()
                val reported = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                observation("LTE", role, bands, age,
                    if (reported) metric(strength.rsrp, -160..-30) else null,
                    if (reported) metric(strength.rsrq, -45..0) else null,
                    if (reported) metric(strength.rssnr, -30..60) else null)
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && cell is CellInfoNr) {
                val strength = cell.cellSignalStrength as? android.telephony.CellSignalStrengthNr
                val identity = cell.cellIdentity as? android.telephony.CellIdentityNr
                val bands = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R)
                    identity?.bands?.toList().orEmpty() else emptyList()
                observation("NR", role, bands, age,
                    metric(strength?.ssRsrp, -160..-30),
                    metric(strength?.ssRsrq, -45..0),
                    metric(strength?.ssSinr, -30..60))
            } else null
        }

    private fun metric(value: Int?, valid: IntRange): Int? =
        value?.takeIf { it != Int.MAX_VALUE && it in valid }

    private fun observation(
        rat: String, role: String, bands: List<Int>, age: Long?,
        rsrp: Int?, rsrq: Int?, sinr: Int?,
    ): Map<String, Any?> = mapOf(
        "rat" to rat, "role" to role, "ageMs" to age,
        "reportedBands" to bands.filter { it in 1..1024 }.distinct().sorted(),
        "rsrpDbm" to rsrp, "rsrqDb" to rsrq, "sinrDb" to sinr,
    )
}
