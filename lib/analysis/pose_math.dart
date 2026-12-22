import 'dart:math' as math;

import 'package:bilge_vision/bilge_vision.dart';

import 'standards.dart';

class Pt {
  final double x;
  final double y;
  const Pt(this.x, this.y);
}

/// b noktasındaki açı (derece), a-b-c.
double angleDeg(Pt a, Pt b, Pt c) {
  final v1x = a.x - b.x;
  final v1y = a.y - b.y;
  final v2x = c.x - b.x;
  final v2y = c.y - b.y;
  final m = math.sqrt(v1x * v1x + v1y * v1y) * math.sqrt(v2x * v2x + v2y * v2y);
  if (m == 0) return double.nan;
  final cosV = ((v1x * v2x + v1y * v2y) / m).clamp(-1.0, 1.0).toDouble();
  return math.acos(cosV) * 180 / math.pi;
}

class PostureItem {
  final String key;
  final String label;
  final String unit;
  final double value;
  final Range target;
  const PostureItem(this.key, this.label, this.unit, this.value, this.target);

  bool get ok => target.contains(value);

  double get score {
    if (ok) return 100;
    final s = 100 - 100 * target.distance(value) / target.width;
    return s < 0 ? 0 : s;
  }
}

class PostureResult {
  final String side; // 'l' | 'r'
  final List<PostureItem> items;
  const PostureResult(this.side, this.items);

  double get score {
    if (items.isEmpty) return 0;
    var sum = 0.0;
    for (final i in items) {
      sum += i.score;
    }
    return sum / items.length;
  }

  PostureItem? item(String key) {
    for (final i in items) {
      if (i.key == key) return i;
    }
    return null;
  }
}

Joint? _get(Joints j, String key, [double minConf = 0.2]) {
  final v = j[key];
  if (v == null || v.c < minConf) return null;
  return v;
}

/// Hangi tarafın (sol/sağ) daha güvenilir göründüğünü seçer.
String chooseSide(Iterable<Joints> frames) {
  var l = 0.0;
  var r = 0.0;
  for (final j in frames) {
    for (final k in ['Shoulder', 'Hip', 'Knee', 'Ankle']) {
      l += j['l$k']?.c ?? 0;
      r += j['r$k']?.c ?? 0;
    }
  }
  return l >= r ? 'l' : 'r';
}

/// Yan görünümde hazır duruş analizi. w, h: görüntünün piksel boyutu (en-boy düzeltmesi için).
PostureResult? computePosture(Joints j, double w, double h, {String? side}) {
  final s = side ?? chooseSide([j]);
  final sh = _get(j, '${s}Shoulder');
  final hip = _get(j, '${s}Hip');
  final knee = _get(j, '${s}Knee');
  final ank = _get(j, '${s}Ankle');
  if (sh == null || hip == null || knee == null || ank == null) return null;

  Pt p(Joint q) => Pt(q.x * w, q.y * h);
  final pSh = p(sh);
  final pHip = p(hip);
  final pKnee = p(knee);
  final pAnk = p(ank);

  final items = <PostureItem>[];
  items.add(PostureItem('knee', 'Diz açısı', '°', angleDeg(pHip, pKnee, pAnk), Standards.kneeRange));
  items.add(PostureItem('hip', 'Kalça açısı', '°', angleDeg(pSh, pHip, pKnee), Standards.hipRange));

  // Gövde eğimi: omuz-kalça çizgisinin düşeyden sapması.
  final dx = (pSh.x - pHip.x).abs();
  final dy = pHip.y - pSh.y; // omuz kalçanın üstünde ise pozitif
  final lean = math.atan2(dx, dy) * 180 / math.pi;
  items.add(PostureItem('trunk', 'Gövde eğimi', '°', lean, Standards.trunkRange));

  // Baş öne ofseti: kulak-omuz yatay farkı / gövde boyu, bakış yönüne göre.
  final ear = _get(j, '${s}Ear');
  final nose = _get(j, 'nose');
  if (ear != null && nose != null) {
    final facing = (nose.x - ear.x) >= 0 ? 1.0 : -1.0;
    final trunkLen = math.sqrt(math.pow(pSh.x - pHip.x, 2) + math.pow(pSh.y - pHip.y, 2));
    if (trunkLen > 0) {
      final off = ((ear.x * w - pSh.x) * facing) / trunkLen;
      items.add(PostureItem('head', 'Baş ofseti', 'x gövde', off < 0 ? 0 : off, Standards.headRange));
    }
  }
  return PostureResult(s, items);
}
