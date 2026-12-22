import 'dart:math' as math;

import 'package:bilge_vision/bilge_vision.dart';

import 'pose_math.dart';
import 'standards.dart';

/// Tek bir postür maddesi için yorum.
class Advice {
  final String key;
  final String label;
  final bool ok;
  final double deviation; // + hedefin üstü, − hedefin altı, 0 hedefte
  final String status; // kısa durum cümlesi
  final String meaning; // ne anlama geliyor
  final String cue; // nasıl düzeltilir
  const Advice({
    required this.key,
    required this.label,
    required this.ok,
    required this.deviation,
    required this.status,
    required this.meaning,
    required this.cue,
  });
}

double _deviation(PostureItem i) {
  if (i.value < i.target.lo) return i.value - i.target.lo;
  if (i.value > i.target.hi) return i.value - i.target.hi;
  return 0;
}

String _unitText(PostureItem i, double v) =>
    i.key == 'head' ? fmtNum(v, 2) : '${fmtNum(v, 0)}°';

String fmtNum(double v, int digits) => v.toStringAsFixed(digits).replaceAll('.', ',');

Advice adviceFor(PostureItem i) {
  final dev = _deviation(i);
  final low = dev < 0;
  final high = dev > 0;
  final amount = _unitText(i, dev.abs());
  final range = '${_unitText(i, i.target.lo)}–${_unitText(i, i.target.hi)}';
  String status;
  String meaning;
  String cue;
  switch (i.key) {
    case 'knee':
      if (low) {
        status = 'Dizler fazla bükülü ($amount hedefin altında).';
        meaning = 'Aşırı çömelme yer değiştirmeyi yavaşlatır ve bacakları çabuk yorar; ilk adım gecikir.';
        cue = 'Kalçayı biraz yukarı al, dizleri hafifçe aç. Ağırlık ayakların ön yarısında kalsın.';
      } else if (high) {
        status = 'Dizler fazla dik ($amount hedefin üstünde).';
        meaning = 'Dik duruşta yerden itme ve yön değiştirme gücü azalır; yanlara hızlı çıkış zorlaşır.';
        cue = 'Dizleri ayak uçlarının üzerine gelecek kadar bük; "yaylanabilir" bir duruş ara.';
      } else {
        status = 'Diz açısı hedef aralıkta.';
        meaning = 'Bacaklar hem güç üretmeye hem hızlı yön değiştirmeye hazır.';
        cue = 'Bu açıyı vuruş aralarında da koru.';
      }
      break;
    case 'hip':
      if (low) {
        status = 'Kalça fazla kapalı ($amount hedefin altında).';
        meaning = 'Gövde çok öne kapanmış ya da aşırı çömelinmiş olabilir; nefes ve görüş alanı kısıtlanır.';
        cue = 'Göğsü biraz aç, kalçayı geriye ve yukarı doğru hafif aç.';
      } else if (high) {
        status = 'Kalça yeterince bükülmemiş ($amount hedefin üstünde).';
        meaning = 'Ağırlık topuklara kayar, öne doğru hızlı hareket ve dönüş zayıflar.';
        cue = 'Kalçayı geriye ve aşağı gönder (otur gibi), gövdeyi bükülen kalçadan öne eğ.';
      } else {
        status = 'Kalça açısı hedef aralıkta.';
        meaning = 'Ağırlık merkezi alçak ve dengeli; dönüş için uygun.';
        cue = 'Kalça dönüşü sırasında bu seviyeyi korumaya çalış.';
      }
      break;
    case 'trunk':
      if (low) {
        status = 'Gövde fazla dik ($amount hedefin altında).';
        meaning = 'Ağırlık geride kalır; masaya yaklaşma ve kısa toplara hamle yavaşlar.';
        cue = 'Göğsü hafifçe öne eğ, omuzlar dizlerin hizasına yaklaşsın; sırtı düz tut.';
      } else if (high) {
        status = 'Gövde fazla öne eğik ($amount hedefin üstünde).';
        meaning = 'Sırt yuvarlanabilir, denge öne kayar ve bel üzerindeki yük artar.';
        cue = 'Sırtı dik tut, eğilmeyi bel yerine kalçadan yap; bakışı topa çevir.';
      } else {
        status = 'Gövde eğimi hedef aralıkta.';
        meaning = 'Hem denge hem topa yakınlık için uygun eğim.';
        cue = 'Eğimi serviste ve karşılamada da sürdür.';
      }
      break;
    default: // head
      if (high) {
        status = 'Baş omuzların önünde (hedefin $amount üstünde).';
        meaning = 'Baş öne çıkınca boyun ve omuzlara yük biner; denge öne kayar.';
        cue = 'Boynu uzat, çeneyi hafif içeri al; kulağı omuz hizasına doğru getir.';
      } else {
        status = 'Baş konumu hedef aralıkta.';
        meaning = 'Boyun nötr; bakış topa dengeli yönelmiş.';
        cue = 'Yorgunlukta başın öne düşmediğini ara ara kontrol et.';
      }
      break;
  }
  return Advice(
    key: i.key,
    label: i.label,
    ok: i.ok,
    deviation: dev,
    status: i.ok ? status : '$status Hedef: $range.',
    meaning: meaning,
    cue: cue,
  );
}

