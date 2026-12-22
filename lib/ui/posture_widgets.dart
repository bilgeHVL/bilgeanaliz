import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../analysis/pose_math.dart';
import '../analysis/posture_advice.dart';
import '../analysis/standards.dart';
import '../theme.dart';
import 'widgets.dart';

void _dashed(Canvas canvas, Offset a, Offset b, Paint paint, {double dash = 9, double gap = 6}) {
  final total = (b - a).distance;
  if (total <= 0) return;
  final dir = (b - a) / total;
  var d = 0.0;
  while (d < total) {
    final e = math.min(d + dash, total);
    canvas.drawLine(a + dir * d, a + dir * e, paint);
    d += dash + gap;
  }
}

/// Hedef (ideal) duruşu kesikli beyaz çizgilerle çizer. Noktalar 0..1 normalize.
class IdealPainter extends CustomPainter {
  final FigurePoints fig;
  final bool labels;
  IdealPainter(this.fig, {this.labels = false});

  Offset _o(Pt p, Size s) => Offset(p.x * s.width, p.y * s.height);

  void _text(Canvas canvas, String t, Offset at, {Color color = C.text, double size = 12}) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(color: color, fontSize: size, fontWeight: FontWeight.w700)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = C.text
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final a = _o(fig.ankle, size);
    final k = _o(fig.knee, size);
    final h = _o(fig.hip, size);
    final s = _o(fig.shoulder, size);
    final e = _o(fig.ear, size);
    _dashed(canvas, a, k, line);
    _dashed(canvas, k, h, line);
    _dashed(canvas, h, s, line);
    _dashed(canvas, s, e, line);
    final dot = Paint()..color = C.text;
    for (final p in [a, k, h, s]) {
      canvas.drawCircle(p, 4, dot);
    }
    canvas.drawCircle(e, 9, Paint()
      ..color = C.text
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5);
    if (labels) {
      _text(canvas, 'Diz ${fmtNum(Standards.idealKnee, 0)}°', k + const Offset(10, -6), color: C.lime);
      _text(canvas, 'Kalça ${fmtNum(fig.hipAngle, 0)}°', h + const Offset(-70, -4), color: C.lime);
      _text(canvas, 'Gövde ${fmtNum(Standards.idealTrunk, 0)}°', s + const Offset(10, 0), color: C.lime);
    }
  }

  @override
  bool shouldRepaint(covariant IdealPainter old) => old.fig != fig || old.labels != labels;
}

/// Fotoğraf olmadan, hedef hazır duruşu gösteren şema.
class IdealSchematic extends StatelessWidget {
  const IdealSchematic({super.key});

