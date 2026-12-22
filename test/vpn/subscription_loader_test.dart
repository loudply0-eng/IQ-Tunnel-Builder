import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/vpn/subscription_loader.dart';

void main() {
  test('only standalone HTTPS URLs are fetched as subscriptions', () {
    expect(SubscriptionLoader.isSubscriptionUrl('https://example.com/sub?token=test'), isTrue);
    expect(SubscriptionLoader.isSubscriptionUrl('http://example.com/sub'), isFalse);
    expect(SubscriptionLoader.isSubscriptionUrl('https://user:pass@example.com/sub'), isFalse);
    expect(SubscriptionLoader.isSubscriptionUrl('https://example.com/sub\nvless://example.com'), isFalse);
    expect(SubscriptionLoader.isSubscriptionUrl('vless://example.com'), isFalse);
  });
  test('direct share links pass through without networking', () async {
    expect(await const SubscriptionLoader().resolve('vless://example.com'),
        'vless://example.com');
  });
}
