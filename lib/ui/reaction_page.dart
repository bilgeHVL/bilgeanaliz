import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../analysis/standards.dart';
import '../data/db.dart';
import '../data/models.dart';
import '../state.dart';
import '../theme.dart';
import 'widgets.dart';

enum _S { idle, waiting, go, tooEarly, between, finished }

class _SimpleTest extends StatefulWidget {
  final bool full;
  final VoidCallback? onToggleFull;
  const _SimpleTest({super.key, this.full = false, this.onToggleFull});

  @override
  State<_SimpleTest> createState() => _SimpleTestState();
}

class _SimpleTestState extends State<_SimpleTest> {
  static const int totalTrials = 10;

  _S state = _S.idle;
  final List<int> times = [];
  int falseStarts = 0;
  int lastMs = 0;
  Timer? waitTimer;
  final Stopwatch sw = Stopwatch();
  final math.Random rng = math.Random();
  bool saved = false;
  DateTime? finishedAt;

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
    sw
      ..stop()
      ..reset();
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
      case _S.finished:
        // Son denemeden hemen sonraki hızlı dokunuş, kaydedilmemiş sonuçları silmesin.
        final f = finishedAt;
        if (f != null && DateTime.now().difference(f) < const Duration(milliseconds: 1500)) return;
        _begin();
        break;
      case _S.idle:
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
        if (ms < Standards.minReactionMs) {
          // İnsan tepkisi olamayacak kadar hızlı: tahminle dokunma, erken sayılır.
          HapticFeedback.mediumImpact();
          setState(() {
            falseStarts++;
            state = _S.tooEarly;
          });
          break;
        }
        setState(() {
          lastMs = ms;
          times.add(ms);
          if (times.length >= totalTrials) {
            state = _S.finished;
            finishedAt = DateTime.now();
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
        'mode': 'simple',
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

    if (widget.full) {
      final active = state == _S.waiting || state == _S.go;
      final bg = state == _S.waiting ? C.orange : (state == _S.go ? C.lime : C.bg);
      final label = state == _S.finished
          ? 'BİTTİ\nOrt. ${mean.round()} ms · En iyi $best ms\nTekrar için dokun'
          : (state == _S.idle && times.isEmpty ? 'BAŞLA\nEkrana dokun' : text);
      return Stack(
        fit: StackFit.expand,
        children: [
          Listener(
            onPointerDown: (_) => _tap(),
            child: Container(
              color: bg,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 44, fontWeight: FontWeight.w900, color: textColor, height: 1.3),
              ),
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: IgnorePointer(
                  child: Text('Deneme ${math.min(times.length + 1, totalTrials)} / $totalTrials',
                      style: TextStyle(color: active ? C.bg : C.muted, fontSize: 14, fontWeight: FontWeight.w700)),
                ),
              ),
            ),
          ),
          if (!active)
            Positioned(
              right: 0,
              top: 0,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: IconButton(
                    tooltip: 'Tam ekrandan çık',
                    iconSize: 30,
                    color: C.text,
                    icon: const Icon(Icons.close_fullscreen),
                    onPressed: widget.onToggleFull,
                  ),
                ),
              ),
            ),
          if (state == _S.finished)
            Positioned(
              left: 24,
              right: 24,
              bottom: 0,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: BigButton(
                    label: saved ? 'Kaydedildi' : 'Ölçümü kaydet',
                    icon: saved ? Icons.check : Icons.save_alt,
                    onPressed: saved ? null : _save,
                  ),
                ),
              ),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Text('Deneme ${math.min(times.length + 1, totalTrials)} / $totalTrials',
              style: const TextStyle(color: C.muted, fontSize: 13)),
        ),
        const SizedBox(height: 8),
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
    );
  }
}


// ---------------------------------------------------------------------------
// Sayfa: mod seçimi
// ---------------------------------------------------------------------------

class ReactionPage extends StatefulWidget {
  const ReactionPage({super.key});

