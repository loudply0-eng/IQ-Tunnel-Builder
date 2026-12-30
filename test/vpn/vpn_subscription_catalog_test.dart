import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/vpn/vpn_subscription_catalog.dart';

VpnSubscriptionSource source(
  String url, {
  VpnSubscriptionProvider provider = VpnSubscriptionProvider.custom,
  bool enabled = true,
}) =>
    VpnSubscriptionSource(
      provider: provider,
      displayName: 'Fictional source',
      subscriptionUrl: Uri.parse(url),
      enabled: enabled,
    );

void main() {
  test('no default sources or bundled endpoints', () {
    expect(VpnSubscriptionCatalog([]).enabledDistinctEntries, isEmpty);
  });
  test('provider labels are separate and local', () {
    expect(VpnSubscriptionProvider.values.map((v) => v.name),
        ['v2shizzi', 'voltx', 'custom']);
  });
  test('only enabled HTTPS metadata without embedded credentials', () {
    final entries = [
      source('https://fictional.invalid/catalog'),
      source('http://fictional.invalid/catalog'),
      source('https://user@fictional.invalid/catalog'),
      source('https://fictional.invalid/catalog#fragment'),
      source('https://fictional.invalid:0/catalog'),
      source('https://fictional.invalid:65536/catalog'),
      source('https://fictional.invalid/disabled', enabled: false),
    ];
    expect(VpnSubscriptionCatalog(entries).enabledDistinctEntries,
        [entries.first]);
  });
  test('duplicate metadata retains different provider labels', () {
    final first = source('https://fictional.invalid/a',
        provider: VpnSubscriptionProvider.v2shizzi);
    final second = source('https://fictional.invalid/a',
        provider: VpnSubscriptionProvider.voltx);
    final duplicate = source('https://fictional.invalid/a',
        provider: VpnSubscriptionProvider.v2shizzi);
    expect(VpnSubscriptionCatalog([first, duplicate, second])
        .enabledDistinctEntries, [first, second]);
  });
  test('catalog is immutable and does not retain mutable input list', () {
    final items = [source('https://fictional.invalid/catalog')];
    final catalog = VpnSubscriptionCatalog(items);
    items.clear();
    expect(catalog.sources, hasLength(1));
    expect(() => catalog.sources.clear(), throwsUnsupportedError);
    expect(() => catalog.enabledDistinctEntries.clear(), throwsUnsupportedError);
  });
}
