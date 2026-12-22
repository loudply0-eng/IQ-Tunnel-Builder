import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/network/radio_observation.dart';
import '../../lib/vpn/manual_band_comparison_page.dart';

void main() {
  testWidgets('capture is tap-only; entered values do not invoke it again', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime.utc(2026, 12, 22, 16);
    var calls = 0;
    final radio = RadioObservation.decode({
      'rat': 'LTE',
      'role': 'primary',
      'ageMs': 100,
      'reportedBands': [3],
      'rsrpDbm': -96,
      'rsrqDb': -10,
      'sinrDb': 14,
    })!;
    await tester.pumpWidget(
      MaterialApp(
        home: ManualBandComparisonPage(
          now: () => now,
          capture: (_) async {
            calls++;
            return CapturedPrimary(radio, now);
          },
        ),
      ),
    );
    expect(calls, 0);
    expect(find.text('الجولة 1 من 3 • الأساس'), findsOneWidget);
    await tester.tap(find.text('التقط إشارة بعد الاختبار'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    for (final (index, value) in ['40', '27', '0', '1'].indexed) {
      final field = find.byType(TextField).at(index);
      await tester.ensureVisible(field);
      await tester.enterText(field, value);
    }
    final same = find.byType(CheckboxListTile);
    await tester.ensureVisible(same);
    await tester.tap(same);
    await tester.pumpAndSettle();
    final save = find.text('سجّل القياس');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('الجولة 1 من 3 • المقارنة'), findsOneWidget);
    expect(calls, 1);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('cancelled read leaves no metrics or automatic retry', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ManualBandComparisonPage(
          capture: (_) async {
            calls++;
            return null;
          },
        ),
      ),
    );
    expect(calls, 0);
    await tester.tap(find.text('التقط إشارة بعد الاختبار'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('ما حفظنا قراءة رئيسية واضحة وحديثة.'), findsOneWidget);
  });
}
