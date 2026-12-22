import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bilge_vision/bilge_vision.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../analysis/pose_math.dart';
import '../analysis/posture_advice.dart';
import '../analysis/standards.dart';
import '../data/db.dart';
import '../data/models.dart';
import '../state.dart';
import '../theme.dart';
import 'posture_widgets.dart';
import 'widgets.dart';

enum _Mode { intro, busy, photo, video }

class PosturePage extends StatefulWidget {
  const PosturePage({super.key});

  @override
  State<PosturePage> createState() => _PosturePageState();
}

class _PosturePageState extends State<PosturePage> {
  _Mode mode = _Mode.intro;
  String? error;
  double progress = 0;
  Timer? progressTimer;
  bool saved = false;
  bool showIdeal = true;

  // Fotoğraf
  String? photoPath;
  ImagePose? photoPose;

  // Video
  String? videoPath;
  VideoPose? video;
  String side = 'l';
  int index = 0;
  Uint8List? frameImg;
  bool playing = false;
  Timer? playTimer;
  double speed = 1.0;
  int frameToken = 0;
  List<double?> kneeSeries = [];
  List<double?> hipSeries = [];
  Map<String, SeriesStat> videoStats = {};

  final ImagePicker picker = ImagePicker();

  @override
  void dispose() {
    progressTimer?.cancel();
    playTimer?.cancel();
    if (mode == _Mode.busy) BilgeVision.cancel();
    super.dispose();
  }

  Future<void> _photo(ImageSource source) async {
    final x = await picker.pickImage(source: source, maxWidth: 2400);
    if (x == null || !mounted) return;
    setState(() {
      mode = _Mode.busy;
      progress = 0;
      error = null;
      saved = false;
    });
    try {
      final p = await BilgeVision.analyzeImage(x.path);
      if (!mounted) return;
      setState(() {
        photoPath = x.path;
        photoPose = p;
        mode = _Mode.photo;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e is AnalysisCancelled ? null : 'Analiz yapılamadı: $e';
        mode = _Mode.intro;
      });
    }
  }

  Future<void> _video() async {
    final x = await picker.pickVideo(source: ImageSource.gallery);
    if (x == null || !mounted) return;
    setState(() {
      mode = _Mode.busy;
      error = null;
      saved = false;
      progress = 0;
    });
    progressTimer?.cancel();
    progressTimer = Timer.periodic(const Duration(milliseconds: 300), (_) async {
      try {
        final p = await BilgeVision.progress();
        if (mounted) setState(() => progress = p);
      } catch (_) {}
    });
    try {
      final v = await BilgeVision.analyzeVideo(x.path);
      progressTimer?.cancel();
      if (!mounted) return;
      if (v.frames.isEmpty) throw 'Videoda kare bulunamadı';
      final s = chooseSide(v.frames.map((f) => f.joints));
      final w = v.width.toDouble();
      final h = v.height.toDouble();
      final knee = <double?>[];
      final hip = <double?>[];
      final results = <PostureResult?>[];
      for (final f in v.frames) {
        final r = computePosture(f.joints, w, h, side: s);
        results.add(r);
        knee.add(r?.item('knee')?.value);
        hip.add(r?.item('hip')?.value);
      }
      setState(() {
        videoPath = x.path;
        video = v;
        side = s;
        kneeSeries = knee;
        hipSeries = hip;
        videoStats = postureStats(results);
        index = 0;
        frameImg = null;
        mode = _Mode.video;
      });
      _loadFrame();
    } catch (e) {
      progressTimer?.cancel();
      if (!mounted) return;
      setState(() {
        error = e is AnalysisCancelled ? null : 'Analiz yapılamadı: $e';
        mode = _Mode.intro;
      });
    }
  }

  Future<void> _loadFrame() async {
    final v = video;
    final path = videoPath;
    if (v == null || path == null) return;
    final token = ++frameToken;
    try {
      final img = await BilgeVision.frameAt(path, v.frames[index].t, maxSize: 900);
      if (!mounted || token != frameToken) return;
      setState(() => frameImg = img);
    } catch (_) {}
  }

  void _seek(int i) {
    final v = video;
    if (v == null) return;
    setState(() {
      index = i.clamp(0, v.frames.length - 1).toInt();
      saved = false;
    });
    _loadFrame();
  }

