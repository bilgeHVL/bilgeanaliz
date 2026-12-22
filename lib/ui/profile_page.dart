import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../analysis/profile.dart';
import '../data/db.dart';
import '../data/models.dart';
import '../state.dart';
import '../theme.dart';
import 'widgets.dart';

/// Performans profili: tüm testlerin güncel durumu, kişisel en iyiler ve hedefler.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  List<TestSummary> tests = [];
  SideCompare? sides;
  bool loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = AppState.I.current?.id;
    if (id == null) return;
    final all = await AppDb.measurements(id);
    final goals = await AppDb.goals(id);
    if (!mounted) return;
    setState(() {
      tests = summarizeTests(all, goals, DateTime.now());
      sides = compareSides(all);
      loaded = true;
    });
  }

  Future<void> _goal(TestSummary t) async {
    final id = AppState.I.current?.id;
    if (id == null) return;
    final d = typeDigits(t.last.type);
    final ctl = TextEditingController(text: t.goal == null ? '' : fmt(t.goal!, d));
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hedef: ${t.label}'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          decoration: InputDecoration(
            labelText: 'Hedef değer (${t.last.unit})',
            helperText: 'En iyi: ${fmt(t.best, d)} · ${t.lower ? 'düşük' : 'yüksek'} değer daha iyi',
          ),
        ),
        actions: [
          if (t.goal != null) TextButton(onPressed: () => Navigator.pop(ctx, 'sil'), child: const Text('Hedefi sil')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(ctx, ctl.text), child: const Text('Kaydet')),
        ],
      ),
    );
    if (r == null || !mounted) return;
    final v = double.tryParse(r.trim().replaceAll(',', '.'));
    if (r != 'sil' && v == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Geçerli bir sayı girin.')));
      return;
    }
    await AppDb.setGoal(id, t.key, r == 'sil' ? null : v);
    _load();
  }

  /// Her test türünden en son yapılan grup, en az iki ölçüm varsa.
  List<TestSummary> get _axes {
    final byType = <String, TestSummary>{};
    for (final t in tests) {
      if (t.count < 2 || t.pctOfBest == null) continue;
      final old = byType[t.last.type];
      if (old == null || t.last.createdAt > old.last.createdAt) byType[t.last.type] = t;
    }
    return byType.values.toList();
  }

  Widget _card(TestSummary t) {
    final d = typeDigits(t.last.type);
    final imp = t.improved;
    final pct = t.pctOfGoal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        onTap: () => _goal(t),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(t.label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
                if (imp != null)
                  Icon(imp ? Icons.trending_up : Icons.trending_down, size: 18, color: imp ? C.lime : C.orange),
                const SizedBox(width: 6),
                Text('${fmt(t.last.value, d)} ${t.last.unit}',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'En iyi ${fmt(t.best, d)} · ${t.count} ölçüm · ${t.daysAgo == 0 ? 'bugün' : '${t.daysAgo} gün önce'}'
              '${t.stale ? ' · tekrar zamanı' : ''}',
              style: TextStyle(fontSize: 12, color: t.stale ? C.orange : C.muted),
            ),
            const SizedBox(height: 8),
            if (t.goal == null)
              const Text('Hedef koymak için dokunun', style: TextStyle(fontSize: 12, color: C.muted))
            else ...[
              if (pct != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (pct / 100).clamp(0.0, 1.0).toDouble(),
                    minHeight: 6,
                    color: t.goalReached ? C.lime : C.orange,
                    backgroundColor: C.line,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              Text(
                t.goalReached
                    ? 'Hedefe ulaşıldı (${fmt(t.goal!, d)} ${t.last.unit})'
                    : 'Hedef ${fmt(t.goal!, d)} ${t.last.unit} · kalan ${fmt((t.goal! - t.last.value).abs(), d)}',
                style: TextStyle(fontSize: 12, color: t.goalReached ? C.lime : C.text),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final axes = _axes;
    final s = sides;
    return Scaffold(
      appBar: AppBar(title: const Text('Performans profili')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            Text(AppState.I.current?.name ?? '', style: const TextStyle(color: C.muted)),
            const SizedBox(height: 8),
            if (loaded && tests.isEmpty)
              const AppCard(child: Text('Henüz ölçüm yok.', style: TextStyle(color: C.muted))),
            if (axes.length >= 3)
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Kişisel en iyiye göre güncel durum',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 260,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: RadarPainter(
                          labels: axes.map((t) => kTypeNames[t.last.type] ?? t.last.type).toList(),
                          percents: axes.map((t) => t.pctOfBest!).toList(),
                        ),
                      ),
                    ),
                    const Text(
                      'Dış halka %100: sporcunun kendi en iyi sonucu; merkez %50. '
                      'Başka sporcularla kıyas değildir.',
                      style: TextStyle(fontSize: 11, color: C.muted, height: 1.4),
                    ),
                  ],
                ),
              )
            else if (tests.isNotEmpty)
              const AppCard(
                child: Text('Profil grafiği için en az üç farklı testte ikişer ölçüm gerekir.',
                    style: TextStyle(color: C.muted, fontSize: 12)),
              ),
            if (s != null) ...[
              const SectionLabel('Yana çıkışta sağ / sol'),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: MetricTile(label: 'Sağ', value: '${fmt(s.right, 2)} sn')),
                        const SizedBox(width: 8),
                        Expanded(child: MetricTile(label: 'Sol', value: '${fmt(s.left, 2)} sn')),
                        const SizedBox(width: 8),
                        Expanded(child: MetricTile(label: 'Fark', value: '%${fmt(s.diffPct, 0)}')),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.diffPct < 5
                          ? 'İki taraf birbirine yakın.'
                          : '${s.slower} tarafa çıkış daha yavaş. Komut süresi yaklaşık olduğundan '
                              'birkaç ölçümle doğrulayın.',
                      style: const TextStyle(fontSize: 12, color: C.muted, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
            if (tests.isNotEmpty) const SectionLabel('Testler ve hedefler'),
            for (final t in tests) _card(t),
          ],
        ),
      ),
    );
  }
}

