import 'dart:math' as math;

import 'package:bilge_vision/bilge_vision.dart';

/// İğne deliği kamera modeli ile mesafe hesabı.
/// Telefon dik (eğimsiz) ve 1x lens varsayılır. Sonuç yaklaşıktır (yaklaşık ±%10-15).
class Distance {
  /// Burun–ayak bileği dikey uzaklığının boya oranı (yaklaşık antropometrik değer).
  static const double noseAnkleRatio = 0.87;

  /// Tahmin ile hedef arasında kabul edilen göreli fark.
  static const double tolerance = 0.15;

  /// Odak uzaklığı (piksel). [longSide] görüntünün uzun kenarı, [fovDeg] o kenarın görüş açısı.
  static double focal(double longSide, double fovDeg) => longSide / (2 * math.tan(fovDeg * math.pi / 360));

  /// [distanceM] uzaklıktaki [sizeM] boyutlu nesnenin piksel boyu.
  static double pixels({required double focalPx, required double sizeM, required double distanceM}) =>
      focalPx * sizeM / distanceM;

  /// Kaydedilen videodaki duruştan tahmini çekim mesafesi (m). Hesaplanamazsa null.
  static double? estimate(VideoPose v, {required double fovDeg, required int heightCm}) {
    if (fovDeg <= 0 || heightCm <= 0 || v.width <= 0 || v.height <= 0) return null;
    final spans = <double>[];
    for (final f in v.frames) {
      final nose = f.joints['nose'];
      final l = f.joints['lAnkle'];
      final r = f.joints['rAnkle'];
      if (nose == null || l == null || r == null) continue;
      if (nose.c < 0.3 || l.c < 0.3 || r.c < 0.3) continue;
      final span = ((l.y + r.y) / 2 - nose.y) * v.height;
      if (span > 0) spans.add(span);
    }
    if (spans.length < 5) return null;
    spans.sort();
    // En dik duruşa yakın değer: %90'lık dilim (çömelme kareleri elenir, tek tük hatalar alınmaz).
    final span = spans[((spans.length - 1) * 0.9).round()];
    final f = focal(math.max(v.width, v.height).toDouble(), fovDeg);
    return f * (heightCm / 100 * noseAnkleRatio) / span;
  }

  static bool isOk(double estimated, double target) => (estimated - target).abs() <= target * tolerance;
}
