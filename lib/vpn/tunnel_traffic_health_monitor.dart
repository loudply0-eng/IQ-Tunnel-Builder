/// Pure, platform-independent traffic health classifier.
///
/// Reports aggregate-counter observations only. A flat counter can be idle;
/// upload without receive can be legitimate one-way traffic. Nothing here
/// probes a network, restarts a tunnel or changes its routing.
enum TunnelTrafficHealth {
  awaitingSamples,
  flowing,
  suspectedStall,
  uploadWithoutReceive,
}

class TunnelTrafficHealthMonitor {
  TunnelTrafficHealthMonitor({this.stallAfter = const Duration(seconds: 20)})
      : assert(stallAfter > Duration.zero);

  final Duration stallAfter;
  DateTime? _lastAt;
  DateTime? _firstZeroAt;
  DateTime? _firstUploadOnlyAt;
  int _uploadOnlyIncreases = 0;
  int? _previousUpload;
  int? _previousDownload;

  void reset() {
    _lastAt = null;
    _firstZeroAt = null;
    _clearUploadOnly();
    _previousUpload = null;
    _previousDownload = null;
  }

  void _clearUploadOnly() {
    _firstUploadOnlyAt = null;
    _uploadOnlyIncreases = 0;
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
    if (_lastAt != null && at.isBefore(_lastAt!)) {
      reset();
    }
    _lastAt = at;
    if (_previousUpload == null || _previousDownload == null ||
        uploadTotal < _previousUpload! || downloadTotal < _previousDownload!) {
      _previousUpload = uploadTotal;
      _previousDownload = downloadTotal;
      _firstZeroAt = at;
      _clearUploadOnly();
      return TunnelTrafficHealth.awaitingSamples;
    }

    final uploaded = uploadTotal > _previousUpload!;
    final downloaded = downloadTotal > _previousDownload!;
    _previousUpload = uploadTotal;
    _previousDownload = downloadTotal;
    if (downloaded) {
      _firstZeroAt = at;
      _clearUploadOnly();
      return TunnelTrafficHealth.flowing;
    }
    if (uploaded) {
      _firstZeroAt = at;
      _firstUploadOnlyAt ??= at;
      _uploadOnlyIncreases++;
      if (_uploadOnlyIncreases >= 2 &&
          at.difference(_firstUploadOnlyAt!) >= stallAfter) {
        return TunnelTrafficHealth.uploadWithoutReceive;
      }
      return TunnelTrafficHealth.flowing;
    }

    _firstZeroAt ??= at;
    if (at.difference(_firstZeroAt!) >= stallAfter) {
      // No active sending observed: do not attribute this to missing receive.
      _clearUploadOnly();
      return TunnelTrafficHealth.suspectedStall;
    }
    return TunnelTrafficHealth.awaitingSamples;
  }
}
