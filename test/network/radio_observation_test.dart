import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/network/radio_observation.dart';

void main() {
 test('radio observations preserve ambiguous and missing values', () {
  const valid = {
    'rat': 'LTE', 'role': 'primary', 'ageMs': 100, 'reportedBands': [3, 3],
    'rsrpDbm': -101, 'rsrqDb': -13, 'sinrDb': 14,
  };
  RadioObservation observation(Map<String, Object?> v) =>
      RadioObservation.decode({...valid, ...v})!;
  void check(bool result) {
    if (!result) throw StateError('radio observation fixture failed');
  }

  final a = observation({});
  check(a.isFresh && a.exactReportedBand == 3 && a.rsrpDbm == -101);
  final b = observation({'reportedBands': [7, 0, 3, 7, -1, 2147483647]});
  check(b.bandConfidence == BandConfidence.ambiguous &&
      b.exactReportedBand == null && b.reportedBands.join(',') == '3,7');
  check(observation({'reportedBands': null}).bandConfidence == BandConfidence.unavailable);
  check(observation({'rsrqDb': 2147483647, 'sinrDb': -99}).rsrqDb == null);
  check(observation({'sinrDb': -99}).sinrDb == null);
  check(!observation({'ageMs': -1}).isFresh);
  check(!observation({'ageMs': 30001}).isFresh);
  check(observation({'ageMs': 30000}).isFresh);
  final cells = RadioObservation.decodeSnapshot([
    valid, {...valid, 'rat': 'NR', 'role': 'secondary', 'reportedBands': [78]},
    {...valid, 'role': 'neighbor'}, {...valid, 'rat': 'GERAN'}, 7,
  ]);
  check(cells.length == 2 && cells.last.rat == RadioRat.nr &&
      cells.every((cell) => !cell.isCarrierAggregationVerified));
  check(RadioObservation.decodeSnapshot(null).isEmpty);
 });
}
