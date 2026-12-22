import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:bilge_vision/bilge_vision.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../analysis/distance.dart';
import '../analysis/jump.dart';
import '../analysis/standards.dart';
import '../data/db.dart';
import '../data/models.dart';
import '../state.dart';
import '../theme.dart';
import 'capture_page.dart';
import 'distance_guide.dart';
import 'jump_guide_page.dart';
import 'reference_card.dart';
import 'widgets.dart';

enum _Phase { intro, analyzing, result }

class JumpPage extends StatefulWidget {
  const JumpPage({super.key});

  @override
  State<JumpPage> createState() => _JumpPageState();
}

class _JumpPageState extends State<JumpPage> {
  _Phase phase = _Phase.intro;
  int typeIndex = 0; // 0 CMJ, 1 SJ, 2 Kollu
  double progress = 0;
  String? error;
  String? videoPath;
  VideoPose? pose;
  List<JumpAttempt> attempts = [];
  int selected = 0;
  double takeoffT = 0;
  double landingT = 0;
  Uint8List? takeoffImg;
  Uint8List? landingImg;
  Timer? timer;
  int loadToken = 0;
  bool saved = false;
  double? estDistance; // kayıttan tahmin edilen çekim mesafesi
  double? targetDistance;

  static const List<String> typeNames = ['CMJ', 'SJ', 'Kollu'];

  @override
  void dispose() {
    timer?.cancel();
    if (phase == _Phase.analyzing) BilgeVision.cancel();
    super.dispose();
  }

  double get frameStep {
    final f = pose?.fps ?? 0;
    return 1.0 / (f > 0 ? f : 30);
  }

  Future<void> _record() async {
    final res = await Navigator.push<CaptureResult>(
      context,
      MaterialPageRoute(
        builder: (_) => const CapturePage(
          title: 'Sıçrama kaydı',
          fps: 240,
          maxSeconds: 8,
          targetDistance: 3.0,
          hint: 'Telefonu sabitleyin, sporcuyu başından ayağına tam boy ve yandan çerçeveye alın. '
              '1–3 sıçrama yapın. Geniş alan için sağ üstteki simgeyle yatay çekime geçebilirsiniz.',
        ),
      ),
    );
    if (res != null) await _analyze(res.path, fov: res.fov, target: res.distanceM);
  }

  Future<void> _pick() async {
    final x = await ImagePicker().pickVideo(source: ImageSource.gallery);
    if (x != null) await _analyze(x.path);
  }

  Future<void> _analyze(String path, {double fov = 0, double? target}) async {
    setState(() {
      phase = _Phase.analyzing;
      progress = 0;
      error = null;
      saved = false;
    });
    timer?.cancel();
    timer = Timer.periodic(const Duration(milliseconds: 300), (_) async {
      try {
        final p = await BilgeVision.progress();
        if (mounted) setState(() => progress = p);
      } catch (_) {}
    });
    try {
      final vp = await BilgeVision.analyzeVideo(path);
      timer?.cancel();
      if (!mounted) return;
      final found = JumpDetector.detect(vp.frames);
      final h = AppState.I.current?.heightCm;
      setState(() {
        targetDistance = target;
        estDistance = h == null ? null : Distance.estimate(vp, fovDeg: fov, heightCm: h);
        videoPath = path;
        takeoffImg = null;
        landingImg = null;
        pose = vp;
        attempts = found;
        selected = 0;
        phase = _Phase.result;
        if (found.isNotEmpty) {
          takeoffT = found[0].takeoff;
          landingT = found[0].landing;
        }
      });
      if (found.isNotEmpty) _loadFrames();
    } catch (e) {
      timer?.cancel();
      if (!mounted) return;
      setState(() {
        error = e is AnalysisCancelled ? null : 'Analiz yapılamadı: $e';
        phase = _Phase.intro;
      });
    }
  }

  Future<void> _loadFrames() async {
    final path = videoPath;
    if (path == null) return;
    final token = ++loadToken;
    try {
      final a = await BilgeVision.frameAt(path, takeoffT, maxSize: 700);
      final b = await BilgeVision.frameAt(path, landingT, maxSize: 700);
      if (!mounted || token != loadToken) return;
      setState(() {
        takeoffImg = a;
        landingImg = b;
      });
    } catch (_) {}
  }

