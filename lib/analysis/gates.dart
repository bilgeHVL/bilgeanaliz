import 'package:bilge_vision/bilge_vision.dart';

/// Kullanıcının videoda işaretlediği dikey çizgilere (x: 0..1) göre zamanlama.

double? hipX(Joints j) {
  final l = j['lHip'];
  final r = j['rHip'];
  final lv = (l != null && l.c >= 0.3) ? l.x : null;
  final rv = (r != null && r.c >= 0.3) ? r.x : null;
  if (lv != null && rv != null) return (lv + rv) / 2;
  return lv ?? rv;
}

class Sample {
  final double t;
  final double x;
  const Sample(this.t, this.x);
}

List<Sample> hipSeries(List<PoseFrame> frames) {
  final out = <Sample>[];
  for (final f in frames) {
    final x = hipX(f.joints);
    if (x != null) out.add(Sample(f.t, x));
  }
  return out;
}

/// [from] anından sonra x çizgisinin [dir] yönünde (+1 sağa, -1 sola) ilk geçildiği an
/// (iki kare arasında doğrusal ara değer). Bulunamazsa null.
double? crossTime(List<Sample> s, double x, int dir, {double from = 0}) {
  for (var i = 1; i < s.length; i++) {
    final a = s[i - 1];
    final b = s[i];
    // Sporcu uzun süre görülemediyse çizgi geçişi tahmin edilmez.
    if (b.t < from || b.t - a.t > 0.25) continue;
    if ((x - a.x) * dir > 0 && (b.x - x) * dir >= 0) {
      final k = (x - a.x) / (b.x - a.x);
      final t = a.t + (b.t - a.t) * k;
      if (t >= from) return t;
    }
  }
  return null;
}

class SprintResult {
  final double total; // başlangıç çizgisinden bitişe (sn)
  final double half; // ilk yarı (5 m), kamera ortalanmışsa geçerli
  const SprintResult(this.total, this.half);
}

/// Kalça başlangıç çizgisini geçtiği andan bitiş çizgisini geçtiği ana kadar.
SprintResult? analyzeSprint(List<PoseFrame> frames, {required double startX, required double finishX}) {
  if ((finishX - startX).abs() < 0.2) return null;
  final s = hipSeries(frames);
  final dir = finishX > startX ? 1 : -1;
  final t0 = crossTime(s, startX, dir);
  if (t0 == null) return null;
  final mid = crossTime(s, (startX + finishX) / 2, dir, from: t0);
  final t1 = crossTime(s, finishX, dir, from: t0);
  if (mid == null || t1 == null || t1 <= t0) return null;
  return SprintResult(t1 - t0, mid - t0);
}

class LateralResult {
  final double reaction; // sesli komut -> ilk hareket (yaklaşık)
  final double movement; // ilk hareket -> hedef çizgi
  double get total => reaction + movement;
  const LateralResult(this.reaction, this.movement);
}

/// [targetX]: komutun gösterdiği yöndeki hedef çizginin yatay konumu.
LateralResult? analyzeLateral(List<PoseFrame> frames, {required double cueT, required double targetX}) {
  final s = hipSeries(frames);
  final pre = [for (final p in s) if (p.t >= cueT - 0.5 && p.t <= cueT) p.x]..sort();
  if (pre.isEmpty) return null;
  final base = pre[pre.length ~/ 2];
  final dir = targetX > base ? 1 : -1;
  double? onset;
  for (final p in s) {
    if (p.t >= cueT && (p.x - base) * dir > 0.015) {
      onset = p.t;
      break;
    }
  }
  if (onset == null) return null;
  final arrive = crossTime(s, targetX, dir, from: onset);
  if (arrive == null) return null;
  return LateralResult(onset - cueT, arrive - onset);
}

class ShuttleCountResult {
  final int traverses;
  final double avgTurnSeconds;
  final double? asymmetryPct; // sağa ve sola geçiş süreleri farkı
  const ShuttleCountResult(this.traverses, this.avgTurnSeconds, this.asymmetryPct);
}

/// İki işaret arasındaki geçişleri sayar. Kalça, işarete aradaki mesafenin [zone]
/// oranı kadar yaklaşınca o işarete ulaşılmış sayılır.
ShuttleCountResult? countTraverses(List<PoseFrame> frames,
    {required double leftX, required double rightX, required double from, required double window, double zone = 0.15}) {
  final width = rightX - leftX;
  if (width < 0.15) return null;
  final s = [for (final p in hipSeries(frames)) if (p.t >= from && p.t <= from + window) p];
  if (s.length < 10) return null;
  var side = 0; // -1 sol işarette, +1 sağ işarette
  final times = <double>[];
  final sides = <int>[];
  for (final p in s) {
    final now = p.x <= leftX + width * zone ? -1 : (p.x >= rightX - width * zone ? 1 : 0);
    if (now != 0 && now != side) {
      side = now;
      times.add(p.t);
      sides.add(now);
    }
  }
  final n = times.length > 1 ? times.length - 1 : 0;
  final toRight = <double>[];
  final toLeft = <double>[];
  for (var i = 1; i < times.length; i++) {
    (sides[i] > 0 ? toRight : toLeft).add(times[i] - times[i - 1]);
  }
  double mean(List<double> v) => v.reduce((a, b) => a + b) / v.length;
  double? asym;
  if (toRight.isNotEmpty && toLeft.isNotEmpty) {
    final r = mean(toRight);
    final l = mean(toLeft);
    asym = (r - l).abs() / ((r + l) / 2) * 100;
  }
  return ShuttleCountResult(n, n > 0 ? (times.last - times.first) / n : 0, asym);
}
