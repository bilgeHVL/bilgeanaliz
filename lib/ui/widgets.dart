import 'dart:math' as math;

import 'package:bilge_vision/bilge_vision.dart';
import 'package:flutter/material.dart';

import '../analysis/standards.dart';
import '../theme.dart';

/// 42.6 -> "42,6"
String fmt(double v, [int digits = 1]) => v.toStringAsFixed(digits).replaceAll('.', ',');

/// Türkçe büyük harf: i -> İ, ı -> I.
String trUpper(String s) => s.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();

String fmtDate(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}.${two(d.month)}.${d.year} ${two(d.hour)}:${two(d.minute)}';
}

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.onTap});

  @override
  Widget build(BuildContext context) {
    // Material: dokunma dalgası ve içteki liste satırları kartın üstünde görünsün.
    final inner = Padding(padding: padding, child: child);
    return Material(
      color: C.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: C.line),
      ),
      child: onTap == null
          ? SizedBox(width: double.infinity, child: inner)
          : InkWell(onTap: onTap, child: SizedBox(width: double.infinity, child: inner)),
    );
  }
}

class BigButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool filled;
  const BigButton({super.key, required this.label, required this.onPressed, this.icon, this.filled = true});

  @override
  Widget build(BuildContext context) {
    final bg = filled ? C.orange : C.surface;
    final fg = filled ? C.bg : C.text;
    return SizedBox(
      height: 56,
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: icon == null ? const SizedBox.shrink() : Icon(icon, size: 20),
        label: Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        style: ElevatedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          disabledBackgroundColor: C.surface,
          disabledForegroundColor: C.muted,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: filled ? BorderSide.none : const BorderSide(color: C.line),
          ),
        ),
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  final String text;
  const SectionLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
      child: Text(
        trUpper(text),
        style: const TextStyle(fontSize: 12, letterSpacing: 1.0, color: C.muted, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  const MetricTile({super.key, required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: C.muted)),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: valueColor ?? C.text),
          ),
        ],
      ),
    );
  }
}

