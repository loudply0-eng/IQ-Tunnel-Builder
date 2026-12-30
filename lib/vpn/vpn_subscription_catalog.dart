/// Local labels for user-authorized VPN subscriptions.
/// No built-in endpoints, credentials, network requests or connection changes.
enum VpnSubscriptionProvider { v2shizzi, voltx, custom }

class VpnSubscriptionSource {
  const VpnSubscriptionSource({
    required this.provider,
    required this.displayName,
    required this.subscriptionUrl,
    this.enabled = true,
  });

  final VpnSubscriptionProvider provider;
  final String displayName;
  final Uri subscriptionUrl;
  final bool enabled;

  /// Structural metadata validation only; not authorization or network safety.
  bool get hasValidHttpsMetadata =>
      subscriptionUrl.scheme == 'https' &&
      subscriptionUrl.host.isNotEmpty &&
      subscriptionUrl.userInfo.isEmpty &&
      !subscriptionUrl.hasFragment &&
      (!subscriptionUrl.hasPort ||
          (subscriptionUrl.port > 0 && subscriptionUrl.port <= 65535));
}

class VpnSubscriptionCatalog {
  VpnSubscriptionCatalog(Iterable<VpnSubscriptionSource> sources)
      : sources = List.unmodifiable(sources);

  final List<VpnSubscriptionSource> sources;

  /// Returns local entries only; never fetches, resolves or follows URLs.
  List<VpnSubscriptionSource> get enabledDistinctEntries {
    final seen = <(VpnSubscriptionProvider, Uri)>{};
    return List.unmodifiable(sources.where((source) =>
        source.enabled &&
        source.hasValidHttpsMetadata &&
        seen.add((source.provider, source.subscriptionUrl))));
  }
}
