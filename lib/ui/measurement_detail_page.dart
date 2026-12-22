import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../analysis/posture_advice.dart';
import '../data/db.dart';
import '../data/models.dart';
import '../theme.dart';
import 'posture_widgets.dart';
import 'reference_card.dart';
import 'widgets.dart';

class MeasurementDetailPage extends StatefulWidget {
  final Measurement m;
  const MeasurementDetailPage({super.key, required this.m});

  @override
  State<MeasurementDetailPage> createState() => _MeasurementDetailPageState();
}

class _MeasurementDetailPageState extends State<MeasurementDetailPage> {
  Measurement? previous;
  double? best;
  int count = 0;

  Map<String, dynamic> get details {
    try {
      final d = jsonDecode(widget.m.details);
      if (d is Map<String, dynamic>) return d;
    } catch (_) {}
    return {};
  }

  @override
  void initState() {
    super.initState();
    _loadContext();
  }

  Future<void> _loadContext() async {
    final m = widget.m;
    final all = await AppDb.measurements(m.athleteId, type: m.type);
    // Yalnızca aynı alt tür (mod, sıçrama tipi, işaret genişliği) karşılaştırılır.
    final same = all.where((x) => variantName(x) == variantName(m)).toList();
    Measurement? prev;
    for (final x in same) {
      if (x.createdAt < m.createdAt) {
        prev = x;
        break; // liste yeniden eskiye sıralı
      }
    }
    double? b;
    for (final x in same) {
      if (b == null) {
        b = x.value;
      } else if (lowerIsBetter(m.type)) {
        b = math.min(b, x.value);
      } else {
        b = math.max(b, x.value);
      }
    }
    if (!mounted) return;
    setState(() {
      previous = prev;
      best = b;
      count = same.length;
    });
  }

  int get _digits => typeDigits(widget.m.type);

