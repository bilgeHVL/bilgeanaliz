import 'package:flutter/material.dart';

import '../analysis/training_load.dart';
import '../data/db.dart';
import '../data/models.dart';
import '../state.dart';
import '../theme.dart';
import 'widgets.dart';

String rpeLabel(int v) {
  switch (v) {
    case 0:
      return 'Girilmedi';
    case 1:
      return 'Çok çok kolay';
    case 2:
      return 'Kolay';
    case 3:
      return 'Orta';
    case 4:
      return 'Biraz zor';
    case 5:
      return 'Zor';
    case 6:
      return 'Zor+';
    case 7:
      return 'Çok zor';
    case 8:
      return 'Çok zor+';
    case 9:
      return 'Aşırı zor';
    default:
      return 'Maksimum';
  }
}

const List<String> _wellKeys = ['sleep', 'stress', 'fatigue', 'soreness'];
const List<String> _wellLabels = ['Uyku kalitesi', 'Stres', 'Yorgunluk', 'Kas ağrısı'];

class TrainingEditPage extends StatefulWidget {
  final Training? training; // düzenlenecek kayıt; null ise yeni
  const TrainingEditPage({super.key, this.training});

  @override
  State<TrainingEditPage> createState() => _TrainingEditPageState();
}

class _TrainingEditPageState extends State<TrainingEditPage> {
  DateTime date = DateTime.now();
  int kindIndex = 0;
  final List<ComboMinutes> combos = [];
  double rpe = 0;
  bool addWellness = false;
  final List<double> well = [3, 3, 3, 3];
  final TextEditingController notes = TextEditingController();
  bool saving = false;

  @override
  void initState() {
    super.initState();
    final t = widget.training;
    if (t == null) return;
    date = DateTime.fromMillisecondsSinceEpoch(t.day);
    final k = kTrainingKinds.indexOf(t.kind);
    kindIndex = k < 0 ? 0 : k;
    combos.addAll(t.combos);
    rpe = t.rpe.clamp(0, 10).toDouble();
    notes.text = t.notes;
    addWellness = t.wellness.isNotEmpty;
    for (var i = 0; i < _wellKeys.length; i++) {
      well[i] = (t.wellness[_wellKeys[i]] ?? 3).clamp(1, 5).toDouble();
    }
  }

  @override
  void dispose() {
    notes.dispose();
    super.dispose();
  }

