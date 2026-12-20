import 'dart:async';

import 'package:bilge_vision/bilge_vision.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

class CaptureResult {
  final String path;
  final double fps;
  final double cueOffset; // kayıt başlangıcından işarete kadar geçen süre (yaklaşık)
  const CaptureResult(this.path, this.fps, this.cueOffset);
}

/// Yerel kamerayla kayıt. cueAfter verilirse 3-2-1 geri sayım + "BAŞLA!" işareti gösterilir
/// ve cueAfter + maxSeconds sonunda kayıt otomatik durur.
class CapturePage extends StatefulWidget {
  final String title;
  final String hint;
  final int fps;
  final double? cueAfter;
  final double maxSeconds;

  const CapturePage({
    super.key,
    required this.title,
    this.hint = '',
    this.fps = 240,
    this.cueAfter,
    this.maxSeconds = 20,
  });

  @override
  State<CapturePage> createState() => _CapturePageState();
}

class _CapturePageState extends State<CapturePage> {
  CameraInfo? info;
  String? error;
  bool recording = false;
  bool saving = false;
  String overlay = '';
  double elapsed = 0;
  Timer? ticker;
  final Stopwatch sw = Stopwatch();
  bool cueFired = false;
  bool landscape = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  void _setLandscape(bool v) {
    if (recording || saving) return;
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
    BilgeVision.stopCamera();
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    super.dispose();
  }

  Future<void> _start() async {
    try {
      await BilgeVision.startRecording();
    } catch (e) {
      setState(() => error = e.toString());
      return;
    }
    sw.reset();
    sw.start();
    cueFired = false;
    setState(() {
      recording = true;
      overlay = '';
    });
    ticker = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
  }

  void _tick() {
    final t = sw.elapsedMilliseconds / 1000.0;
    final cue = widget.cueAfter;
    String text = '';
    if (cue != null) {
      final remain = cue - t;
      if (remain > 0) {
        text = '${remain.ceil()}';
      } else if (!cueFired) {
        cueFired = true;
        HapticFeedback.heavyImpact();
        text = 'BAŞLA!';
      } else if (t < cue + 1.0) {
        text = 'BAŞLA!';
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
      Navigator.pop(context, CaptureResult(clip.path, clip.fps, widget.cueAfter ?? 0));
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
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    child: _recordButton(),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _recordButton() {
    return SizedBox(
      height: 56,
      width: double.infinity,
      child: ElevatedButton(
        onPressed: (info == null || saving) ? null : (recording ? _stop : _start),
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
                  fontSize: overlay == 'BAŞLA!' ? 64 : 96,
                  fontWeight: FontWeight.w900,
                  color: overlay == 'BAŞLA!' ? C.lime : C.text,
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
                child: Text('● ${elapsed.toStringAsFixed(1)} sn',
                    style: const TextStyle(color: C.orange, fontWeight: FontWeight.w700)),
              ),
            ),
        ],
      ),
    );
  }
}
