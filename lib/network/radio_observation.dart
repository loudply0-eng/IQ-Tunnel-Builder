enum RadioRat { lte, nr }
enum ServingRole { primary, secondary, registered }
enum BandConfidence { reportedSingle, ambiguous, unavailable }

/// A handset observation, not evidence of access to an alternative band or CA.
class RadioObservation {
  final RadioRat rat;
  final ServingRole role;
  final List<int> reportedBands;
  final int? ageMs, rsrpDbm, rsrqDb, sinrDb;
  const RadioObservation._(this.rat, this.role, this.reportedBands, this.ageMs,
      this.rsrpDbm, this.rsrqDb, this.sinrDb);

  bool get isFresh => ageMs != null && ageMs! <= 30000;
  BandConfidence get bandConfidence => reportedBands.length == 1
      ? BandConfidence.reportedSingle
      : reportedBands.isEmpty
          ? BandConfidence.unavailable
          : BandConfidence.ambiguous;
  int? get exactReportedBand =>
      bandConfidence == BandConfidence.reportedSingle ? reportedBands.single : null;

  /// Multiple observed serving cells do not prove simultaneous aggregation.
  bool get isCarrierAggregationVerified => false;

  static RadioObservation? decode(Object? value) {
    if (value is! Map) return null;
    final rat = switch (value['rat']) {
      'LTE' => RadioRat.lte,
      'NR' => RadioRat.nr,
      _ => null,
    };
    final role = switch (value['role']) {
      'primary' => ServingRole.primary,
      'secondary' => ServingRole.secondary,
      'registered' => ServingRole.registered,
      _ => null,
    };
    if (rat == null || role == null) return null;
    final rawBands = value['reportedBands'];
    final bands = rawBands is List
        ? (rawBands.whereType<int>().where((x) => x >= 1 && x <= 1024).toSet().toList()..sort())
        : <int>[];
    int? bounded(String key, int lo, int hi) {
      final x = value[key];
      return x is int && x >= lo && x <= hi ? x : null;
    }

    return RadioObservation._(rat, role, List.unmodifiable(bands),
        bounded('ageMs', 0, 0x7fffffffffffffff),
        bounded('rsrpDbm', -160, -30), bounded('rsrqDb', -45, 0),
        bounded('sinrDb', -30, 60));
  }

  static List<RadioObservation> decodeSnapshot(Object? value) {
    if (value is! List) return const [];
    return List.unmodifiable(value.map(decode).whereType<RadioObservation>());
  }
}