  @override
  State<ReactionPage> createState() => _ReactionPageState();
}

class _ReactionPageState extends State<ReactionPage> {
  int mode = 0; // 0 basit, 1 sesli renk, 2 4 bölge
  bool full = false;

  // Tam ekrana geçerken test durumu (sonuçlar, deneme sırası) kaybolmasın diye GlobalKey.
  final List<GlobalKey> _keys = [GlobalKey(), GlobalKey(), GlobalKey()];

  void _setFull(bool v) {
    setState(() => full = v);
    AppState.I.fullBleed.value = v;
    if (v) {
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      _restoreSystem();
    }
  }

  void _restoreSystem() {
    AppState.I.fullBleed.value = false;
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  @override
  void dispose() {
    if (full) _restoreSystem();
    super.dispose();
  }

  Widget _test() {
    final toggle = () => _setFull(!full);
    switch (mode) {
      case 0:
        return _SimpleTest(key: _keys[0], full: full, onToggleFull: toggle);
      case 1:
        return _ChoiceTest(key: _keys[1], voice: true, full: full, onToggleFull: toggle);
      default:
        return _ChoiceTest(key: _keys[2], voice: false, full: full, onToggleFull: toggle);
    }
  }

  static const List<String> descriptions = [
    'Daire yeşile dönünce olabildiğince hızlı dokunun. Erken dokunursanız deneme tekrarlanır. '
        'Ölçüm, ekran yenileme hızı (≈8–17 ms) ve dokunma gecikmesi kadar hassastır.',
    'Ekranda aynı anda birden çok renk durur. Telefon bir rengin adını söyleyince o renge dokunun. '
        'Her denemede renklerin yeri değişir. Yanlış renge dokunmak hata sayılır.',
    'Ekran renksiz dört bölgeye ayrılmıştır. Bir bölge renkle yanınca ona dokunun. '
        'Yanlış bölge hata sayılır, erken dokunma denemeyi tekrarlatır.',
  ];

  @override
  Widget build(BuildContext context) {
    if (full) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _setFull(false);
        },
        child: Scaffold(backgroundColor: C.bg, body: _test()),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Reaksiyon testi')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            Segmented(
              labels: const ['Basit', 'Sesli renk', '4 bölge'],
              selected: mode,
              onChanged: (i) => setState(() => mode = i),
            ),
            const SizedBox(height: 10),
            Text(descriptions[mode], style: const TextStyle(color: C.muted, fontSize: 12, height: 1.4)),
            const SizedBox(height: 10),
            BigButton(
              label: 'Tam ekran (tüm ekran test alanı)',
              icon: Icons.fullscreen,
              filled: false,
              onPressed: () => _setFull(true),
            ),
            const SizedBox(height: 12),
            _test(),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Seçmeli reaksiyon: sesli renk ve 4 bölge
// ---------------------------------------------------------------------------

const List<String> _colorNames = ['Kırmızı', 'Mavi', 'Yeşil', 'Sarı', 'Mor', 'Turuncu'];
const List<Color> _colorValues = [
  Color(0xFFE53935),
  Color(0xFF1E88E5),
  Color(0xFF43A047),
  Color(0xFFFDD835),
  Color(0xFF8E24AA),
  Color(0xFFFB8C00),
];

class _Trial {
  final int ms;
  final bool ok;
  const _Trial(this.ms, this.ok);
}

enum _CS { idle, waiting, go, early, between, finished }

class _ChoiceTest extends StatefulWidget {
  final bool voice;
  final bool full;
  final VoidCallback? onToggleFull;
  const _ChoiceTest({super.key, required this.voice, this.full = false, this.onToggleFull});

  @override
  State<_ChoiceTest> createState() => _ChoiceTestState();
}

class _ChoiceTestState extends State<_ChoiceTest> {
  static const int totalTrials = 10;

  final math.Random rng = math.Random();
  final Stopwatch sw = Stopwatch();
  final FlutterTts tts = FlutterTts();

