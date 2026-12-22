import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Bir eklem noktası: x,y 0..1 arası (sol-üst orijinli), c güven (0..1).
class Joint {
  final double x;
  final double y;
  final double c;
  const Joint(this.x, this.y, this.c);
}

typedef Joints = Map<String, Joint>;

Joints _parseJoints(dynamic raw) {
  final out = <String, Joint>{};
  if (raw is Map) {
    raw.forEach((k, v) {
      if (v is List && v.length >= 3) {
        out[k.toString()] = Joint(
          (v[0] as num).toDouble(),
          (v[1] as num).toDouble(),
          (v[2] as num).toDouble(),
        );
      }
    });
  }
  return out;
}

class PoseFrame {
  final double t;
  final Joints joints;
  const PoseFrame(this.t, this.joints);
}

class VideoPose {
  final double fps;
  final double duration;
  final int width;
  final int height;
  final List<PoseFrame> frames;
  const VideoPose({
    required this.fps,
    required this.duration,
    required this.width,
    required this.height,
    required this.frames,
  });
}

class ImagePose {
  final int width;
  final int height;
  final Joints joints;
  const ImagePose({required this.width, required this.height, required this.joints});
}

class CameraInfo {
  final double fps;
  final int width;
  final int height;
  /// Görüntünün uzun kenarındaki görüş açısı (derece); bilinmiyorsa 0.
  final double fov;
  const CameraInfo(this.fps, this.width, this.height, [this.fov = 0]);
}

class RecordedClip {
  final String path;
  final double fps;
  const RecordedClip(this.path, this.fps);
}

/// Kullanıcı analizi iptal etti; hata olarak gösterilmez.
class AnalysisCancelled implements Exception {
  const AnalysisCancelled();
  @override
  String toString() => 'Analiz iptal edildi';
}

class BilgeVision {
  static const MethodChannel _c = MethodChannel('bilge_vision');

  static Future<CameraInfo> startCamera({int fps = 240}) async {
    final r = await _c.invokeMethod<Map<dynamic, dynamic>>('startCamera', {'fps': fps});
    final m = r ?? const {};
    return CameraInfo(
      (m['fps'] as num?)?.toDouble() ?? 30,
      (m['width'] as num?)?.toInt() ?? 0,
      (m['height'] as num?)?.toInt() ?? 0,
      (m['fov'] as num?)?.toDouble() ?? 0,
    );
  }

  static Future<void> stopCamera() async {
    await _c.invokeMethod<void>('stopCamera');
  }

  static Future<String> startRecording() async {
    final r = await _c.invokeMethod<String>('startRecording');
    return r ?? '';
  }

  static Future<RecordedClip> stopRecording() async {
    final r = await _c.invokeMethod<Map<dynamic, dynamic>>('stopRecording');
    final m = r ?? const {};
    return RecordedClip(m['path'] as String, (m['fps'] as num?)?.toDouble() ?? 30);
  }

  /// Uzun testlerde ekranın kapanmasını engeller.
  static Future<void> keepAwake(bool on) async {
    await _c.invokeMethod<void>('keepAwake', {'on': on});
  }

  /// 0..1 arası analiz ilerlemesi.
  static Future<double> progress() async {
    final r = await _c.invokeMethod<double>('progress');
    return r ?? 0;
  }

  static Future<void> cancel() async {
    await _c.invokeMethod<void>('cancel');
  }

  static Future<ImagePose> analyzeImage(String path) async {
    final r = await _c.invokeMethod<Map<dynamic, dynamic>>('analyzeImage', {'path': path});
    final m = r ?? const {};
    return ImagePose(
      width: (m['width'] as num).toInt(),
      height: (m['height'] as num).toInt(),
      joints: _parseJoints(m['joints']),
    );
  }

  /// stride 0: otomatik (>=120 fps ise her 2 karede bir, değilse her kare).
  static Future<VideoPose> analyzeVideo(String path, {int stride = 0}) async {
    Map<dynamic, dynamic>? r;
    // Uzun analizde ekran kapanırsa iOS uygulamayı askıya alır ve okuma yarıda kalır.
    await keepAwake(true);
    try {
      r = await _c.invokeMethod<Map<dynamic, dynamic>>('analyzeVideo', {
        'path': path,
        'stride': stride,
      });
    } on PlatformException catch (e) {
      if (e.code == 'cancelled') throw const AnalysisCancelled();
      rethrow;
    } finally {
      await keepAwake(false);
    }
    final m = r ?? const {};
    final list = (m['frames'] as List?) ?? const [];
    final frames = <PoseFrame>[];
    for (final e in list) {
      final fm = e as Map;
      frames.add(PoseFrame((fm['t'] as num).toDouble(), _parseJoints(fm['j'])));
    }
    return VideoPose(
      fps: (m['fps'] as num?)?.toDouble() ?? 30,
      duration: (m['duration'] as num?)?.toDouble() ?? 0,
      width: (m['width'] as num?)?.toInt() ?? 0,
      height: (m['height'] as num?)?.toInt() ?? 0,
      frames: frames,
    );
  }

  /// Videodan tam zamanlı tek kare (JPEG).
  static Future<Uint8List?> frameAt(String path, double t, {int maxSize = 1080}) async {
    final r = await _c.invokeMethod<Uint8List>('frameAt', {
      'path': path,
      't': t,
      'maxSize': maxSize,
    });
    return r;
  }
}

/// Yerel kamera önizlemesi (iOS ve Android).
class BilgeCameraPreview extends StatelessWidget {
  const BilgeCameraPreview({super.key});

  @override
  Widget build(BuildContext context) {
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return const UiKitView(
          viewType: 'bilge_vision/preview',
          creationParamsCodec: StandardMessageCodec(),
        );
      case TargetPlatform.android:
        return const AndroidView(
          viewType: 'bilge_vision/preview',
          creationParamsCodec: StandardMessageCodec(),
        );
      default:
        return const Center(child: Text('Kamera yalnızca iPhone ve Android üzerinde çalışır'));
    }
  }
}
