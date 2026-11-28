package com.iqtunnel.xray

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.util.Base64
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequest
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI
import java.net.URL
import java.nio.charset.StandardCharsets
import java.security.KeyFactory
import java.security.Signature
import java.security.spec.X509EncodedKeySpec
import java.util.Locale
import java.util.concurrent.TimeUnit
import javax.net.ssl.HttpsURLConnection

/**
 * Periodically checks the signed production manifest while IQ Tunnel is not open.
 *
 * Android WorkManager is intentionally used instead of exact alarms: update checks
 * are deferrable background work and do not need an exact wall-clock execution time.
 */
internal class UpdateAvailabilityWorker(
    appContext: Context,
    params: WorkerParameters,
) : Worker(appContext, params) {

    override fun doWork(): Result {
        // The Android platform Ed25519 provider is available from API 33.
        // Older devices retain the existing signed foreground update check.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return Result.success()

        return try {
            val update = fetchAndVerifyUpdate() ?: return Result.success()
            val installedBuild = installedBuildNumber()
            if (update.buildNumber <= installedBuild) return Result.success()

            if (postUpdateNotification(applicationContext, update)) {
                Result.success()
            } else {
                // Permission is not granted or notifications are disabled. Do not
                // mark this build as notified; a later run can notify after opt-in.
                Result.success()
            }
        } catch (_: IOException) {
            Result.retry()
        } catch (_: Exception) {
            // Invalid JSON, malformed fields, or a failed signature must never
            // create a notification. Retry is reserved for transport failures.
            Result.success()
        }
    }

    private fun fetchAndVerifyUpdate(): VerifiedUpdate? {
        var currentUrl = MANIFEST_URL
        for (redirect in 0..MAX_REDIRECTS) {
            val connection = (URL(currentUrl).openConnection() as? HttpsURLConnection)
                ?: throw IOException("The update manifest must use HTTPS.")
            connection.connectTimeout = CONNECT_TIMEOUT_MS
            connection.readTimeout = READ_TIMEOUT_MS
            connection.requestMethod = "GET"
            connection.instanceFollowRedirects = false
            connection.setRequestProperty("Accept", "application/json")
            connection.setRequestProperty("Cache-Control", "no-cache, no-store, max-age=0")
            connection.setRequestProperty("Pragma", "no-cache")
            connection.setRequestProperty("User-Agent", "IQ-Tunnel-Background-Updater")

            try {
                val code = connection.responseCode
                if (code in 300..399) {
                    val location = connection.getHeaderField("Location")
                    if (location.isNullOrBlank() || redirect == MAX_REDIRECTS) {
                        throw IOException("The update manifest redirect is invalid.")
                    }
                    val next = URI(currentUrl).resolve(location.trim())
                    if (!next.scheme.equals("https", ignoreCase = true) ||
                        next.host.isNullOrBlank() || next.userInfo != null
                    ) {
                        throw IOException("The update manifest redirected outside HTTPS.")
                    }
                    currentUrl = next.toString()
                    continue
                }

                if (code == HttpURLConnection.HTTP_NOT_FOUND ||
                    code == HttpURLConnection.HTTP_UNAVAILABLE
                ) {
                    return null
                }
                if (code >= 500) throw IOException("The update server returned HTTP $code.")
                if (code != HttpURLConnection.HTTP_OK) return null

                val declaredLength = connection.contentLengthLong
                if (declaredLength > MAX_MANIFEST_BYTES) return null
                val bytes = connection.inputStream.use { input ->
                    val output = ByteArrayOutputStream()
                    val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                    var total = 0
                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break
                        total += count
                        if (total > MAX_MANIFEST_BYTES) {
                            throw IOException("The update manifest exceeds its size limit.")
                        }
                        output.write(buffer, 0, count)
                    }
                    output.toByteArray()
                }
                return parseAndVerifyManifest(bytes)
            } finally {
                connection.disconnect()
            }
        }
        throw IOException("Too many redirects while checking for updates.")
    }

    private fun parseAndVerifyManifest(bytes: ByteArray): VerifiedUpdate? {
        val json = JSONObject(String(bytes, StandardCharsets.UTF_8))
        val version = json.opt("version") as? String ?: return null
        val rawBuild = json.opt("build_number")
        val buildNumber = when (rawBuild) {
            is Int -> rawBuild.toLong()
            is Long -> rawBuild
            else -> return null
        }
        val downloadUrl = json.opt("download_url") as? String ?: return null
        val sha256 = (json.opt("sha256") as? String)?.lowercase(Locale.US) ?: return null
        val notesValue = json.opt("notes")
        val notes = when {
            notesValue == null || notesValue === JSONObject.NULL -> ""
            notesValue is String -> notesValue
            else -> return null
        }
        val signature = json.opt("signature") as? String ?: return null
        val downloadUri = Uri.parse(downloadUrl)

        if (version.isBlank() || buildNumber <= 0L ||
            !downloadUri.scheme.equals("https", ignoreCase = true) ||
            downloadUri.host.isNullOrBlank() || downloadUri.userInfo != null ||
            !SHA256_PATTERN.matches(sha256) || signature.isBlank()
        ) {
            return null
        }

        val payload = buildString {
            append("{\"version\":")
            append(JSONObject.quote(version))
            append(",\"build_number\":")
            append(buildNumber)
            append(",\"download_url\":")
            append(JSONObject.quote(downloadUrl))
            append(",\"sha256\":")
            append(JSONObject.quote(sha256))
            append(",\"notes\":")
            append(JSONObject.quote(notes))
            append('}')
        }

        if (!verifyEd25519(payload, signature)) return null
        return VerifiedUpdate(version, buildNumber, notes)
    }

    private fun verifyEd25519(payload: String, encodedSignature: String): Boolean {
        val rawPublicKey = Base64.decode(PUBLIC_KEY_BASE64, Base64.DEFAULT)
        val signatureBytes = Base64.decode(encodedSignature, Base64.DEFAULT)
        if (rawPublicKey.size != 32 || signatureBytes.size != 64) return false

        // SubjectPublicKeyInfo header for the Ed25519 algorithm followed by
        // the pinned 32-byte raw public key used by the Dart updater.
        val x509Prefix = byteArrayOf(
            0x30, 0x2a, 0x30, 0x05, 0x06, 0x03,
            0x2b, 0x65, 0x70, 0x03, 0x21, 0x00,
        )
        val publicKey = KeyFactory.getInstance("Ed25519").generatePublic(
            X509EncodedKeySpec(x509Prefix + rawPublicKey),
        )
        val verifier = Signature.getInstance("Ed25519")
        verifier.initVerify(publicKey)
        verifier.update(payload.toByteArray(StandardCharsets.UTF_8))
        return verifier.verify(signatureBytes)
    }

    private fun installedBuildNumber(): Long {
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            applicationContext.packageManager.getPackageInfo(applicationContext.packageName, 0)
        } else {
            @Suppress("DEPRECATION")
            applicationContext.packageManager.getPackageInfo(applicationContext.packageName, 0)
        }
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            info.versionCode.toLong()
        }
    }

    internal data class VerifiedUpdate(
        val version: String,
        val buildNumber: Long,
        val notes: String,
    )

    companion object {
        private const val MANIFEST_URL =
            "https://mahmoudaljuorany.store/updates/iq-tunnel/manifest.json"
        private const val PUBLIC_KEY_BASE64 = "4eOsYpXniRBp1ZTJjq5c3HbDW8tCvWbv1fr5PLVl+sk="
        private const val WORK_NAME = "iq-tunnel-signed-update-check"
        private const val CHANNEL_ID = "iq_tunnel_updates"
        private const val NOTIFICATION_ID = 7412
        private const val PREFERENCES_NAME = "iq_tunnel_update_notifications"
        private const val KEY_LAST_NOTIFIED_BUILD = "last_notified_build"
        private const val MAX_MANIFEST_BYTES = 64 * 1024
        private const val MAX_REDIRECTS = 5
        private const val CONNECT_TIMEOUT_MS = 10_000
        private const val READ_TIMEOUT_MS = 15_000
        private val SHA256_PATTERN = Regex("^[a-f0-9]{64}$")

        fun schedule(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
            val constraints = Constraints.Builder()
                .setRequiredNetworkType(NetworkType.CONNECTED)
                .build()
            val request = PeriodicWorkRequest.Builder(
                UpdateAvailabilityWorker::class.java,
                6,
                TimeUnit.HOURS,
            )
                .setConstraints(constraints)
                .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.MINUTES)
                .build()
            WorkManager.getInstance(context).enqueueUniquePeriodicWork(
                WORK_NAME,
                ExistingPeriodicWorkPolicy.KEEP,
                request,
            )
        }

        fun notifyFromVerifiedAppCheck(
            context: Context,
            version: String,
            buildNumber: Long,
            notes: String,
        ): Boolean {
            return postUpdateNotification(
                context.applicationContext,
                VerifiedUpdate(version, buildNumber, notes),
            )
        }

        fun notificationsEnabled(context: Context): Boolean {
            return NotificationManagerCompat.from(context).areNotificationsEnabled()
        }

        private fun postUpdateNotification(
            context: Context,
            update: VerifiedUpdate,
        ): Boolean {
            if (Build.VERSION.SDK_INT >= 33 &&
                ContextCompat.checkSelfPermission(
                    context,
                    Manifest.permission.POST_NOTIFICATIONS,
                ) != PackageManager.PERMISSION_GRANTED
            ) {
                return false
            }
            if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) return false

            val preferences = context.getSharedPreferences(PREFERENCES_NAME, Context.MODE_PRIVATE)
            val lastNotifiedBuild = preferences.getLong(KEY_LAST_NOTIFIED_BUILD, 0L)
            if (update.buildNumber <= lastNotifiedBuild) return true

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val manager = context.getSystemService(NotificationManager::class.java)
                manager.createNotificationChannel(
                    NotificationChannel(
                        CHANNEL_ID,
                        "تحديثات IQ Tunnel",
                        NotificationManager.IMPORTANCE_DEFAULT,
                    ).apply {
                        description = "تنبيهات عند توفر إصدار جديد من IQ Tunnel"
                    },
                )
            }

            val launchIntent = context.packageManager.getLaunchIntentForPackage(context.packageName)
                ?.apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                }
            val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    PendingIntent.FLAG_IMMUTABLE
                } else {
                    0
                }
            val pendingIntent = launchIntent?.let {
                PendingIntent.getActivity(context, NOTIFICATION_ID, it, pendingFlags)
            }

            val language = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                .getString("flutter.app_language", "ar") ?: "ar"
            val isRtlLanguage = language == "ar" || language == "ku" || language == "fa"
            val title = if (isRtlLanguage) {
                "تحديث جديد متوفر في IQ Tunnel"
            } else {
                "New IQ Tunnel update available"
            }
            val message = if (isRtlLanguage) {
                "الإصدار ${update.version} متوفر الآن. افتح التطبيق للتنزيل والتثبيت."
            } else {
                "Version ${update.version} is available. Open the app to download and install it."
            }
            val body = if (update.notes.isBlank()) message else "$message\n${update.notes}"

            val builder = NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_iqtunnel_notification)
                .setContentTitle(title)
                .setContentText(message)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setPriority(NotificationCompat.PRIORITY_DEFAULT)
                .setCategory(NotificationCompat.CATEGORY_STATUS)
                .setAutoCancel(true)
                .setOnlyAlertOnce(true)
            if (pendingIntent != null) builder.setContentIntent(pendingIntent)

            return try {
                NotificationManagerCompat.from(context).notify(NOTIFICATION_ID, builder.build())
                preferences.edit().putLong(KEY_LAST_NOTIFIED_BUILD, update.buildNumber).apply()
                true
            } catch (_: SecurityException) {
                false
            }
        }
    }
}