  void _select(int i) {
    setState(() {
      selected = i;
      takeoffT = attempts[i].takeoff;
      landingT = attempts[i].landing;
      saved = false;
    });
    _loadFrames();
  }

  void _shift(bool isTakeoff, int frames) {
    setState(() {
      if (isTakeoff) {
        takeoffT = math.max(0, takeoffT + frames * frameStep);
      } else {
        landingT = math.max(0, landingT + frames * frameStep);
      }
      saved = false;
    });
    _loadFrames();
  }

  double get flight => landingT - takeoffT;

  Future<void> _save() async {
    final a = AppState.I.current;
    if (a?.id == null || flight <= 0) return;
    final h = heightFromFlight(flight);
    await AppDb.insertMeasurement(Measurement(
      athleteId: a!.id!,
      type: 'jump',
      value: h,
      unit: 'cm',
      protocol: '${Standards.jumpProtocol} | ${typeNames[typeIndex]}',
      createdAt: DateTime.now().millisecondsSinceEpoch,
      details: jsonEncode({
        'test': typeNames[typeIndex],
        'flightMs': (flight * 1000).round(),
        'fps': pose?.fps,
        'distanceM': estDistance == null ? null : double.parse(estDistance!.toStringAsFixed(2)),
        'attempts': attempts.map((e) => {'flightMs': (e.flight * 1000).round(), 'cm': e.heightCm}).toList(),
      }),
    ));
    if (!mounted) return;
    setState(() => saved = true);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ölçüm kaydedildi')));
  }

