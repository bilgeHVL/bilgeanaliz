import 'package:bilge_vision/bilge_vision.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../analysis/gates.dart';
import '../theme.dart';
import 'capture_page.dart';
import 'mark_points_page.dart';
import 'reference_card.dart';
import 'test_common.dart';
import 'widgets.dart';

class SprintPage extends StatefulWidget {
  const SprintPage({super.key});

  @override
  State<SprintPage> createState() => _SprintPageState();
}

class _SprintPageState extends State<SprintPage> {
  VideoPose? video;
  String? path;
  List<double> marks = [0.1, 0.9];
  double meters = 10;
  SprintResult? result;
  String? error;
  bool saved = false;

  Future<void> _record() async {
    final r = await Navigator.push<CaptureResult>(
      context,
      MaterialPageRoute(
        builder: (_) => const CapturePage(
          title: 'Sprint kaydı',
          fps: 120,
          maxSeconds: 10,
          targetDistance: 8,
          maxDistance: 12,
          startLandscape: true,
          hint: 'Telefonu yatay ve dik, parkurun ortasına, yaklaşık 8 m uzağa koyun. İki çizgi de görünmeli. '
              'Sporcu başlangıç çizgisinin 0,5 m gerisinden çıkar.',
        ),
      ),
    );
    if (r != null) await _load(r.path);
  }

  Future<void> _pick() async {
    final x = await ImagePicker().pickVideo(source: ImageSource.gallery);
    if (x != null) await _load(x.path);
  }

  Future<void> _load(String p) async {
    final v = await analyzeWithProgress(context, p);
    if (v == null || !mounted) return;
    setState(() {
      video = v;
      path = p;
      result = null;
    });
    await _mark();
  }

  Future<void> _mark() async {
    final v = video;
    if (v == null) return;
    final m = await Navigator.push<MarkResult>(
      context,
      MaterialPageRoute(
        builder: (_) => MarkPointsPage(
          title: 'Başlangıç ve bitiş',
          help: 'Çizgileri yerdeki başlangıç ve bitiş işaretlerinin üzerine sürükleyin.',
          videoPath: path!,
          duration: v.duration,
          aspect: videoAspect(v),
          labels: const ['Başlangıç', 'Bitiş'],
          initial: marks,
          meters: meters,
        ),
      ),
    );
    if (m == null || !mounted) return;
    final r = analyzeSprint(v.frames, startX: m.xs[0], finishX: m.xs[1]);
    setState(() {
      marks = m.xs;
      meters = m.meters;
      result = r;
      saved = false;
      error = r == null
          ? 'Süre hesaplanamadı. Sporcu iki çizgiyi de görüntüde geçmeli ve çizgiler doğru sırada olmalı.'
          : null;
    });
  }

  Future<void> _save() async {
    final r = result;
    if (r == null) return;
    final ok = await saveMeasurement(context,
        type: 'sprint',
        value: round2(r.total),
        unit: 'sn',
        protocol: 'sprint-v1 | ${fmt(meters, 1)} m | kalça çizgi geçişi | yan çekim',
        details: {'distanceM': meters, 'split5': round2(r.half), 'fps': video?.fps});
    if (ok && mounted) setState(() => saved = true);
  }

  @override
  Widget build(BuildContext context) {
    final r = result;
    return Scaffold(
      appBar: AppBar(title: const Text('10 m sprint')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            const AppCard(
              child: Text(
                'Süre, kalçanın başlangıç çizgisini geçtiği andan bitiş çizgisini geçtiği ana kadar ölçülür. '
                'Kamera parkurun tam ortasında ve dik durmazsa hata artar. Fotosel kadar hassas değildir.',
                style: TextStyle(color: C.muted, fontSize: 12, height: 1.4),
              ),
            ),
            if (error != null) ...[
              const SizedBox(height: 10),
              Text(error!, style: const TextStyle(color: C.orange)),
            ],
            if (r != null) ...[
              const SectionLabel('Sonuç'),
              Row(
                children: [
                  Expanded(child: MetricTile(label: '${fmt(meters, 1)} m', value: '${fmt(r.total, 2)} sn')),
                  const SizedBox(width: 8),
                  Expanded(child: MetricTile(label: 'İlk yarı', value: '${fmt(r.half, 2)} sn')),
                  const SizedBox(width: 8),
                  Expanded(child: MetricTile(label: 'Ort. hız', value: '${fmt(meters / r.total, 2)} m/sn')),
                ],
              ),
              const SizedBox(height: 10),
              BigButton(label: saved ? 'Kaydedildi' : 'Ölçümü kaydet', onPressed: saved ? null : _save),
            ],
            const SizedBox(height: 10),
            if (video != null) ...[
              BigButton(label: 'Çizgileri yeniden tanımla', filled: false, onPressed: _mark),
              const SizedBox(height: 10),
            ],
            BigButton(label: 'Kaydet ve ölç', icon: Icons.videocam, onPressed: _record),
            const SizedBox(height: 10),
            BigButton(label: 'Videodan seç', filled: false, onPressed: _pick),
            const SizedBox(height: 10),
            const ReferenceCard(type: 'sprint'),
          ],
        ),
      ),
    );
  }
}
