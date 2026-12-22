import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../analysis/training_load.dart';
import '../theme.dart';
import '../ui/widgets.dart';
import 'report_data.dart';

/// Flutter çizicilerini (uygulamadaki grafikler) PNG'ye çevirir; PDF'e görüntü olarak gömülür.
Future<Uint8List> _renderPng(CustomPainter painter, double w, double h) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final size = Size(w, h);
  canvas.drawRRect(
    RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14)),
    Paint()..color = C.surface,
  );
  canvas.save();
  canvas.translate(16, 14);
  painter.paint(canvas, Size(w - 32, h - 28));
  canvas.restore();
  final picture = recorder.endRecording();
  final image = await picture.toImage(w.round(), h.round());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

String _d(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}.${two(d.month)}.${d.year}';
}

String _f(double v, int digits) => v.toStringAsFixed(digits).replaceAll('.', ',');

const PdfColor _ink = PdfColor.fromInt(0xFF0D1B1E);
const PdfColor _muted = PdfColor.fromInt(0xFF5C7570);
const PdfColor _orange = PdfColor.fromInt(0xFFFF7A2F);
const PdfColor _green = PdfColor.fromInt(0xFF3F8F4A);
const PdfColor _line = PdfColor.fromInt(0xFFD5DEDB);
const PdfColor _soft = PdfColor.fromInt(0xFFF2F5F0);

Future<Uint8List> buildReportPdf(List<ReportData> reports, {DateTime? now}) async {
  final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
  final doc = pw.Document(title: 'Atlas Perform gelişim raporu', author: 'Atlas Perform');
  final stamp = _d((now ?? DateTime.now()).millisecondsSinceEpoch);

  for (final r in reports) {
    final content = await _athleteContent(r);
    doc.addPage(
      pw.MultiPage(
        maxPages: 100,
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.fromLTRB(32, 32, 32, 36),
          theme: pw.ThemeData.withFont(base: regular, bold: bold),
        ),
        footer: (ctx) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('Atlas Perform · ${r.athlete.name} · $stamp',
                style: const pw.TextStyle(fontSize: 8, color: _muted)),
            pw.Text('Sayfa ${ctx.pageNumber}/${ctx.pagesCount}',
                style: const pw.TextStyle(fontSize: 8, color: _muted)),
          ],
        ),
        build: (ctx) => content,
      ),
    );
  }
  return doc.save();
}

pw.Widget _h2(String t) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
      child: pw.Text(t, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: _ink)),
    );

pw.Widget _cell(String t, {bool header = false, pw.TextAlign align = pw.TextAlign.left, PdfColor? color}) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
    child: pw.Text(
      t,
      textAlign: align,
      style: pw.TextStyle(
        fontSize: 9,
        fontWeight: header ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: color ?? (header ? _ink : _ink),
      ),
    ),
  );
}

