/// Pure, platform-independent traffic health classifier.
///
/// A running VPN core is not proof that packets are flowing. This classifier
/// only reports a *suspected* stall; it never restarts the tunnel or claims
/// that a particular network route is broken.
enum TunnelTrafficHealth { awaitingSamples, flowing, suspectedStall }

class TunnelTrafficHealthMonitor {
  TunnelTrafficHealthMonitor({this.stallAfter = const Duration(seconds: 20)})
      : assert(stallAfter > Duration.zero);

  final Duration stallAfter;
  DateTime? _firstZeroAt;
  int? _previousUpload;
  int? _previousDownload;

  void reset() {
    _firstZeroAt = null;
    _previousUpload = null;
    _previousDownload = null;
  }

  TunnelTrafficHealth observe({
    required DateTime at,
    required bool connected,
    required bool statsAvailable,
    required int uploadTotal,
    required int downloadTotal,
  }) {
    if (!connected || !statsAvailable || uploadTotal < 0 || downloadTotal < 0) {
      reset();
      return TunnelTrafficHealth.awaitingSamples;
    }
    if (_previousUpload == null || _previousDownload == null ||
        uploadTotal < _previousUpload! || downloadTotal < _previousDownload!) {
      _previousUpload = uploadTotal;
      _previousDownload = downloadTotal;
      _firstZeroAt = at;
      return TunnelTrafficHealth.awaitingSamples;
    }

    final changed = uploadTotal > _previousUpload! ||
        downloadTotal > _previousDownload!;
    _previousUpload = uploadTotal;
    _previousDownload = downloadTotal;
    if (changed) {
      _firstZeroAt = at;
      return TunnelTrafficHealth.flowing;
    }
    _firstZeroAt ??= at;
    if (at.isBefore(_firstZeroAt!)) {
      _firstZeroAt = at;
      return TunnelTrafficHealth.awaitingSamples;
    }
    return at.difference(_firstZeroAt!) >= stallAfter
        ? TunnelTrafficHealth.suspectedStall
        : TunnelTrafficHealth.awaitingSamples;
  }
}
