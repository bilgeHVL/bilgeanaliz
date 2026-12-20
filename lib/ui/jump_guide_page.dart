import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'widgets.dart';

/// Animasyonlu çubuk adam: yandan CMJ / SJ sıçrama evreleri.
class _Key {
  final double t;
  final double knee; // diz iç açısı (180 = düz)
  final double shank; // kaval kemiği düşeyden öne eğimi
  final double trunk; // gövde eğimi
  const _Key(this.t, this.knee, this.shank, this.trunk);
}

const List<_Key> _cmj = [
  _Key(0.00, 176, 3, 5),
  _Key(0.14, 176, 3, 5),
  _Key(0.38, 95, 30, 40),
  _Key(0.48, 178, 4, 8),
  _Key(0.82, 178, 4, 8),
  _Key(0.90, 135, 22, 30),
  _Key(1.00, 176, 3, 5),
];

const List<_Key> _sj = [
  _Key(0.00, 176, 3, 5),
  _Key(0.12, 176, 3, 5),
  _Key(0.26, 95, 30, 40),
  _Key(0.52, 95, 30, 40),
  _Key(0.58, 178, 4, 8),
  _Key(0.84, 178, 4, 8),
  _Key(0.92, 135, 22, 30),
  _Key(1.00, 176, 3, 5),
];

_Key _lerp(List<_Key> keys, double t) {
  for (var i = 0; i < keys.length - 1; i++) {
    final a = keys[i];
    final b = keys[i + 1];
    if (t >= a.t && t <= b.t) {
      final u = b.t == a.t ? 0.0 : (t - a.t) / (b.t - a.t);
      final e = u * u * (3 - 2 * u); // yumuşak geçiş
      return _Key(t, a.knee + (b.knee - a.knee) * e, a.shank + (b.shank - a.shank) * e,
          a.trunk + (b.trunk - a.trunk) * e);
    }
  }
  return keys.last;
}

/// t (0..1) için evre adı.
String jumpPhaseName(double t, bool sj) {
  if (!sj) {
    if (t < 0.14) return 'Dik dur, hareketsiz bekle';
    if (t < 0.38) return 'Hızlıca çömel (aşağı hareket)';
    if (t < 0.48) return 'Patlayıcı itiş';
    if (t < 0.82) return 'Havada: bacaklar düz';
    return 'Aynı noktaya, düz bacakla in';
  }
  if (t < 0.12) return 'Dik dur';
  if (t < 0.26) return 'Yavaşça çömel (~90° diz)';
  if (t < 0.52) return 'Çömelmede 2–3 sn bekle (aşağı sallanma yok)';
  if (t < 0.58) return 'Doğrudan yukarı it';
  if (t < 0.84) return 'Havada: bacaklar düz';
  return 'Aynı noktaya, düz bacakla in';
}

class JumpFigurePainter extends CustomPainter {
  final double t;
  final bool sj;
  JumpFigurePainter(this.t, this.sj);

