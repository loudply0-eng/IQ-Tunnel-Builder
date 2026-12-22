import 'package:flutter/material.dart';

import '../network/manual_band_comparison.dart';
import '../network/radio_observation.dart';

class CapturedPrimary {
  final RadioObservation observation;
  final DateTime at;
  const CapturedPrimary(this.observation, this.at);
}

class ManualBandComparisonPage extends StatefulWidget {
  final Future<CapturedPrimary?> Function(BuildContext) capture;
  final DateTime Function() now;
  const ManualBandComparisonPage({
    super.key,
    required this.capture,
    this.now = DateTime.now,
  });

  @override
  State<ManualBandComparisonPage> createState() => _ManualBandComparisonState();
}

class _ManualBandComparisonState extends State<ManualBandComparisonPage> {
  final _rounds = <ManualComparisonRound>[];
  ManualComparisonReading? _baseline;
  CapturedPrimary? _snapshot;
  final _speed = TextEditingController();
  final _ping = TextEditingController();
  final _loss = TextEditingController();
  final _seconds = TextEditingController();
  bool _same = false;
  bool _busy = false;
  String? _status;

  Future<void> _capture() async {
    if (_busy || _rounds.length == 3) return;
    setState(() {
      _busy = true;
      _snapshot = null;
      _status = null;
      _same = false;
      for (final c in [_speed, _ping, _loss, _seconds]) {
        c.clear();
      }
    });
    try {
      final reading = await widget.capture(context);
      if (!mounted) return;
      setState(() {
        _snapshot = reading;
        if (reading == null) _status = 'ما حفظنا قراءة رئيسية واضحة وحديثة.';
      });
    } on Exception {
      if (mounted) setState(() => _status = 'تعذرت قراءة الإشارة.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  double? _number(TextEditingController control) =>
      double.tryParse(control.text.trim());

  void _save() {
    final read = _snapshot,
        speed = _number(_speed),
        ping = _number(_ping),
        loss = _number(_loss);
    final seconds = int.tryParse(_seconds.text.trim());
    if (!_same ||
        read == null ||
        speed == null ||
        ping == null ||
        loss == null ||
        seconds == null ||
        seconds < 0 ||
        seconds > 30) {
      setState(
        () => _status = 'كمّل القراءة ونتائج القياس وأكّد نفس ظروف الاختبار.',
      );
      return;
    }
    final reading = ManualComparisonReading(
      read.observation,
      snapshotAt: read.at,
      measuredAt: read.at.subtract(Duration(seconds: seconds)),
      mbps: speed,
      latencyMs: ping,
      lossPercent: loss,
    );
    if (_rounds.length == 3 || !reading.usableAt(widget.now())) {
      setState(
        () => _status =
            'القياس قديم أو القراءة ناقصة؛ سجّل اختبار فعلي ولقطة حديثة.',
      );
      return;
    }
    final previous = _baseline;
    final first = _rounds.firstOrNull;
    if ((previous != null &&
            (previous.group == reading.group ||
                previous.primary.rat != reading.primary.rat ||
                previous.measuredAt.difference(reading.measuredAt).abs() >
                    const Duration(minutes: 5))) ||
        (first != null &&
            (previous == null
                    ? first.baseline.group
                    : first.alternative.group) !=
                reading.group)) {
      setState(
        () => _status = 'لازم نفس الترددين بكل الجولات، مختلفين ومن نفس النوع، وبين اختبارَي الجولة أقل من خمس دقايق.',
      );
      return;
    }
    setState(() {
      if (previous == null) {
        _baseline = reading;
      } else {
        _rounds.add(ManualComparisonRound(previous, reading));
        _baseline = null;
      }
      _snapshot = null;
      _same = false;
      _status = null;
      for (final controller in [_speed, _ping, _loss, _seconds]) {
        controller.clear();
      }
    });
  }

  @override
  void dispose() {
    for (final controller in [_speed, _ping, _loss, _seconds]) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget _field(String label, TextEditingController c) => TextField(
    controller: c,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(labelText: label),
  );

  @override
  Widget build(BuildContext context) {
    final done = _rounds.length == 3;
    final evidence = done
        ? compareObservedPrimaryBands(
            _rounds,
            now: widget.now(),
            contextConfirmed: true,
          ).firstOrNull
        : null;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('قارن قياسات الإشارة')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'اختبارات تدخلها إنت، بدون تشغيل فحص أو تغيير تردد من التطبيق. التردد الظاهر رئيسي، مو دليل على عدم التجميع. النتائج تبقى بهالصفحة فقط.',
            ),
            if (done) ...[
              Text(
                evidence?.recommended == true
                    ? 'القياسات المقارنة مالت ${evidence!.group} كانت أفضل بصورة متكررة.'
                    : 'القياسات الحالية ما تكفي حتى نوصي بتردد.',
              ),
              TextButton(
                onPressed: () => setState(() {
                  _rounds.clear();
                  _status = null;
                }),
                child: const Text('ابدأ مقارنة جديدة'),
              ),
            ] else ...[
              Text(
                'الجولة ${_rounds.length + 1} من 3 • ${_baseline == null ? 'الأساس' : 'المقارنة'}',
              ),
              FilledButton(
                onPressed: _busy ? null : _capture,
                child: const Text('التقط إشارة بعد الاختبار'),
              ),
              if (_snapshot != null) ...[
                _field('سرعة التنزيل (Mbps)', _speed),
                _field('زمن الاستجابة (ms)', _ping),
                _field('فقد الحزم (%)', _loss),
                _field('كم ثانية قبل لقطة الإشارة انتهى الاختبار؟', _seconds),
                CheckboxListTile(
                  value: _same,
                  title: const Text(
                    'نفس التلفون والشريحة والمكان والخادم وطريقة الاختبار وحالة VPN',
                  ),
                  onChanged: (v) => setState(() => _same = v == true),
                ),
                FilledButton(
                  onPressed: _save,
                  child: const Text('سجّل القياس'),
                ),
              ],
              if (_status case final status?) Text(status),
            ],
          ],
        ),
      ),
    );
  }
}
