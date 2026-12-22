import 'dart:math' as math;

import 'package:bilge_vision/bilge_vision.dart';
import 'package:flutter/material.dart';

import '../analysis/gates.dart';
import '../theme.dart';
import 'capture_page.dart';
import 'mark_points_page.dart';
import 'reference_card.dart';
import 'test_common.dart';
import 'widgets.dart';

class LateralPage extends StatefulWidget {
  const LateralPage({super.key});

  @override
  State<LateralPage> createState() => _LateralPageState();
}

class _LateralPageState extends State<LateralPage> {
  VideoPose? video;
  CaptureResult? clip;
  List<double> marks = [0.08, 0.92];
  double meters = 10;
  LateralResult? result;
  String? error;
  bool saved = false;

  Future<void> _record() async {
    final r = await Navigator.push<CaptureResult>(
      context,
      MaterialPageRoute(
        builder: (_) => const CapturePage(
          title: 'Yana çıkış kaydı',
          fps: 60,
          cueAfter: 3,
          maxSeconds: 6,
          randomDirection: true,
          targetDistance: 8,
          maxDistance: 12,
          startLandscape: true,
          hint: 'Sporcu iki hedefin tam ortasında, yüzü kameraya dönük bekler. Sesli "Sağ" ya da "Sol" '
              'komutunda o yöndeki hedefe koşup geçer. Telefon yatay, yaklaşık 8 m uzakta; sesi açın.',
        ),
      ),
    );
    if (r == null || !mounted) return;
    final v = await analyzeWithProgress(context, r.path);
    if (v == null || !mounted) return;
    setState(() {
      video = v;
      clip = r;
      result = null;
    });
    await _mark();
  }

  Future<void> _mark() async {
    final v = video;
    final c = clip;
    if (v == null || c == null) return;
    final m = await Navigator.push<MarkResult>(
      context,
      MaterialPageRoute(
        builder: (_) => MarkPointsPage(
          title: 'İki hedefi tanımlayın',
          help: 'Çizgileri yerdeki iki hedefin üzerine sürükleyin; aradaki toplam mesafeyi yazın (standart 10 m).',
          videoPath: c.path,
          duration: v.duration,
          aspect: videoAspect(v),
          labels: const ['Hedef 1', 'Hedef 2'],
          initial: marks,
          meters: meters,
        ),
      ),
    );
    if (m == null || !mounted) return;
    // Sporcu kameraya dönük: onun sağı görüntünün solu.
    final target = c.direction == 'Sağ' ? math.min(m.xs[0], m.xs[1]) : math.max(m.xs[0], m.xs[1]);
    final cueT = (v.frames.isEmpty ? 0.0 : v.frames.first.t) + c.cueOffset;
    var r = analyzeLateral(v.frames, cueT: cueT, targetX: target);
    String? err;
    if (r == null) {
      err = 'Hesaplanamadı. Sporcu komut anında görünür olmalı ve hedef çizgisini geçmeli.';
    } else if (r.reaction < 0.1) {
      err = 'Erken çıkış: sporcu komuttan önce hareket etmiş. Testi tekrarlayın.';
      r = null;
    }
    setState(() {
      marks = m.xs;
      meters = m.meters;
      result = r;
      error = err;
      saved = false;
    });
  }

  Future<void> _save() async {
    final r = result;
    if (r == null) return;
    final half = meters / 2;
    final ok = await saveMeasurement(context,
        type: 'lateral',
        value: round2(r.total),
        unit: 'sn',
        protocol: 'lateral-v1 | ${fmt(half, 1)} m | sesli yön komutu | ön çekim',
        details: {
          'distanceM': half,
          'direction': clip?.direction,
          'reactionSec': round2(r.reaction),
          'movementSec': round2(r.movement),
        });
    if (ok && mounted) setState(() => saved = true);
  }

  @override
  Widget build(BuildContext context) {
    final r = result;
    return Scaffold(
      appBar: AppBar(title: const Text('5 m yana çıkış')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            const AppCard(
              child: Text(
                'Ortadan 5 m sağdaki ve soldaki hedefe çıkış. "Hareket" süresi videodan ölçülür; "tepki" süresi '
                'sesin gecikmesi yüzünden yaklaşıktır (yaklaşık ±0,2 sn).',
                style: TextStyle(color: C.muted, fontSize: 12, height: 1.4),
              ),
            ),
            if (error != null) ...[
              const SizedBox(height: 10),
              Text(error!, style: const TextStyle(color: C.orange)),
            ],
            if (r != null) ...[
              SectionLabel('Sonuç · ${clip?.direction}'),
              Row(
                children: [
                  Expanded(child: MetricTile(label: 'Toplam', value: '${fmt(r.total, 2)} sn')),
                  const SizedBox(width: 8),
                  Expanded(child: MetricTile(label: 'Tepki (yakl.)', value: '${fmt(r.reaction, 2)} sn')),
                  const SizedBox(width: 8),
                  Expanded(child: MetricTile(label: 'Hareket', value: '${fmt(r.movement, 2)} sn')),
                ],
              ),
              const SizedBox(height: 10),
              BigButton(label: saved ? 'Kaydedildi' : 'Ölçümü kaydet', onPressed: saved ? null : _save),
            ],
            const SizedBox(height: 10),
            if (video != null) ...[
              BigButton(label: 'Hedefleri yeniden tanımla', filled: false, onPressed: _mark),
              const SizedBox(height: 10),
            ],
            BigButton(label: 'Testi başlat', icon: Icons.videocam, onPressed: _record),
            const SizedBox(height: 10),
            const ReferenceCard(type: 'lateral'),
          ],
        ),
      ),
    );
  }
}