  void _togglePlay() {
    final v = video;
    if (v == null) return;
    if (playing) {
      playTimer?.cancel();
      setState(() => playing = false);
      return;
    }
    setState(() => playing = true);
    void step() {
      if (!mounted || video == null) return;
      final vv = video!;
      if (index >= vv.frames.length - 1) {
        setState(() => playing = false);
        return;
      }
      final dt = (vv.frames[index + 1].t - vv.frames[index].t).clamp(0.005, 0.5).toDouble();
      _seek(index + 1);
      playTimer = Timer(Duration(milliseconds: (dt / speed * 1000).round()), () {
        if (playing) step();
      });
    }

    step();
  }

  PostureResult? get _current {
    if (mode == _Mode.photo && photoPose != null) {
      final p = photoPose!;
      return computePosture(p.joints, p.width.toDouble(), p.height.toDouble());
    }
    if (mode == _Mode.video && video != null) {
      final v = video!;
      return computePosture(v.frames[index].joints, v.width.toDouble(), v.height.toDouble(), side: side);
    }
    return null;
  }

  Future<void> _save() async {
    final r = _current;
    final a = AppState.I.current;
    if (r == null || a?.id == null) return;
    await AppDb.insertMeasurement(Measurement(
      athleteId: a!.id!,
      type: 'posture',
      value: r.score,
      unit: '/100',
      protocol: Standards.postureProtocol,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      details: jsonEncode({
        'source': mode == _Mode.photo ? 'photo' : 'video',
        'side': r.side,
        'items': {for (final i in r.items) i.key: double.parse(i.value.toStringAsFixed(2))},
        if (mode == _Mode.video) 'frameTime': video!.frames[index].t,
      }),
    ));
    if (!mounted) return;
    setState(() => saved = true);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ölçüm kaydedildi')));
  }

  FigurePoints? _idealFor(Joints j, double w, double h, String? sd) => idealFigure(j, w, h, side: sd);