Future<List<pw.Widget>> _athleteContent(ReportData r) async {
  final w = <pw.Widget>[];

  // Başlık bandı
  w.add(
    pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(14),
      decoration: const pw.BoxDecoration(color: _ink, borderRadius: pw.BorderRadius.all(pw.Radius.circular(10))),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('${r.period.title} gelişim raporu',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: PdfColors.white)),
          pw.SizedBox(height: 4),
          pw.Text(r.athlete.name,
              style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: _orange)),
          pw.SizedBox(height: 2),
          pw.Text('${_d(r.fromDay)} – ${_d(r.toDay)}', style: const pw.TextStyle(fontSize: 10, color: PdfColors.white)),
        ],
      ),
    ),
  );

  // Özet tablo
  w.add(_h2('Test özeti'));
  if (r.tests.isEmpty) {
    w.add(pw.Text('Bu dönemde kayıtlı ölçüm yok.', style: const pw.TextStyle(fontSize: 10, color: _muted)));
  } else {
    final rows = <pw.TableRow>[
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: _soft),
        children: [
          _cell('Test', header: true),
          _cell('Adet', header: true, align: pw.TextAlign.right),
          _cell('Ortalama', header: true, align: pw.TextAlign.right),
          _cell('En iyi', header: true, align: pw.TextAlign.right),
          _cell('Son', header: true, align: pw.TextAlign.right),
          _cell('Önceki dönem', header: true, align: pw.TextAlign.right),
          _cell('Değişim', header: true, align: pw.TextAlign.right),
        ],
      ),
    ];
    for (final g in r.tests) {
      final c = g.change;
      final imp = g.improved;
      rows.add(pw.TableRow(children: [
        _cell(g.label),
        _cell('${g.items.length}', align: pw.TextAlign.right),
        _cell('${_f(g.mean, g.digits)} ${g.unit}', align: pw.TextAlign.right),
        _cell('${_f(g.best, g.digits)} ${g.unit}', align: pw.TextAlign.right),
        _cell('${_f(g.last, g.digits)} ${g.unit}', align: pw.TextAlign.right),
        _cell(g.prevMean == null ? '–' : '${_f(g.prevMean!, g.digits)} ${g.unit}', align: pw.TextAlign.right),
        _cell(
          c == null ? '–' : '${c >= 0 ? '+' : '−'}${_f(c.abs(), g.digits)}',
          align: pw.TextAlign.right,
          color: imp == null ? _muted : (imp ? _green : _orange),
        ),
      ]));
    }
    w.add(pw.Table(
      border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _line, width: 0.5),
        bottom: pw.BorderSide(color: _line, width: 0.5),
      ),
      columnWidths: const {
        0: pw.FlexColumnWidth(2.6),
        1: pw.FlexColumnWidth(0.8),
        2: pw.FlexColumnWidth(1.6),
        3: pw.FlexColumnWidth(1.6),
        4: pw.FlexColumnWidth(1.6),
        5: pw.FlexColumnWidth(1.8),
        6: pw.FlexColumnWidth(1.2),
      },
      children: rows,
    ));
    w.add(pw.SizedBox(height: 4));
    w.add(pw.Text(
      'Değişim: dönem ortalamasının bir önceki aynı uzunluktaki dönemin ortalamasıyla farkı. '
      'Yeşil iyileşme, turuncu geriye gidiştir (reaksiyon, sprint ve yana çıkışta düşük değer daha iyidir).',
      style: const pw.TextStyle(fontSize: 8, color: _muted),
    ));

    // Her test için grafik ve yorum
    for (final g in r.tests) {
      // Başlık, yorum ve grafik sayfa sonunda birbirinden ayrılmasın.
      final block = <pw.Widget>[];
      block.add(_h2(g.label));
      block.add(pw.Text(commentFor(g), style: const pw.TextStyle(fontSize: 10)));
      if (g.items.length >= 2) {
        final png = await _renderPng(
          SeriesChartPainter(
            series: [g.values.map<double?>((e) => e).toList()],
            colors: const [C.orange],
            dots: true,
          ),
          1000,
          230,
        );
        block.add(pw.SizedBox(height: 6));
        block.add(pw.Image(pw.MemoryImage(png), width: 500));
      }
      final shown = g.items.length > 12 ? g.items.sublist(g.items.length - 12) : g.items;
      block.add(pw.SizedBox(height: 4));
      block.add(pw.Text(
        shown.map((m) => '${_d(m.createdAt).substring(0, 5)}: ${_f(m.value, g.digits)}').join('   '),
        style: const pw.TextStyle(fontSize: 8, color: _muted),
      ));
      w.add(pw.Inseparable(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: block)));
    }
  }

  // Postür
  if (r.posture.isNotEmpty) {
    w.add(_h2('Postür değerlendirmesi (dönemin son ölçümü)'));
    if (r.postureScore != null) {
      w.add(pw.Text('Genel skor: ${_f(r.postureScore!, 0)} / 100', style: const pw.TextStyle(fontSize: 10)));
      w.add(pw.SizedBox(height: 4));
    }
    final rows = <pw.TableRow>[
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: _soft),
        children: [
          _cell('Madde', header: true),
          _cell('Değer', header: true),
          _cell('Hedef', header: true),
          _cell('Yorum ve düzeltme', header: true),
        ],
      ),
    ];
    for (final p in r.posture) {
      rows.add(pw.TableRow(children: [
        _cell(p.label),
        _cell(p.value, color: p.ok ? _green : _orange),
        _cell(p.target),
        _cell(p.ok ? p.status : '${p.status} ${p.cue}'),
      ]));
    }
    w.add(pw.Table(
      border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _line, width: 0.5),
        bottom: pw.BorderSide(color: _line, width: 0.5),
      ),
      columnWidths: const {
        0: pw.FlexColumnWidth(1.6),
        1: pw.FlexColumnWidth(1.0),
        2: pw.FlexColumnWidth(1.3),
        3: pw.FlexColumnWidth(5.0),
      },
      children: rows,
    ));
    w.add(pw.SizedBox(height: 4));
    w.add(pw.Text(
      'Hedef aralıklar başlangıç değerleridir; antrenör onayıyla güncellenmelidir.',
      style: const pw.TextStyle(fontSize: 8, color: _muted),
    ));
  }

  // Antrenman
  w.add(_h2('Antrenman'));
  if (r.trainingSessions == 0) {
    w.add(pw.Text('Bu dönemde antrenman kaydı yok.', style: const pw.TextStyle(fontSize: 10, color: _muted)));
  } else {
    final prev = r.prevTrainingMinutes;
    final lines = <String>[
      '${r.trainingSessions} seans · toplam ${fmtDuration(r.trainingMinutes)}'
          '${prev == null ? '' : ' (önceki dönem: ${fmtDuration(prev)})'}',
      if (r.avgRpe != null) 'Ortalama RPE ${_f(r.avgRpe!, 1)} · toplam yük ${r.trainingLoad.round()}',
      if (r.avgHooper != null) 'Ortalama Hooper indeksi ${_f(r.avgHooper!, 1)} (4 en iyi, 20 en kötü)',
      if (r.loadSummary?.acwr != null)
        'Akut/kronik yük oranı ${_f(r.loadSummary!.acwr!, 2)}: ${acwrComment(r.loadSummary!.acwr!)}',
    ];
    for (final l in lines) {
      w.add(pw.Padding(padding: const pw.EdgeInsets.only(bottom: 2), child: pw.Text(l, style: const pw.TextStyle(fontSize: 10))));
    }
    if (r.bucketMinutes.any((m) => m > 0)) {
      final png = await _renderPng(
        BarsPainter(
          values: r.bucketMinutes.map((e) => e.toDouble()).toList(),
          labels: r.bucketLabels,
        ),
        1000,
        230,
      );
      w.add(pw.SizedBox(height: 6));
      w.add(pw.Text(
        r.period == ReportPeriod.week ? 'Günlük süre (dk)' : 'Haftalık süre (dk)',
        style: const pw.TextStyle(fontSize: 9, color: _muted),
      ));
      w.add(pw.SizedBox(height: 2));
      w.add(pw.Image(pw.MemoryImage(png), width: 500));
    }
    if (r.combos.isNotEmpty) {
      w.add(pw.SizedBox(height: 8));
      w.add(pw.Text('Kombinasyonlara göre süre', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)));
      w.add(pw.SizedBox(height: 4));
      final maxMin = r.combos.first.minutes;
      for (final c in r.combos) {
        w.add(
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 2),
            child: pw.Row(
              children: [
                pw.SizedBox(width: 150, child: pw.Text(c.name, style: const pw.TextStyle(fontSize: 9))),
                pw.Expanded(
                  child: pw.Stack(
                    children: [
                      pw.Container(height: 7, color: _soft),
                      pw.Container(height: 7, width: 280 * c.minutes / maxMin, color: _orange),
                    ],
                  ),
                ),
                pw.SizedBox(width: 6),
                pw.SizedBox(
                  width: 52,
                  child: pw.Text(fmtDuration(c.minutes),
                      textAlign: pw.TextAlign.right, style: const pw.TextStyle(fontSize: 9)),
                ),
              ],
            ),
          ),
        );
      }
    }
  }

  w.add(pw.SizedBox(height: 16));
  w.add(pw.Text(
    'Bu rapor uygulamada kayıtlı ölçümlerden otomatik üretilmiştir. Ölçümler telefon kamerasıyla yapıldığı için '
    'laboratuvar cihazlarının yerini tutmaz; aynı protokolle tekrar edilen ölçümlerin birbirine göre değişimi daha '
    'güvenilirdir. Sağlık ve performans kararlarında antrenör veya uzman görüşü alınmalıdır.',
    style: const pw.TextStyle(fontSize: 8, color: _muted),
  ));
  return w;
}