  Offset _dir(double angleFromUp, double len) {
    final a = angleFromUp * math.pi / 180;
    return Offset(math.sin(a) * len, -math.cos(a) * len);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final ground = size.height * 0.86;
    final unit = size.height * 0.52; // boy ≈ unit
    final ls = unit * 0.27;
    final lt = unit * 0.27;
    final ltr = unit * 0.33;
    final k = _lerp(sj ? _sj : _cmj, t);

    // Uçuş yüksekliği
    final fs = sj ? 0.58 : 0.48;
    final fe = sj ? 0.84 : 0.82;
    var lift = 0.0;
    if (t > fs && t < fe) {
      final u = (t - fs) / (fe - fs);
      lift = 4 * u * (1 - u) * unit * 0.30;
    }

    canvas.drawLine(
      Offset(size.width * 0.1, ground),
      Offset(size.width * 0.9, ground),
      Paint()
        ..color = C.line
        ..strokeWidth = 3,
    );
    // Başlangıç yüksekliği referansı (ayak bileği tabanı)
    canvas.drawLine(
      Offset(size.width * 0.2, ground - lift - 2),
      Offset(size.width * 0.8, ground - lift - 2),
      Paint()
        ..color = C.lime.withOpacity(lift > 1 ? 0.25 : 0)
        ..strokeWidth = 1,
    );

    final ankle = Offset(size.width * 0.5, ground - 6 - lift);
    final knee = ankle + _dir(k.shank, ls);
    final hip = knee + _dir(k.shank - (180 - k.knee), lt);
    final sh = hip + _dir(k.trunk, ltr);
    final head = sh + _dir(k.trunk * 0.6, unit * 0.12);

    final bone = Paint()
      ..color = C.lime
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(ankle, knee, bone);
    canvas.drawLine(knee, hip, bone);
    canvas.drawLine(hip, sh, bone);
    // Ayak
    canvas.drawLine(ankle, ankle + Offset(unit * 0.09, 0), bone);
    // Eller belde (kollar)
    final elbow = hip + _dir(k.trunk + 55, unit * 0.12) + _dir(k.trunk, ltr * 0.45);
    canvas.drawLine(sh, elbow, Paint()
      ..color = C.lime.withOpacity(0.7)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round);
    canvas.drawLine(elbow, hip, Paint()
      ..color = C.lime.withOpacity(0.7)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round);
    canvas.drawCircle(head, unit * 0.07, Paint()..color = C.text);
    final dot = Paint()..color = C.orange;
    for (final p in [ankle, knee, hip, sh]) {
      canvas.drawCircle(p, 6, dot);
    }

    if (lift > 1) {
      // havada kalma işareti
      final tp = TextPainter(
        text: const TextSpan(
          text: 'uçuş süresi ölçülür',
          style: TextStyle(color: C.lime, fontSize: 12, fontWeight: FontWeight.w700),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(size.width * 0.62, ground - lift - 28));
    }
  }

  @override
  bool shouldRepaint(covariant JumpFigurePainter old) => old.t != t || old.sj != sj;
}

/// Telefonun konumunu gösteren kuş bakışı şema.
class _SetupPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.28;
    final cy = size.height * 0.5;
    // Sporcu
    canvas.drawCircle(Offset(cx, cy), 14, Paint()..color = C.lime);
    // Sporcunun yan yönü oku (kameraya dik değil, kameraya yan duruyor)
    // Telefon
    final px = size.width * 0.82;
    final phone = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(px, cy), width: 16, height: 30),
      const Radius.circular(4),
    );
    canvas.drawRRect(phone, Paint()..color = C.orange);
    // Görüş konisi
    final cone = Path()
      ..moveTo(px - 8, cy)
      ..lineTo(cx - 30, cy - size.height * 0.36)
      ..lineTo(cx - 30, cy + size.height * 0.36)
      ..close();
    canvas.drawPath(cone, Paint()..color = C.orange.withOpacity(0.12));
    // Mesafe oku
    final arrow = Paint()
      ..color = C.muted
      ..strokeWidth = 1.5;
    canvas.drawLine(Offset(cx + 18, cy + 36), Offset(px - 12, cy + 36), arrow);
    void label(String t, Offset at, {Color color = C.muted}) {
      final tp = TextPainter(
        text: TextSpan(text: t, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, at);
    }

    label('2–3 m', Offset((cx + px) / 2 - 18, cy + 40));
    label('Sporcu\n(yan duruş)', Offset(cx - 28, cy - 46), color: C.lime);
    label('Telefon\n(bel hizası,\nsabit)', Offset(px - 24, cy - 56), color: C.orange);
    // Sporcunun baktığı yön (yukarı)
    canvas.drawLine(Offset(cx, cy - 18), Offset(cx, cy - 34), Paint()
      ..color = C.lime
      ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class JumpGuidePage extends StatefulWidget {
  const JumpGuidePage({super.key});

  @override
  State<JumpGuidePage> createState() => _JumpGuidePageState();
}

class _JumpGuidePageState extends State<JumpGuidePage> with SingleTickerProviderStateMixin {
  late final AnimationController ctrl;
  int type = 0; // 0 CMJ, 1 SJ

  @override
  void initState() {
    super.initState();
    ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 5200))..repeat();
  }

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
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

  Widget _bullet(String text, {bool good = true}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(good ? Icons.check_circle : Icons.cancel, size: 16, color: good ? C.lime : C.orange),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13, height: 1.4))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sj = type == 1;
    return Scaffold(
      appBar: AppBar(title: const Text('Sıçrama testi nasıl yapılır?')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          children: [
            Segmented(
              labels: const ['CMJ · yaylanarak', 'SJ · beklemeli'],
              selected: type,
              onChanged: (i) => setState(() => type = i),
            ),
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
              child: AnimatedBuilder(
                animation: ctrl,
                builder: (context, _) {
                  return Column(
                    children: [
                      SizedBox(
                        height: 230,
                        width: double.infinity,
                        child: CustomPaint(painter: JumpFigurePainter(ctrl.value, sj)),
                      ),
                      Text(jumpPhaseName(ctrl.value, sj),
                          style: const TextStyle(fontWeight: FontWeight.w700, color: C.orange)),
                    ],
                  );
                },
              ),
            ),
            const SectionLabel('Telefon nereye konur?'),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 150,
                    width: double.infinity,
                    child: CustomPaint(painter: _SetupPainter()),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Telefonu sabitleyin (tripod ya da yere dayalı). Sporcu kameraya yan dönük durur; '
                    'baştan ayağa tüm vücut ve sıçrama yüksekliği için başın üstünde boşluk görünmelidir. '
                    'Zoom yapmayın, sporcuya göre zemin çizgisi yatay olsun.',
                    style: TextStyle(color: C.muted, fontSize: 13, height: 1.4),
                  ),
                ],
              ),
            ),
            const SectionLabel('Hazırlık'),
            _step(1, 'Işık ve zemin', 'Aydınlık, düz ve kaymayan zemin. Arka plandan farklı renkte, ayağı belli eden kıyafet ve ayakkabı giyin.'),
            _step(2, 'Kayıt hızı', 'Uygulama 240 fps kaydeder. Kare sayısı yüksek olduğu için kalkış ve iniş anı daha doğru bulunur.'),
            _step(3, 'Isınma', '5–10 dakika ısının; 2–3 deneme sıçrama yapıp sonra ölçüme başlayın.'),
            SectionLabel(sj ? 'SJ nasıl yapılır' : 'CMJ nasıl yapılır'),
            if (!sj) ...[
              _step(1, 'Başlangıç', 'Eller belde, ayaklar omuz genişliğinde, kameraya yan. 1–2 saniye hareketsiz dik durun.'),
              _step(2, 'Çömelme ve itiş', 'Seçtiğiniz derinliğe kadar hızlıca çömelin ve durmadan, olabildiğince yükseğe sıçrayın. Eller belden ayrılmasın.'),
              _step(3, 'Havada', 'Dizler ve ayak bilekleri düz kalsın; bacakları havada kırmayın.'),
              _step(4, 'İniş', 'Kalktığınız noktaya, iki ayak birlikte, bacaklar düz ve ayak uçlarına doğru inin; sonra dizlerle yumuşatın.'),
            ] else ...[
              _step(1, 'Başlangıç', 'Eller belde. Dizler yaklaşık 90° olacak şekilde çömelin.'),
              _step(2, 'Bekleme', '2–3 saniye tam hareketsiz bekleyin. Aşağı yaylanma (karşı hareket) olmamalı; olursa o sıçramayı tekrarlayın.'),
              _step(3, 'İtiş', 'Hiç aşağı inmeden doğrudan yukarı patlayın.'),
              _step(4, 'Havada ve iniş', 'CMJ ile aynı: bacaklar düz, aynı noktaya iniş.'),
            ],
            const SectionLabel('Protokol'),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _bullet('3 deneme yapın; denemeler arası 30–60 sn dinlenin.'),
                  _bullet('Uygulama yükseklikleri ayrı ayrı gösterir; en iyi denemeyi kaydedebilir ya da hepsini ayrı kaydedebilirsiniz.'),
                  _bullet('Karşılaştırma için hep aynı saatte, aynı ısınma ve aynı ayakkabıyla ölçün.'),
                  _bullet('Test haftalık ya da iki haftalık aralıklarla tekrarlandığında gelişim anlamlı olur.'),
                ],
              ),
            ),
            const SectionLabel('Sık yapılan hatalar'),
            AppCard(
              child: Column(
                children: [
                  _bullet('Havada dizleri bükmek: uçuş süresi uzar, yükseklik olduğundan fazla çıkar.', good: false),
                  _bullet('Dizleri bükük inmek: iniş anı geç algılanır, sonuç şişer.', good: false),
                  _bullet('Eller belden ayrılıp kol sallamak: protokol dışı, sonuç karşılaştırılamaz.', good: false),
                  _bullet('Çerçeveden çıkmak ya da kamerayı kaydırmak: iskelet takibi bozulur.', good: false),
                  _bullet('SJ’de çömelmeden önce aşağı yaylanmak: test CMJ’ye dönüşür.', good: false),
                ],
              ),
            ),
            const SectionLabel('Uygulamada ölçüm'),
            _step(1, 'Kaydet', '“Kaydı başlat”a basın; 3 sn sonra “BAŞLA” sinyalinde sıçrayın.'),
            _step(2, 'Otomatik bulma', 'Uygulama kalkış ve iniş karelerini bulur. Her sıçrama için kareler gösterilir.'),
            _step(3, 'İnce ayar', 'Kalkış/iniş karelerini ±1 ve ±5 kare düğmeleriyle düzeltin: ayak yerden kesildiği ilk kare ve değdiği ilk kare.'),
            _step(4, 'Kaydet', 'Sonuç, uçuş süresinden h = g·t²/8 ile hesaplanır ve geçmişe kaydedilir.'),
            const SizedBox(height: 4),
            const Text(
              'Not: Uçuş süresi yöntemi, bacaklar düz kaldığında çok güvenilirdir; temas matı veya kuvvet platformu '
              'kadar kesin değildir. Aynı yöntemle yapılan ölçümlerin kendi arasındaki değişim daha güvenilirdir.',
              style: TextStyle(color: C.muted, fontSize: 11, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}
