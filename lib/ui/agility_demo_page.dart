import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'widgets.dart';

/// Çeviklik testinin simülasyonu: ön görünümde iki işaret arasında yan adım.
class AgilityDemoPage extends StatefulWidget {
  const AgilityDemoPage({super.key});

  @override
  State<AgilityDemoPage> createState() => _AgilityDemoPageState();
}

class _AgilityDemoPageState extends State<AgilityDemoPage> with SingleTickerProviderStateMixin {
  static const double countdown = 3;
  static const double window = 15;
  static const double tail = 3;
  static const double total = countdown + window + tail;
  static const double traverseSec = 1.7; // örnek hız (gerçek değerler sporcuya göre değişir)

  late final AnimationController ctrl;
  int speed = 0; // 0 gerçek hız, 1 yavaş

  @override
  void initState() {
    super.initState();
    ctrl = AnimationController(vsync: this, duration: const Duration(seconds: 21))..repeat();
  }

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  void _setSpeed(int i) {
    setState(() => speed = i);
    final v = ctrl.value;
    ctrl.duration = Duration(seconds: i == 0 ? 21 : 42);
    ctrl.repeat(min: 0, max: 1, period: ctrl.duration);
    ctrl.value = v;
  }

  Widget _step(int n, String title, String body) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: C.orange, shape: BoxShape.circle),
            child: Text('$n', style: const TextStyle(color: C.bg, fontWeight: FontWeight.w800, fontSize: 13)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 2),
                Text(body, style: const TextStyle(color: C.muted, fontSize: 13, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Çeviklik testi: örnek uygulama')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          children: [
            Segmented(
              labels: const ['Normal hız', 'Yavaş (0,5x)'],
              selected: speed,
              onChanged: _setSpeed,
            ),
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.all(10),
              child: AnimatedBuilder(
                animation: ctrl,
                builder: (context, _) {
                  final t = ctrl.value * total;
                  return Column(
                    children: [
                      SizedBox(
                        height: 220,
                        width: double.infinity,
                        child: CustomPaint(painter: _AgilityPainter(t)),
                      ),
                      const SizedBox(height: 6),
                      _hud(t),
                    ],
                  );
                },
              ),
            ),
            const SectionLabel('Sahayı kur'),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 150,
                    width: double.infinity,
                    child: CustomPaint(painter: _SetupTopPainter()),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Yere 2,5 m arayla iki işaret (bant ya da huni) koyun. Telefon, işaretlerin ortasının '
                    'karşısında yaklaşık 4 m geride, bel hizasında ve sabit durur. İki işaret ve sporcunun tüm vücudu '
                    'çerçeveye sığmalıdır.',
                    style: TextStyle(color: C.muted, fontSize: 13, height: 1.4),
                  ),
                ],
              ),
            ),
            const SectionLabel('Adım adım'),
            _step(1, 'Başlangıç', 'Sporcu soldaki işaretin yanında, hazır duruşta (dizler hafif bükük) bekler.'),
            _step(2, 'Kayıt', '“Kaydı başlat”a basın. 3 sn geri sayımdan sonra telefon sesli “Başla” der.'),
            _step(3, 'Yan adım', '15 sn boyunca iki işaret arasında yan adımla gidip gelin. Ayakları çaprazlamayın, bakış ileride kalsın.'),
            _step(4, 'Dönüş', 'İşarete ulaşınca dış ayak işaret hizasını geçsin, hızla yön değiştirin. Mümkün olduğunca çok geçiş yapın.'),
            _step(5, 'Sonuç', 'Uygulama geçiş sayısını, ortalama dönüş süresini ve sol/sağ farkını hesaplar.'),
            const SectionLabel('Ne ölçülür?'),
            AppCard(
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('• Geçiş sayısı: 15 sn’de işaretler arası tamamlanan gidiş.', style: TextStyle(fontSize: 13, height: 1.5)),
                  Text('• Ortalama dönüş süresi: iki yön değiştirme arası ortalama süre.', style: TextStyle(fontSize: 13, height: 1.5)),
                  Text('• Sol/sağ farkı: iki yöndeki hareket mesafesi farkı (%).', style: TextStyle(fontSize: 13, height: 1.5)),
                  Text('• İlk tepki: sinyalden harekete geçiş süresi (yaklaşık).', style: TextStyle(fontSize: 13, height: 1.5)),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text(
                'Simülasyondaki hız yalnızca örnektir; gerçek değerler sporcuya ve işaret mesafesine göre değişir.',
                style: TextStyle(color: C.muted, fontSize: 11, height: 1.4),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hud(double t) {
    String label;
    Color color = C.text;
    var count = 0;
    var remaining = window;
    if (t < countdown) {
      label = 'Hazırlan… ${(countdown - t).ceil()}';
      color = C.orange;
    } else if (t < countdown + window) {
      final e = t - countdown;
      label = 'BAŞLA!';
      color = C.lime;
      count = (e / traverseSec).floor();
      remaining = window - e;
    } else {
      label = 'DUR';
      color = C.orange;
      count = (window / traverseSec).floor();
      remaining = 0;
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 18)),
        Text('Kalan ${remaining.toStringAsFixed(1).replaceAll('.', ',')} sn',
            style: const TextStyle(color: C.muted, fontSize: 13)),
        Text('Geçiş: $count', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
      ],
    );
  }
}

