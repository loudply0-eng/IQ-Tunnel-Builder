import 'band_recommendation.dart';
import 'radio_observation.dart';

/// In-memory only. Labels are observed PRIMARY bands, not proof of
/// single-carrier operation. Use no IDs or positions to define cohort.
class ManualComparisonReading {
  final RadioObservation primary;
  final DateTime snapshotAt, measuredAt;
  final double mbps, latencyMs, lossPercent;

  const ManualComparisonReading(
    this.primary, {
    required this.snapshotAt,
    required this.measuredAt,
    required this.mbps,
    required this.latencyMs,
    required this.lossPercent,
  });

  String? get group {
    final band = primary.exactReportedBand;
    if (band == null || primary.role != ServingRole.primary || !primary.isFresh)
      return null;
    return primary.rat == RadioRat.lte ? 'LTE B$band' : 'NR n$band';
  }

  bool usableAt(DateTime now) {
    const maxBandToTestOffset = Duration(seconds: 30);
    final age = now.difference(measuredAt);
    final actualSnapshotLag =
        snapshotAt.difference(measuredAt).abs() +
        Duration(milliseconds: primary.ageMs ?? 30001);
    bool valid(double v, double max) => v.isFinite && v >= 0 && v <= max;
    return group != null &&
        !age.isNegative &&
        age <= const Duration(hours: 2) &&
        !snapshotAt.isAfter(now) &&
        actualSnapshotLag <= maxBandToTestOffset &&
        primary.rsrpDbm != null &&
        primary.rsrqDb != null &&
        primary.sinrDb != null &&
        valid(mbps, 100000) &&
        valid(latencyMs, 60000) &&
        valid(lossPercent, 100);
  }

  BandSample _sample(String round) => BandSample(
    'manual-local',
    group!,
    round,
    measuredAt,
    rsrp: primary.rsrpDbm!.toDouble(),
    rsrq: primary.rsrqDb!.toDouble(),
    sinr: primary.sinrDb!.toDouble(),
    mbps: mbps,
    latencyMs: latencyMs,
    lossPercent: lossPercent,
  );
}

class ManualComparisonRound {
  final ManualComparisonReading baseline, alternative;
  const ManualComparisonRound(this.baseline, this.alternative);
}

/// Caller gathers 3 independent paired tests in one session and requires
/// renewed same-phone/SIM/site/server/method/VPN-state attestation per pair.
/// The app cannot verify user-entered results or the RF path. Do not surface
/// a pending pair as a recommendation. Never store this in preferences.
List<BandEvidence> compareObservedPrimaryBands(
  List<ManualComparisonRound> rounds, {
  required DateTime now,
  required bool contextConfirmed,
}) {
  if (!contextConfirmed || rounds.length != 3) return const [];
  final b = rounds.first.baseline.group, a = rounds.first.alternative.group;
  if (b == null ||
      a == null ||
      a == b ||
      rounds.first.baseline.primary.rat != rounds.first.alternative.primary.rat)
    return const [];
  final seen = <DateTime>{};
  final samples = <BandSample>[];
  for (final (index, round) in rounds.indexed) {
    final base = round.baseline, other = round.alternative;
    if (!base.usableAt(now) ||
        !other.usableAt(now) ||
        base.group != b ||
        other.group != a ||
        !seen.add(base.measuredAt) ||
        !seen.add(other.measuredAt) ||
        base.measuredAt.difference(other.measuredAt).abs() >
            const Duration(minutes: 5)) {
      return const [];
    }
    final id = 'pair-$index';
    samples.addAll([base._sample(id), other._sample(id)]);
  }
  return rankObservedBands(
    samples,
    now: now,
    context: 'manual-local',
    baseline: b,
  );
}
