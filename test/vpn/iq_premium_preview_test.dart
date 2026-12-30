import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/vpn/iq_premium_preview.dart';

void main() {
  testWidgets('premium service is clearly marked as unavailable', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: IqPremiumPreview())),
    );
    expect(find.text('IQ Premium'), findsOneWidget);
    expect(find.text('غير مفعّل حالياً'), findsOneWidget);
    expect(find.textContaining('لا توجد خطط متاحة للشراء الآن'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
    expect(find.byType(TextField), findsNothing);
  });
}
