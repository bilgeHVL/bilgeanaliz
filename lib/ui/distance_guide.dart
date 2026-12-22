import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../analysis/distance.dart';
import '../theme.dart';
import 'widgets.dart';

/// Önizleme üzerine sanal ölçüm çizgileri: baş ve zemin çizgisi (boy + hedef mesafeye göre),
/// isteğe bağlı yerdeki iki işaret arasındaki genişlik.
class DistanceGuide extends StatefulWidget {
  final double fovDeg;
  final double videoAspect; // uzun kenar / kısa kenar
  final bool landscape;
  final int heightCm;
  final double distanceM;
  final double? markerWidthM;

  const DistanceGuide({
    super.key,
    required this.fovDeg,
    required this.videoAspect,
    required this.landscape,
    required this.heightCm,
    required this.distanceM,
    this.markerWidthM,
  });

  @override
  State<DistanceGuide> createState() => _DistanceGuideState();
}

class _DistanceGuideState extends State<DistanceGuide> {
  double ground = 0.92; // görüntü yüksekliğine oranla zemin çizgisi

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        // Önizleme görüntüyü sığdırır (kırpmaz); çizimi görüntünün kapladığı alana göre yap.
        final aspect = widget.landscape ? widget.videoAspect : 1 / widget.videoAspect;
        var w = box.maxWidth;
        var h = w / aspect;
        if (h > box.maxHeight) {
          h = box.maxHeight;
          w = h * aspect;
        }
        return Center(
          child: SizedBox(
            width: w,
            height: h,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onVerticalDragUpdate: (d) => setState(() {
                ground = (ground + d.delta.dy / h).clamp(0.55, 0.98).toDouble();
              }),
              child: CustomPaint(
                size: Size(w, h),
                painter: _GuidePainter(widget, ground),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GuidePainter extends CustomPainter {
  final DistanceGuide g;
  final double ground;
  _GuidePainter(this.g, this.ground);

  void _label(Canvas canvas, String text, Offset at, Color color, double maxWidth) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700, backgroundColor: Colors.black54),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);
    tp.paint(canvas, at);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final f = Distance.focal(math.max(size.width, size.height), g.fovDeg);
    final person = Distance.pixels(focalPx: f, sizeM: g.heightCm / 100, distanceM: g.distanceM);
    final yGround = size.height * ground;
    final yHead = yGround - person;
    final cx = size.width / 2;

    final line = Paint()
      ..color = C.lime
      ..strokeWidth = 2;
    final soft = Paint()
      ..color = C.lime.withOpacity(0.5)
      ..strokeWidth = 1;

    canvas.drawLine(Offset(0, yGround), Offset(size.width, yGround), line);
    _label(canvas, 'ZEMİN: ayaklar bu çizgide', Offset(8, yGround - 16), C.lime, size.width - 16);

    for (var y = 0.0; y < size.height; y += 14) {
      canvas.drawLine(Offset(cx, y), Offset(cx, math.min(y + 7, size.height)), soft);
    }

    if (yHead >= 0) {
      for (var x = 0.0; x < size.width; x += 16) {
        canvas.drawLine(Offset(x, yHead), Offset(math.min(x + 10, size.width), yHead), line);
      }
      _label(canvas, 'BAŞ: ${g.heightCm} cm · ${fmt(g.distanceM)} m', Offset(8, yHead + 4), C.lime,
          size.width - 16);
    } else {
      _label(canvas, 'Sporcu bu mesafede kadraja sığmaz: mesafeyi artırın', const Offset(8, 8), C.orange,
          size.width - 16);
    }

    final m = g.markerWidthM;
    if (m != null) {
      final half = Distance.pixels(focalPx: f, sizeM: m, distanceM: g.distanceM) / 2;
      if (half <= size.width / 2) {
        final mark = Paint()
          ..color = C.orange
          ..strokeWidth = 4;
        for (final x in [cx - half, cx + half]) {
          canvas.drawLine(Offset(x, yGround - 36), Offset(x, math.min(yGround + 12, size.height)), mark);
        }
        _label(canvas, 'İşaretler: ${fmt(m)} m', Offset(cx - 50, yGround - 56), C.orange, 140);
      } else {
        _label(canvas, '${fmt(m)} m işaretler sığmıyor: uzaklaşın ya da yatay çekin',
            Offset(8, size.height * 0.5), C.orange, size.width - 16);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GuidePainter old) =>
      old.ground != ground ||
      old.g.distanceM != g.distanceM ||
      old.g.heightCm != g.heightCm ||
      old.g.fovDeg != g.fovDeg ||
      old.g.landscape != g.landscape;
}

/// Kayıttan sonra tahmini mesafeyi gösteren kart metni.
class DistanceCheckText extends StatelessWidget {
  final double? estimated;
  final double? target;
  const DistanceCheckText({super.key, required this.estimated, required this.target});

  @override
  Widget build(BuildContext context) {
    final e = estimated;
    final t = target;
    if (e == null || t == null) {
      return const Text(
        'Mesafe doğrulanamadı (sporcunun boyu girilmemiş, video galeriden seçilmiş ya da duruş algılanamadı).',
        style: TextStyle(color: C.muted, fontSize: 12),
      );
    }
    final ok = Distance.isOk(e, t);
    return Text(
      ok
          ? '✓ Mesafe uygun: tahmini ${fmt(e)} m (hedef ${fmt(t)} m)'
          : '! Mesafe hedeften farklı: tahmini ${fmt(e)} m (hedef ${fmt(t)} m). '
              'Ölçümü aynı mesafeden tekrarlayın.',
      style: TextStyle(color: ok ? C.lime : C.orange, fontSize: 12, fontWeight: FontWeight.w600),
    );
  }
}