  _CS state = _CS.idle;
  int colorCount = 4; // sesli modda 4 veya 6
  bool showText = false;
  bool saved = false;
  String? ttsError;

  final List<_Trial> trials = [];
  int falseStarts = 0;

  /// Konum -> renk indeksi (sesli mod). Dörtlü modda konum indeksi hedeftir.
  List<int> order = [];
  int target = 0; // sesli: hedef renk indeksi; dörtlü: hedef konum
  int quadColor = 0;
  int? tappedPos;
  int? targetPos;

  Timer? waitTimer;
  Timer? nextTimer;
  Timer? speechFallback;

  @override
  void initState() {
    super.initState();
    _resetOrder();
    if (widget.voice) _initTts();
  }

  Future<void> _initTts() async {
    try {
      await tts.setLanguage('tr-TR');
      await tts.setSpeechRate(0.5);
      await tts.setVolume(1.0);
      await tts.setPitch(1.0);
      if (Platform.isIOS) {
        await tts.setIosAudioCategory(
          IosTextToSpeechAudioCategory.playback,
          [IosTextToSpeechAudioCategoryOptions.mixWithOthers],
          IosTextToSpeechAudioMode.defaultMode,
        );
      }
      tts.setStartHandler(() {
        // Süre, konuşmanın gerçekten başladığı andan itibaren ölçülür.
        if (state == _CS.go && !sw.isRunning) {
          speechFallback?.cancel();
          sw
            ..reset()
            ..start();
        }
      });
    } catch (e) {
      if (mounted) setState(() => ttsError = 'Ses motoru başlatılamadı: $e');
    }
  }

  @override
  void dispose() {
    waitTimer?.cancel();
    nextTimer?.cancel();
    speechFallback?.cancel();
    if (widget.voice) tts.stop();
    super.dispose();
  }

  int get tileCount => widget.voice ? colorCount : 4;

  void _resetOrder() {
    order = List<int>.generate(tileCount, (i) => i);
  }

  void _begin() {
    waitTimer?.cancel();
    nextTimer?.cancel();
    setState(() {
      trials.clear();
      falseStarts = 0;
      saved = false;
      tappedPos = null;
      targetPos = null;
    });
    _arm();
  }

  void _arm() {
    waitTimer?.cancel();
    sw
      ..stop()
      ..reset();
    setState(() {
      state = _CS.waiting;
      tappedPos = null;
      targetPos = null;
      if (widget.voice) {
        order = List<int>.generate(tileCount, (i) => i)..shuffle(rng);
      }
    });
    final delay = 1000 + rng.nextInt(2500);
    waitTimer = Timer(Duration(milliseconds: delay), _fire);
  }

  void _fire() {
    if (!mounted) return;
    if (widget.voice) {
      target = rng.nextInt(tileCount);
      targetPos = order.indexOf(target);
      setState(() => state = _CS.go);
      // Konuşma başlangıcı gelmezse 700 ms sonra yine de saymaya başla.
      speechFallback?.cancel();
      speechFallback = Timer(const Duration(milliseconds: 700), () {
        if (mounted && state == _CS.go && !sw.isRunning) {
          sw
            ..reset()
            ..start();
        }
      });
      tts.speak(_colorNames[target]).catchError((Object e) {
        if (mounted) setState(() => ttsError = 'Ses çalınamadı: $e');
      });
    } else {
      target = rng.nextInt(4);
      targetPos = target;
      quadColor = rng.nextInt(_colorValues.length);
      setState(() => state = _CS.go);
      SchedulerBinding.instance.addPostFrameCallback((_) {
        sw
          ..reset()
          ..start();
      });
    }
  }