  int get total => combos.fold<int>(0, (sum, c) => sum + c.minutes);

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (d != null) setState(() => date = d);
  }

  Future<void> _addCombo() async {
    final used = combos.map((c) => c.name).toSet();
    final controller = TextEditingController();
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.surface,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Kombinasyon / alıştırma seç', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final name in kComboPresets)
                    if (!used.contains(name))
                      ActionChip(
                        label: Text(name),
                        backgroundColor: C.surface2,
                        side: const BorderSide(color: C.line),
                        onPressed: () => Navigator.pop(ctx, name),
                      ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  hintText: 'Kendi alıştırma adın',
                  filled: true,
                  fillColor: C.surface2,
                  border: OutlineInputBorder(borderSide: BorderSide.none),
                ),
                onSubmitted: (v) {
                  if (v.trim().isNotEmpty) Navigator.pop(ctx, v.trim());
                },
              ),
              const SizedBox(height: 10),
              BigButton(
                label: 'Ekle',
                onPressed: () {
                  final v = controller.text.trim();
                  if (v.isNotEmpty) Navigator.pop(ctx, v);
                },
              ),
            ],
          ),
        );
      },
    );
    // Denetleyici burada kapatılmaz: sayfa kapanış animasyonu onu hâlâ kullanır.
    if (picked != null && !used.contains(picked)) {
      setState(() => combos.add(ComboMinutes(picked, 10)));
    }
  }

  void _step(int index, int delta) {
    final c = combos[index];
    final m = (c.minutes + delta).clamp(5, 600).toInt();
    setState(() => combos[index] = ComboMinutes(c.name, m));
  }

  Future<void> _save() async {
    final a = AppState.I.current;
    if (a?.id == null || combos.isEmpty) return;
    setState(() => saving = true);
    final wellness = <String, int>{};
    if (addWellness) {
      for (var i = 0; i < _wellKeys.length; i++) {
        wellness[_wellKeys[i]] = well[i].round();
      }
    }
    final old = widget.training;
    final t = Training(
      id: old?.id,
      athleteId: old?.athleteId ?? a!.id!,
      day: dayStart(date),
      kind: kTrainingKinds[kindIndex],
      minutes: total,
      rpe: rpe.round(),
      combos: List<ComboMinutes>.from(combos),
      notes: notes.text.trim(),
      wellness: wellness,
      createdAt: old?.createdAt ?? DateTime.now().millisecondsSinceEpoch,
    );
    if (old == null) {
      await AppDb.insertTraining(t);
    } else {
      await AppDb.updateTraining(t);
    }
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final r = rpe.round();
    final load = r * total;
    String two(int n) => n.toString().padLeft(2, '0');
    return Scaffold(
      appBar: AppBar(title: Text(widget.training == null ? 'Antrenman ekle' : 'Antrenmanı düzenle')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            AppCard(
              onTap: _pickDate,
              child: Row(
                children: [
                  const Icon(Icons.calendar_today, size: 18, color: C.orange),
                  const SizedBox(width: 10),
                  Text('${two(date.day)}.${two(date.month)}.${date.year}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const Spacer(),
                  const Text('Değiştir', style: TextStyle(color: C.muted, fontSize: 12)),
                ],
              ),
            ),
            const SectionLabel('Tür'),
            Segmented(
              labels: const ['Masa', 'Fiziksel', 'Maç', 'Turnuva'],
              selected: kindIndex,
              onChanged: (i) => setState(() => kindIndex = i),
            ),
            const SectionLabel('Kombinasyonlar ve süreler'),
            if (combos.isEmpty)
              const AppCard(
                child: Text(
                  'Antrenmanda yaptığınız alıştırmaları ekleyin ve her birine kaç dakika ayırdığınızı girin.',
                  style: TextStyle(color: C.muted, height: 1.4),
                ),
              ),
            for (var i = 0; i < combos.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(combos[i].name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      ),
                      IconButton(
                        onPressed: () => _step(i, -5),
                        icon: const Icon(Icons.remove_circle_outline),
                        color: C.muted,
                      ),
                      SizedBox(
                        width: 56,
                        child: Text('${combos[i].minutes} dk',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      ),
                      IconButton(
                        onPressed: () => _step(i, 5),
                        icon: const Icon(Icons.add_circle_outline),
                        color: C.orange,
                      ),
                      IconButton(
                        onPressed: () => setState(() => combos.removeAt(i)),
                        icon: const Icon(Icons.close, size: 18),
                        color: C.muted,
                      ),
                    ],
                  ),
                ),
              ),
            BigButton(label: 'Kombinasyon ekle', icon: Icons.add, filled: false, onPressed: _addCombo),
            const SizedBox(height: 10),
            AppCard(
              child: Row(
                children: [
                  const Text('Toplam süre', style: TextStyle(color: C.muted)),
                  const Spacer(),
                  Text(fmtDuration(total), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: C.lime)),
                ],
              ),
            ),
            const SectionLabel('Zorluk (RPE, 0–10)'),
            AppCard(
              child: Column(
                children: [
                  Row(
                    children: [
                      Text(r == 0 ? '–' : '$r',
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: C.orange)),
                      const SizedBox(width: 10),
                      Expanded(child: Text(rpeLabel(r), style: const TextStyle(color: C.muted))),
                      if (r > 0) Text('Yük: $load', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                  Slider(
                    value: rpe,
                    min: 0,
                    max: 10,
                    divisions: 10,
                    activeColor: C.orange,
                    inactiveColor: C.line,
                    onChanged: (v) => setState(() => rpe = v),
                  ),
                  const Text(
                    'Antrenmandan sonra "bu seans ne kadar zordu?" sorusunun cevabı. '
                    'Yük = RPE × dakika; haftalık yük takibinde kullanılır.',
                    style: TextStyle(color: C.muted, fontSize: 11, height: 1.4),
                  ),
                ],
              ),
            ),
            const SectionLabel('Günlük form (isteğe bağlı)'),
            AppCard(
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    activeColor: C.lime,
                    title: const Text('Bugünün formunu ekle', style: TextStyle(fontSize: 14)),
                    subtitle: const Text('1 = çok iyi · 5 = çok kötü', style: TextStyle(color: C.muted, fontSize: 11)),
                    value: addWellness,
                    onChanged: (v) => setState(() => addWellness = v),
                  ),
                  if (addWellness)
                    for (var i = 0; i < _wellKeys.length; i++)
                      Row(
                        children: [
                          SizedBox(width: 110, child: Text(_wellLabels[i], style: const TextStyle(fontSize: 13))),
                          Expanded(
                            child: Slider(
                              value: well[i],
                              min: 1,
                              max: 5,
                              divisions: 4,
                              label: well[i].round().toString(),
                              activeColor: C.lime,
                              inactiveColor: C.line,
                              onChanged: (v) => setState(() => well[i] = v),
                            ),
                          ),
                          SizedBox(width: 18, child: Text('${well[i].round()}')),
                        ],
                      ),
                ],
              ),
            ),
            const SectionLabel('Not'),
            TextField(
              controller: notes,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Örn. serviste tutarlılık, bilek ağrısı yok…',
                filled: true,
                fillColor: C.surface,
                border: OutlineInputBorder(borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 20),
            BigButton(
              label: 'Kaydet',
              icon: Icons.check,
              onPressed: (combos.isEmpty || saving) ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}
