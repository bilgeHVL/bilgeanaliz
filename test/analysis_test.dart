import 'dart:math' as math;

import 'package:bilge_vision/bilge_vision.dart';
import 'package:bilgeanaliz/analysis/agility.dart';
import 'package:bilgeanaliz/analysis/jump.dart';
import 'package:bilgeanaliz/analysis/pose_math.dart';
import 'package:bilgeanaliz/analysis/posture_advice.dart';
import 'package:bilgeanaliz/analysis/standards.dart';
import 'package:bilgeanaliz/analysis/training_load.dart';
import 'package:bilgeanaliz/data/backup.dart';
import 'package:bilgeanaliz/data/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bilgeanaliz/ui/ideas_page.dart';

void main() {
  test('uçuş süresinden yükseklik', () {
    expect(heightFromFlight(0.5), closeTo(30.66, 0.05));
    expect(heightFromFlight(0), 0);
  });

  test('açı hesabı', () {
    expect(angleDeg(const Pt(0, 0), const Pt(1, 1), const Pt(0, 2)), closeTo(90, 0.001));
    expect(angleDeg(const Pt(0, 0), const Pt(0, 1), const Pt(0, 2)), closeTo(180, 0.001));
  });

  test('sıçrama tespiti (sentetik balistik yörünge)', () {
    const g = 9.81;
    const hTrue = 0.40;
    final flight = 2 * math.sqrt(2 * hTrue / g);
    const scale = 0.8 / 1.75;
    final frames = <PoseFrame>[];
    for (var t = 0.0; t < 4.0; t += 1 / 120) {
      var y = 0.85;
      if (t > 1.5 && t < 1.5 + flight) {
        final tt = t - 1.5;
        y = 0.85 - (g * flight / 2 * tt - 0.5 * g * tt * tt) * scale;
      }
      frames.add(PoseFrame(t, {'lAnkle': Joint(0.5, y, 0.9), 'rAnkle': Joint(0.52, y, 0.9)}));
    }
    final found = JumpDetector.detect(frames);
    expect(found.length, 1);
    expect(found.first.heightCm, closeTo(40, 2));
  });

  test('çeviklik: geçiş sayısı', () {
    final frames = <PoseFrame>[];
    for (var i = 0; i < 60 * 18; i++) {
      final t = i / 60.0;
      final x = t < 3.3 ? 0.5 : 0.5 + 0.25 * math.sin(2 * math.pi * (t - 3.3) / 1.1);
      frames.add(PoseFrame(t, {'lHip': Joint(x, 0.5, 0.9), 'rHip': Joint(x + 0.02, 0.5, 0.9)}));
    }
    final r = AgilityAnalyzer.analyze(frames, cueT: 3.0, window: 15);
    expect(r, isNotNull);
    expect(r!.traverses, inInclusiveRange(22, 28));
    expect(r.avgTurnSeconds, closeTo(0.55, 0.05));
  });

  test('yedek dosyası gidiş-dönüş', () {
    final text = BackupCodec.encode([
      {
        'athlete': {'name': 'Ali', 'birth_year': 2010, 'hand': 'Sağ', 'created_at': 1},
        'measurements': [
          {'type': 'jump', 'value': 30.5, 'unit': 'cm', 'details': '{}', 'protocol': 'p', 'created_at': 5}
        ],
        'trainings': [],
      }
    ]);
    final back = BackupCodec.decode(text);
    expect(back.length, 1);
    expect(back.first.athlete['name'], 'Ali');
    expect(back.first.measurements.first['value'], 30.5);
    expect(() => BackupCodec.decode('{"format":"baska"}'), throwsA(isA<BackupFormatException>()));
    expect(() => BackupCodec.decode('bozuk'), throwsA(isA<BackupFormatException>()));
  });

  test('ideal duruş açıları hedef aralıkta', () {
    const j = <String, Joint>{
      'lShoulder': Joint(0.52, 0.3, 0.9),
      'lHip': Joint(0.5, 0.5, 0.9),
      'lKnee': Joint(0.55, 0.7, 0.9),
      'lAnkle': Joint(0.5, 0.9, 0.9),
      'lEar': Joint(0.53, 0.22, 0.9),
      'nose': Joint(0.56, 0.22, 0.9),
    };
    final f = idealFigure(j, 1000, 1000, side: 'l')!;
    Pt px(Pt p) => Pt(p.x * 1000, p.y * 1000);
    final knee = angleDeg(px(f.hip), px(f.knee), px(f.ankle));
    expect(Standards.kneeRange.contains(knee), isTrue);
    expect(knee, closeTo(120, 0.5));
    expect(Standards.hipRange.contains(f.hipAngle), isTrue);
  });

  test('postür yorumu hedef dışında sapmayı verir', () {
    const item = PostureItem('knee', 'Diz açısı', '°', 100, Standards.kneeRange);
    final a = adviceFor(item);
    expect(a.ok, isFalse);
    expect(a.deviation, closeTo(-10, 1e-9));
  });

  test('antrenman yükü, ACWR ve kombinasyon toplamı', () {
    Training t(int offset, int min, int rpe) => Training(
          athleteId: 1,
          day: DateTime(2026, 12, 20 - offset).millisecondsSinceEpoch,
          kind: 'Masa başı',
          minutes: min,
          rpe: rpe,
          combos: [ComboMinutes('Servis çalışması', min)],
          createdAt: 0,
        );
    final list = [t(0, 60, 5), t(1, 60, 5), t(10, 60, 5), t(20, 60, 5)];
    final s = summarizeLoad(list, DateTime(2026, 12, 20).millisecondsSinceEpoch);
    expect(s.minutes, 120);
    expect(s.sessions, 2);
    expect(s.load, closeTo(600, 1e-9));
    // 21 günlük veri: kronik haftalık ort. = 1200 / 3 = 400; ACWR = 600 / 400.
    expect(s.acwr, closeTo(1.5, 1e-9));
    final c = comboTotals(list);
    expect(c.first.minutes, 240);
  });

  test('ACWR: düzenli yükte 1,0 (ilk haftalarda şişmez)', () {
    final end = DateTime(2026, 12, 20);
    final list = <Training>[];
    for (var d = 0; d < 15; d++) {
      list.add(Training(
        athleteId: 1,
        day: DateTime(2026, 12, 20 - d).millisecondsSinceEpoch,
        kind: 'Masa başı',
        minutes: 60,
        rpe: 5,
        combos: const [],
        createdAt: 0,
      ));
    }
    final s = summarizeLoad(list, end.millisecondsSinceEpoch);
    expect(s.acwr, isNotNull);
    expect(s.acwr!, closeTo(1.0, 0.01));
  });

  test('sürüm planı: yüksek öncelik önce, yapılanlar ayrı', () {
    final list = [
      const Idea(title: 'Düşük iş', priority: 0, createdAt: 1),
      const Idea(title: 'Acil iş', priority: 2, module: 1, kind: 2, createdAt: 2, detail: 'ayrıntı'),
      const Idea(title: 'Bitti', status: 2, createdAt: 3),
    ];
    final md = buildVersionPlan(list, now: DateTime(2026, 12, 20));
    expect(md.indexOf('Acil iş') < md.indexOf('Düşük iş'), isTrue);
    expect(md.contains('## Yapılanlar'), isTrue);
    expect(md.contains('Açık not: 2 · Yapılan: 1'), isTrue);
    expect(md.contains('ayrıntı'), isTrue);
  });
}