class _AgilityPainter extends CustomPainter {
  final double t; // sahne zamanı (sn)
  _AgilityPainter(this.t);

  static const double traverseSec = _AgilityDemoPageState.traverseSec;

  /// Gövdenin yatay konumu 0..1 (0 sol işaret, 1 sağ işaret) ve yön (+1 sağa).
  (double, int) _pos() {
    final e = t - _AgilityDemoPageState.countdown;
    if (e <= 0) return (0.0, 1);
    if (e >= _AgilityDemoPageState.window) {
      final n = (_AgilityDemoPageState.window / traverseSec).floor();
      return (n.isEven ? 0.0 : 1.0, n.isEven ? 1 : -1);
    }
    final k = (e / traverseSec).floor();
    final u = (e - k * traverseSec) / traverseSec;
    final eased = u * u * (3 - 2 * u) * 0.35 + u * 0.65; // dönüşte yavaşlama
    final goingRight = k.isEven;
    return (goingRight ? eased : 1 - eased, goingRight ? 1 : -1);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final ground = size.height * 0.88;
    final left = size.width * 0.14;
    final right = size.width * 0.86;
    canvas.drawLine(
      Offset(size.width * 0.04, ground),
      Offset(size.width * 0.96, ground),
      Paint()
        ..color = C.line
        ..strokeWidth = 3,
    );
    // İşaretler (huni)
    void cone(double x) {
      final p = Path()
        ..moveTo(x - 10, ground)
        ..lineTo(x + 10, ground)
        ..lineTo(x, ground - 28)
        ..close();
      canvas.drawPath(p, Paint()..color = C.orange);
    }

    cone(left);
    cone(right);
    // Mesafe etiketi
    final tp = TextPainter(
      text: const TextSpan(text: '2,5 m', style: TextStyle(color: C.muted, fontSize: 11, fontWeight: FontWeight.w600)),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.drawLine(Offset(left, ground + 10), Offset(right, ground + 10), Paint()
      ..color = C.muted
      ..strokeWidth = 1);
    tp.paint(canvas, Offset((left + right) / 2 - tp.width / 2, ground - 22));

    final (pos, dir) = _pos();
    final cx = left + (right - left) * pos;
    final e = math.max(0.0, t - _AgilityDemoPageState.countdown);
    final moving = t > _AgilityDemoPageState.countdown && e < _AgilityDemoPageState.window;
    final stepPhase = moving ? e * 5.2 : 0.0; // adım sıklığı
    final bob = moving ? math.sin(stepPhase * 2) * 3 : 0.0;

    final hipY = ground - 66 + bob.abs() * -0.5 + 4;
    final shY = hipY - 52;
    final bone = Paint()
      ..color = C.lime
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    // Ayaklar: yön yönündeki ayak açılır, diğeri kapanır
    final spread = moving ? 14 + 12 * (0.5 + 0.5 * math.sin(stepPhase * 2 * math.pi / 2)) : 14.0;
    final lead = Offset(cx + dir * spread, ground);
    final trail = Offset(cx - dir * (spread * 0.6), ground);
    final hip = Offset(cx, hipY);
    final kneeLead = Offset((hip.dx + lead.dx) / 2 + dir * 4, (hip.dy + lead.dy) / 2 - 2);
    final kneeTrail = Offset((hip.dx + trail.dx) / 2 - dir * 4, (hip.dy + trail.dy) / 2 - 2);
    canvas.drawLine(hip, kneeLead, bone);
    canvas.drawLine(kneeLead, lead, bone);
    canvas.drawLine(hip, kneeTrail, bone);
    canvas.drawLine(kneeTrail, trail, bone);
    final sh = Offset(cx, shY);
    canvas.drawLine(hip, sh, bone);
    // Kollar (dirsekler bükük, öne)
    final arm = Paint()
      ..color = C.lime.withOpacity(0.75)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(sh, Offset(cx - 16, shY + 20), arm);
    canvas.drawLine(sh, Offset(cx + 16, shY + 20), arm);
    canvas.drawCircle(Offset(cx, shY - 14), 11, Paint()..color = C.text);
    final dot = Paint()..color = C.orange;
    for (final p in [hip, sh, kneeLead, kneeTrail, lead, trail]) {
      canvas.drawCircle(p, 4, dot);
    }
    // Yön oku
    if (moving) {
      final ay = shY - 40;
      final ax = cx + dir * 4.0;
      final a = Paint()
        ..color = C.orange
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(ax - dir * 14, ay), Offset(ax + dir * 14, ay), a);
      canvas.drawLine(Offset(ax + dir * 14, ay), Offset(ax + dir * 7, ay - 6), a);
      canvas.drawLine(Offset(ax + dir * 14, ay), Offset(ax + dir * 7, ay + 6), a);
    }
  }

