import 'dart:math' as math;

import 'package:bilge_vision/bilge_vision.dart';

class AgilityResult {
  final int traverses; // iki işaret arası geçiş sayısı
  final double avgTurnSeconds; // iki dönüş noktası arası ortalama süre
  final double? onsetSeconds; // işaretten ilk harekete (yaklaşık)
  final double? asymmetryPct; // sol/sağ genlik farkı (%)
  final List<double> times; // örnek zamanları (işaretten itibaren)
  final List<double> xs; // kalça yatay konumu (0..1)
  const AgilityResult({
    required this.traverses,
    required this.avgTurnSeconds,
    required this.onsetSeconds,
    required this.asymmetryPct,
    required this.times,
    required this.xs,
  });
}

class Extreme {
  final int index;
  final bool isMax;
  const Extreme(this.index, this.isMax);
}

/// Histerezisli tepe/çukur bulucu: thr kadar geri dönüş olmadan uç nokta onaylanmaz.
List<Extreme> findExtremes(List<double> x, double thr) {
  final out = <Extreme>[];
  if (x.length < 2) return out;
  var dir = 0; // 0 belirsiz, 1 tepe aranıyor, -1 çukur aranıyor
  var maxV = x[0];
  var maxI = 0;
  var minV = x[0];
  var minI = 0;
  for (var i = 1; i < x.length; i++) {
    final v = x[i];
    if (dir == 0) {
      if (v > maxV) {
        maxV = v;
        maxI = i;
      }
      if (v < minV) {
        minV = v;
        minI = i;
      }
      if (v <= maxV - thr && maxI > minI) {
        out.add(Extreme(maxI, true));
        dir = -1;
        minV = v;
        minI = i;
      } else if (v >= minV + thr && minI > maxI) {
        out.add(Extreme(minI, false));
        dir = 1;
        maxV = v;
        maxI = i;
      }
    } else if (dir == 1) {
      if (v > maxV) {
        maxV = v;
        maxI = i;
      } else if (v <= maxV - thr) {
        out.add(Extreme(maxI, true));
        dir = -1;
        minV = v;
        minI = i;
      }
    } else {
      if (v < minV) {
        minV = v;
        minI = i;
      } else if (v >= minV + thr) {
        out.add(Extreme(minI, false));
        dir = 1;
        maxV = v;
        maxI = i;
      }
    }
  }
  return out;
}

class AgilityAnalyzer {
  /// cueT: işaret (BAŞLA) anının videodaki zamanı. window: test süresi (sn).
  static AgilityResult? analyze(List<PoseFrame> frames, {required double cueT, double window = 15}) {
    final ts = <double>[];
    final xs = <double>[];
    final pre = <double>[]; // işaretten önceki yarım saniye
    for (final f in frames) {
      final x = _hipX(f.joints);
      if (x == null) continue;
      if (f.t >= cueT - 0.5 && f.t < cueT) pre.add(x);
      if (f.t >= cueT && f.t <= cueT + window) {
        ts.add(f.t - cueT);
        xs.add(x);
      }
    }
    if (xs.length < 10) return null;

    final sm = _smooth(xs, 5);
    final sorted = List<double>.from(sm)..sort();
    final p05 = sorted[(sorted.length * 0.05).floor()];
    final p95 = sorted[math.min(sorted.length - 1, (sorted.length * 0.95).floor())];
    final range = p95 - p05;
    final thr = math.max(0.04, 0.4 * range);

    final ext = findExtremes(sm, thr);
    final traverses = ext.length > 1 ? ext.length - 1 : 0;

    double avgTurn = 0;
    if (ext.length > 1) {
      avgTurn = (ts[ext.last.index] - ts[ext.first.index]) / (ext.length - 1);
    }

    double? onset;
    if (pre.isNotEmpty) {
      final p = List<double>.from(pre)..sort();
      final base = p[p.length ~/ 2];
      for (var i = 0; i < sm.length; i++) {
        if ((sm[i] - base).abs() > 0.03) {
          onset = ts[i];
          break;
        }
      }
    }

    double? asym;
    final maxes = ext.where((e) => e.isMax).map((e) => sm[e.index]).toList();
    final mins = ext.where((e) => !e.isMax).map((e) => sm[e.index]).toList();
    if (maxes.isNotEmpty && mins.isNotEmpty) {
      final center = sm.reduce((a, b) => a + b) / sm.length;
      final right = maxes.reduce((a, b) => a + b) / maxes.length - center;
      final left = center - mins.reduce((a, b) => a + b) / mins.length;
      final mean = (left + right) / 2;
      if (mean > 0) asym = (left - right).abs() / mean * 100;
    }

    return AgilityResult(
      traverses: traverses,
      avgTurnSeconds: avgTurn,
      onsetSeconds: onset,
      asymmetryPct: asym,
      times: ts,
      xs: sm,
    );
  }

  static double? _hipX(Joints j) {
    final l = j['lHip'];
    final r = j['rHip'];
    final lv = (l != null && l.c >= 0.3) ? l.x : null;
    final rv = (r != null && r.c >= 0.3) ? r.x : null;
    if (lv != null && rv != null) return (lv + rv) / 2;
    return lv ?? rv;
  }

  static List<double> _smooth(List<double> v, int win) {
    final half = win ~/ 2;
    final out = List<double>.filled(v.length, 0);
    for (var i = 0; i < v.length; i++) {
      var s = 0.0;
      var n = 0;
      for (var k = i - half; k <= i + half; k++) {
        if (k >= 0 && k < v.length) {
          s += v[k];
          n++;
        }
      }
      out[i] = s / n;
    }
    return out;
  }
}
