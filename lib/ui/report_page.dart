import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../data/db.dart';
import '../report/pdf_report.dart';
import '../report/report_data.dart';
import '../state.dart';
import '../theme.dart';
import 'test_common.dart';
import 'widgets.dart';

class ReportPage extends StatefulWidget {
  const ReportPage({super.key});

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  int periodIndex = 0; // 0 haftalık, 1 aylık
  final Set<int> selected = {};
  bool busy = false;
  String? message;
  bool isError = false;
  List<ReportData> preview = [];

  @override
  void initState() {
    super.initState();
    final cur = AppState.I.current;
    if (cur?.id != null) selected.add(cur!.id!);
    _preview();
  }

  ReportPeriod get period => periodIndex == 0 ? ReportPeriod.week : ReportPeriod.month;

  Future<List<ReportData>> _collect() async {
    final now = DateTime.now();
    final out = <ReportData>[];
    for (final a in AppState.I.athletes) {
      if (a.id == null || !selected.contains(a.id)) continue;
      final ms = await AppDb.measurements(a.id!);
      final ts = await AppDb.trainings(a.id!);
      out.add(buildReportData(athlete: a, period: period, now: now, measurements: ms, trainings: ts));
    }
    return out;
  }

  Future<void> _preview() async {
    final list = await _collect();
    if (!mounted) return;
    setState(() => preview = list);
  }

  Future<void> _make() async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final reports = await _collect();
      if (reports.isEmpty) {
        setState(() {
          message = 'Önce en az bir profil seçin.';
          isError = true;
        });
        return;
      }
      final bytes = await buildReportPdf(reports);
      final dir = await getTemporaryDirectory();
      final now = DateTime.now();
      String two(int n) => n.toString().padLeft(2, '0');
      final stamp = '${now.year}${two(now.month)}${two(now.day)}';
      final who = reports.length == 1
          ? reports.first.athlete.name.replaceAll(RegExp(r'[^A-Za-z0-9ğüşıöçĞÜŞİÖÇ]'), '_')
          : 'toplu';
      final file = File('${dir.path}/gelisim_raporu_${period == ReportPeriod.week ? 'haftalik' : 'aylik'}_${who}_$stamp.pdf');
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      await shareFile(context, file.path, text: '${period.title} gelişim raporu');
      if (!mounted) return;
      setState(() {
        message = 'PDF hazırlandı (${reports.length} profil, ${(bytes.length / 1024).round()} KB).';
        isError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        message = 'Rapor oluşturulamadı: $e';
        isError = true;
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final athletes = AppState.I.athletes;
    return Scaffold(
      appBar: AppBar(title: const Text('Gelişim raporu (PDF)')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            Segmented(
              labels: const ['Haftalık (7 gün)', 'Aylık (30 gün)'],
              selected: periodIndex,
              onChanged: (i) {
                setState(() => periodIndex = i);
                _preview();
              },
            ),
            const SizedBox(height: 10),
            const Text(
              'Rapor; bu dönemdeki tüm testleri, önceki döneme göre değişimi, grafikleri, postür yorumunu '
              've antrenman özetini (süre, yük, kombinasyonlar) içerir.',
              style: TextStyle(color: C.muted, fontSize: 12, height: 1.4),
            ),
            const SectionLabel('Profiller'),
            if (athletes.isEmpty)
              const AppCard(child: Text('Henüz profil yok.', style: TextStyle(color: C.muted))),
            for (final a in athletes)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: CheckboxListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    activeColor: C.orange,
                    checkColor: C.bg,
                    value: a.id != null && selected.contains(a.id),
                    title: Text(a.name),
                    onChanged: (v) {
                      if (a.id == null) return;
                      setState(() {
                        if (v == true) {
                          selected.add(a.id!);
                        } else {
                          selected.remove(a.id!);
                        }
                      });
                      _preview();
                    },
                  ),
                ),
              ),
            if (preview.isNotEmpty) ...[
              const SectionLabel('Bu dönemde bulunan veri'),
              for (final p in preview)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: AppCard(
                    child: Row(
                      children: [
                        Expanded(child: Text(p.athlete.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                        Text(
                          '${p.tests.fold<int>(0, (s, g) => s + g.items.length)} ölçüm · ${p.trainingSessions} antrenman',
                          style: const TextStyle(color: C.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 16),
            BigButton(
              label: 'PDF oluştur ve paylaş',
              icon: Icons.picture_as_pdf,
              onPressed: (busy || selected.isEmpty) ? null : _make,
            ),
            if (busy)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: LinearProgressIndicator(color: C.orange, backgroundColor: C.line),
              ),
            if (message != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(message!, style: TextStyle(color: isError ? C.orange : C.lime, fontSize: 13, height: 1.4)),
              ),
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                'Paylaşım ekranından “Dosyalara Kaydet”, e-posta veya mesaj uygulaması ile gönderebilirsiniz.',
                style: TextStyle(color: C.muted, fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
