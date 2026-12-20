import 'dart:convert';

import '../analysis/posture_advice.dart';
import '../analysis/training_load.dart';
import '../data/models.dart';

enum ReportPeriod { week, month }

extension ReportPeriodX on ReportPeriod {
  int get days => this == ReportPeriod.week ? 7 : 30;
  String get title => this == ReportPeriod.week ? 'Haftalık' : 'Aylık';
}

/// Bir test (ve reaksiyonda bir mod) için dönem istatistikleri.
class TestGroup {
  final String key;
  final String label;
  final String unit;
  final int digits;
  final bool lowerBetter;
  final List<Measurement> items; // eskiden yeniye, dönem içi
  final double? prevMean; // önceki dönem ortalaması
  const TestGroup({
    required this.key,
    required this.label,
    required this.unit,
    required this.digits,
    required this.lowerBetter,
    required this.items,
    required this.prevMean,
  });

  List<double> get values => items.map((m) => m.value).toList();
  double get mean => values.reduce((a, b) => a + b) / values.length;
  double get last => items.last.value;
  double get first => items.first.value;
  double get best => lowerBetter
      ? values.reduce((a, b) => a < b ? a : b)
      : values.reduce((a, b) => a > b ? a : b);

  double? get change => prevMean == null ? null : mean - prevMean!;

  /// true iyileşme, false kötüleşme, null belirsiz/değişim yok.
  bool? get improved {
    final c = change;
    if (c == null || c.abs() < 1e-9) return null;
    return lowerBetter ? c < 0 : c > 0;
  }
}

class PostureLine {
  final String label;
  final String value;
  final String target;
  final bool ok;
  final String status;
  final String cue;
  const PostureLine(this.label, this.value, this.target, this.ok, this.status, this.cue);
}

class ReportData {
  final Athlete athlete;
  final ReportPeriod period;
  final int fromDay;
  final int toDay; // dahil
  final List<TestGroup> tests;
  final int trainingMinutes;
  final int trainingSessions;
  final double trainingLoad;
  final double? avgRpe;
  final double? avgHooper;
  final List<ComboMinutes> combos;
  final List<int> bucketMinutes;
  final List<String> bucketLabels;
  final LoadSummary? loadSummary;
  final int? prevTrainingMinutes;
  final List<PostureLine> posture;
  final double? postureScore;
  const ReportData({
    required this.athlete,
    required this.period,
    required this.fromDay,
    required this.toDay,
    required this.tests,
    required this.trainingMinutes,
    required this.trainingSessions,
    required this.trainingLoad,
    required this.avgRpe,
    required this.avgHooper,
    required this.combos,
    required this.bucketMinutes,
    required this.bucketLabels,
    required this.loadSummary,
    required this.prevTrainingMinutes,
    required this.posture,
    required this.postureScore,
  });
}

String _groupKey(Measurement m) => m.type == 'reaction' ? 'reaction:${modeName(m.protocol)}' : m.type;

String _groupLabel(Measurement m) {
  if (m.type == 'reaction') {
    final n = modeName(m.protocol);
    return n.isEmpty ? 'Reaksiyon' : 'Reaksiyon · $n';
  }
  return kTypeNames[m.type] ?? m.type;
}

int _digits(String type) => (type == 'reaction' || type == 'agility') ? 0 : 1;

const List<String> _order = ['jump', 'posture', 'reaction', 'agility'];

