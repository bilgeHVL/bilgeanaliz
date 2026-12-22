import 'package:flutter/material.dart';

import '../analysis/training_load.dart';
import '../data/db.dart';
import '../data/models.dart';
import '../state.dart';
import '../theme.dart';
import 'training_edit_page.dart';
import 'widgets.dart';

class TrainingPage extends StatefulWidget {
  const TrainingPage({super.key});

  @override
  State<TrainingPage> createState() => _TrainingPageState();
}

class _TrainingPageState extends State<TrainingPage> {
  List<Training> items = [];
  bool loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final a = AppState.I.current;
    if (a?.id == null) return;
    final list = await AppDb.trainings(a!.id!);
    if (!mounted) return;
    setState(() {
      items = list;
      loaded = true;
    });
  }

  Future<void> _edit([Training? t]) async {
    final ok =
        await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => TrainingEditPage(training: t)));
    if (ok == true) _load();
  }

  String _dayLabel(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int n) => n.toString().padLeft(2, '0');
    const names = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
    return '${two(d.day)}.${two(d.month)}.${d.year} ${names[d.weekday - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = dayStart(now);
    final summary = summarizeLoad(items, today);
    final weeks = weeklyBuckets(items, now.millisecondsSinceEpoch, weeks: 8);
    final since30 = DateTime(now.year, now.month, now.day - 29).millisecondsSinceEpoch;
    final combos = comboTotals(items.where((t) => t.day >= since30));
    final comboMax = combos.isEmpty ? 1 : combos.first.minutes;
    String wl(WeekBucket b) {
      final d = DateTime.fromMillisecondsSinceEpoch(b.start);
      return '${d.day}/${d.month}';
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Antrenman günlüğü')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _edit,
        backgroundColor: C.orange,
        foregroundColor: C.bg,
        icon: const Icon(Icons.add),
        label: const Text('Antrenman ekle'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
          children: [
            Text(AppState.I.current?.name ?? '', style: const TextStyle(color: C.muted)),
            const SizedBox(height: 8),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Son 7 gün', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: MetricTile(label: 'Süre', value: fmtDuration(summary.minutes))),
                      const SizedBox(width: 8),
                      Expanded(child: MetricTile(label: 'Seans', value: '${summary.sessions}')),
                      const SizedBox(width: 8),
                      Expanded(child: MetricTile(label: 'Yük', value: summary.load.round().toString(), valueColor: C.orange)),
                    ],
                  ),
                  if (summary.acwr != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Akut/kronik yük oranı: ${fmt(summary.acwr!, 2)} · ${acwrComment(summary.acwr!)}',
                      style: const TextStyle(fontSize: 12, color: C.lime, height: 1.35),
                    ),
                  ],
                  if (summary.monotony != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Monotoni ${fmt(summary.monotony!, 1)} · Zorlanma ${summary.strain!.round()}',
                        style: const TextStyle(fontSize: 12, color: C.muted),
                      ),
                    ),
                ],
              ),
            ),
            const SectionLabel('Haftalık süre (dk)'),
            AppCard(
              child: SizedBox(
                height: 130,
                child: CustomPaint(
                  size: const Size(double.infinity, 130),
                  painter: BarsPainter(
                    values: weeks.map((b) => b.minutes.toDouble()).toList(),
                    labels: weeks.map(wl).toList(),
                  ),
                ),
              ),
            ),
            const SectionLabel('Son 30 gün: kombinasyonlar'),
            AppCard(
              child: combos.isEmpty
                  ? const Text('Henüz kayıt yok.', style: TextStyle(color: C.muted))
                  : Column(
                      children: [
                        for (final c in combos)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(child: Text(c.name, style: const TextStyle(fontSize: 13))),
                                    Text(fmtDuration(c.minutes),
                                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: c.minutes / comboMax,
                                    minHeight: 6,
                                    color: C.orange,
                                    backgroundColor: C.line,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
            const SectionLabel('Kayıtlar'),
            if (loaded && items.isEmpty)
              const AppCard(child: Text('Henüz antrenman kaydı yok.', style: TextStyle(color: C.muted))),
            for (final t in items)
              Dismissible(
                key: ValueKey('t${t.id}'),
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
                      title: const Text('Kayıt silinsin mi?'),
                      content: const Text('Bu işlem geri alınamaz.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
                        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sil')),
                      ],
                    ),
                  );
                },
                onDismissed: (_) async {
                  setState(() => items = items.where((x) => x.id != t.id).toList());
                  if (t.id != null) await AppDb.deleteTraining(t.id!);
                  _load();
                },
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    onTap: () => _edit(t),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text('${_dayLabel(t.day)} · ${t.kind}',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                            ),
                            Text(fmtDuration(t.minutes),
                                style: const TextStyle(fontWeight: FontWeight.w800, color: C.lime)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        for (final c in t.combos)
                          Text('• ${c.name} — ${c.minutes} dk', style: const TextStyle(fontSize: 12, color: C.muted)),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 12,
                          children: [
                            if (t.rpe > 0)
                              Text('RPE ${t.rpe} · yük ${t.load.round()}',
                                  style: const TextStyle(fontSize: 12, color: C.orange)),
                            if (t.hooper != null)
                              Text('Hooper ${t.hooper}', style: const TextStyle(fontSize: 12, color: C.muted)),
                          ],
                        ),
                        if (t.notes.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(t.notes, style: const TextStyle(fontSize: 12, height: 1.35)),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Düzenlemek için kayda dokunun, silmek için sola kaydırın. Yük, ACWR ve monotoni göstergeleri takım sporlarında kullanılan '
                'oturum-RPE yöntemidir; yol gösterici niteliktedir.',
                style: TextStyle(color: C.muted, fontSize: 11, height: 1.4),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