  void _tapTile(int pos) {
    switch (state) {
      case _CS.waiting:
        waitTimer?.cancel();
        HapticFeedback.mediumImpact();
        setState(() {
          falseStarts++;
          state = _CS.early;
        });
        nextTimer?.cancel();
        nextTimer = Timer(const Duration(milliseconds: 1000), () {
          if (mounted && state == _CS.early) _arm();
        });
        break;
      case _CS.go:
        if (!sw.isRunning || sw.elapsedMilliseconds < Standards.minReactionMs) {
          // Komut henüz duyulmadan ya da tahminle dokunuldu: erken sayılır.
          speechFallback?.cancel();
          if (widget.voice) tts.stop();
          HapticFeedback.mediumImpact();
          setState(() {
            falseStarts++;
            state = _CS.early;
          });
          nextTimer?.cancel();
          nextTimer = Timer(const Duration(milliseconds: 1000), () {
            if (mounted && state == _CS.early) _arm();
          });
          break;
        }
        sw.stop();
        speechFallback?.cancel();
        final ms = sw.elapsedMilliseconds;
        final ok = pos == targetPos;
        if (!ok) HapticFeedback.heavyImpact();
        setState(() {
          trials.add(_Trial(ms, ok));
          tappedPos = pos;
          state = trials.length >= totalTrials ? _CS.finished : _CS.between;
        });
        if (trials.length < totalTrials) {
          nextTimer?.cancel();
          nextTimer = Timer(const Duration(milliseconds: 1000), () {
            if (mounted && state == _CS.between) _arm();
          });
        }
        break;
      case _CS.idle:
      case _CS.early:
      case _CS.between:
      case _CS.finished:
        break;
    }
  }

  List<int> get okTimes => trials.where((t) => t.ok).map((t) => t.ms).toList();
  int get errors => trials.where((t) => !t.ok).length;
  double get mean {
    final l = okTimes;
    return l.isEmpty ? 0 : l.reduce((a, b) => a + b) / l.length;
  }

  int get best {
    final l = okTimes;
    return l.isEmpty ? 0 : l.reduce(math.min);
  }

  double get sd {
    final l = okTimes;
    if (l.length < 2) return 0;
    final m = mean;
    var s = 0.0;
    for (final t in l) {
      s += (t - m) * (t - m);
    }
    return math.sqrt(s / (l.length - 1));
  }

  Future<void> _save() async {
    final a = AppState.I.current;
    if (a?.id == null || okTimes.isEmpty) return;
    await AppDb.insertMeasurement(Measurement(
      athleteId: a!.id!,
      type: 'reaction',
      value: mean,
      unit: 'ms',
      protocol: widget.voice ? Standards.reactionVoiceProtocol : Standards.reactionQuadProtocol,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      details: jsonEncode({
        'mode': widget.voice ? 'voice' : 'quad',
        'tiles': tileCount,
        'trials': trials.map((t) => {'ms': t.ms, 'ok': t.ok}).toList(),
        'bestMs': best,
        'sdMs': double.parse(sd.toStringAsFixed(1)),
        'errors': errors,
        'falseStarts': falseStarts,
      }),
    ));
    if (!mounted) return;
    setState(() => saved = true);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ölçüm kaydedildi')));
  }

  Color _tileColor(int pos) {
    if (widget.voice) return _colorValues[order[pos]];
    if (state == _CS.go && pos == targetPos) return _colorValues[quadColor];
    return C.surface2;
  }