/// Aralık genişliğine göre normalleştirilmiş sapmaya göre, en çok sapandan başlayarak sıralı maddeler.
List<PostureItem> priorityItems(PostureResult r) {
  final off = r.items.where((i) => !i.ok).toList();
  off.sort((a, b) => (b.target.distance(b.value) / b.target.width)
      .compareTo(a.target.distance(a.value) / a.target.width));
  return off;
}

String overallComment(PostureResult r) {
  final total = r.items.length;
  final okCount = r.items.where((i) => i.ok).length;
  if (total == 0) return '';
  if (okCount == total) {
    return 'Tüm ölçümler hedef aralıkta. Hazır duruşunuz dengeli görünüyor.';
  }
  final first = priorityItems(r).first;
  return '$total ölçümden $okCount tanesi hedefte. Önce "${first.label}" üzerinde çalışın.';
}

// ---------------------------------------------------------------------------
// İdeal (hedef) duruş çizimi
// ---------------------------------------------------------------------------

class FigurePoints {
  final Pt ankle;
  final Pt knee;
  final Pt hip;
  final Pt shoulder;
  final Pt ear;
  const FigurePoints(this.ankle, this.knee, this.hip, this.shoulder, this.ear);

  double get hipAngle => angleDeg(shoulder, hip, knee);
}

Pt _dir(double angleFromUpDeg, double facing, double len) {
  final a = angleFromUpDeg * math.pi / 180;
  return Pt(math.sin(a) * facing * len, -math.cos(a) * len);
}

/// Sporcunun kendi kemik uzunluklarıyla, ayak bileğine sabitlenmiş ideal duruş noktaları (0..1 normalize).
/// Yan görünüm gerekir; eklemler bulunamazsa null.
FigurePoints? idealFigure(Joints j, double w, double h, {String? side}) {
  final s = side ?? chooseSide([j]);
  Joint? get(String k) {
    final v = j['$s$k'];
    if (v == null || v.c < 0.2) return null;
    return v;
  }

  final sh = get('Shoulder');
  final hip = get('Hip');
  final knee = get('Knee');
  final ank = get('Ankle');
  if (sh == null || hip == null || knee == null || ank == null) return null;
  Pt p(Joint q) => Pt(q.x * w, q.y * h);
  double dist(Pt a, Pt b) => math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2));
  final pSh = p(sh);
  final pHip = p(hip);
  final pKnee = p(knee);
  final pAnk = p(ank);
  final ls = dist(pKnee, pAnk);
  final lt = dist(pHip, pKnee);
  final ltr = dist(pSh, pHip);
  if (ls <= 0 || lt <= 0 || ltr <= 0) return null;

  final ear = get('Ear');
  final nose = j['nose'];
  double facing;
  if (ear != null && nose != null && nose.c >= 0.2) {
    facing = nose.x >= ear.x ? 1.0 : -1.0;
  } else {
    facing = pKnee.x >= pAnk.x ? 1.0 : -1.0;
  }

  const kneeIdeal = Standards.idealKnee;
  const sLean = Standards.idealShank;
  const trunkIdeal = Standards.idealTrunk;

  final d1 = _dir(sLean, facing, ls);
  final kneeP = Pt(pAnk.x + d1.x, pAnk.y + d1.y);
  final d2 = _dir(sLean - (180 - kneeIdeal), facing, lt);
  final hipP = Pt(kneeP.x + d2.x, kneeP.y + d2.y);
  final d3 = _dir(trunkIdeal, facing, ltr);
  final shP = Pt(hipP.x + d3.x, hipP.y + d3.y);

  var earDy = ear != null ? (pSh.y - ear.y * h) : 0.0;
  if (earDy < 0.1 * ltr) earDy = 0.3 * ltr;
  final earP = Pt(shP.x + Standards.idealHead * ltr * facing, shP.y - earDy);

  Pt n(Pt q) => Pt(q.x / w, q.y / h);
  return FigurePoints(n(pAnk), n(kneeP), n(hipP), n(shP), n(earP));
}