  Widget _frameBox(String label, Uint8List? img, bool isTakeoff) {
    return Expanded(
      child: Column(
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: C.muted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          AspectRatio(
            aspectRatio: (pose != null && pose!.width > 0 && pose!.height > 0) ? pose!.width / pose!.height : 9 / 16,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: C.line),
              ),
              clipBehavior: Clip.antiAlias,
              child: img == null
                  ? const Center(child: CircularProgressIndicator())
                  : Image.memory(img, fit: BoxFit.contain, gaplessPlayback: true),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final f in const [-5, -1, 1, 5])
                Expanded(
                  child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: SizedBox(
                    height: 44,
                    child: TextButton(
                      onPressed: () => _shift(isTakeoff, f),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        backgroundColor: C.surface,
                        foregroundColor: C.text,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: Text(f > 0 ? '+$f' : '$f', style: const TextStyle(fontSize: 13)),
                    ),
                  ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _intro() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Segmented(labels: typeNames, selected: typeIndex, onChanged: (i) => setState(() => typeIndex = i)),
        const SizedBox(height: 12),
        AppCard(
          child: Text(
            typeIndex == 0
                ? 'CMJ: eller belde, hızlı çömel ve olabildiğince yükseğe sıçra. Havada bacakları uzatın, ayak uçlarına inin.'
                : typeIndex == 1
                    ? 'SJ: yarım çömelmede 2 sn bekle, aşağı sarkma yapmadan sıçra.'
                    : 'Kollu sıçrama: kollar serbest; hızlı çömel, kolları savurarak olabildiğince yükseğe sıçra.',
            style: const TextStyle(color: C.muted, height: 1.4),
          ),
        ),
        const SizedBox(height: 12),
        const AppCard(
          child: Text(
            'Yöntem: havada kalma süresinden yükseklik (h = g·t²/8). '
            'Kalkış ve iniş karelerini otomatik bulur, siz kare kare doğrularsınız. '
            'Hassasiyet kare hızına bağlıdır: 60 fps ve üstünde süre hatası birkaç ms (≈ ±0,5 cm), '
            '30 fps\'te ise yükseklik yaklaşık 3 cm fazla çıkabilir. iPhone 240 fps, çoğu Android en çok 60 fps çeker.',
            style: TextStyle(color: C.muted, fontSize: 12, height: 1.4),
          ),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(error!, style: const TextStyle(color: C.orange)),
          ),
        const SizedBox(height: 20),
        BigButton(
          label: 'Nasıl yapılır? (animasyonlu rehber)',
          icon: Icons.school_outlined,
          filled: false,
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const JumpGuidePage())),
        ),
        const SizedBox(height: 10),
        BigButton(label: 'Yüksek kare hızıyla kaydet', icon: Icons.videocam, onPressed: _record),
        const SizedBox(height: 10),
        BigButton(label: 'Videodan seç', icon: Icons.video_library_outlined, filled: false, onPressed: _pick),
        const Padding(
          padding: EdgeInsets.only(top: 10),
          child: Text(
            'Dışarıdan video seçerseniz gerçek zamanlı (yavaşlatılmamış) olmalıdır; '
            'yavaşlatılmış videolarda süre yanlış çıkar.',
            style: TextStyle(color: C.muted, fontSize: 11),
          ),
        ),
      ],
    );
  }

  Widget _analyzing() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Video analiz ediliyor', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            LinearProgressIndicator(value: progress, color: C.orange, backgroundColor: C.line),
            const SizedBox(height: 8),
            Text('%${(progress * 100).round()}', style: const TextStyle(color: C.muted)),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () async {
                await BilgeVision.cancel();
              },
              child: const Text('İptal'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _result() {
    final fps = pose?.fps ?? 0;
    final fpsLow = fps < 100;
    final fpsVeryLow = fps < 45;
    if (attempts.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const AppCard(
            child: Text(
              'Sıçrama bulunamadı. Sporcunun tam boy göründüğünden, kameranın sabit olduğundan ve '
              'ayakların net seçildiğinden emin olup tekrar deneyin.',
              style: TextStyle(color: C.muted, height: 1.4),
            ),
          ),
          const SizedBox(height: 16),
          BigButton(label: 'Yeni ölçüm', onPressed: () => setState(() => phase = _Phase.intro)),
        ],
      );
    }
    final h = heightFromFlight(flight);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (var i = 0; i < attempts.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('Deneme ${i + 1}: ${fmt(attempts[i].heightCm)} cm'),
                    selected: selected == i,
                    onSelected: (_) => _select(i),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(fmt(h), style: const TextStyle(fontSize: 48, fontWeight: FontWeight.w800)),
                  const SizedBox(width: 6),
                  const Text('cm', style: TextStyle(fontSize: 18, color: C.muted, fontWeight: FontWeight.w600)),
                  const Spacer(),
                  Text(typeNames[typeIndex],
                      style: const TextStyle(color: C.lime, fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: MetricTile(label: 'Havada kalma', value: '${(flight * 1000).round()} ms')),
                  const SizedBox(width: 8),
                  Expanded(
                    child: MetricTile(
                      label: 'Kalkış hızı',
                      value: '${fmt(Standards.gravity * flight / 2, 2)} m/sn',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: MetricTile(label: 'Kare hızı', value: '${(pose?.fps ?? 0).round()} fps'),
                  ),
                ],
              ),
              if (fpsLow)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    fpsVeryLow
                        ? 'Çok düşük kare hızı (${fps.round()} fps): yükseklik yaklaşık 3 cm fazla çıkabilir. '
                            'Kalkış/iniş karelerini mutlaka elle düzeltin ya da daha yüksek kare hızıyla çekin.'
                        : 'Kare hızı ${fps.round()} fps: sonuçlar kullanılabilir; kalkış/iniş karelerini yine de doğrulayın. '
                            'Farklı kare hızlarıyla alınan ölçümleri birbiriyle kıyaslamayın.',
                    style: const TextStyle(color: C.orange, fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        AppCard(child: DistanceCheckText(estimated: estDistance, target: targetDistance)),
        const SectionLabel('Kalkış ve iniş karelerini doğrulayın'),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _frameBox('Kalkış (ayak yerden kesilen kare)', takeoffImg, true),
            const SizedBox(width: 12),
            _frameBox('İniş (ayak yere değen kare)', landingImg, false),
          ],
        ),
        const SizedBox(height: 10),
        ReferenceCard(type: 'jump', variant: typeNames[typeIndex]),
        const SizedBox(height: 16),
        BigButton(
          label: saved ? 'Kaydedildi' : 'Ölçümü kaydet',
          icon: saved ? Icons.check : Icons.save_alt,
          onPressed: (saved || flight <= 0) ? null : _save,
        ),
        const SizedBox(height: 10),
        BigButton(label: 'Yeni ölçüm', filled: false, onPressed: () => setState(() => phase = _Phase.intro)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    switch (phase) {
      case _Phase.intro:
        body = _intro();
        break;
      case _Phase.analyzing:
        body = _analyzing();
        break;
      case _Phase.result:
        body = _result();
        break;
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Sıçrama testi')),
      body: SafeArea(child: body),
    );
  }
}