  @override
  bool shouldRepaint(covariant _AgilityPainter old) => old.t != t;
}

class _SetupTopPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height * 0.30;
    final l = size.width * 0.2;
    final r = size.width * 0.8;
    final cone = Paint()..color = C.orange;
    canvas.drawCircle(Offset(l, cy), 8, cone);
    canvas.drawCircle(Offset(r, cy), 8, cone);
    canvas.drawLine(Offset(l + 12, cy), Offset(r - 12, cy), Paint()
      ..color = C.line
      ..strokeWidth = 2);
    canvas.drawCircle(Offset(l + 22, cy), 11, Paint()..color = C.lime);
    final phone = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(size.width / 2, size.height * 0.88), width: 30, height: 14),
      const Radius.circular(4),
    );
    canvas.drawRRect(phone, Paint()..color = C.orange);
    final cone2 = Path()
      ..moveTo(size.width / 2, size.height * 0.88 - 7)
      ..lineTo(l - 24, cy - 18)
      ..lineTo(r + 24, cy - 18)
      ..close();
    canvas.drawPath(cone2, Paint()..color = C.orange.withOpacity(0.10));
    void label(String t, Offset at, Color color) {
      final tp = TextPainter(
        text: TextSpan(text: t, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, at);
    }

    label('2,5 m', Offset(size.width / 2 - 16, cy + 6), C.muted);
    label('başlangıç', Offset(l - 18, cy + 14), C.lime);
    label('~4 m · bel hizası · sabit', Offset(size.width / 2 + 24, size.height * 0.80), C.orange);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