  Widget _viewer() {
    if (mode == _Mode.photo && photoPose != null && photoPath != null) {
      final p = photoPose!;
      return AspectRatio(
        aspectRatio: p.width / p.height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.file(File(photoPath!), fit: BoxFit.fill),
            CustomPaint(painter: SkeletonPainter(p.joints, highlightSide: _current?.side)),
            if (showIdeal && _idealFor(p.joints, p.width.toDouble(), p.height.toDouble(), _current?.side) != null)
              CustomPaint(
                painter: IdealPainter(
                    _idealFor(p.joints, p.width.toDouble(), p.height.toDouble(), _current?.side)!),
              ),
          ],
        ),
      );
    }
    final v = video!;
    return AspectRatio(
      aspectRatio: v.width / v.height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (frameImg != null) Image.memory(frameImg!, fit: BoxFit.fill, gaplessPlayback: true),
          CustomPaint(painter: SkeletonPainter(v.frames[index].joints, highlightSide: side)),
          if (showIdeal &&
              _idealFor(v.frames[index].joints, v.width.toDouble(), v.height.toDouble(), side) != null)
            CustomPaint(
              painter: IdealPainter(
                  _idealFor(v.frames[index].joints, v.width.toDouble(), v.height.toDouble(), side)!),
            ),
        ],
      ),
    );
  }

  Widget _items(PostureResult? r) {
    if (r == null) {
      return const AppCard(
        child: Text(
          'Bu karede yan görünüm için omuz, kalça, diz ve ayak bileği net seçilemedi. '
          'Sporcunun tam boy ve yandan göründüğü bir kare deneyin.',
          style: TextStyle(color: C.muted, height: 1.4),
        ),
      );
    }
    return PostureAnalysisView(result: r);
  }

  Widget _intro() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        const AppCard(
          child: Text(
            'Yandan, tam boy bir fotoğraf veya video seçin. Telefon yaklaşık 2 m uzakta, bel hizasında '
            've sabit olmalı. Sporcu hazır duruşta beklemeli.',
            style: TextStyle(color: C.muted, height: 1.4),
          ),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(error!, style: const TextStyle(color: C.orange)),
          ),
        const SizedBox(height: 12),
        const IdealSchematic(),
        const SizedBox(height: 16),
        BigButton(label: 'Fotoğraf çek', icon: Icons.photo_camera, onPressed: () => _photo(ImageSource.camera)),
        const SizedBox(height: 10),
        BigButton(
          label: 'Galeriden fotoğraf seç',
          icon: Icons.photo_library_outlined,
          filled: false,
          onPressed: () => _photo(ImageSource.gallery),
        ),
        const SizedBox(height: 10),
        BigButton(label: 'Galeriden video seç', icon: Icons.video_library_outlined, filled: false, onPressed: _video),
        const Padding(
          padding: EdgeInsets.only(top: 12),
          child: Text(
            'Hedef aralıklar başlangıç değerleridir; antrenör onayıyla güncellenecektir. '
            'Fotoğraf ve videolar cihazdan çıkmaz.',
            style: TextStyle(color: C.muted, fontSize: 11),
          ),
        ),
      ],
    );
  }

  Widget _busy() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Analiz ediliyor', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            LinearProgressIndicator(value: progress > 0 ? progress : null, color: C.orange, backgroundColor: C.line),
            const SizedBox(height: 16),
            const TextButton(onPressed: BilgeVision.cancel, child: Text('İptal')),
          ],
        ),
      ),
    );
  }

  Widget _result() {
    final r = _current;
    final v = video;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        Row(
          children: [
            const Text('Postür skoru', style: TextStyle(color: C.muted)),
            const Spacer(),
            Text(r == null ? '–' : fmt(r.score, 0),
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: C.lime)),
            const Text(' / 100', style: TextStyle(color: C.muted)),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(borderRadius: BorderRadius.circular(18), child: _viewer()),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          activeColor: C.lime,
          title: const Text('Hedef duruşu göster (beyaz kesikli)', style: TextStyle(fontSize: 13)),
          subtitle: const Text('Yeşil: senin duruşun · Beyaz: hedef duruş (kendi kemik uzunluklarınla)',
              style: TextStyle(fontSize: 11, color: C.muted)),
          value: showIdeal,
          onChanged: (x) => setState(() => showIdeal = x),
        ),
        if (mode == _Mode.video && v != null) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              IconButton(
                onPressed: _togglePlay,
                icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                style: IconButton.styleFrom(
                  backgroundColor: C.orange,
                  foregroundColor: C.bg,
                  minimumSize: const Size(44, 44),
                ),
              ),
              Expanded(
                child: Slider(
                  value: index.toDouble(),
                  min: 0,
                  max: (v.frames.length - 1).toDouble().clamp(1.0, double.infinity).toDouble(),
                  activeColor: C.orange,
                  inactiveColor: C.line,
                  onChanged: (x) => _seek(x.round()),
                ),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Kare ${index + 1} / ${v.frames.length} · ${fmt(v.frames[index].t, 2)} sn',
                  style: const TextStyle(fontSize: 12, color: C.muted)),
              Row(
                children: [
                  for (final s in const [1.0, 0.5, 0.25])
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: ChoiceChip(
                        label: Text('${s}x'),
                        selected: speed == s,
                        onSelected: (_) => setState(() => speed = s),
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SectionLabel('Açılar zaman içinde'),
          AppCard(
            child: Column(
              children: [
                SizedBox(
                  height: 120,
                  child: CustomPaint(
                    size: const Size(double.infinity, 120),
                    painter: SeriesChartPainter(
                      series: [kneeSeries, hipSeries],
                      colors: const [C.orange, C.lime],
                      cursor: index,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Row(
                  children: [
                    Text('● Diz  ', style: TextStyle(color: C.orange, fontSize: 12)),
                    Text('● Kalça', style: TextStyle(color: C.lime, fontSize: 12)),
                  ],
                ),
              ],
            ),
          ),
        ],
        if (mode == _Mode.video && videoStats.isNotEmpty) ...[
          const SectionLabel('Video özeti'),
          PostureStatsCard(stats: videoStats),
        ],
        const SectionLabel('Ayrıntılı analiz'),
        _items(r),
        const SizedBox(height: 8),
        BigButton(
          label: saved ? 'Kaydedildi' : 'Bu kareyi kaydet',
          icon: saved ? Icons.check : Icons.save_alt,
          onPressed: (r == null || saved) ? null : _save,
        ),
        const SizedBox(height: 10),
        BigButton(
          label: 'Yeni analiz',
          filled: false,
          onPressed: () {
            playTimer?.cancel();
            setState(() {
              playing = false;
              mode = _Mode.intro;
            });
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    switch (mode) {
      case _Mode.intro:
        body = _intro();
        break;
      case _Mode.busy:
        body = _busy();
        break;
      case _Mode.photo:
      case _Mode.video:
        body = _result();
        break;
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Postür analizi')),
      body: SafeArea(child: body),
    );
  }
}
