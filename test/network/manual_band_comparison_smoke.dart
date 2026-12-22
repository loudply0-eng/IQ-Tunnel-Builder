import '../../lib/network/manual_band_comparison.dart';
import '../../lib/network/radio_observation.dart';

void main() {
  final now = DateTime.utc(2026, 12, 22, 16);
  ManualComparisonReading reading(
    int mins, {
    bool baseline = false,
    String rat = 'LTE',
    String role = 'primary',
    List<int>? bands,
    int age = 2000,
    int lag = 3,
    double? loss,
    double? mbps,
    int? sinr = 14,
  }) {
    final measured = now.subtract(Duration(minutes: mins));
    final radio = RadioObservation.decode({
      'rat': rat,
      'role': role,
      'reportedBands': bands ?? [baseline ? 3 : 7],
      'ageMs': age,
      'rsrpDbm': -96,
      'rsrqDb': -10,
      'sinrDb': sinr,
    })!;
    return ManualComparisonReading(
      radio,
      snapshotAt: measured.add(Duration(seconds: lag)),
      measuredAt: measured,
      mbps: mbps ?? (baseline ? 7 : 90),
      latencyMs: baseline ? 120 : 35,
      lossPercent: loss ?? (baseline ? 3 : 0),
    );
  }

  final rounds = [
    for (final min in [18, 12, 6])
      ManualComparisonRound(reading(min, baseline: true), reading(min - 1)),
  ];
  void check(bool value, String label) {
    if (!value) throw StateError(label);
  }

  bool rejected(ManualComparisonReading sample) => compareObservedPrimaryBands(
    [...rounds.take(2), ManualComparisonRound(rounds.last.baseline, sample)],
    now: now,
    contextConfirmed: true,
  ).isEmpty;
  final good = compareObservedPrimaryBands(
    rounds,
    now: now,
    contextConfirmed: true,
  );
  check(
    good.single.recommended && good.single.pairedRounds == 3,
    'three independent wins',
  );
  check(
    compareObservedPrimaryBands(
      rounds,
      now: now,
      contextConfirmed: false,
    ).isEmpty,
    'context',
  );
  check(
    compareObservedPrimaryBands(
      rounds.take(2).toList(),
      now: now,
      contextConfirmed: true,
    ).isEmpty,
    'pair count',
  );
  check(rejected(reading(5, bands: [3])), 'same primary');
  check(rejected(reading(5, rat: 'NR')), 'cross RAT');
  check(rejected(reading(5, role: 'secondary')), 'secondary');
  check(rejected(reading(5, bands: [7, 8])), 'ambiguous band');
  check(rejected(reading(5, sinr: null)), 'missing radio quality');
  check(rejected(reading(5, mbps: double.nan)), 'invalid metric');
  check(rejected(reading(5, age: 29000)), 'actual snapshot drift');
  check(rejected(reading(-1)), 'future');
  check(rejected(rounds[1].alternative), 'duplicate time');
  check(rejected(reading(0, lag: 0)), 'pair more than five minutes apart');
  final weak = compareObservedPrimaryBands(
    [
      ...rounds.take(2),
      ManualComparisonRound(rounds.last.baseline, reading(5, loss: 8)),
    ],
    now: now,
    contextConfirmed: true,
  );
  check(!weak.single.recommended, 'loss veto');
  print('MANUAL_BAND_COMPARISON_14_FIXTURES_OK');
}
