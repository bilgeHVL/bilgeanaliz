import 'dart:async';
import 'dart:math' as math;

import 'package:bilge_vision/bilge_vision.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../state.dart';
import '../theme.dart';
import 'distance_guide.dart';
import 'height_dialog.dart';
import 'test_common.dart';
import 'widgets.dart';

class CaptureResult {
  final String path;
  final double fps;
  final double cueOffset; // kayıt başlangıcından işarete kadar geçen süre (yaklaşık)
  final double fov; // uzun kenar görüş açısı (derece), 0 = bilinmiyor
  final double distanceM; // ekranda seçilen hedef mesafe
  final String direction; // yön komutu verildiyse 'Sağ' | 'Sol'
  const CaptureResult(this.path, this.fps, this.cueOffset, {this.fov = 0, this.distanceM = 0, this.direction = ''});
}

/// Yerel kamerayla kayıt. cueAfter verilirse 3-2-1 geri sayım + "BAŞLA!" işareti gösterilir
/// ve cueAfter + maxSeconds sonunda kayıt otomatik durur.
class CapturePage extends StatefulWidget {
  final String title;
  final String hint;
  final int fps;
  final double? cueAfter;
  final double maxSeconds;
  final double targetDistance; // m
  final double? markerWidth; // yerdeki iki işaret arası (m)
  final bool randomDirection; // cueAfter anında "Sağ"/"Sol" komutu
  final bool startLandscape;
  final double maxDistance;

  const CapturePage({
    super.key,
    required this.title,
    this.hint = '',
    this.fps = 240,
    this.cueAfter,
    this.maxSeconds = 20,
    this.targetDistance = 3.0,
    this.markerWidth,
    this.randomDirection = false,
    this.startLandscape = false,
    this.maxDistance = 6,
  });

  @override
  State<CapturePage> createState() => _CapturePageState();
}

class _CapturePageState extends State<CapturePage> {
  CameraInfo? info;
  String? error;
  bool recording = false;
  bool saving = false;
  bool starting = false;
  String overlay = '';
  double elapsed = 0;
  Timer? ticker;
  final Stopwatch sw = Stopwatch();
  bool cueFired = false;
  bool landscape = false;
  late double distance = widget.targetDistance;
  bool guide = true;
  final FlutterTts tts = FlutterTts();
  String direction = '';
  double cueAt = 0; // komutun gerçekten verildiği an

