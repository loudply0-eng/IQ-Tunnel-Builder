package com.iqtunnel.xray

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import java.net.Inet4Address
import java.net.Inet6Address
import java.net.NetworkInterface

/** Local, read-only snapshot. No addresses, credentials or profile data are returned. */
internal object NetworkDiagnostics {
    fun snapshot(context: Context): Map<String, Any?> {
        val manager = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val active = if (Build.VERSION.SDK_INT >= 23) manager.activeNetwork else null
        val networks = manager.allNetworks.mapNotNull { network ->
            val caps = manager.getNetworkCapabilities(network) ?: return@mapNotNull null
            val links = manager.getLinkProperties(network)
            val transports = listOf(
                NetworkCapabilities.TRANSPORT_VPN to "VPN",
                NetworkCapabilities.TRANSPORT_WIFI to "Wi-Fi",
                NetworkCapabilities.TRANSPORT_CELLULAR to "Cellular",
                NetworkCapabilities.TRANSPORT_BLUETOOTH to "Bluetooth",
                NetworkCapabilities.TRANSPORT_ETHERNET to "Ethernet",
            ).filter { caps.hasTransport(it.first) }.map { it.second }
            val routes = links?.routes.orEmpty()
            val dns = links?.dnsServers.orEmpty()
            mapOf(
                "transports" to transports,
                "active" to (if (Build.VERSION.SDK_INT >= 23) network == active else null),
                "internetCapability" to caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET),
                "validated" to (if (Build.VERSION.SDK_INT >= 23)
                    caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) else null),
                "interface" to links?.interfaceName,
                "mtu" to (if (Build.VERSION.SDK_INT >= 29) links?.mtu?.takeIf { it > 0 } else null),
                "ipv4Default" to routes.any { it.isDefaultRoute && it.destination.address is Inet4Address },
                "ipv6Default" to routes.any { it.isDefaultRoute && it.destination.address is Inet6Address },
                "ipv4DnsCount" to dns.count { it is Inet4Address },
                "ipv6DnsCount" to dns.count { it is Inet6Address },
                "linkPropertiesAvailable" to (links != null),
            )
        }
        val interfaces = try {
            NetworkInterface.getNetworkInterfaces()?.toList()?.mapNotNull { iface ->
                try {
                    mapOf("name" to iface.name, "up" to iface.isUp, "loopback" to iface.isLoopback)
                } catch (_: Exception) { null }
            }.orEmpty()
        } catch (_: Exception) { null }
        return mapOf(
            "androidSdk" to Build.VERSION.SDK_INT,
            "networks" to networks,
            "interfaces" to interfaces,
            "vpnObserved" to networks.any { (it["transports"] as? List<*>)?.contains("VPN") == true },
            "socketProtection" to IqTunnelVpnService.socketProtectionDiagnostics(),
            // VPN presence, OS validation and interface names never prove tethered traffic uses it.
            "sharingVerified" to false,
        )
    }
}
