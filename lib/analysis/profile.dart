import 'dart:convert';

import '../data/models.dart';

/// Bir ölçüm grubunun (test + alt tür) güncel durumu.
class TestSummary {
  final String key;
  final Measurement last;
  final double? previous;
  final double best;
  final int count;
  final int daysAgo;
  final double? goal;
  const TestSummary({
    required this.key,
    required this.last,
    required this.previous,
    required this.best,
    required this.count,
    required this.daysAgo,
    required this.goal,
  });

  String get label => measurementLabel(last);
  bool get lower => lowerIsBetter(last.type);

  /// Son sonucun kişisel en iyiye oranı (%). Sıfır ya da eksi değer alabilen testte null.
  double? get pctOfBest => _ratio(last.value, best, lower);

  /// Son sonucun hedefe oranı (%), 100 ve üstü hedefe ulaşıldı demektir.
  double? get pctOfGoal => goal == null ? null : _ratio(last.value, goal!, lower);

  bool get goalReached => goal != null && (lower ? last.value <= goal! : last.value >= goal!);

  /// true iyileşme, false gerileme, null aynı ya da karşılaştırma yok.
  bool? get improved {
    final p = previous;
    if (p == null || (last.value - p).abs() < 1e-9) return null;
    return lower ? last.value < p : last.value > p;
  }

  /// Dört haftadan eski ölçüm güncel durumu göstermez.
  bool get stale => daysAgo > 28;
}

double? _ratio(double v, double ref, bool lower) {
  if (v <= 0 || ref <= 0) return null;
  return (lower ? ref / v : v / ref) * 100;
}

/// Tüm ölçümleri gruplayıp özetler; sıra kTypeNames sırasıdır.
List<TestSummary> summarizeTests(List<Measurement> all, Map<String, double> goals, DateTime now) {
  final groups = <String, List<Measurement>>{};
  for (final m in all) {
    groups.putIfAbsent(measurementKey(m), () => []).add(m);
  }
  final out = <TestSummary>[];
  groups.forEach((key, list) {
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final lower = lowerIsBetter(list.first.type);
    final values = list.map((m) => m.value);
    final d = DateTime.fromMillisecondsSinceEpoch(list.first.createdAt);
    // UTC gün farkı: yaz saati geçişinde 23 saatlik gün eksik sayılmasın.
    final days = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
    out.add(TestSummary(
      key: key,
      last: list.first,
      previous: list.length > 1 ? list[1].value : null,
      best: values.reduce((a, b) => lower ? (a < b ? a : b) : (a > b ? a : b)),
      count: list.length,
      daysAgo: days,
      goal: goals[key],
    ));
  });
  final order = kTypeNames.keys.toList();
  out.sort((a, b) {
    final c = order.indexOf(a.last.type).compareTo(order.indexOf(b.last.type));
    return c != 0 ? c : a.key.compareTo(b.key);
  });
  return out;
}

/// Yana çıkışta sağ ve sol tarafın karşılaştırması (aynı mesafe, yön başına son 5 ölçümün ortalaması).
class SideCompare {
  final double right;
  final double left;
  const SideCompare(this.right, this.left);

  double get diffPct => (right - left).abs() / ((right + left) / 2) * 100;
  String get slower => right > left ? 'Sağ' : 'Sol';
}

SideCompare? compareSides(List<Measurement> all) {
  final list = all.where((m) => m.type == 'lateral').toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  if (list.isEmpty) return null;
  final variant = variantName(list.first);
  final side = <String, List<double>>{'Sağ': [], 'Sol': []};
  for (final m in list) {
    if (variantName(m) != variant) continue;
    try {
      final dir = (jsonDecode(m.details) as Map<String, dynamic>)['direction'];
      final v = side[dir];
      if (v != null && v.length < 5) v.add(m.value);
    } catch (_) {}
  }
  double mean(List<double> v) => v.reduce((a, b) => a + b) / v.length;
  if (side['Sağ']!.isEmpty || side['Sol']!.isEmpty) return null;
  return SideCompare(mean(side['Sağ']!), mean(side['Sol']!));
}
