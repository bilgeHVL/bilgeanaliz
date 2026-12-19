import 'dart:math' as math;

import 'package:bilge_vision/bilge_vision.dart';

import 'standards.dart';

class JumpAttempt {
  final double takeoff; // sn
  final double landing; // sn
  const JumpAttempt(this.takeoff, this.landing);

  double get flight => landing - takeoff;
  double get heightCm => heightFromFlight(flight);
  double get takeoffVelocity => Standards.gravity * flight / 2; // m/sn

  JumpAttempt copyWith({double? takeoff, double? landing}) =>
      JumpAttempt(takeoff ?? this.takeoff, landing ?? this.landing);
}

/// Havada kalma süresinden sıçrama yüksekliği (cm): h = g·t² / 8.
double heightFromFlight(double flightSeconds) {
  if (flightSeconds <= 0) return 0;
  return 100 * Standards.gravity * flightSeconds * flightSeconds / 8;
}

class JumpDetector {
  /// Ayak bileği yüksekliğinin zemine göre yükselmesinden uçuş aralıklarını bulur.
  /// Sonuç bir ÖNERİDİR; kullanıcı kalkış/iniş karelerini görsel olarak ince ayarlar.
  static List<JumpAttempt> detect(List<PoseFrame> frames) {
    final ts = <double>[];
    final ys = <double>[];
    for (final f in frames) {
      final y = _ankleY(f.joints);
      if (y != null) {
        ts.add(f.t);
        ys.add(y);
      }
    }
    if (ys.length < 10) return [];

    final sm = _smooth(ys);
    final sorted = List<double>.from(sm)..sort();
    final baseline = sorted[math.min(sorted.length - 1, (sorted.length * 0.85).floor())];
    final rise = baseline - sorted.first;
    if (rise < 0.02) return [];

    final thr = math.max(0.006, 0.12 * rise);
    final level = baseline - thr;

    final out = <JumpAttempt>[];
    double? startT;
    var segMin = double.infinity;
    for (var i = 1; i < sm.length; i++) {
      if (startT != null && sm[i] < segMin) segMin = sm[i];
      final dt = ts[i] - ts[i - 1];
      final prevFly = sm[i - 1] < level;
      final fly = sm[i] < level;
      if (!prevFly && fly) {
        if (dt > 0.1) {
          startT = null;
          continue;
        }
        final frac = (sm[i - 1] - level) / (sm[i - 1] - sm[i]);
        startT = ts[i - 1] + frac * dt;
        segMin = sm[i];
      } else if (prevFly && !fly && startT != null) {
        if (dt > 0.1) {
          startT = null;
          continue;
        }
        final frac = (level - sm[i - 1]) / (sm[i] - sm[i - 1]);
        final endT = ts[i - 1] + frac * dt;
        // Eşik, parabolik uçuşun iki ucunu kırpar: süre sqrt(1 - f) kadar kısalır.
        // f = eşik / bu uçuşun tepe yüksekliği. Ortayı koruyarak süreyi geri ölçekle.
        final peak = baseline - segMin;
        final f = peak > 0 ? math.min(0.5, thr / peak) : 0.0;
        final raw = endT - startT;
        final fl = raw / math.sqrt(1 - f);
        final mid = (startT + endT) / 2;
        if (fl >= 0.15 && fl <= 1.2) {
          out.add(JumpAttempt(mid - fl / 2, mid + fl / 2));
        }
        startT = null;
      }
    }
    return out;
  }

  static double? _ankleY(Joints j) {
    final l = j['lAnkle'];
    final r = j['rAnkle'];
    final lv = (l != null && l.c >= 0.3) ? l.y : null;
    final rv = (r != null && r.c >= 0.3) ? r.y : null;
    if (lv != null && rv != null) return (lv + rv) / 2;
    return lv ?? rv;
  }

  static List<double> _smooth(List<double> v) {
    final out = List<double>.filled(v.length, 0);
    for (var i = 0; i < v.length; i++) {
      final a = v[math.max(0, i - 1)];
      final b = v[i];
      final c = v[math.min(v.length - 1, i + 1)];
      out[i] = (a + b + c) / 3;
    }
    return out;
  }
}
