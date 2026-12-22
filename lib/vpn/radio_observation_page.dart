import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../network/radio_observation.dart';
import 'manual_band_comparison_page.dart';

class RadioObservationPage extends StatefulWidget {
  final bool captureForComparison;
  const RadioObservationPage({super.key, this.captureForComparison = false});
  @override
  State<RadioObservationPage> createState() => _RadioObservationPageState();
}

class _RadioObservationPageState extends State<RadioObservationPage> {
  static const _channel = MethodChannel('iq_tunnel/libxray');
  bool _busy = false;
  bool _explained = false;
  List<RadioObservation> _rows = const [];
  String? _message;
  DateTime? _capturedAt;

  CapturedPrimary? get _comparisonReading {
    final primary = _rows.where((r) => r.role == ServingRole.primary).toList();
    if (_capturedAt == null ||
        primary.length != 1 ||
        !primary.single.isFresh ||
        primary.single.exactReportedBand == null)
      return null;
    return CapturedPrimary(primary.single, _capturedAt!);
  }

  Future<void> _read() async {
    if (_busy) return;
    if (!_explained) {
      final allow = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('قراءة إشارة الهاتف'),
          content: const Text(
            'أندرويد يتطلب إذن الموقع الدقيق لقراءة معلومات الإشارة. نقرأ الإشارة فقط لما تضغط الزر، وما نخزن القياسات أو نرسلها. ما نقرأ إحداثيات موقعك.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('متابعة'),
            ),
          ],
        ),
      );
      if (!mounted || allow != true) return;
      _explained = true;
    }
    setState(() {
      _busy = true;
      _rows = const [];
      _message = null;
      _capturedAt = null;
    });
    try {
      final result = await _channel.invokeMapMethod<String, Object?>(
        'observeServingRadioOnce',
      );
      if (!mounted) return;
      final rows = RadioObservation.decodeSnapshot(result?['cells']);
      final message = switch (result?['status']) {
        'observed' =>
          rows.isEmpty ? 'ما توفرت قراءة LTE أو NR مسجلة من الجهاز.' : null,
        'ready' => 'الإذن متاح. اضغط قراءة الإشارة حتى ناخذ لقطة.',
        'permission' => 'ما حصلنا إذن الموقع الدقيق؛ القراءة ما تمت.',
        'cooldown' => 'انتظر 30 ثانية بين طلبات القراءة.',
        'timeout' => 'أندرويد ما رجّع قراءة ضمن الوقت المتاح.',
        'unsupported' => 'الجهاز أو إصدار أندرويد ما يدعم هالقراءة.',
        _ => 'ما قدرنا نقرأ الإشارة هسه.',
      };
      setState(() {
        _rows = rows;
        _message = message;
        _capturedAt = result?['status'] == 'observed' ? DateTime.now() : null;
      });
    } on PlatformException {
      if (mounted) setState(() => _message = 'ما قدرنا نقرأ الإشارة هسه.');
    } on MissingPluginException {
      if (mounted) setState(() => _message = 'القراءة مو متوفرة على هالنسخة.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _reading(int? value, String unit) =>
      value == null ? 'غير متاح' : '$value $unit';

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: const Text('إشارة شبكة الهاتف')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'قراءة يدوية فقط. ما تغيّر تردد الهاتف، وما نتحقق من تجميع الترددات.',
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy ? null : _read,
            child: Text(_busy ? 'جاي نقرا…' : 'اقرأ الإشارة'),
          ),
          if (_message case final message?) Text(message),
          if (widget.captureForComparison)
            FilledButton(
              onPressed: _busy || _comparisonReading == null
                  ? null
                  : () => Navigator.of(context).pop(_comparisonReading),
              child: const Text('استخدم هذه القراءة'),
            )
          else
            TextButton(
              onPressed: _busy
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ManualBandComparisonPage(
                          capture: (context) =>
                              Navigator.of(context).push<CapturedPrimary>(
                                MaterialPageRoute(
                                  builder: (_) => const RadioObservationPage(
                                    captureForComparison: true,
                                  ),
                                ),
                              ),
                        ),
                      ),
                    ),
              child: const Text('قارن قياسات الإشارة'),
            ),
          for (final row in _rows)
            Card(
              child: ListTile(
                title: Text(row.rat == RadioRat.lte ? 'LTE' : 'NR'),
                subtitle: Text(
                  [
                    switch (row.role) {
                      ServingRole.primary => 'خلية خدمة رئيسية',
                      ServingRole.secondary => 'خلية خدمة ثانوية',
                      ServingRole.registered => 'خلية مسجّلة؛ الدور غير محدد',
                    },
                    switch (row.bandConfidence) {
                      BandConfidence.reportedSingle =>
                        'تردد أبلغ عنه الجهاز: ${row.rat == RadioRat.lte ? 'B' : 'n'}${row.exactReportedBand}',
                      BandConfidence.ambiguous =>
                        'تردد غير محسوم: ${row.reportedBands.join(', ')}',
                      BandConfidence.unavailable => 'التردد غير متاح',
                    },
                    if (!row.isFresh) 'قراءة قديمة أو وقتها غير معروف',
                    if (row.ageMs != null)
                      'عمر العينة وقت أخذها: ${row.ageMs! ~/ 1000} ث',
                    'RSRP: ${_reading(row.rsrpDbm, 'dBm')} • RSRQ: ${_reading(row.rsrqDb, 'dB')} • SINR: ${_reading(row.sinrDb, 'dB')}',
                  ].join('\n'),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
