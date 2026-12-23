package com.iqtunnel.xray

import android.os.Build
import java.util.concurrent.TimeUnit

/** Explicitly initiated, bounded, read-only capability probe. No route changes. */
internal object RootSharingProbe {
    // All commands are constant. No user-provided strings or network data enter the shell.
    private val probe = """
        printf 'IQT_UID=%s\n' "${'$'}(id -u 2>/dev/null)"
        if [ "${'$'}(id -u 2>/dev/null)" != 0 ]; then exit 1; fi
        if ip rule show >/dev/null 2>&1; then echo IQT_IP4_RULE=1; else echo IQT_IP4_RULE=0; fi
        if ip -6 rule show >/dev/null 2>&1; then echo IQT_IP6_RULE=1; else echo IQT_IP6_RULE=0; fi
        if iptables --version >/dev/null 2>&1; then echo IQT_IPTABLES=1; else echo IQT_IPTABLES=0; fi
        if ip6tables --version >/dev/null 2>&1; then echo IQT_IP6TABLES=1; else echo IQT_IP6TABLES=0; fi
        printf 'IQT_FORWARD4=%s\n' "${'$'}(cat /proc/sys/net/ipv4/ip_forward 2>/dev/null)"
        printf 'IQT_FORWARD6=%s\n' "${'$'}(cat /proc/sys/net/ipv6/conf/all/forwarding 2>/dev/null)"
        echo IQT_DONE=1
    """.trimIndent()

    fun run(): Map<String, Any?> {
        if (Build.VERSION.SDK_INT < 26) return mapOf("status" to "unsupported")
        val process = try {
            ProcessBuilder("su", "-c", probe).redirectErrorStream(true).start()
        } catch (_: Exception) {
            return mapOf("status" to "unavailable")
        }
        try {
            // Fixed commands return only a few short lines. Unanswered prompts
            // and unusual su implementations fail at the timeout.
            if (!process.waitFor(15, TimeUnit.SECONDS)) {
                return mapOf("status" to "timeout")
            }
            val buffer = ByteArray(4096)
            val stream = process.inputStream
            var count = 0
            while (count < buffer.size && stream.available() > 0) {
                val n = stream.read(buffer, count,
                    minOf(buffer.size - count, stream.available()))
                if (n <= 0) break
                count += n
            }
            val observations = String(buffer, 0, count, Charsets.UTF_8)
                .lineSequence()
                .map { it.trim() }
                .filter { it.matches(Regex("IQT_[A-Z0-9_]+=[01]")) }
                .groupBy({ it.substringBefore('=') }, { it.substringAfter('=') })
                .mapValues { (_, values) -> values.singleOrNull() }
            if (process.exitValue() != 0 || observations["IQT_UID"] != "0") {
                return mapOf("status" to "not_granted")
            }
            if (observations["IQT_DONE"] != "1") {
                return mapOf("status" to "unavailable")
            }
            fun flag(key: String): Boolean? = when (observations[key]) {
                "1" -> true
                "0" -> false
                else -> null
            }
            return mapOf(
                "status" to "granted",
                "ipv4PolicyReadable" to flag("IQT_IP4_RULE"),
                "ipv6PolicyReadable" to flag("IQT_IP6_RULE"),
                "iptablesExecutable" to flag("IQT_IPTABLES"),
                "ip6tablesExecutable" to flag("IQT_IP6TABLES"),
                "ipv4Forwarding" to flag("IQT_FORWARD4"),
                "ipv6Forwarding" to flag("IQT_FORWARD6"),
            )
        } catch (_: Exception) {
            return mapOf("status" to "unavailable")
        } finally {
            process.destroy()
            try { process.inputStream.close() } catch (_: Exception) {}
            try { process.outputStream.close() } catch (_: Exception) {}
            try { process.errorStream.close() } catch (_: Exception) {}
        }
    }
}
