import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../data/db.dart';
import '../data/models.dart';
import '../theme.dart';
import 'test_common.dart';
import 'widgets.dart';

Color _priorityColor(int p) => p == 2 ? C.orange : (p == 1 ? C.lime : C.muted);
Color _statusColor(int s) => s == 2 ? const Color(0xFF5FB36A) : (s == 1 ? C.lime : C.muted);

String _date(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}.${two(d.month)}.${d.year}';
}

/// Notları sürüm planı (Markdown) metnine çevirir: öncelik ve duruma göre gruplanır.
String buildVersionPlan(List<Idea> all, {DateTime? now}) {
  final open = all.where((i) => i.status != 2).toList()
    ..sort((a, b) {
      final p = b.priority.compareTo(a.priority);
      return p != 0 ? p : a.createdAt.compareTo(b.createdAt);
    });
  final done = all.where((i) => i.status == 2).toList();
  final b = StringBuffer()
    ..writeln('# Atlas Perform: sürüm planı notları')
    ..writeln('Tarih: ${_date((now ?? DateTime.now()).millisecondsSinceEpoch)}')
    ..writeln('Açık not: ${open.length} · Yapılan: ${done.length}')
    ..writeln();
  String line(Idea i) {
    final t = StringBuffer('- [${Idea.kinds[i.kind]}] **${i.title}** '
        '(${Idea.modules[i.module]}, öncelik: ${Idea.priorities[i.priority]}, ${Idea.statuses[i.status]})');
    if (i.detail.trim().isNotEmpty) t.write('\n  ${i.detail.trim().replaceAll('\n', '\n  ')}');
    return t.toString();
  }

  for (var p = 2; p >= 0; p--) {
    final group = open.where((i) => i.priority == p).toList();
    if (group.isEmpty) continue;
    b.writeln('## Öncelik: ${Idea.priorities[p]}');
    for (final i in group) {
      b.writeln(line(i));
    }
    b.writeln();
  }
  if (done.isNotEmpty) {
    b.writeln('## Yapılanlar');
    for (final i in done) {
      b.writeln(line(i));
    }
  }
  return b.toString();
}

class IdeasPage extends StatefulWidget {
  const IdeasPage({super.key});

  @override
  State<IdeasPage> createState() => _IdeasPageState();
}