ReportData buildReportData({
  required Athlete athlete,
  required ReportPeriod period,
  required DateTime now,
  required List<Measurement> measurements,
  required List<Training> trainings,
}) {
  final today = dayStart(now);
  final days = period.days;
  final fromDt = DateTime(now.year, now.month, now.day - (days - 1));
  final from = fromDt.millisecondsSinceEpoch;
  final prevFrom = DateTime(now.year, now.month, now.day - (2 * days - 1)).millisecondsSinceEpoch;
  final endExclusive = DateTime(now.year, now.month, now.day + 1).millisecondsSinceEpoch;

  bool inCur(int ms) => ms >= from && ms < endExclusive;
  bool inPrev(int ms) => ms >= prevFrom && ms < from;

  final cur = <String, List<Measurement>>{};
  final prev = <String, List<Measurement>>{};
  final sample = <String, Measurement>{};
  for (final m in measurements) {
    final k = _groupKey(m);
    if (inCur(m.createdAt)) {
      cur.putIfAbsent(k, () => []).add(m);
      sample[k] = m;
    } else if (inPrev(m.createdAt)) {
      prev.putIfAbsent(k, () => []).add(m);
    }
  }
  final groups = <TestGroup>[];
  final keys = cur.keys.toList();
  keys.sort((a, b) {
    final ta = a.split(':').first;
    final tb = b.split(':').first;
    final c = _order.indexOf(ta).compareTo(_order.indexOf(tb));
    return c != 0 ? c : a.compareTo(b);
  });
  for (final k in keys) {
    final items = cur[k]!..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final s = sample[k]!;
    double? pm;
    final p = prev[k];
    if (p != null && p.isNotEmpty) {
      pm = p.map((e) => e.value).reduce((a, b) => a + b) / p.length;
    }
    groups.add(TestGroup(
      key: k,
      label: _groupLabel(s),
      unit: s.unit,
      digits: _digits(s.type),
      lowerBetter: lowerIsBetter(s.type),
      items: items,
      prevMean: pm,
    ));
  }

  // Postür: dönemdeki en son ölçüm
  final posture = <PostureLine>[];
  double? postureScore;
  final postureList = cur['posture'];
  if (postureList != null && postureList.isNotEmpty) {
    final last = postureList.last;
    try {
      final d = jsonDecode(last.details) as Map<String, dynamic>;
      final r = postureFromDetails((d['items'] as Map<String, dynamic>?) ?? {}, (d['side'] as String?) ?? 'l');
      if (r != null) {
        postureScore = r.score;
        for (final i in r.items) {
          final a = adviceFor(i);
          final isHead = i.key == 'head';
          String f(double v) => v.toStringAsFixed(isHead ? 2 : 0).replaceAll('.', ',');
          posture.add(PostureLine(
            i.label,
            isHead ? f(i.value) : '${f(i.value)}°',
            isHead ? '${f(i.target.lo)}–${f(i.target.hi)}' : '${f(i.target.lo)}–${f(i.target.hi)}°',
            i.ok,
            a.status,
            a.cue,
          ));
        }
      }
    } catch (_) {}
  }

  // Antrenman
  final curTr = trainings.where((t) => t.day >= from && t.day <= today).toList();
  final prevTr = trainings.where((t) => t.day >= prevFrom && t.day < from).toList();
  var minutes = 0;
  var load = 0.0;
  var rpeSum = 0;
  var rpeN = 0;
  var hSum = 0;
  var hN = 0;
  for (final t in curTr) {
    minutes += t.minutes;
    load += t.load;
    if (t.rpe > 0) {
      rpeSum += t.rpe;
      rpeN++;
    }
    final h = t.hooper;
    if (h != null) {
      hSum += h;
      hN++;
    }
  }
  var prevMinutes = 0;
  for (final t in prevTr) {
    prevMinutes += t.minutes;
  }

  final bucketMinutes = <int>[];
  final bucketLabels = <String>[];
  if (period == ReportPeriod.week) {
    for (var i = days - 1; i >= 0; i--) {
      final d0 = DateTime(now.year, now.month, now.day - i);
      final ms = d0.millisecondsSinceEpoch;
      var sum = 0;
      for (final t in curTr) {
        if (t.day == ms) sum += t.minutes;
      }
      bucketMinutes.add(sum);
      bucketLabels.add('${d0.day}/${d0.month}');
    }
  } else {
    final wb = weeklyBuckets(trainings, now.millisecondsSinceEpoch, weeks: 5);
    for (final b in wb) {
      bucketMinutes.add(b.minutes);
      final d = DateTime.fromMillisecondsSinceEpoch(b.start);
      bucketLabels.add('${d.day}/${d.month}');
    }
  }

  return ReportData(
    athlete: athlete,
    period: period,
    fromDay: from,
    toDay: today,
    tests: groups,
    trainingMinutes: minutes,
    trainingSessions: curTr.length,
    trainingLoad: load,
    avgRpe: rpeN == 0 ? null : rpeSum / rpeN,
    avgHooper: hN == 0 ? null : hSum / hN,
    combos: comboTotals(curTr),
    bucketMinutes: bucketMinutes,
    bucketLabels: bucketLabels,
    loadSummary: trainings.isEmpty ? null : summarizeLoad(trainings, today),
    prevTrainingMinutes: prevTr.isEmpty ? null : prevMinutes,
    posture: posture,
    postureScore: postureScore,
  );
}

String _n(double v, int digits) => v.toStringAsFixed(digits).replaceAll('.', ',');

/// Her test için tek cümlelik yorum.
String commentFor(TestGroup g) {
  final cnt = g.items.length;
  final mean = _n(g.mean, g.digits);
  final c = g.change;
  if (c == null) {
    return '$cnt ölçümde ortalama $mean ${g.unit}. Karşılaştırmak için önceki dönemde ölçüm yok.';
  }
  final diff = '${c >= 0 ? '+' : '−'}${_n(c.abs(), g.digits)} ${g.unit}';
  final imp = g.improved;
  final verdict = imp == null ? 'değişim yok' : (imp ? 'iyileşme' : 'geriye gidiş');
  return '$cnt ölçümde ortalama $mean ${g.unit}; önceki döneme göre $diff ($verdict).';
}
