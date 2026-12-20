import 'dart:math' as math;

import '../data/models.dart';

const int msPerDay = 86400000;

/// Antrenman türleri.
const List<String> kTrainingKinds = ['Masa başı', 'Fiziksel', 'Maç', 'Turnuva'];

/// Masa tenisine özel hazır kombinasyon / alıştırma adları.
const List<String> kComboPresets = [
  'Isınma',
  'FH-FH ayak çalışması',
  'FH-BH geçişli',
  'Orta-FH-BH',
  'Rastgele top (random)',
  'Çoklu top (multiball)',
  'Servis çalışması',
  'Servis karşılama',
  'Servis + 3. top',
  'Blok / kontra',
  'Açılış topspin',
  'Kısa oyun (push-flick)',
  'Maç / puanlı oyun',
  'Fiziksel (masadan uzak)',
  'Esneme / soğuma',
];

class WeekBucket {
  final int start; // hafta başlangıcı (pazartesi 00:00, ms)
  final int minutes;
  final double load;
  final int sessions;
  const WeekBucket(this.start, this.minutes, this.load, this.sessions);
}

/// Verilen günün haftasının pazartesi başlangıcı.
int weekStart(int dayMs) {
  final d = DateTime.fromMillisecondsSinceEpoch(dayMs);
  final monday = DateTime(d.year, d.month, d.day - (d.weekday - 1));
  return monday.millisecondsSinceEpoch;
}

/// Son [weeks] haftanın toplamları, eskiden yeniye. Son eleman içinde bulunulan hafta.
List<WeekBucket> weeklyBuckets(List<Training> list, int nowMs, {int weeks = 8}) {
  final thisWeek = weekStart(dayStart(DateTime.fromMillisecondsSinceEpoch(nowMs)));
  final out = <WeekBucket>[];
  for (var i = weeks - 1; i >= 0; i--) {
    final start = DateTime.fromMillisecondsSinceEpoch(thisWeek);
    final s = DateTime(start.year, start.month, start.day - 7 * i).millisecondsSinceEpoch;
    final e = DateTime(start.year, start.month, start.day - 7 * i + 7).millisecondsSinceEpoch;
    var min = 0;
    var load = 0.0;
    var n = 0;
    for (final t in list) {
      if (t.day >= s && t.day < e) {
        min += t.minutes;
        load += t.load;
        n++;
      }
    }
    out.add(WeekBucket(s, min, load, n));
  }
  return out;
}

class LoadSummary {
  final int minutes;
  final int sessions;
  final double load;
  final double? monotony; // 7 günlük günlük yük ort / sd
  final double? strain; // haftalık yük × monotoni
  final double? acwr; // akut (7 gün) / kronik (28 gün ort. haftalık)
  const LoadSummary({
    required this.minutes,
    required this.sessions,
    required this.load,
    required this.monotony,
    required this.strain,
    required this.acwr,
  });
}

/// [endDay] (dahil) gününe kadar son 7 günün özeti ve ACWR.
/// ACWR için en az 14 günlük veri aralığı gerekir; yoksa null.
LoadSummary summarizeLoad(List<Training> list, int endDay) {
  DateTime dt(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);
  int dayOffset(int n) {
    final e = dt(endDay);
    return DateTime(e.year, e.month, e.day - n).millisecondsSinceEpoch;
  }

  final acuteFrom = dayOffset(6);
  final dailyLoad = List<double>.filled(7, 0);
  var minutes = 0;
  var sessions = 0;
  var acute = 0.0;
  for (final t in list) {
    if (t.day > endDay) continue;
    if (t.day >= acuteFrom) {
      // gün indeksi: 0 = en eski
      var idx = 0;
      for (var i = 0; i < 7; i++) {
        if (t.day == dayOffset(6 - i)) idx = i;
      }
      dailyLoad[idx] += t.load;
      minutes += t.minutes;
      sessions++;
      acute += t.load;
    }
  }
  double? monotony;
  double? strain;
  final mean = acute / 7;
  var varSum = 0.0;
  for (final v in dailyLoad) {
    varSum += (v - mean) * (v - mean);
  }
  final sd = math.sqrt(varSum / 6);
  if (sd > 1e-9) {
    monotony = mean / sd;
    strain = acute * monotony;
  }

  double? acwr;
  final chronicFrom = dayOffset(27);
  var chronicTotal = 0.0;
  var earliest = endDay;
  for (final t in list) {
    if (t.day <= endDay && t.day < earliest) earliest = t.day;
    if (t.day >= chronicFrom && t.day <= endDay) chronicTotal += t.load;
  }
  final spanDays = ((endDay - earliest) / msPerDay).round();
  // Kronik pencere: elde veri olan gün kadar (en çok 28). Aksi halde ilk haftalarda
  // ortalama yapay olarak düşük kalır ve ACWR olduğundan yüksek çıkar.
  final windowDays = math.min(28, spanDays + 1);
  final chronicWeekly = chronicTotal / (windowDays / 7);
  if (spanDays >= 14 && chronicWeekly > 1e-9) {
    acwr = acute / chronicWeekly;
  }
  return LoadSummary(
    minutes: minutes,
    sessions: sessions,
    load: acute,
    monotony: monotony,
    strain: strain,
    acwr: acwr,
  );
}

/// Kombinasyon bazında toplam dakika (çoktan aza).
List<ComboMinutes> comboTotals(Iterable<Training> list) {
  final map = <String, int>{};
  for (final t in list) {
    for (final c in t.combos) {
      map[c.name] = (map[c.name] ?? 0) + c.minutes;
    }
  }
  final out = map.entries.map((e) => ComboMinutes(e.key, e.value)).toList();
  out.sort((a, b) => b.minutes.compareTo(a.minutes));
  return out;
}

String fmtDuration(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m dk';
  if (m == 0) return '$h sa';
  return '$h sa $m dk';
}

String acwrComment(double v) {
  if (v < 0.8) return 'Yük düşük: son hafta alışılmışın altında.';
  if (v <= 1.3) return 'Yük dengeli aralıkta (0,8–1,3).';
  if (v <= 1.5) return 'Yük artışı yüksek; toparlanmaya dikkat.';
  return 'Ani yük artışı: sakatlık riski için dinlenme düşünün.';
}
