import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/vpn/provider_catalog_summary.dart';
import 'package:iq_tunnel/vpn/vpn_subscription_catalog.dart';

void main() {
  Widget page(VpnSubscriptionCatalog catalog) => MaterialApp(
        home: Scaffold(body: ProviderCatalogSummary(catalog: catalog)),
      );

  testWidgets('empty preview honestly labels sources as local only',
      (tester) async {
    await tester.pumpWidget(page(VpnSubscriptionCatalog([])));
    expect(find.text('مجموعة السيرفرات الأولى'), findsOneWidget);
    expect(find.text('مجموعة السيرفرات الثانية'), findsOneWidget);
    expect(find.text('ملفاتي الخاصة'), findsOneWidget);
    expect(find.text('لا توجد مصادر محلية صالحة'), findsNWidgets(3));
    expect(find.text('هذه معلومات محلية فقط؛ لم يتم اختبار الاتصال.'),
        findsOneWidget);
  });

  testWidgets('counts valid unique enabled entries without showing URLs',
      (tester) async {
    final entry = VpnSubscriptionSource(
      provider: VpnSubscriptionProvider.v2shizzi,
      displayName: 'Fixture only',
      subscriptionUrl: Uri.parse('https://fictional.invalid/source'),
    );
    final disabled = VpnSubscriptionSource(
      provider: VpnSubscriptionProvider.voltx,
      displayName: 'Disabled fixture',
      subscriptionUrl: Uri.parse('https://fictional.invalid/other'),
      enabled: false,
    );
    await tester.pumpWidget(page(VpnSubscriptionCatalog([entry, entry, disabled])));
    expect(find.text('مصادر محلية مفعّلة: 1'), findsOneWidget);
    expect(find.text('لا توجد مصادر محلية صالحة'), findsNWidgets(2));
    expect(find.textContaining('fictional.invalid'), findsNothing);
    expect(find.text('Fixture only'), findsNothing);
  });
}
