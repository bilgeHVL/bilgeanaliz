import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../analysis/references.dart';
import '../data/db.dart';
import '../data/models.dart';
import '../state.dart';
import '../theme.dart';
import 'measurement_detail_page.dart';
import 'reference_card.dart';
import 'test_common.dart';
import 'widgets.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  static const List<String> types = [
    'jump', 'posture', 'reaction', 'agility', 'lateral', 'longjump', 'sprint', 'sitreach', 'shuttle'
  ];
  int tab = 0;
  List<Measurement> items = [];
  List<String> variants = [];
  String? variant;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final a = AppState.I.current;
    if (a?.id == null) return;
    var list = await AppDb.measurements(a!.id!, type: types[tab]);
    final names = <String>[];
    for (final m in list) {
      final v = variantName(m);
      if (v.isNotEmpty && !names.contains(v)) names.add(v);
    }
    if (variant == null || !names.contains(variant)) variant = names.isEmpty ? null : names.first;
    if (variant != null) list = list.where((m) => variantName(m) == variant).toList();
    if (!mounted) return;
    setState(() {
      items = list;
      variants = names;
    });
  }

  String _val(Measurement m) {
    final d = typeDigits(m.type);
    return '${fmt(m.value, d)} ${m.unit}';
  }

  Future<void> _export() async {
    final a = AppState.I.current;
    if (a?.id == null) return;
    final all = await AppDb.measurements(a!.id!);
    // Türkçe Excel için: BOM, noktalı virgül ayırıcı ve ondalık virgül.
    final sb = StringBuffer('\uFEFFtarih;test;tür;değer;birim;protokol\n');
    for (final m in all.reversed) {
      final proto = m.protocol.replaceAll('"', "'");
      sb.writeln('${fmtDate(m.createdAt)};${kTypeNames[m.type] ?? m.type};${variantName(m)};${fmt(m.value, 2)};${m.unit};"$proto"');
    }
    final dir = await getTemporaryDirectory();
    final safe = a.name.replaceAll(RegExp(r'[^A-Za-z0-9ğüşıöçĞÜŞİÖÇ]'), '_');
    final file = File('${dir.path}/olcumler_$safe.csv');
    await file.writeAsString(sb.toString());
    if (!mounted) return;
      await shareFile(context, file.path, text: '${a.name} ölçümleri');
  }

  @override
  Widget build(BuildContext context) {
    final a = AppState.I.current;
    final type = types[tab];
    // Grafik için eskiden yeniye sırala.
    final chart = items.reversed.map<double?>((m) => m.value).toList();
    String? trend;
    if (items.length >= 2) {
      final diff = items.first.value - items[1].value;
      final better = lowerIsBetter(type) ? diff < 0 : diff > 0;
      final d = typeDigits(type);
      trend = '${diff >= 0 ? '+' : '−'}${fmt(diff.abs(), d)} ${items.first.unit} (önceki ölçüme göre)';
      if (diff == 0) trend = 'Önceki ölçümle aynı';
      return _body(a, type, chart, trend, better);
    }
    return _body(a, type, chart, null, true);
  }

  Widget _body(Athlete? a, String type, List<double?> chart, String? trend, bool better) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gelişim'),
        actions: [
          IconButton(
            tooltip: 'CSV olarak paylaş',
            onPressed: a == null ? null : _export,
            icon: const Icon(Icons.ios_share),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            Text(a == null ? '' : a.name, style: const TextStyle(color: C.muted)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (var i = 0; i < types.length; i++)
                  ChoiceChip(
                    label: Text(kTypeNames[types[i]] ?? types[i]),
                    selected: tab == i,
                    showCheckmark: false,
                    onSelected: (_) {
                      setState(() {
                        tab = i;
                        variant = null;
                      });
                      _load();
                    },
                  ),
              ],
            ),
            if (variants.length > 1) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  for (final v in variants)
                    ChoiceChip(
                      label: Text(v),
                      selected: v == variant,
                      showCheckmark: false,
                      onSelected: (_) {
                        setState(() => variant = v);
                        _load();
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            AppCard(
              child: items.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: Text('Bu test için ölçüm yok.', style: TextStyle(color: C.muted))),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(kTypeNames[type] ?? type,
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                            const Spacer(),
                            if (trend != null)
                              Flexible(
                                child: Text(
                                  trend,
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: better ? C.lime : C.orange,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 140,
                          child: chart.length < 2
                              ? const Center(child: Text('Grafik için en az 2 ölçüm gerekir.',
                                  style: TextStyle(color: C.muted, fontSize: 12)))
                              : CustomPaint(
                                  size: const Size(double.infinity, 140),
                                  painter: SeriesChartPainter(
                                    series: [chart],
                                    colors: const [C.orange],
                                    dots: true,
                                  ),
                                ),
                        ),
                      ],
                    ),
            ),
            if (referencesFor(type, variant ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              ReferenceCard(type: type, variant: variant ?? ''),
            ],
            const SectionLabel('Ölçümler'),
            for (final m in items)
              Dismissible(
                key: ValueKey(m.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(color: C.orange, borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.delete, color: C.bg),
                ),
                confirmDismiss: (_) async {
                  return await showDialog<bool>(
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
                },
                onDismissed: (_) async {
                  setState(() => items = items.where((x) => x.id != m.id).toList());
                  if (m.id != null) await AppDb.deleteMeasurement(m.id!);
                  _load();
                },
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    onTap: () async {
                      final changed = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(builder: (_) => MeasurementDetailPage(m: m)),
                      );
                      if (changed == true) _load();
                    },
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(fmtDate(m.createdAt), style: const TextStyle(fontSize: 14)),
                              Text(m.protocol.split('|').first.trim(),
                                  style: const TextStyle(fontSize: 11, color: C.muted)),
                            ],
                          ),
                        ),
                        Text(_val(m), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      ],
                    ),
                  ),
                ),
              ),
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Ayrıntı için ölçüme dokunun; silmek için sola kaydırın. Veriler yalnızca bu cihazda tutulur.',
                style: TextStyle(color: C.muted, fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
