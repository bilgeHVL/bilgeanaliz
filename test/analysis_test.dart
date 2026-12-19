import 'dart:math' as math;

import 'package:bilge_vision/bilge_vision.dart';
import 'package:bilgeanaliz/analysis/agility.dart';
import 'package:bilgeanaliz/analysis/jump.dart';
import 'package:bilgeanaliz/analysis/pose_math.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
