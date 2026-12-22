import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/vpn/radio_observation_page.dart';

void main() {
  testWidgets('reads only after deliberate user action and requires a second tap after permission', (tester) async {
    const channel = MethodChannel('iq_tunnel/libxray');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'observeServingRadioOnce');
      calls++;
      if (calls == 1) return {'status': 'ready'};
      return {'status': 'observed', 'cells': [
        {'rat': 'LTE', 'role': 'primary', 'ageMs': 100, 'reportedBands': [3],
         'rsrpDbm': -101, 'rsrqDb': -13, 'sinrDb': 14},
      ]};
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(const MaterialApp(home: RadioObservationPage()));
    expect(calls, 0);
    await tester.tap(find.text('اقرأ الإشارة'));
    await tester.pumpAndSettle();
    expect(calls, 0);
    await tester.tap(find.text('متابعة'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.textContaining('اضغط قراءة الإشارة'), findsOneWidget);
    await tester.tap(find.text('اقرأ الإشارة'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.textContaining('B3'), findsOneWidget);
  });
}