  @override
  void initState() {
    super.initState();
    BilgeVision.keepAwake(true); // telefon sehpada beklerken ekran kapanmasın
    setupVoice(tts);
    _init();
    if (widget.startLandscape) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _setLandscape(true));
    }
  }

  void _setLandscape(bool v) {
    if (recording || saving || starting) return;
    setState(() => landscape = v);
    SystemChrome.setPreferredOrientations(v
        ? const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
        : const [DeviceOrientation.portraitUp]);
  }

  Future<void> _init() async {
    try {
      final i = await BilgeVision.startCamera(fps: widget.fps);
      if (!mounted) return;
      setState(() => info = i);
    } catch (e) {
      if (!mounted) return;
      setState(() => error = e.toString());
    }
  }

  @override
  void dispose() {
    ticker?.cancel();
    tts.stop();
    BilgeVision.keepAwake(false);
    BilgeVision.stopCamera();
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    super.dispose();
  }

  Future<void> _start() async {
    if (starting || recording) return;
    setState(() {
      starting = true;
      error = null;
    });
    try {
      await BilgeVision.startRecording();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        starting = false;
        error = e.toString();
      });
      return;
    }
    if (!mounted) return;
    starting = false;
    sw.reset();
    sw.start();
    cueFired = false;
    final rnd = math.Random();
    // Yön testinde tahmin edilemesin diye komut 0-2 sn rastgele gecikir.
    cueAt = (widget.cueAfter ?? 0) + (widget.randomDirection ? rnd.nextDouble() * 2 : 0);
    direction = widget.randomDirection ? (rnd.nextBool() ? 'Sağ' : 'Sol') : '';
    setState(() {
      recording = true;
      overlay = '';
    });
    ticker = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
  }

  void _tick() {
    final t = sw.elapsedMilliseconds / 1000.0;
    final cue = widget.cueAfter == null ? null : cueAt;
    String text = '';
    if (cue != null) {
      final remain = cue - t;
      final word = direction.isEmpty ? 'BAŞLA!' : trUpper(direction);
      if (remain > 0) {
        text = widget.randomDirection ? 'Hazır' : '${remain.ceil()}';
      } else if (!cueFired) {
        cueFired = true;
        cueAt = t;
        HapticFeedback.heavyImpact();
        // Sporcu ekranı göremez; komut sesli verilir.
        tts.speak(direction.isEmpty ? 'Başla' : direction);
        text = word;
      } else if (t < cue + 1.0) {
        text = word;
      }
      if (t >= cue + widget.maxSeconds + 0.5) {
        _stop();
      }
    } else if (t >= widget.maxSeconds) {
      _stop();
    }
    if (mounted) {
      setState(() {
        elapsed = t;
        overlay = text;
      });
    }
  }

  Future<void> _stop() async {
    if (!recording || saving) return;
    ticker?.cancel();
    sw.stop();
    setState(() {
      saving = true;
      recording = false;
    });
    try {
      final clip = await BilgeVision.stopRecording();
      if (!mounted) return;
      Navigator.pop(
        context,
        CaptureResult(clip.path, clip.fps, widget.cueAfter == null ? 0 : cueAt,
            fov: info?.fov ?? 0, distanceM: distance, direction: direction),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString();
        saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            tooltip: landscape ? 'Dikey çekime geç' : 'Yatay çekime geç',
            icon: Icon(landscape ? Icons.stay_current_portrait : Icons.stay_current_landscape,
                color: (recording || saving) ? C.muted : C.lime),
            onPressed: (recording || saving) ? null : () => _setLandscape(!landscape),
          ),
          if (info != null)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(999)),
                  child: Text('${info!.fps.round()} fps',
                      style: const TextStyle(color: C.lime, fontSize: 12, fontWeight: FontWeight.w700)),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: landscape
            ? Row(
                children: [
                  Expanded(child: _preview(const EdgeInsets.fromLTRB(12, 4, 8, 8))),
                  SizedBox(
                    width: 220,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 8, 16, 12),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (widget.hint.isNotEmpty)
                            Flexible(
                              child: SingleChildScrollView(
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Text(widget.hint,
                                      style: const TextStyle(fontSize: 11, color: C.muted, height: 1.4)),
                                ),
                              ),
                            ),
                          _distanceBar(),
                          const SizedBox(height: 8),
                          _recordButton(),
                        ],
                      ),
                    ),
                  ),
                ],
              )
            : Column(
                children: [
                  Expanded(child: _preview(const EdgeInsets.fromLTRB(20, 8, 20, 12))),
                  if (widget.hint.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                      child: Text(widget.hint,
                          textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: C.muted)),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: _distanceBar(),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    child: _recordButton(),
                  ),
                ],
              ),
      ),
    );
  }

  double _videoAspect() {
    final i = info;
    if (i == null || i.width <= 0 || i.height <= 0) return 16 / 9;
    final long = i.width > i.height ? i.width : i.height;
    final short = i.width > i.height ? i.height : i.width;
    return long / short;
  }

  Future<void> _height() async {
    final a = AppState.I.current;
    if (a == null) return;
    if (await askHeight(context, a) != null && mounted) setState(() {});
  }

  /// Hedef mesafe seçimi ve ölçüm çizgisi aç/kapat.
  Widget _distanceBar() {
    if (info == null) return const SizedBox.shrink();
    if (info!.fov <= 0) {
      return const Text('Bu cihazda kamera görüş açısı okunamadı; mesafeyi şerit metre ile ayarlayın.',
          style: TextStyle(fontSize: 11, color: C.orange));
    }
    if (AppState.I.current?.heightCm == null) {
      return TextButton.icon(
        onPressed: recording ? null : _height,
        icon: const Icon(Icons.height, color: C.lime),
        label: const Text('Ölçüm çizgisi için sporcunun boyunu girin'),
      );
    }
    final locked = recording || saving;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: 'Ölçüm çizgisini gizle/göster',
          onPressed: () => setState(() => guide = !guide),
          icon: Icon(guide ? Icons.straighten : Icons.visibility_off, color: C.lime),
        ),
        IconButton(
          tooltip: 'Mesafeyi azalt',
          onPressed: (locked || distance <= 2) ? null : () => setState(() => distance -= 0.5),
          icon: const Icon(Icons.remove),
        ),
        Flexible(
          child: Text('${fmt(distance)} m',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        ),
        IconButton(
          tooltip: 'Mesafeyi artır',
          onPressed: (locked || distance >= widget.maxDistance) ? null : () => setState(() => distance += 0.5),
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }

  Widget _recordButton() {
    return SizedBox(
      height: 56,
      width: double.infinity,
      child: ElevatedButton(
        onPressed: (info == null || saving || starting) ? null : (recording ? _stop : _start),
        style: ElevatedButton.styleFrom(
          backgroundColor: recording ? C.lime : C.orange,
          foregroundColor: C.bg,
          disabledBackgroundColor: C.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        child: Text(
          saving ? 'Kaydediliyor...' : (recording ? 'Kaydı bitir' : 'Kaydı başlat'),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }

  Widget _preview(EdgeInsets margin) {
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: C.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (info != null) const BilgeCameraPreview(),
          if (guide && info != null && info!.fov > 0 && AppState.I.current?.heightCm != null)
            DistanceGuide(
              fovDeg: info!.fov,
              videoAspect: _videoAspect(),
              landscape: landscape,
              heightCm: AppState.I.current!.heightCm!,
              distanceM: distance,
              markerWidthM: widget.markerWidth,
            ),
          if (error != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(error!, textAlign: TextAlign.center, style: const TextStyle(color: C.orange)),
              ),
            ),
          if (info == null && error == null) const Center(child: CircularProgressIndicator()),
          if (overlay.isNotEmpty)
            Center(
              child: Text(
                overlay,
                style: TextStyle(
                  fontSize: int.tryParse(overlay) == null ? 64 : 96,
                  fontWeight: FontWeight.w900,
                  color: int.tryParse(overlay) == null ? C.lime : C.text,
                  shadows: const [Shadow(blurRadius: 12, color: Colors.black)],
                ),
              ),
            ),
          if (recording)
            Positioned(
              left: 12,
              top: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(999)),
                child: Text('● ${fmt(elapsed)} sn',
                    style: const TextStyle(color: C.orange, fontWeight: FontWeight.w700)),
              ),
            ),
        ],
      ),
    );
  }
}