class Segmented extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;
  const Segmented({super.key, required this.labels, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: C.line),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: Container(
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == selected ? C.orange : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    labels[i],
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: i == selected ? C.bg : C.muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Hedef aralık göstergesi: değer işaretçisi ve hedef bant.
class RangeGauge extends StatelessWidget {
  final double value;
  final Range target;
  final double min;
  final double max;
  const RangeGauge({super.key, required this.value, required this.target, required this.min, required this.max});

  @override
  Widget build(BuildContext context) {
    final ok = target.contains(value);
    return SizedBox(
      height: 14,
      child: CustomPaint(
        painter: _GaugePainter(value, target, min, max, ok ? C.lime : C.orange),
        size: const Size(double.infinity, 14),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  final double value;
  final Range target;
  final double min;
  final double max;
  final Color color;
  _GaugePainter(this.value, this.target, this.min, this.max, this.color);

  double _x(double v, double w) => ((v - min) / (max - min)).clamp(0.0, 1.0).toDouble() * w;

  @override
  void paint(Canvas canvas, Size size) {
    final track = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 3, size.width, 8),
      const Radius.circular(4),
    );
    canvas.drawRRect(track, Paint()..color = C.line);
    final band = RRect.fromRectAndRadius(
      Rect.fromLTRB(_x(target.lo, size.width), 3, _x(target.hi, size.width), 11),
      const Radius.circular(4),
    );
    canvas.drawRRect(band, Paint()..color = C.rangeBand);
    final mx = _x(value, size.width);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(mx - 2, 0, 4, 14), const Radius.circular(2)),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _GaugePainter old) =>
      old.value != value || old.min != min || old.max != max;
}

/// İskelet katmanı (normalize 0..1 koordinatlar).
class SkeletonPainter extends CustomPainter {
  final Joints joints;
  final String? highlightSide; // 'l' | 'r'
  SkeletonPainter(this.joints, {this.highlightSide});

  static const List<List<String>> bones = [
    ['lShoulder', 'rShoulder'],
    ['lShoulder', 'lElbow'],
    ['lElbow', 'lWrist'],
    ['rShoulder', 'rElbow'],
    ['rElbow', 'rWrist'],
    ['lShoulder', 'lHip'],
    ['rShoulder', 'rHip'],
    ['lHip', 'rHip'],
    ['lHip', 'lKnee'],
    ['lKnee', 'lAnkle'],
    ['rHip', 'rKnee'],
    ['rKnee', 'rAnkle'],
    ['lEar', 'lShoulder'],
    ['rEar', 'rShoulder'],
  ];

  Offset? _pt(String k, Size s) {
    final j = joints[k];
    if (j == null || j.c < 0.2) return null;
    return Offset(j.x * s.width, j.y * s.height);
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final b in bones) {
      final a = _pt(b[0], size);
      final c = _pt(b[1], size);
      if (a == null || c == null) continue;
      final onSide = highlightSide != null && b[0].startsWith(highlightSide!) && b[1].startsWith(highlightSide!);
      canvas.drawLine(
        a,
        c,
        Paint()
          ..color = onSide ? C.lime : C.lime.withOpacity(0.55)
          ..strokeWidth = onSide ? 5 : 3
          ..strokeCap = StrokeCap.round,
      );
    }
    for (final k in joints.keys) {
      final p = _pt(k, size);
      if (p != null) canvas.drawCircle(p, 5, Paint()..color = C.orange);
    }
  }

  @override
  bool shouldRepaint(covariant SkeletonPainter old) => old.joints != joints || old.highlightSide != highlightSide;
}

/// Çok serili çizgi grafik; null değerler boşluk bırakır.
class SeriesChartPainter extends CustomPainter {
  final List<List<double?>> series;
  final List<Color> colors;
  final double? minY;
  final double? maxY;
  final int? cursor; // seri indeksi
  final bool dots;
  SeriesChartPainter({
    required this.series,
    required this.colors,
    this.minY,
    this.maxY,
    this.cursor,
    this.dots = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    var lo = minY ?? double.infinity;
    var hi = maxY ?? -double.infinity;
    var n = 0;
    for (final s in series) {
      n = math.max(n, s.length);
      for (final v in s) {
        if (v == null) continue;
        if (minY == null) lo = math.min(lo, v);
        if (maxY == null) hi = math.max(hi, v);
      }
    }
    if (n < 2 || lo.isInfinite || hi.isInfinite) return;
    if (hi - lo < 1e-9) {
      hi = lo + 1;
    }
    final pad = (hi - lo) * 0.08;
    if (minY == null) lo -= pad;
    if (maxY == null) hi += pad;

    final grid = Paint()
      ..color = C.line
      ..strokeWidth = 1;
    for (var g = 0; g < 4; g++) {
      final y = size.height * g / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    double px(int i) => size.width * i / (n - 1);
    double py(double v) => size.height - (v - lo) / (hi - lo) * size.height;

    for (var si = 0; si < series.length; si++) {
      final paint = Paint()
        ..color = colors[si % colors.length]
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      Path? path;
      for (var i = 0; i < series[si].length; i++) {
        final v = series[si][i];
        if (v == null) {
          if (path != null) canvas.drawPath(path, paint);
          path = null;
          continue;
        }
        final pt = Offset(px(i), py(v));
        if (path == null) {
          path = Path()..moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
        if (dots) canvas.drawCircle(pt, 4, Paint()..color = colors[si % colors.length]);
      }
      if (path != null) canvas.drawPath(path, paint);
    }

    final c = cursor;
    if (c != null && c >= 0 && c < n) {
      canvas.drawLine(
        Offset(px(c), 0),
        Offset(px(c), size.height),
        Paint()
          ..color = C.text
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(covariant SeriesChartPainter old) => true;
}

/// Basit sütun grafik. [highlightLast] son sütunu vurgular.
class BarsPainter extends CustomPainter {
  final List<double> values;
  final List<String> labels;
  final Color color;
  final bool highlightLast;
  BarsPainter({required this.values, required this.labels, this.color = C.orange, this.highlightLast = true});

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    const labelH = 16.0;
    final chartH = size.height - labelH;
    var maxV = 0.0;
    for (final v in values) {
      if (v > maxV) maxV = v;
    }
    if (maxV <= 0) maxV = 1;
    final slot = size.width / values.length;
    final barW = slot * 0.6;
    for (var i = 0; i < values.length; i++) {
      final h = chartH * (values[i] / maxV);
      final x = slot * i + (slot - barW) / 2;
      final isLast = highlightLast && i == values.length - 1;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, chartH - h, barW, h < 2 ? 2 : h), const Radius.circular(4)),
        Paint()..color = isLast ? C.lime : color.withOpacity(0.85),
      );
      if (i < labels.length) {
        final tp = TextPainter(
          text: TextSpan(text: labels[i], style: const TextStyle(color: C.muted, fontSize: 10)),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(slot * i + (slot - tp.width) / 2, chartH + 3));
      }
    }
  }

  @override
  bool shouldRepaint(covariant BarsPainter old) => true;
}
