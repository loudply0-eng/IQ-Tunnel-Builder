/// Recommendation only. No measurements, network I/O or modem actions.
class BandSample {
  final String context, group, round;
  final DateTime at;
  final double? rsrp, rsrq, sinr, mbps, latencyMs, lossPercent;
  const BandSample(this.context, this.group, this.round, this.at, {
    this.rsrp, this.rsrq, this.sinr, this.mbps, this.latencyMs, this.lossPercent,
  });
}
class BandEvidence {
  final String group;
  final int pairedRounds;
  final double? advantage;
  final bool recommended;
  const BandEvidence(this.group, this.pairedRounds, this.advantage, this.recommended);
}
double? _bandScore(BandSample s) {
  bool valid(double? v, double lo, double hi) =>
      v != null && v.isFinite && v >= lo && v <= hi;
  if (!valid(s.rsrp, -160, -30) || !valid(s.rsrq, -45, 0) ||
      !valid(s.sinr, -30, 60) || !valid(s.mbps, 0, 100000) ||
      !valid(s.latencyMs, 0, 60000) || !valid(s.lossPercent, 0, 100)) return null;
  double norm(double v) => v.clamp(0, 1).toDouble();
  return 36*norm(s.mbps!/100) + 22*norm(1-s.latencyMs!/250) +
      22*norm(1-s.lossPercent!/10) + 8*norm((s.sinr!+5)/30) +
      6*norm((s.rsrq!+20)/15) + 6*norm((s.rsrp!+125)/45);
}
/// Context must uniquely encode SIM/operator, area, endpoint and test mode.
/// Group must be observed (e.g. LTE B3, or measured LTE CA primary B3 +
/// secondary B7). Never derive per-band performance from CA or assume
/// neighbour bands are available. Round is a trusted comparison-session ID.
List<BandEvidence> rankObservedBands(Iterable<BandSample> samples, {
  required DateTime now, required String context, required String baseline,
}) {
  if (context.isEmpty || baseline.isEmpty) return const [];
  final grouped = <String, Map<String, List<BandSample>>>{};
  for (final s in samples) {
    final age = now.difference(s.at);
    if (s.context != context || s.group.isEmpty || s.round.isEmpty ||
        age.isNegative || age > const Duration(hours: 2)) continue;
    (grouped.putIfAbsent(s.group, () => {}).putIfAbsent(s.round, () => [])).add(s);
  }
  final current = grouped[baseline] ?? {};
  final result = <BandEvidence>[];
  for (final entry in grouped.entries) {
    if (entry.key == baseline) continue;
    final pairs = <(DateTime, double)>[];
    for (final round in entry.value.keys) {
      final left = entry.value[round]!, right = current[round];
      if (left.length != 1 || right == null || right.length != 1) continue;
      final a = left.single, b = right.single;
      if (a.at.difference(b.at).abs() > const Duration(minutes: 5)) continue;
      final x = _bandScore(a), y = _bandScore(b);
      if (x != null && y != null) {
        final time = a.at.isAfter(b.at) ? a.at : b.at;
        // A degraded loss reading must not count as a winning round.
        final advantage = a.lossPercent! > b.lossPercent! + 2 ?
            (x - y).clamp(-100.0, 0.0).toDouble() : x - y;
        pairs.add((time, advantage));
      }
    }
    pairs.sort((a,b) => a.$1.compareTo(b.$1));
    final distinct = <(DateTime, double)>[];
    for (final p in pairs) {
      if (distinct.isEmpty || p.$1.difference(distinct.last.$1) >= const Duration(minutes: 5)) {
        distinct.add(p);
      }
    }
    final deltas = distinct.map((p) => p.$2).toList()..sort();
    final count = deltas.length;
    final median = count < 3 ? null :
        count.isOdd ? deltas[count ~/ 2] : (deltas[count ~/ 2 - 1] + deltas[count ~/ 2]) / 2;
    final recent = count >= 3 && now.difference(distinct.last.$1) <= const Duration(minutes: 20);
    final win = recent && median! >= 12 && distinct.reversed.take(3).every((p) => p.$2 >= 8);
    result.add(BandEvidence(entry.key, count, median, win));
  }
  result.sort((a,b) {
    final byScore=(b.advantage ?? double.negativeInfinity).compareTo(a.advantage ?? double.negativeInfinity);
    return byScore != 0 ? byScore : a.group.compareTo(b.group);
  });
  return List.unmodifiable(result);
}
