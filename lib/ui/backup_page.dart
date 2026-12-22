import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../data/backup.dart';
import '../data/db.dart';
import '../state.dart';
import '../theme.dart';
import 'test_common.dart';
import 'widgets.dart';

class BackupPage extends StatefulWidget {
  const BackupPage({super.key});

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  final Set<int> selected = {};
  bool busy = false;
  String? message;
  bool messageIsError = false;

  @override
  void initState() {
    super.initState();
    for (final a in AppState.I.athletes) {
      if (a.id != null) selected.add(a.id!);
    }
  }

  void _toast(String text, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      message = text;
      messageIsError = error;
    });
  }

  Future<void> _export() async {
    if (selected.isEmpty) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final text = await AppDb.exportBackup(selected.toList());
      final dir = await getTemporaryDirectory();
      final now = DateTime.now();
      String two(int n) => n.toString().padLeft(2, '0');
      final stamp = '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}';
      final file = File('${dir.path}/bilgeanaliz_yedek_$stamp.json');
      await file.writeAsString(text);
      if (!mounted) return;
      await shareFile(context, file.path, text: 'Atlas Perform yedeği (${selected.length} profil)');
      _toast('Yedek dosyası hazırlandı. Dosyalar, iCloud Drive veya e-posta gibi güvenli bir yere kaydedin.');
    } catch (e) {
      _toast('Yedek alınamadı: $e', error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _import() async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final res = await FilePicker.pickFile(type: FileType.any);
      if (res == null) return;
      final text = utf8.decode(await res.readAsBytes(), allowMalformed: true);
      final entries = BackupCodec.decode(text);
      var m = 0;
      var t = 0;
      for (final e in entries) {
        m += e.measurements.length;
        t += e.trainings.length;
      }
      if (!mounted) return;
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Yedek geri yüklensin mi?'),
          content: Text(
            '${entries.length} profil, $m ölçüm, $t antrenman kaydı bulundu.\n\n'
            'Aynı ad ve doğum yılına sahip profil varsa üzerine yazılmaz; yalnızca eksik kayıtlar eklenir.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Geri yükle')),
          ],
        ),
      );
      if (go != true) return;
      final rep = await AppDb.importBackup(text);
      await AppState.I.reload();
      selected
        ..clear()
        ..addAll(AppState.I.athletes.where((a) => a.id != null).map((a) => a.id!));
      _toast(
        'Tamamlandı: ${rep.newAthletes} yeni profil; ${rep.addedMeasurements} ölçüm ve '
        '${rep.addedTrainings} antrenman eklendi. '
        '${rep.addedIdeas > 0 ? '${rep.addedIdeas} fikir notu eklendi. ' : ''}'
        '${rep.skippedMeasurements + rep.skippedTrainings} kayıt zaten vardı, atlandı.',
      );
    } on BackupFormatException catch (e) {
      _toast(e.message, error: true);
    } catch (e) {
      _toast('Geri yükleme başarısız: $e', error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final athletes = AppState.I.athletes;
    return Scaffold(
      appBar: AppBar(title: const Text('Yedekle / geri yükle')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            const AppCard(
              child: Text(
                'Seçtiğiniz profillerin tüm verisi (ölçümler, hedefler ve antrenman günlüğü) ve fikir notları tek bir dosyaya aktarılır. '
                'Telefon değiştirirken ya da uygulamayı yeniden yüklerken bu dosyayı geri yükleyebilirsiniz. '
                'Videolar ve fotoğraflar yedeğe dahil değildir; yalnızca sayısal sonuçlar saklanır.',
                style: TextStyle(color: C.muted, height: 1.4, fontSize: 13),
              ),
            ),
            const SectionLabel('Yedeklenecek profiller'),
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
                    subtitle: Text(a.birthYear == null ? '${a.hand} el' : '${a.birthYear} · ${a.hand} el',
                        style: const TextStyle(color: C.muted, fontSize: 12)),
                    onChanged: (v) {
                      if (a.id == null) return;
                      setState(() {
                        if (v == true) {
                          selected.add(a.id!);
                        } else {
                          selected.remove(a.id!);
                        }
                      });
                    },
                  ),
                ),
              ),
            if (athletes.length > 1)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() {
                    if (selected.length == athletes.length) {
                      selected.clear();
                    } else {
                      selected
                        ..clear()
                        ..addAll(athletes.where((a) => a.id != null).map((a) => a.id!));
                    }
                  }),
                  child: Text(selected.length == athletes.length ? 'Seçimi temizle' : 'Hepsini seç'),
                ),
              ),
            const SizedBox(height: 8),
            BigButton(
              label: 'Yedek dosyası oluştur (${selected.length})',
              icon: Icons.upload_file,
              onPressed: (busy || selected.isEmpty) ? null : _export,
            ),
            const SizedBox(height: 10),
            BigButton(
              label: 'Yedekten geri yükle',
              icon: Icons.download,
              filled: false,
              onPressed: busy ? null : _import,
            ),
            if (busy)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: LinearProgressIndicator(color: C.orange, backgroundColor: C.line),
              ),
            if (message != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(
                  message!,
                  style: TextStyle(color: messageIsError ? C.orange : C.lime, height: 1.4, fontSize: 13),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
