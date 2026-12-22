import 'package:flutter_test/flutter_test.dart';

import 'manual_band_comparison_smoke.dart' as smoke;

void main() {
  test(
    'manual comparison rejects incomplete evidence and ranks measured rounds',
    smoke.main,
  );
}
