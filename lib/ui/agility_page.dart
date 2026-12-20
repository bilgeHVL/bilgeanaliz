import 'dart:async';
import 'dart:convert';

import 'package:bilge_vision/bilge_vision.dart';
import 'package:flutter/material.dart';

import '../analysis/agility.dart';
import '../analysis/standards.dart';
import '../data/db.dart';
import '../data/models.dart';
import '../state.dart';
import '../theme.dart';
import 'capture_page.dart';
import 'agility_demo_page.dart';
import 'widgets.dart';

class AgilityPage extends StatefulWidget {
  const AgilityPage({super.key});

  @override
  State<AgilityPage> createState() => _AgilityPageState();
}

class _AgilityPageState extends State<AgilityPage> {
  static const double window = 15;
  static const double cueAfter = 3;

  bool busy = false;
  double progress = 0;
  String? error;
  AgilityResult? result;
  double fps = 0;
  bool saved = false;
  Timer? timer;

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _record() async {
    final res = await Navigator.push<CaptureResult>(
      context,
      MaterialPageRoute(
        builder: (_) => const CapturePage(
          title: 'Çeviklik kaydı',
          fps: 60,
          cueAfter: cueAfter,
          maxSeconds: window,
          hint: 'İki işaret arası 2,5 m. Sporcuyu önden, ortada ve tam boy çerçeveye alın. '
              'Telefon sabit olsun. "BAŞLA!" sinyalinde 15 sn boyunca işaretler arasında yan adımla gidip gelin. Geniş alan için sağ üstteki simgeyle yatay çekime geçebilirsiniz.',
        ),
      ),
    );
    if (res == null) return;
    setState(() {
      busy = true;
      progress = 0;
      error = null;
      saved = false;
      result = null;
    });
    timer?.cancel();
    timer = Timer.periodic(const Duration(milliseconds: 300), (_) async {
      try {
        final p = await BilgeVision.progress();
        if (mounted) setState(() => progress = p);
      } catch (_) {}
    });
    try {
      final v = await BilgeVision.analyzeVideo(res.path);
      timer?.cancel();
      if (!mounted) return;
      final startT = v.frames.isEmpty ? 0.0 : v.frames.first.t;
      final r = AgilityAnalyzer.analyze(v.frames, cueT: startT + res.cueOffset, window: window);
      setState(() {
        busy = false;
        fps = v.fps;
        result = r;
        if (r == null) error = 'Hareket algılanamadı. Sporcunun tam boy ve net göründüğünden emin olun.';
      });
    } catch (e) {
      timer?.cancel();
      if (!mounted) return;
      setState(() {
        busy = false;
        error = 'Analiz yapılamadı: $e';
      });
    }
  }

  Future<void> _save() async {
    final r = result;
    final a = AppState.I.current;
    if (r == null || a?.id == null) return;
    await AppDb.insertMeasurement(Measurement(
      athleteId: a!.id!,
      type: 'agility',
      value: r.traverses.toDouble(),
      unit: 'geçiş',
      protocol: Standards.agilityProtocol,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      details: jsonEncode({
        'avgTurnSec': double.parse(r.avgTurnSeconds.toStringAsFixed(3)),
        'onsetSec': r.onsetSeconds,
        'asymmetryPct': r.asymmetryPct,
        'windowSec': window,
        'fps': fps,
      }),
    ));
    if (!mounted) return;
    setState(() => saved = true);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ölçüm kaydedildi')));
  }

  @override
  Widget build(BuildContext context) {
    final r = result;
    return Scaffold(
      appBar: AppBar(title: const Text('Ayak çevikliği')),
      body: SafeArea(
        child: busy
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Video analiz ediliyor',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 16),
                      LinearProgressIndicator(value: progress, color: C.orange, backgroundColor: C.line),
                    ],
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  const AppCard(
                    child: Text(
                      'Masa tenisine özel yan adım testi: iki işaret arasında 15 sn boyunca olabildiğince '
                      'hızlı git-gel. Kalça hareketinden geçiş sayısı ve dönüş süresi hesaplanır.',
                      style: TextStyle(color: C.muted, height: 1.4),
                    ),
                  ),
                  const SizedBox(height: 10),
                  BigButton(
                    label: 'Örnek uygulamayı izle (simülasyon)',
                    icon: Icons.play_circle_outline,
                    filled: false,
                    onPressed: () =>
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const AgilityDemoPage())),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(error!, style: const TextStyle(color: C.orange)),
                    ),
                  if (r != null) ...[
                    const SectionLabel('Sonuç'),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text('${r.traverses}',
                                  style: const TextStyle(fontSize: 48, fontWeight: FontWeight.w800)),
                              const SizedBox(width: 6),
                              const Text('geçiş / 15 sn', style: TextStyle(color: C.muted)),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: MetricTile(
                                  label: 'Ort. dönüş süresi',
                                  value: '${fmt(r.avgTurnSeconds, 2)} sn',
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: MetricTile(
                                  label: 'İlk hareket (yakl.)',
                                  value: r.onsetSeconds == null ? '–' : '${fmt(r.onsetSeconds!, 2)} sn',
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: MetricTile(
                                  label: 'Sol/sağ farkı',
                                  value: r.asymmetryPct == null ? '–' : '%${fmt(r.asymmetryPct!, 0)}',
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          const Text('Kalça yatay konumu', style: TextStyle(color: C.muted, fontSize: 12)),
                          const SizedBox(height: 6),
                          SizedBox(
                            height: 110,
                            child: CustomPaint(
                              size: const Size(double.infinity, 110),
                              painter: SeriesChartPainter(
                                series: [r.xs.map<double?>((e) => e).toList()],
                                colors: const [C.lime],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    BigButton(
                      label: saved ? 'Kaydedildi' : 'Ölçümü kaydet',
                      icon: saved ? Icons.check : Icons.save_alt,
                      onPressed: saved ? null : _save,
                    ),
                  ],
                  const SizedBox(height: 16),
                  BigButton(
                    label: r == null ? 'Testi başlat' : 'Yeni test',
                    icon: Icons.videocam,
                    filled: r == null,
                    onPressed: _record,
                  ),
                ],
              ),
      ),
    );
  }
}