  Widget _header() {
    final m = widget.m;
    final p = previous;
    String? delta;
    Color deltaColor = C.muted;
    if (p != null) {
      final diff = m.value - p.value;
      final better = lowerIsBetter(m.type) ? diff < 0 : diff > 0;
      delta = diff == 0
          ? 'Önceki ölçümle aynı'
          : '${diff > 0 ? '+' : '−'}${fmt(diff.abs(), _digits)} ${m.unit} önceki ölçüme göre';
      deltaColor = diff == 0 ? C.muted : (better ? C.lime : C.orange);
    }
    final isBest = best != null && (m.value - best!).abs() < 1e-9 && count > 1;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${kTypeNames[m.type] ?? m.type}${variantName(m).isEmpty ? '' : ' · ${variantName(m)}'}',
              style: const TextStyle(color: C.muted, fontSize: 12)),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(fmt(m.value, _digits), style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w800)),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(m.unit, style: const TextStyle(color: C.muted, fontSize: 16)),
              ),
              const Spacer(),
              if (isBest)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: C.rangeBand, borderRadius: BorderRadius.circular(10)),
                  child: const Text('En iyi', style: TextStyle(color: C.lime, fontWeight: FontWeight.w700, fontSize: 12)),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(fmtDate(m.createdAt), style: const TextStyle(fontSize: 13)),
          if (delta != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(delta, style: TextStyle(color: deltaColor, fontWeight: FontWeight.w600, fontSize: 13)),
            ),
          const SizedBox(height: 8),
          Text(m.protocol, style: const TextStyle(color: C.muted, fontSize: 11, height: 1.35)),
        ],
      ),
    );
  }

  List<Widget> _jump() {
    final d = details;
    final attempts = (d['attempts'] as List<dynamic>?) ?? [];
    return [
      const SectionLabel('Sıçrama ayrıntısı'),
      AppCard(
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: MetricTile(label: 'Test', value: '${d['test'] ?? '-'}')),
                const SizedBox(width: 8),
                Expanded(child: MetricTile(label: 'Havada kalma', value: '${d['flightMs'] ?? '-'} ms')),
                const SizedBox(width: 8),
                Expanded(child: MetricTile(label: 'Kayıt hızı', value: '${(d['fps'] as num?)?.round() ?? '-'} fps')),
              ],
            ),
            if (d['flightMs'] is num)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Kalkış hızı ≈ ${fmt(9.81 * (d['flightMs'] as num) / 2000, 2)} m/sn (g · uçuş süresi / 2)',
                    style: const TextStyle(color: C.muted, fontSize: 12),
                  ),
                ),
              ),
          ],
        ),
      ),
      if (attempts.isNotEmpty) ...[
        const SectionLabel('Bulunan sıçramalar'),
        for (var i = 0; i < attempts.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Text('Sıçrama ${i + 1}', style: const TextStyle(fontSize: 13)),
                  const Spacer(),
                  Text('${(attempts[i] as Map<String, dynamic>)['flightMs']} ms · '
                      '${fmt(((attempts[i] as Map<String, dynamic>)['cm'] as num).toDouble(), 1)} cm',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ),
      ],
    ];
  }

  List<Widget> _posture() {
    final d = details;
    final items = (d['items'] as Map<String, dynamic>?) ?? {};
    final r = postureFromDetails(items, (d['side'] as String?) ?? 'l');
    if (r == null) return [];
    return [
      const SectionLabel('Ayrıntılı analiz'),
      PostureAnalysisView(result: r),
      const SizedBox(height: 12),
      const IdealSchematic(),
    ];
  }

  List<Widget> _reaction() {
    final d = details;
    final raw = (d['trials'] as List<dynamic>?) ?? [];
    final ok = <double>[];
    var wrong = 0;
    for (final t in raw) {
      if (t is num) {
        ok.add(t.toDouble());
      } else if (t is Map<String, dynamic>) {
        if (t['ok'] == true) {
          ok.add((t['ms'] as num).toDouble());
        } else {
          wrong++;
        }
      }
    }
    return [
      const SectionLabel('Denemeler'),
      AppCard(
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: MetricTile(label: 'En iyi', value: '${d['bestMs'] ?? '-'} ms', valueColor: C.lime)),
                const SizedBox(width: 8),
                Expanded(child: MetricTile(label: 'Sapma', value: '${d['sdMs'] ?? '-'} ms')),
                const SizedBox(width: 8),
                Expanded(
                  child: MetricTile(
                    label: 'Hata',
                    value: '$wrong',
                    valueColor: wrong == 0 ? C.lime : C.orange,
                  ),
                ),
              ],
            ),
            if (ok.length >= 2) ...[
              const SizedBox(height: 14),
              SizedBox(
                height: 90,
                child: CustomPaint(
                  size: const Size(double.infinity, 90),
                  painter: SeriesChartPainter(
                    series: [ok.map<double?>((e) => e).toList()],
                    colors: const [C.orange],
                    dots: true,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Erken dokunma: ${d['falseStarts'] ?? 0}. Denemeler: ${ok.map((e) => e.round()).join(', ')} ms',
                style: const TextStyle(color: C.muted, fontSize: 12, height: 1.4),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  /// Yeni testler: kayıtlı ayrıntılar ve referans ortalamalar.
  List<Widget> _other() {
    const names = {
      'split5': 'İlk 5 m (sn)',
      'reactionSec': 'Tepki, yaklaşık (sn)',
      'movementSec': 'Hareket (sn)',
      'direction': 'Yön',
      'source': 'Yöntem',
      'level': 'Seviye',
      'speedKmh': 'Hız (km/sa)',
      'vo2max': 'Tahmini VO2max',
      'distanceM': 'Mesafe (m)',
    };
    final d = details;
    final rows = names.entries.where((e) => d[e.key] != null).toList();
    return [
      if (rows.isNotEmpty) ...[
        const SectionLabel('Ayrıntı'),
        AppCard(
          child: Column(
            children: [
              for (final e in rows)
                Row(
                  children: [
                    Expanded(child: Text(e.value, style: const TextStyle(color: C.muted))),
                    Text(_show(d[e.key]), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 10),
      ReferenceCard(type: widget.m.type, variant: variantName(widget.m)),
    ];
  }

  /// 1.85 -> 1,85; tam sayılar olduğu gibi.
  String _show(dynamic v) {
    if (v is! num) return '$v';
    if (v == v.roundToDouble()) return v.round().toString();
    return fmt(v.toDouble(), 2).replaceFirst(RegExp(r'0$'), '');
  }

  List<Widget> _agility() {
    final d = details;
    String f(dynamic v, String unit, [int digits = 2]) =>
        v is num ? '${fmt(v.toDouble(), digits)} $unit' : '–';
    return [
      const SectionLabel('Çeviklik ayrıntısı'),
      AppCard(
        child: Row(
          children: [
            Expanded(child: MetricTile(label: 'Ort. dönüş', value: f(d['avgTurnSec'], 'sn'))),
            const SizedBox(width: 8),
            Expanded(child: MetricTile(label: 'İlk tepki', value: f(d['onsetSec'], 'sn'))),
            const SizedBox(width: 8),
            Expanded(child: MetricTile(label: 'Yön farkı', value: d['asymmetryPct'] is num ? '%${fmt((d['asymmetryPct'] as num).toDouble(), 0)}' : '–')),
          ],
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    List<Widget> body;
    switch (m.type) {
      case 'jump':
        body = _jump();
        break;
      case 'posture':
        body = _posture();
        break;
      case 'reaction':
        body = _reaction();
        break;
      case 'agility':
        body = _agility();
        break;
      default:
        body = _other();
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ölçüm detayı'),
        actions: [
          IconButton(
            tooltip: 'Sil',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Ölçüm silinsin mi?'),
                  content: const Text('Bu işlem geri alınamaz.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
                    TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sil')),
                  ],
                ),
              );
              if (ok == true && m.id != null) {
                await AppDb.deleteMeasurement(m.id!);
                if (context.mounted) Navigator.pop(context, true);
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [_header(), ...body],
        ),
      ),
    );
  }
}
