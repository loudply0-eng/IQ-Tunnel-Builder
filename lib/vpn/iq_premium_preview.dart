import 'package:flutter/material.dart';

/// Offline preview of a future IQ Tunnel paid service.
/// No inventory, ownership verification, pricing, payment or live provisioning.
class IqPremiumPreview extends StatelessWidget {
  const IqPremiumPreview({super.key});

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('IQ Premium', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                const Text('السيرفرات المدفوعة الخاصة بـ IQ Tunnel'),
                const Text('غير مفعّل حالياً'),
                const Text(
                  'خدمة مستقبلية للسيرفرات المملوكة لنا أو المتعاقد عليها؛ '
                  'لا توجد خطط متاحة للشراء الآن.',
                ),
                const SizedBox(height: 8),
                const FilledButton(
                  onPressed: null,
                  child: Text('الاشتراك غير متاح'),
                ),
              ],
            ),
          ),
        ),
      );
}
