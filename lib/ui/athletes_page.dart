import 'package:flutter/material.dart';

import '../data/db.dart';
import '../data/models.dart';
import '../state.dart';
import '../theme.dart';
import 'widgets.dart';

class AthletesPage extends StatefulWidget {
  const AthletesPage({super.key});

  @override
  State<AthletesPage> createState() => _AthletesPageState();
}

class _AthletesPageState extends State<AthletesPage> {
  final AppState app = AppState.I;

  Future<void> _add() async {
    final nameCtl = TextEditingController();
    final yearCtl = TextEditingController();
    var hand = 'Sağ';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Yeni sporcu'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Ad soyad'),
              ),
              TextField(
                controller: yearCtl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Doğum yılı (isteğe bağlı)'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text('Oynadığı el: '),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Sağ'),
                    selected: hand == 'Sağ',
                    onSelected: (_) => setD(() => hand = 'Sağ'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Sol'),
                    selected: hand == 'Sol',
                    onSelected: (_) => setD(() => hand = 'Sol'),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ekle')),
          ],
        ),
      ),
    );
    if (ok != true || nameCtl.text.trim().isEmpty) return;
    final id = await AppDb.insertAthlete(Athlete(
      name: nameCtl.text.trim(),
      birthYear: int.tryParse(yearCtl.text.trim()),
      hand: hand,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    ));
    await app.reload();
    final created = app.athletes.where((a) => a.id == id).toList();
    if (created.isNotEmpty) app.select(created.first);
    if (mounted) setState(() {});
  }

  Future<void> _delete(Athlete a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sporcu silinsin mi?'),
        content: Text('${a.name} ve tüm ölçümleri kalıcı olarak silinecek. Bu işlem geri alınamaz.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sil')),
        ],
      ),
    );
    if (ok != true || a.id == null) return;
    await AppDb.deleteAthlete(a.id!);
    await app.reload();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sporcular')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        backgroundColor: C.orange,
        foregroundColor: C.bg,
        icon: const Icon(Icons.add),
        label: const Text('Sporcu ekle'),
      ),
      body: AnimatedBuilder(
        animation: app,
        builder: (context, _) {
          if (app.athletes.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Henüz sporcu yok. Ölçüm yapmak için önce bir sporcu ekleyin.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: C.muted),
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
            itemCount: app.athletes.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final a = app.athletes[i];
              final sel = app.current?.id == a.id;
              return AppCard(
                onTap: () {
                  app.select(a);
                  Navigator.pop(context);
                },
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: sel ? C.orange : C.surface2,
                      foregroundColor: sel ? C.bg : C.text,
                      child: Text(a.initials, style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(a.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                          Text(
                            [if (a.birthYear != null) '${a.birthYear}', '${a.hand} el'].join(' · '),
                            style: const TextStyle(fontSize: 12, color: C.muted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Sil',
                      onPressed: () => _delete(a),
                      icon: const Icon(Icons.delete_outline, color: C.muted),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
