import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../analysis/standards.dart';
import '../data/db.dart';
import '../data/models.dart';
import '../state.dart';
import '../theme.dart';
import 'widgets.dart';

enum _S { idle, waiting, go, tooEarly, between, finished }

class ReactionPage extends StatefulWidget {
  const ReactionPage({super.key});

  @override
  State<ReactionPage> createState() => _ReactionPageState();
}

class _ReactionPageState extends State<ReactionPage> {
  static const int totalTrials = 10;

  _S state = _S.idle;
  final List<int> times = [];
  int falseStarts = 0;
  int lastMs = 0;
  Timer? waitTimer;
  final Stopwatch sw = Stopwatch();
  final math.Random rng = math.Random();
  bool saved = false;

  @override
  void dispose() {
    waitTimer?.cancel();
    super.dispose();
  }

  void _begin() {
    setState(() {
      times.clear();
      falseStarts = 0;
      saved = false;
    });
    _arm();
  }

  void _arm() {
    waitTimer?.cancel();
    setState(() => state = _S.waiting);
    final delay = 1000 + rng.nextInt(3000);
    waitTimer = Timer(Duration(milliseconds: delay), () {
      if (!mounted) return;
      setState(() => state = _S.go);
      // Süre, ekranın renk değiştirdiği kareden itibaren ölçülür.
      SchedulerBinding.instance.addPostFrameCallback((_) {
        sw
          ..reset()
          ..start();
      });
    });
  }

  void _tap() {
    switch (state) {
      case _S.idle:
      case _S.finished:
        _begin();
        break;
      case _S.waiting:
        waitTimer?.cancel();
        HapticFeedback.mediumImpact();
        setState(() {
          falseStarts++;
          state = _S.tooEarly;
        });
        break;
      case _S.tooEarly:
        _arm();
        break;
      case _S.go:
        sw.stop();
        final ms = sw.elapsedMilliseconds;
        setState(() {
          lastMs = ms;
          times.add(ms);
          if (times.length >= totalTrials) {
            state = _S.finished;
          } else {
            state = _S.between;
          }
        });
        if (times.length < totalTrials) {
          Future.delayed(const Duration(milliseconds: 900), () {
            if (mounted && state == _S.between) _arm();
          });
        }
        break;
      case _S.between:
        break;
    }
  }

  double get mean => times.isEmpty ? 0 : times.reduce((a, b) => a + b) / times.length;
  int get best => times.isEmpty ? 0 : times.reduce(math.min);
  double get sd {
    if (times.length < 2) return 0;
    final m = mean;
    var s = 0.0;
    for (final t in times) {
      s += (t - m) * (t - m);
    }
    return math.sqrt(s / (times.length - 1));
  }

  Future<void> _save() async {
    final a = AppState.I.current;
    if (a?.id == null || times.isEmpty) return;
    await AppDb.insertMeasurement(Measurement(
      athleteId: a!.id!,
      type: 'reaction',
      value: mean,
      unit: 'ms',
      protocol: Standards.reactionProtocol,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      details: jsonEncode({
        'trials': times,
        'bestMs': best,
        'sdMs': double.parse(sd.toStringAsFixed(1)),
        'falseStarts': falseStarts,
      }),
    ));
    if (!mounted) return;
    setState(() => saved = true);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ölçüm kaydedildi')));
  }

  @override
  Widget build(BuildContext context) {
    Color circle;
    String text;
    Color textColor = C.bg;
    switch (state) {
      case _S.idle:
        circle = C.surface2;
        textColor = C.text;
        text = times.isEmpty ? 'BAŞLA' : '$lastMs ms';
        break;
      case _S.between:
        circle = C.surface2;
        textColor = C.text;
        text = '$lastMs ms';
        break;
      case _S.waiting:
        circle = C.orange;
        text = 'BEKLE';
        break;
      case _S.go:
        circle = C.lime;
        text = 'ŞİMDİ!';
        break;
      case _S.tooEarly:
        circle = C.surface2;
        textColor = C.orange;
        text = 'ÇOK ERKEN\nDokun, tekrar';
        break;
      case _S.finished:
        circle = C.surface2;
        textColor = C.text;
        text = 'BİTTİ\nTekrar için dokun';
        break;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reaksiyon testi'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 20),
            child: Center(
              child: Text('Deneme ${math.min(times.length + 1, totalTrials)} / $totalTrials',
                  style: const TextStyle(color: C.muted, fontSize: 13)),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Listener(
                  onPointerDown: (_) => _tap(),
                  child: Container(
                    width: 220,
                    height: 220,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: circle,
                      shape: BoxShape.circle,
                      border: Border.all(color: C.line, width: 3),
                    ),
                    child: Text(
                      text,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: textColor),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Daire yeşile dönünce olabildiğince hızlı dokunun. Erken dokunursanız deneme tekrarlanır. '
              'Ölçüm, ekran yenileme hızı (≈8–17 ms) ve dokunma gecikmesi kadar hassastır.',
              style: TextStyle(color: C.muted, fontSize: 12, height: 1.4),
            ),
            if (times.isNotEmpty) ...[
              const SectionLabel('Sonuçlar'),
              AppCard(
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: MetricTile(label: 'Ortalama', value: '${mean.round()} ms')),
                        const SizedBox(width: 8),
                        Expanded(child: MetricTile(label: 'En iyi', value: '$best ms', valueColor: C.lime)),
                        const SizedBox(width: 8),
                        Expanded(child: MetricTile(label: 'Sapma', value: '${sd.round()} ms')),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 80,
                      child: CustomPaint(
                        size: const Size(double.infinity, 80),
                        painter: SeriesChartPainter(
                          series: [times.map<double?>((e) => e.toDouble()).toList()],
                          colors: const [C.orange],
                          dots: true,
                        ),
                      ),
                    ),
                    if (falseStarts > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text('Erken dokunma: $falseStarts',
                            style: const TextStyle(color: C.orange, fontSize: 12)),
                      ),
                  ],
                ),
              ),
            ],
            if (state == _S.finished) ...[
              const SizedBox(height: 16),
              BigButton(
                label: saved ? 'Kaydedildi' : 'Ölçümü kaydet',
                icon: saved ? Icons.check : Icons.save_alt,
                onPressed: saved ? null : _save,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