/// Radar grafik: merkez %50, dış halka %100.
class RadarPainter extends CustomPainter {
  final List<String> labels;
  final List<double> percents;
  RadarPainter({required this.labels, required this.percents});

  @override
  void paint(Canvas canvas, Size size) {
    final n = percents.length;
    if (n < 3) return;
    final c = size.center(Offset.zero);
    final r = math.min(size.width, size.height) / 2 - 30;
    Offset at(int i, double k) {
      final a = -math.pi / 2 + 2 * math.pi * i / n;
      return c + Offset(math.cos(a), math.sin(a)) * (r * k);
    }

    Path ring(double Function(int) k) {
      final p = Path();
      for (var i = 0; i < n; i++) {
        final o = at(i, k(i));
        i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
      }
      return p..close();
    }

    final grid = Paint()
      ..color = C.line
      ..style = PaintingStyle.stroke;
    for (final k in const [0.2, 0.4, 0.6, 0.8, 1.0]) {
      canvas.drawPath(ring((_) => k), grid);
    }
    for (var i = 0; i < n; i++) {
      canvas.drawLine(c, at(i, 1), grid);
    }
    final shape = ring((i) => ((percents[i] - 50) / 50).clamp(0.03, 1.0).toDouble());
    canvas.drawPath(shape, Paint()..color = const Color(0x55FF7A2F));
    canvas.drawPath(
      shape,
      Paint()
        ..color = C.orange
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    for (var i = 0; i < n; i++) {
      final tp = TextPainter(
        text: TextSpan(
          text: '${labels[i]}\n%${percents[i].round()}',
          style: const TextStyle(color: C.text, fontSize: 10, fontWeight: FontWeight.w600, height: 1.25),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 90);
      final o = at(i, 1);
      final dir = (o - c) / r;
      final p = o + Offset(dir.dx * (tp.width / 2 + 6), dir.dy * (tp.height / 2 + 4));
      tp.paint(
        canvas,
        Offset(
          (p.dx - tp.width / 2).clamp(0.0, math.max(0.0, size.width - tp.width)).toDouble(),
          p.dy - tp.height / 2,
        ),
      );
    }
  }

  @override
  bool shouldRepaint(covariant RadarPainter old) => true;
}
