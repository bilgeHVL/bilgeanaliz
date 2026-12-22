import 'dart:async';

import 'package:bilge_vision/bilge_vision.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../analysis/shuttle.dart';
import '../state.dart';
import '../theme.dart';
import 'reference_card.dart';
import 'test_common.dart';
import 'widgets.dart';

/// 20 m mekik koşusu: sesli tempo, sporcu bırakınca sonuç.
class ShuttlePage extends StatefulWidget {
  const ShuttlePage({super.key});

  @override
  State<ShuttlePage> createState() => _ShuttlePageState();
}

class _ShuttlePageState extends State<ShuttlePage> with WidgetsBindingObserver {
  final FlutterTts tts = FlutterTts();
  final Stopwatch sw = Stopwatch();
  Timer? timer;
  bool running = false;
  bool finished = false;
  bool saved = false;
  String? warning;
  int level = 1;
  int inLevel = 0; // bu seviyede tamamlanan koşu
  int total = 0; // toplam tamamlanan koşu
  double nextBeep = 0;
  static const double countdown = 5;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    setupVoice(tts);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    tts.stop();
    BilgeVision.keepAwake(false);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (running && state == AppLifecycleState.paused) {
      _stop();
      setState(() => warning = 'Uygulama arka plana alındı; tempo bozulduğu için test durduruldu.');
    }
  }

  void _start() {
    BilgeVision.keepAwake(true);
    sw
      ..reset()
      ..start();
    setState(() {
      running = true;
      finished = false;
      saved = false;
      warning = null;
      level = 1;
      inLevel = 0;
      total = 0;
      nextBeep = countdown;
    });
    tts.speak('Hazır olun');
    var started = false;
    timer = Timer.periodic(const Duration(milliseconds: 20), (_) {
      final t = sw.elapsedMicroseconds / 1e6;
      if (t < nextBeep) {
        if (!started && mounted) setState(() {});
        return;
      }
      if (!started) {
        started = true;
        tts.speak('Başla');
      } else {
        total++;
        inLevel++;
        if (inLevel >= Shuttle.shuttlesIn(level)) {
          level++;
          inLevel = 0;
          tts.speak('Seviye $level');
        } else {
          tts.speak('Dön');
        }
      }
      // Birikimli hedef zaman: zamanlayıcı gecikmesi temposu kaydırmaz.
      nextBeep += Shuttle.interval(level);
      if (mounted) setState(() {});
    });
  }

  void _stop() {
    timer?.cancel();
    sw.stop();
    tts.stop();
    BilgeVision.keepAwake(false);
    setState(() {
      running = false;
      finished = total > 0;
    });
  }

  int? get _age {
    final y = AppState.I.current?.birthYear;
    return y == null ? null : DateTime.now().year - y;
  }

  Future<void> _save() async {
    final ok = await saveMeasurement(context,
        type: 'shuttle',
        value: level.toDouble(),
        unit: 'seviye',
        protocol: 'shuttle-v1 | Léger 20 m | 8,5 km/sa, +0,5 / dk',
        details: {
          'level': level,
          'speedKmh': Shuttle.speedKmh(level),
          'distanceM': total * 20,
          'vo2max': double.parse(Shuttle.vo2max(level, _age).toStringAsFixed(1)),
        });
    if (ok && mounted) setState(() => saved = true);
  }

  @override
  Widget build(BuildContext context) {
    final t = sw.elapsedMicroseconds / 1e6;
    return Scaffold(
      appBar: AppBar(title: const Text('20 m mekik koşusu')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            const AppCard(
              child: Text(
                '20 m arayla iki çizgi. Her sesli komutta karşı çizgiye varmış olun. Sporcu tempoya iki kez üst '
                'üste yetişemezse "Sporcu bıraktı" düğmesine basın. Telefonun sesini açın.',
                style: TextStyle(color: C.muted, fontSize: 12, height: 1.4),
              ),
            ),
            if (warning != null) ...[
              const SizedBox(height: 10),
              Text(warning!, style: const TextStyle(color: C.orange)),
            ],
            const SizedBox(height: 16),
            if (running && t < countdown)
              Center(
                child: Text('${(countdown - t).ceil()}',
                    style: const TextStyle(fontSize: 80, fontWeight: FontWeight.w900)),
              )
            else if (running || finished) ...[
              Row(
                children: [
                  Expanded(child: MetricTile(label: 'Seviye', value: '$level')),
                  const SizedBox(width: 8),
                  Expanded(child: MetricTile(label: 'Mesafe', value: '${total * 20} m')),
                  const SizedBox(width: 8),
                  Expanded(child: MetricTile(label: 'Hız', value: '${fmt(Shuttle.speedKmh(level), 1)} km/sa')),
                ],
              ),
              if (finished) ...[
                const SizedBox(height: 8),
                Text('Tahmini VO2max: ${fmt(Shuttle.vo2max(level, _age), 1)} ml/kg/dk (Léger 1988 denklemi)',
                    style: const TextStyle(fontSize: 12, color: C.muted)),
                const SizedBox(height: 10),
                BigButton(label: saved ? 'Kaydedildi' : 'Ölçümü kaydet', onPressed: saved ? null : _save),
              ],
            ],
            const SizedBox(height: 14),
            BigButton(
              label: running ? 'Sporcu bıraktı' : 'Testi başlat',
              icon: running ? Icons.stop : Icons.play_arrow,
              onPressed: running ? _stop : _start,
            ),
            const SizedBox(height: 10),
            const ReferenceCard(type: 'shuttle'),
          ],
        ),
      ),
    );
  }
}
