import 'package:flutter/material.dart';

import 'vpn_subscription_catalog.dart';

/// Read-only local metadata preview, not connected to application services.
/// It deliberately displays no source URL, name, credential or online status.
class ProviderCatalogSummary extends StatelessWidget {
  const ProviderCatalogSummary({super.key, required this.catalog});

  final VpnSubscriptionCatalog catalog;

  static const _labels = {
    VpnSubscriptionProvider.v2shizzi: 'مجموعة السيرفرات الأولى',
    VpnSubscriptionProvider.voltx: 'مجموعة السيرفرات الثانية',
    VpnSubscriptionProvider.custom: 'ملفاتي الخاصة',
  };

  @override
  Widget build(BuildContext context) {
    final entries = catalog.enabledDistinctEntries;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('مصادر الاشتراك المحلية'),
          const Text('هذه معلومات محلية فقط؛ لم يتم اختبار الاتصال.'),
          for (final provider in VpnSubscriptionProvider.values)
            _ProviderRow(
              label: _labels[provider]!,
              count: entries.where((entry) => entry.provider == provider).length,
            ),
        ],
      ),
    );
  }
}

class _ProviderRow extends StatelessWidget {
  const _ProviderRow({required this.label, required this.count});
  final String label;
  final int count;

  @override
  Widget build(BuildContext context) => ListTile(
        title: Text(label),
        subtitle: Text(count == 0
            ? 'لا توجد مصادر محلية صالحة'
            : 'مصادر محلية مفعّلة: $count'),
        leading: const Icon(Icons.list_alt_outlined),
      );
}
