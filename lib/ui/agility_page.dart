import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:bilge_vision/bilge_vision.dart';
import 'package:flutter/material.dart';

import '../analysis/agility.dart';
import '../analysis/distance.dart';
import '../analysis/gates.dart';
import '../data/db.dart';
import '../data/models.dart';
import '../state.dart';
import '../theme.dart';
import 'capture_page.dart';
import 'distance_guide.dart';
import 'mark_points_page.dart';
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
  VideoPose? video;
  String? videoPath;
  double cueT = 0;
  List<double> marks = [0.2, 0.8];
  double widthM = 2.5;
  double fps = 0;
  bool saved = false;
  double? estDistance;
  double? targetDistance;
  Timer? timer;

  @override
  void dispose() {
    timer?.cancel();
    if (busy) BilgeVision.cancel();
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
          targetDistance: 4.0,
          hint: 'Yere iki işaret koyun (öneri 2,5 m); kayıttan sonra bunları video üzerinde işaretlersiniz. Sporcuyu önden, ortada ve tam boy çerçeveye alın. '
              'Telefon dik ve sabit olsun. Sporcu geri sayımda dik dursun. Sesli "Başla" komutunda 15 sn boyunca işaretler arasında yan adımla gidip gelin. Geniş alan için sağ üstteki simgeyle yatay çekime geçebilirsiniz.',
        ),
      ),
    );
    if (res == null || !mounted) return;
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
      final h = AppState.I.current?.heightCm;
      setState(() {
        busy = false;
        video = v;
        videoPath = res.path;
        cueT = (v.frames.isEmpty ? 0.0 : v.frames.first.t) + res.cueOffset;
        fps = v.fps;
        targetDistance = res.distanceM;
        estDistance = h == null ? null : Distance.estimate(v, fovDeg: res.fov, heightCm: h);
      });
      await _mark();
    } catch (e) {
      timer?.cancel();
      if (!mounted) return;
      setState(() {
        busy = false;
        error = e is AnalysisCancelled ? null : 'Analiz yapılamadı: $e';
      });
    }
  }

  /// Kullanıcı iki noktayı karede işaretler; sonuç bu noktalara göre hesaplanır.
  Future<void> _mark() async {
    final v = video;
    final path = videoPath;
    if (v == null || path == null) return;
    final m = await Navigator.push<MarkResult>(
      context,
      MaterialPageRoute(
        builder: (_) => MarkPointsPage(
          title: 'İki noktayı tanımlayın',
          help: 'Çizgileri yerdeki iki işaretin üzerine sürükleyin ve aralarındaki mesafeyi yazın.',
          videoPath: path,
          duration: v.duration,
          aspect: (v.width > 0 && v.height > 0) ? v.width / v.height : 9 / 16,
          labels: const ['Nokta 1', 'Nokta 2'],
          initial: marks,
          meters: widthM,
          initialTime: cueT,
        ),
      ),
    );
    if (m == null || !mounted) return;
    final left = math.min(m.xs[0], m.xs[1]);
    final right = math.max(m.xs[0], m.xs[1]);
    // Ayak işarete değdiğinde kalça yaklaşık 0,35 m içeride kalır.
    final zone = (0.35 / m.meters).clamp(0.1, 0.3).toDouble();
    final c = countTraverses(v.frames, leftX: left, rightX: right, from: cueT, window: window, zone: zone);
    final base = AgilityAnalyzer.analyze(v.frames, cueT: cueT, window: window);
    setState(() {
      marks = [m.xs[0], m.xs[1]];
      widthM = m.meters;
      saved = false;
      if (c == null || base == null) {
        result = null;
        error = 'Sonuç hesaplanamadı. İki noktayı birbirinden ayırın; sporcunun net göründüğünden emin olun.';
      } else {
        error = null;
        result = AgilityResult(
          traverses: c.traverses,
          avgTurnSeconds: c.avgTurnSeconds,
          onsetSeconds: base.onsetSeconds,
          asymmetryPct: c.asymmetryPct,
          times: base.times,
          xs: base.xs,
        );
      }
    });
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
      protocol: 'agility-v2 | 15 sn yan adım | işaretler ${fmt(widthM, 1)} m (kullanıcı tanımlı) | ön çekim',
      createdAt: DateTime.now().millisecondsSinceEpoch,
      details: jsonEncode({
        'avgTurnSec': double.parse(r.avgTurnSeconds.toStringAsFixed(3)),
        'onsetSec': r.onsetSeconds,
        'asymmetryPct': r.asymmetryPct,
        'windowSec': window,
        'widthM': widthM,
        'fps': fps,
        'distanceM': estDistance == null ? null : double.parse(estDistance!.toStringAsFixed(2)),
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
                      const SizedBox(height: 16),
                      const TextButton(onPressed: BilgeVision.cancel, child: Text('İptal')),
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
                  if (video != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: BigButton(
                        label: 'İki noktayı yeniden tanımla (${fmt(widthM, 1)} m)',
                        icon: Icons.tune,
                        filled: false,
                        onPressed: _mark,
                      ),
                    ),
                  if (r != null) ...[
                    const SectionLabel('Sonuç'),
                    AppCard(child: DistanceCheckText(estimated: estDistance, target: targetDistance)),
                    const SizedBox(height: 8),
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
                                  label: 'Yön farkı',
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
