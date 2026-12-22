import 'package:bilge_vision/bilge_vision.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../theme.dart';
import 'capture_page.dart';
import 'mark_points_page.dart';
import 'reference_card.dart';
import 'test_common.dart';
import 'widgets.dart';

class LongJumpPage extends StatefulWidget {
  const LongJumpPage({super.key});

  @override
  State<LongJumpPage> createState() => _LongJumpPageState();
}

class _LongJumpPageState extends State<LongJumpPage> {
  final TextEditingController tape = TextEditingController();
  VideoPose? video;
  String? path;
  List<double> marks = [0.2, 0.4, 0.25, 0.75];
  double calib = 1;
  double? distance;
  bool fromVideo = true;
  bool saved = false;

  @override
  void dispose() {
    tape.dispose();
    super.dispose();
  }

  Future<void> _record() async {
    final r = await Navigator.push<CaptureResult>(
      context,
      MaterialPageRoute(
        builder: (_) => const CapturePage(
          title: 'Uzun atlama kaydı',
          fps: 60,
          maxSeconds: 8,
          targetDistance: 4,
          startLandscape: true,
          hint: 'Yandan, yatay çekin. Atlama hattının üzerine aralığı bilinen iki işaret koyun (örneğin 1 m).',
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
      distance = null;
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
          title: 'Ölçek ve atlama',
          help: 'İniş karesini kaydırıcıyla seçin. İlk iki çizgi: aralığı bilinen işaretler. '
              'Üçüncü: başlangıç çizgisi. Dördüncü: iniş topuğu (geridekisi).',
          videoPath: path!,
          duration: v.duration,
          aspect: videoAspect(v),
          labels: const ['İşaret 1', 'İşaret 2', 'Başlangıç', 'İniş topuğu'],
          initial: marks,
          meters: calib,
          initialTime: v.duration * 0.7,
        ),
      ),
    );
    if (m == null || !mounted) return;
    final base = (m.xs[1] - m.xs[0]).abs();
    if (base < 0.02) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('İki ölçek işareti üst üste; çizgileri gerçek işaretlere taşıyın.')));
    }
    setState(() {
      marks = m.xs;
      calib = m.meters;
      saved = false;
      fromVideo = true;
      distance = base < 0.02 ? null : (m.xs[3] - m.xs[2]).abs() / base * m.meters;
    });
  }

  void _manual() {
    final v = double.tryParse(tape.text.trim().replaceAll(',', '.'));
    setState(() {
      distance = (v == null || v <= 0 || v > 4) ? null : v;
      fromVideo = false;
      saved = false;
    });
  }

  Future<void> _save() async {
    final d = distance;
    if (d == null) return;
    final ok = await saveMeasurement(context,
        type: 'longjump',
        value: round2(d),
        unit: 'm',
        protocol: 'longjump-v1 | durarak | ${fromVideo ? 'videodan' : 'şerit metre'}',
        details: {'source': fromVideo ? 'videodan' : 'şerit metre'});
    if (ok && mounted) setState(() => saved = true);
  }

  @override
  Widget build(BuildContext context) {
    final d = distance;
    return Scaffold(
      appBar: AppBar(title: const Text('Durarak uzun atlama')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            const AppCard(
              child: Text(
                'Ayaklar bitişik, başlangıç çizgisinin gerisinden ileri sıçrayın. En güvenilir ölçüm şerit metredir; '
                'videodan ölçümde kamera atlama hattına dik olmalı.',
                style: TextStyle(color: C.muted, fontSize: 12, height: 1.4),
              ),
            ),
            // Koşullu bölümlerin üstünde durur; altta olsaydı ilk rakamda yeri değişip klavye kapanırdı.
            const SizedBox(height: 8),
            TextField(
              controller: tape,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Şerit metre sonucu (m), örn. 1,85'),
              onChanged: (_) => _manual(),
            ),
            if (d != null) ...[
              const SectionLabel('Sonuç'),
              MetricTile(label: 'Mesafe', value: '${fmt(d, 2)} m'),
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
            const ReferenceCard(type: 'longjump'),
          ],
        ),
      ),
    );
  }
}