/// Fotoğraf olmadan gösterilecek standart şema (normalize koordinat, sağa bakan).
FigurePoints schematicFigure() {
  const ls = 0.22;
  const lt = 0.24;
  const ltr = 0.30;
  const kneeIdeal = Standards.idealKnee;
  const sLean = Standards.idealShank;
  const trunkIdeal = Standards.idealTrunk;
  const ankle = Pt(0.42, 0.88);
  final d1 = _dir(sLean, 1, ls);
  final kneeP = Pt(ankle.x + d1.x, ankle.y + d1.y);
  final d2 = _dir(sLean - (180 - kneeIdeal), 1, lt);
  final hipP = Pt(kneeP.x + d2.x, kneeP.y + d2.y);
  final d3 = _dir(trunkIdeal, 1, ltr);
  final shP = Pt(hipP.x + d3.x, hipP.y + d3.y);
  final earP = Pt(shP.x + Standards.idealHead * ltr, shP.y - 0.3 * ltr);
  return FigurePoints(ankle, kneeP, hipP, shP, earP);
}

// ---------------------------------------------------------------------------
// Video: kareler boyunca istatistik
// ---------------------------------------------------------------------------

class SeriesStat {
  final String key;
  final String label;
  final int count;
  final double mean;
  final double sd;
  final double min;
  final double max;
  final double pctInTarget; // 0..100
  const SeriesStat(this.key, this.label, this.count, this.mean, this.sd, this.min, this.max, this.pctInTarget);
}

Map<String, SeriesStat> postureStats(Iterable<PostureResult?> results) {
  final values = <String, List<double>>{};
  final labels = <String, String>{};
  final ranges = <String, Range>{};
  for (final r in results) {
    if (r == null) continue;
    for (final i in r.items) {
      if (i.value.isNaN) continue;
      values.putIfAbsent(i.key, () => []).add(i.value);
      labels[i.key] = i.label;
      ranges[i.key] = i.target;
    }
  }
  final out = <String, SeriesStat>{};
  values.forEach((key, list) {
    final n = list.length;
    final mean = list.reduce((a, b) => a + b) / n;
    var ss = 0.0;
    var lo = list.first;
    var hi = list.first;
    var inT = 0;
    for (final v in list) {
      ss += (v - mean) * (v - mean);
      if (v < lo) lo = v;
      if (v > hi) hi = v;
      if (ranges[key]!.contains(v)) inT++;
    }
    final sd = n > 1 ? math.sqrt(ss / (n - 1)) : 0.0;
    out[key] = SeriesStat(key, labels[key]!, n, mean, sd, lo, hi, 100.0 * inT / n);
  });
  return out;
}

/// Kaydedilmiş ölçümün ayrıntılarından postür sonucu kurar.
PostureResult? postureFromDetails(Map<String, dynamic> items, String side) {
  const labels = {
    'knee': 'Diz açısı',
    'hip': 'Kalça açısı',
    'trunk': 'Gövde eğimi',
    'head': 'Baş ofseti',
  };
  const units = {'knee': '°', 'hip': '°', 'trunk': '°', 'head': 'x gövde'};
  const ranges = {
    'knee': Standards.kneeRange,
    'hip': Standards.hipRange,
    'trunk': Standards.trunkRange,
    'head': Standards.headRange,
  };
  final list = <PostureItem>[];
  for (final key in const ['knee', 'hip', 'trunk', 'head']) {
    final v = items[key];
    if (v is num) {
      list.add(PostureItem(key, labels[key]!, units[key]!, v.toDouble(), ranges[key]!));
    }
  }
  if (list.isEmpty) return null;
  return PostureResult(side, list);
}
