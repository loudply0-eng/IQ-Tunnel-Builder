/// Provider labels and subscription metadata for user-authorized VPN sources.
///
/// This module intentionally contains no server credentials or private keys.
/// A subscription URL must be configured by the operator at runtime.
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

  /// Do not accept insecure HTTP or embedded URL credentials.
  bool get isSafeToFetch =>
      subscriptionUrl.scheme == 'https' &&
      subscriptionUrl.host.isNotEmpty &&
      subscriptionUrl.userInfo.isEmpty;
}

class VpnSubscriptionCatalog {
  const VpnSubscriptionCatalog(this.sources);

  final List<VpnSubscriptionSource> sources;

  List<VpnSubscriptionSource> get fetchable => List.unmodifiable(
        sources.where((source) => source.enabled && source.isSafeToFetch),
      );

  /// De-duplicate endpoints without collapsing separate provider labels.
  List<VpnSubscriptionSource> get distinctFetchable {
    final seen = <String>{};
    return List.unmodifiable(fetchable.where((source) =>
        seen.add('${source.provider.name}|${source.subscriptionUrl}')));
  }
}