  Widget _tile(int pos) {
    final isTarget = pos == targetPos;
    final showResult = state == _CS.between || state == _CS.finished;
    Color? border;
    if (showResult && isTarget) border = C.lime;
    if (showResult && pos == tappedPos && !isTarget) border = Colors.white;
    final active = state != _CS.idle;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Listener(
          onPointerDown: (_) => _tapTile(pos),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 40),
            decoration: BoxDecoration(
              color: widget.voice && !active ? _tileColor(pos).withOpacity(0.45) : _tileColor(pos),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: border ?? C.line, width: border == null ? 2 : 5),
            ),
            alignment: Alignment.center,
            child: showResult && pos == tappedPos && !isTarget
                ? const Icon(Icons.close, color: Colors.white, size: 40)
                : (showResult && isTarget ? const Icon(Icons.check, color: Colors.white, size: 40) : null),
          ),
        ),
      ),
    );
  }

  Widget _board() {
    final n = tileCount;
    // Tam ekranda yatayken iki satırlı düzen yerine sütun sayısını artır.
    final cols = (widget.full && n == 6 && MediaQuery.of(context).size.width > 600) ? 3 : 2;
    final rows = (n / cols).ceil();
    final grid = Column(
      children: [
        for (var r = 0; r < rows; r++)
          Expanded(
            child: Row(
              children: [
                for (var c = 0; c < cols; c++) _tile(r * cols + c),
              ],
            ),
          ),
      ],
    );
    if (widget.full) return grid;
    return SizedBox(height: rows == 3 ? 380.0 : 320.0, child: grid);
  }

  Widget _fullLayout() {
    final running = state != _CS.idle && state != _CS.finished;
    final canExit = state != _CS.waiting && state != _CS.go;
    final lastBad = state == _CS.between && trials.isNotEmpty && !trials.last.ok;
    return Stack(
      fit: StackFit.expand,
      children: [
        Padding(padding: const EdgeInsets.all(4), child: _board()),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: IgnorePointer(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(999)),
                          child: Text(
                            '${_status.isEmpty ? 'Hazır' : _status}   ·   ${math.min(trials.length + (running ? 1 : 0), totalTrials)} / $totalTrials',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: state == _CS.early || lastBad ? C.orange : Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (canExit)
                    Container(
                      decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                      child: IconButton(
                        tooltip: 'Tam ekrandan çık',
                        color: Colors.white,
                        icon: const Icon(Icons.close_fullscreen),
                        onPressed: widget.onToggleFull,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (!running)
          Center(
            child: SingleChildScrollView(
              child: Container(
                width: 320,
                margin: const EdgeInsets.all(16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: C.bg.withOpacity(0.94),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: C.line),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.voice) ...[
                      Segmented(
                        labels: const ['4 renk', '6 renk'],
                        selected: colorCount == 4 ? 0 : 1,
                        onChanged: (i) => setState(() {
                          colorCount = i == 0 ? 4 : 6;
                          _resetOrder();
                        }),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        activeColor: C.lime,
                        title: const Text('Komutu yazıyla da göster', style: TextStyle(fontSize: 13)),
                        value: showText,
                        onChanged: (v) => setState(() => showText = v),
                      ),
                    ],
                    if (trials.isNotEmpty && okTimes.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            Expanded(child: MetricTile(label: 'Ortalama', value: '${mean.round()} ms')),
                            const SizedBox(width: 8),
                            Expanded(child: MetricTile(label: 'En iyi', value: '$best ms', valueColor: C.lime)),
                            const SizedBox(width: 8),
                            Expanded(
                                child: MetricTile(
                                    label: 'Hata',
                                    value: '$errors / ${trials.length}',
                                    valueColor: errors == 0 ? C.lime : C.orange)),
                          ],
                        ),
                      ),
                    if (ttsError != null)
                      Text(ttsError!, style: const TextStyle(color: C.orange, fontSize: 12)),
                    BigButton(
                      label: state == _CS.finished ? 'Tekrar başlat' : 'Testi başlat',
                      icon: Icons.play_arrow,
                      onPressed: _begin,
                    ),
                    if (state == _CS.finished) ...[
                      const SizedBox(height: 8),
                      BigButton(
                        label: saved ? 'Kaydedildi' : 'Ölçümü kaydet',
                        icon: saved ? Icons.check : Icons.save_alt,
                        filled: false,
                        onPressed: (saved || okTimes.isEmpty) ? null : _save,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  String get _status {
    switch (state) {
      case _CS.idle:
        return trials.isEmpty ? 'Hazır olunca başlatın' : '';
      case _CS.waiting:
        return 'Hazır ol… (henüz dokunma)';
      case _CS.go:
        if (widget.voice) {
          return showText ? 'Dinle: ${_colorNames[target]}' : 'Dinle ve o renge dokun';
        }
        return 'Yanan bölgeye dokun!';
      case _CS.early:
        return 'Çok erken! Deneme tekrarlanacak.';
      case _CS.between:
        final last = trials.last;
        return last.ok ? '${last.ms} ms' : 'Yanlış! (${last.ms} ms)';
      case _CS.finished:
        return 'Bitti';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.full) return _fullLayout();
    final running = state != _CS.idle && state != _CS.finished;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.voice && !running)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: Segmented(
                    labels: const ['4 renk', '6 renk'],
                    selected: colorCount == 4 ? 0 : 1,
                    onChanged: (i) => setState(() {
                      colorCount = i == 0 ? 4 : 6;
                      _resetOrder();
                    }),
                  ),
                ),
              ],
            ),
          ),
        Row(
          children: [
            Expanded(
              child: Text(_status,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: state == _CS.early || (state == _CS.between && !trials.last.ok) ? C.orange : C.text,
                  )),
            ),
            Text('Deneme ${math.min(trials.length + (running ? 1 : 0), totalTrials)} / $totalTrials',
                style: const TextStyle(color: C.muted, fontSize: 13)),
          ],
        ),
        const SizedBox(height: 8),
        _board(),
        if (widget.voice)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            activeColor: C.lime,
            title: const Text('Komutu yazıyla da göster', style: TextStyle(fontSize: 13)),
            value: showText,
            onChanged: (v) => setState(() => showText = v),
          ),
        if (ttsError != null)
          Text(ttsError!, style: const TextStyle(color: C.orange, fontSize: 12)),
        if (widget.voice)
          const Padding(
            padding: EdgeInsets.only(top: 4, bottom: 4),
            child: Text(
              'Sesin duyulması için telefonun sesi açık olmalı. Süre, komutun konuşulmaya başladığı andan '
              'ölçülür; kelimenin süresi dahildir, bu yüzden değerler basit testten yüksektir. '
              'Yalnızca aynı testin kendi geçmişiyle karşılaştırın.',
              style: TextStyle(color: C.muted, fontSize: 11, height: 1.4),
            ),
          ),
        if (!running) ...[
          const SizedBox(height: 8),
          BigButton(
            label: state == _CS.finished ? 'Tekrar başlat' : 'Testi başlat',
            icon: Icons.play_arrow,
            onPressed: _begin,
          ),
        ],
        if (trials.isNotEmpty) ...[
          const SectionLabel('Sonuçlar'),
          AppCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: MetricTile(label: 'Ortalama', value: okTimes.isEmpty ? '–' : '${mean.round()} ms')),
                    const SizedBox(width: 8),
                    Expanded(
                        child: MetricTile(
                            label: 'En iyi', value: okTimes.isEmpty ? '–' : '$best ms', valueColor: C.lime)),
                    const SizedBox(width: 8),
                    Expanded(
                        child: MetricTile(
                            label: 'Hata', value: '$errors / ${trials.length}',
                            valueColor: errors == 0 ? C.lime : C.orange)),
                  ],
                ),
                if (okTimes.length >= 2) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 80,
                    child: CustomPaint(
                      size: const Size(double.infinity, 80),
                      painter: SeriesChartPainter(
                        series: [okTimes.map<double?>((e) => e.toDouble()).toList()],
                        colors: const [C.orange],
                        dots: true,
                      ),
                    ),
                  ),
                ],
                if (falseStarts > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('Erken dokunma: $falseStarts', style: const TextStyle(color: C.orange, fontSize: 12)),
                  ),
              ],
            ),
          ),
        ],
        if (state == _CS.finished) ...[
          const SizedBox(height: 16),
          BigButton(
            label: saved ? 'Kaydedildi' : 'Ölçümü kaydet',
            icon: saved ? Icons.check : Icons.save_alt,
            onPressed: (saved || okTimes.isEmpty) ? null : _save,
          ),
        ],
      ],
    );
  }
}