  @override
  Widget build(BuildContext context) {
    final fig = schematicFigure();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Hedef hazır duruş (yandan)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 4),
          const Text(
            'Analizdeki beyaz kesikli çizgi, sporcunun kendi kemik uzunluklarıyla çizilen bu duruşun karşılığıdır.',
            style: TextStyle(color: C.muted, fontSize: 12, height: 1.35),
          ),
          const SizedBox(height: 10),
          AspectRatio(
            aspectRatio: 1.15,
            child: Container(
              decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(14)),
              child: CustomPaint(painter: IdealPainter(fig, labels: true)),
            ),
          ),
          const SizedBox(height: 10),
          _row('Diz açısı', '${fmtNum(Standards.kneeRange.lo, 0)}–${fmtNum(Standards.kneeRange.hi, 0)}°'),
          _row('Kalça açısı', '${fmtNum(Standards.hipRange.lo, 0)}–${fmtNum(Standards.hipRange.hi, 0)}°'),
          _row('Gövde eğimi', '${fmtNum(Standards.trunkRange.lo, 0)}–${fmtNum(Standards.trunkRange.hi, 0)}°'),
          _row('Baş ofseti', '${fmtNum(Standards.headRange.lo, 2)}–${fmtNum(Standards.headRange.hi, 2)} x gövde'),
        ],
      ),
    );
  }

  Widget _row(String a, String b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(a, style: const TextStyle(color: C.muted, fontSize: 13)),
            Text(b, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

const Map<String, List<double>> kGaugeRanges = {
  'knee': [60.0, 180.0],
  'hip': [60.0, 180.0],
  'trunk': [0.0, 60.0],
  'head': [0.0, 0.8],
};

String _val(PostureItem i) => i.key == 'head' ? fmtNum(i.value, 2) : '${fmtNum(i.value, 0)}°';
String _rng(PostureItem i) => i.key == 'head'
    ? '${fmtNum(i.target.lo, 2)}–${fmtNum(i.target.hi, 2)}'
    : '${fmtNum(i.target.lo, 0)}–${fmtNum(i.target.hi, 0)}°';

/// Skor, öncelikli düzeltme, madde madde yorum ve karşılaştırma tablosu.
class PostureAnalysisView extends StatelessWidget {
  final PostureResult result;
  const PostureAnalysisView({super.key, required this.result});

  @override
  Widget build(BuildContext context) {
    final r = result;
    final priority = priorityItems(r);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text('Genel değerlendirme', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  const Spacer(),
                  Text(fmtNum(r.score, 0),
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: C.lime)),
                  const Text(' / 100', style: TextStyle(color: C.muted)),
                ],
              ),
              const SizedBox(height: 6),
              Text(overallComment(r), style: const TextStyle(height: 1.4)),
              if (priority.length > 1) ...[
                const SizedBox(height: 8),
                Text(
                  'Düzeltme sırası: ${priority.map((e) => e.label).join(' → ')}',
                  style: const TextStyle(color: C.orange, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
        ),
        const SectionLabel('Senin değerin ↔ hedef'),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Column(
            children: [
              const Row(
                children: [
                  Expanded(flex: 3, child: Text('Madde', style: TextStyle(color: C.muted, fontSize: 11))),
                  Expanded(flex: 2, child: Text('Sen', style: TextStyle(color: C.muted, fontSize: 11))),
                  Expanded(flex: 3, child: Text('Hedef', style: TextStyle(color: C.muted, fontSize: 11))),
                  Expanded(flex: 2, child: Text('Fark', style: TextStyle(color: C.muted, fontSize: 11))),
                ],
              ),
              const Divider(color: C.line, height: 12),
              for (final i in r.items) _tableRow(i),
            ],
          ),
        ),
        const SectionLabel('Madde madde yorum'),
        for (final i in r.items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _adviceCard(i),
          ),
      ],
    );
  }

  Widget _tableRow(PostureItem i) {
    final a = adviceFor(i);
    final diff = a.deviation == 0
        ? '—'
        : '${a.deviation > 0 ? '+' : '−'}${i.key == 'head' ? fmtNum(a.deviation.abs(), 2) : fmtNum(a.deviation.abs(), 0)}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(flex: 3, child: Text(i.label, style: const TextStyle(fontSize: 13))),
          Expanded(flex: 2, child: Text(_val(i), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
          Expanded(flex: 3, child: Text(_rng(i), style: const TextStyle(color: C.muted, fontSize: 12))),
          Expanded(
            flex: 2,
            child: Text(diff,
                style: TextStyle(color: i.ok ? C.lime : C.orange, fontWeight: FontWeight.w700, fontSize: 13)),
          ),
        ],
      ),
    );
  }

  Widget _adviceCard(PostureItem i) {
    final a = adviceFor(i);
    final range = kGaugeRanges[i.key]!;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(i.ok ? Icons.check_circle : Icons.error_outline, size: 18, color: i.ok ? C.lime : C.orange),
              const SizedBox(width: 8),
              Expanded(child: Text(i.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
              Text(_val(i),
                  style: TextStyle(color: i.ok ? C.lime : C.orange, fontWeight: FontWeight.w800, fontSize: 15)),
            ],
          ),
          const SizedBox(height: 8),
          RangeGauge(value: i.value, target: i.target, min: range[0], max: range[1]),
          const SizedBox(height: 8),
          Text(a.status, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.35)),
          const SizedBox(height: 6),
          Text(a.meaning, style: const TextStyle(fontSize: 12, color: C.muted, height: 1.4)),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.tips_and_updates_outlined, size: 16, color: C.lime),
              const SizedBox(width: 6),
              Expanded(child: Text(a.cue, style: const TextStyle(fontSize: 12, height: 1.4))),
            ],
          ),
        ],
      ),
    );
  }
}

/// Video boyunca her maddenin ortalama, aralık ve hedefte kalma yüzdesi.
class PostureStatsCard extends StatelessWidget {
  final Map<String, SeriesStat> stats;
  const PostureStatsCard({super.key, required this.stats});

  @override
  Widget build(BuildContext context) {
    final order = ['knee', 'hip', 'trunk', 'head'].where(stats.containsKey).toList();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Tüm video boyunca', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 8),
          for (final k in order) _line(stats[k]!),
          const SizedBox(height: 4),
          const Text(
            '“Hedefte” = karelerin yüzde kaçında değer hedef aralığında. Yalnızca iskeletin güvenle bulunduğu kareler sayılır.',
            style: TextStyle(color: C.muted, fontSize: 11, height: 1.35),
          ),
        ],
      ),
    );
  }

  Widget _line(SeriesStat s) {
    final d = s.key == 'head' ? 2 : 0;
    final u = s.key == 'head' ? '' : '°';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(s.label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
              Text('ort. ${fmtNum(s.mean, d)}$u · ${fmtNum(s.min, d)}–${fmtNum(s.max, d)}$u',
                  style: const TextStyle(fontSize: 12, color: C.muted)),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (s.pctInTarget / 100).clamp(0.0, 1.0).toDouble(),
                    minHeight: 6,
                    color: s.pctInTarget >= 70 ? C.lime : C.orange,
                    backgroundColor: C.line,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text('%${fmtNum(s.pctInTarget, 0)} hedefte', style: const TextStyle(fontSize: 12)),
            ],
          ),
        ],
      ),
    );
  }
}