class _IdeasPageState extends State<IdeasPage> {
  List<Idea> items = [];
  bool loaded = false;
  int filter = 0; // 0 hepsi, 1 yeni, 2 planlandı, 3 yapıldı

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await AppDb.ideas();
    if (!mounted) return;
    setState(() {
      items = list;
      loaded = true;
    });
  }

  Future<void> _edit([Idea? idea]) async {
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => IdeaEditPage(idea: idea)),
    );
    if (ok == true) _load();
  }

  Future<void> _copy() async {
    if (items.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: buildVersionPlan(items)));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Sürüm planı panoya kopyalandı. Sohbete yapıştırabilirsiniz.')),
    );
  }

  Future<void> _share() async {
    if (items.isEmpty) return;
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/bilgeanaliz-surum-plani.md');
      await file.writeAsString(buildVersionPlan(items));
      if (!mounted) return;
      await shareFile(context, file.path, text: 'Atlas Perform sürüm planı notları');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Paylaşılamadı: $e')));
    }
  }

  Future<void> _delete(Idea i) async {
    if (i.id == null) return;
    setState(() => items = items.where((x) => x.id != i.id).toList());
    await AppDb.deleteIdea(i.id!);
    _load();
  }

  int _count(int status) => items.where((i) => i.status == status).length;

  @override
  Widget build(BuildContext context) {
    final shown = filter == 0 ? items : items.where((i) => i.status == filter - 1).toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Fikir notları'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(child: Text('${items.length} not', style: const TextStyle(color: C.muted, fontSize: 13))),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                children: [
                  const Text(
                    'Uygulama için aklınıza gelen özellik, iyileştirme ve hataları buraya yazın. '
                    'Hepsini sürüm planı olarak dışa aktarıp yeni sürüm için kullanabiliriz.',
                    style: TextStyle(color: C.muted, fontSize: 12, height: 1.4),
                  ),
                  const SizedBox(height: 10),
                  Segmented(
                    labels: [
                      'Hepsi ${items.length}',
                      'Yeni ${_count(0)}',
                      'Plan ${_count(1)}',
                      'Yapıldı ${_count(2)}',
                    ],
                    selected: filter,
                    onChanged: (i) => setState(() => filter = i),
                  ),
                  const SizedBox(height: 12),
                  if (loaded && shown.isEmpty)
                    const AppCard(
                      child: Text('Bu görünümde not yok. "Yeni not ekle" ile başlayın.',
                          style: TextStyle(color: C.muted)),
                    ),
                  for (final i in shown)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Dismissible(
                        key: ValueKey('idea-${i.id}'),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          decoration: BoxDecoration(color: C.orange, borderRadius: BorderRadius.circular(18)),
                          child: const Icon(Icons.delete_outline, color: C.bg),
                        ),
                        confirmDismiss: (_) async {
                          return await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  backgroundColor: C.surface,
                                  title: const Text('Not silinsin mi?'),
                                  content: Text(i.title),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
                                    TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sil')),
                                  ],
                                ),
                              ) ??
                              false;
                        },
                        onDismissed: (_) => _delete(i),
                        child: AppCard(
                          onTap: () => _edit(i),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(color: _priorityColor(i.priority), shape: BoxShape.circle),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(i.title,
                                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                                  ),
                                  Text(Idea.statuses[i.status],
                                      style: TextStyle(
                                          fontSize: 11, fontWeight: FontWeight.w700, color: _statusColor(i.status))),
                                ],
                              ),
                              if (i.detail.trim().isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(i.detail,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12, color: C.muted, height: 1.45)),
                              ],
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  _Tag('${Idea.kinds[i.kind]} · ${Idea.modules[i.module]}'),
                                  const SizedBox(width: 8),
                                  Text(_date(i.createdAt), style: const TextStyle(fontSize: 11, color: C.muted)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Column(
                children: [
                  BigButton(label: 'Yeni not ekle', icon: Icons.add, onPressed: () => _edit()),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: OutlinedButton.icon(
                            onPressed: items.isEmpty ? null : _copy,
                            icon: const Icon(Icons.copy, size: 18),
                            label: const Text('Panoya kopyala'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: OutlinedButton.icon(
                            onPressed: items.isEmpty ? null : _share,
                            icon: const Icon(Icons.ios_share, size: 18),
                            label: const Text('Dosya olarak paylaş'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  const _Tag(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(8)),
      child: Text(text, style: const TextStyle(fontSize: 11)),
    );
  }
}

class IdeaEditPage extends StatefulWidget {
  final Idea? idea;
  const IdeaEditPage({super.key, this.idea});

  @override
  State<IdeaEditPage> createState() => _IdeaEditPageState();
}

class _IdeaEditPageState extends State<IdeaEditPage> {
  late final TextEditingController title;
  late final TextEditingController detail;
  late int kind;
  late int module;
  late int priority;
  late int status;
  String? error;

  @override
  void initState() {
    super.initState();
    final i = widget.idea;
    title = TextEditingController(text: i?.title ?? '');
    detail = TextEditingController(text: i?.detail ?? '');
    kind = i?.kind ?? 0;
    module = i?.module ?? 0;
    priority = i?.priority ?? 1;
    status = i?.status ?? 0;
  }

  @override
  void dispose() {
    title.dispose();
    detail.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = title.text.trim();
    if (t.isEmpty) {
      setState(() => error = 'Başlık boş olamaz.');
      return;
    }
    final old = widget.idea;
    if (old == null) {
      await AppDb.insertIdea(Idea(
        title: t,
        detail: detail.text.trim(),
        kind: kind,
        module: module,
        priority: priority,
        status: status,
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ));
    } else {
      await AppDb.updateIdea(old.copyWith(
        title: t,
        detail: detail.text.trim(),
        kind: kind,
        module: module,
        priority: priority,
        status: status,
      ));
    }
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  Widget _chips(List<String> labels, int selected, ValueChanged<int> onChanged) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < labels.length; i++)
          ChoiceChip(
            label: Text(labels[i]),
            selected: i == selected,
            onSelected: (_) => setState(() => onChanged(i)),
            selectedColor: C.orange,
            backgroundColor: C.surface,
            labelStyle: TextStyle(
              color: i == selected ? C.bg : C.muted,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
            side: BorderSide(color: i == selected ? C.orange : C.line),
            showCheckmark: false,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.idea == null ? 'Yeni not' : 'Notu düzenle')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                children: [
                  TextField(
                    controller: title,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(labelText: 'Başlık', errorText: error),
                    onChanged: (_) {
                      if (error != null) setState(() => error = null);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: detail,
                    minLines: 3,
                    maxLines: 8,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: 'Açıklama (ne olsun, neden)'),
                  ),
                  const SectionLabel('Tür'),
                  _chips(Idea.kinds, kind, (i) => kind = i),
                  const SectionLabel('Modül'),
                  _chips(Idea.modules, module, (i) => module = i),
                  const SectionLabel('Öncelik'),
                  _chips(Idea.priorities, priority, (i) => priority = i),
                  const SectionLabel('Durum'),
                  _chips(Idea.statuses, status, (i) => status = i),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: BigButton(label: 'Notu kaydet', icon: Icons.check, onPressed: _save),
            ),
          ],
        ),
      ),
    );
  }
}
