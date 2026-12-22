import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:bilge_vision/bilge_vision.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:share_plus/share_plus.dart';

import '../data/db.dart';
import '../data/models.dart';
import '../state.dart';
import '../theme.dart';

/// Videoyu ilerleme penceresiyle analiz eder. Hata ya da iptalde null döner.
Future<VideoPose?> analyzeWithProgress(BuildContext context, String path) async {
  final progress = ValueNotifier<double>(0);
  final nav = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        backgroundColor: C.surface,
        title: const Text('Video analiz ediliyor'),
        content: ValueListenableBuilder<double>(
          valueListenable: progress,
          builder: (_, v, __) => LinearProgressIndicator(value: v, color: C.orange, backgroundColor: C.line),
        ),
        actions: [TextButton(onPressed: () => BilgeVision.cancel(), child: const Text('İptal'))],
      ),
    ),
  );
  final timer = Timer.periodic(const Duration(milliseconds: 300), (_) async {
    try {
      progress.value = await BilgeVision.progress();
    } catch (_) {}
  });
  VideoPose? out;
  try {
    out = await BilgeVision.analyzeVideo(path);
  } on AnalysisCancelled {
    // Kullanıcı iptal etti.
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Analiz yapılamadı: $e')));
  }
  timer.cancel();
  nav.pop();
  return out;
}

double videoAspect(VideoPose v) => (v.width > 0 && v.height > 0) ? v.width / v.height : 16 / 9;

/// Seçili sporcuya ölçüm kaydeder.
Future<bool> saveMeasurement(
  BuildContext context, {
  required String type,
  required double value,
  required String unit,
  required String protocol,
  Map<String, Object?> details = const {},
}) async {
  final a = AppState.I.current;
  if (a?.id == null) return false;
  final messenger = ScaffoldMessenger.of(context);
  await AppDb.insertMeasurement(Measurement(
    athleteId: a!.id!,
    type: type,
    value: value,
    unit: unit,
    protocol: protocol,
    createdAt: DateTime.now().millisecondsSinceEpoch,
    details: jsonEncode(details),
  ));
  messenger.showSnackBar(const SnackBar(content: Text('Ölçüm kaydedildi')));
  return true;
}

double round2(double v) => double.parse(v.toStringAsFixed(2));

/// Sesli komut: iPhone sessiz anahtarı açıkken de duyulsun.
Future<void> setupVoice(FlutterTts tts) async {
  try {
    await tts.setLanguage('tr-TR');
    await tts.setVolume(1.0);
    if (Platform.isIOS) {
      await tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playback,
          [IosTextToSpeechAudioCategoryOptions.duckOthers]);
    }
  } catch (_) {}
}

/// Dosyayı sistem paylaşım ekranıyla paylaşır. iPad'de pencerenin açılacağı yer gerekir.
Future<void> shareFile(BuildContext context, String path, {String? text}) async {
  final box = context.findRenderObject();
  final origin = box is RenderBox && box.hasSize
      ? Rect.fromCenter(center: box.localToGlobal(box.size.center(Offset.zero)), width: 1, height: 1)
      : null;
  await SharePlus.instance.share(ShareParams(files: [XFile(path)], text: text, sharePositionOrigin: origin));
}
