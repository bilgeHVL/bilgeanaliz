import 'package:flutter/material.dart';

import '../data/db.dart';
import '../data/models.dart';
import '../state.dart';
import '../theme.dart';
import 'agility_page.dart';
import 'jump_page.dart';
import 'lateral_page.dart';
import 'long_jump_page.dart';
import 'posture_page.dart';
import 'reaction_page.dart';
import 'shuttle_page.dart';
import 'sit_reach_page.dart';
import 'sprint_page.dart';
import 'widgets.dart';

class _Step {
  final String type;
  final String rest;
  final Widget page;
  const _Step(this.type, this.rest, this.page);
}

/// Yormayandan yorana: dinlenik testler, patlayıcı güç, çeviklik, sürat, en son dayanıklılık.
const List<_Step> _steps = [
  _Step('posture', 'Isınmadan önce, dinlenik', PosturePage()),
  _Step('reaction', 'Sessiz ortam, oturarak ya da ayakta hep aynı', ReactionPage()),
  _Step('sitreach', '5-10 dk hafif ısınmadan sonra', SitReachPage()),
  _Step('jump', 'Denemeler arası 1 dk dinlenme', JumpPage()),
  _Step('longjump', 'Denemeler arası 1 dk dinlenme', LongJumpPage()),
  _Step('lateral', 'Her yöne birkaç deneme, arada 1-2 dk', LateralPage()),
  _Step('agility', 'Öncesinde 3 dk dinlenme', AgilityPage()),
  _Step('sprint', 'Denemeler arası 2-3 dk dinlenme', SprintPage()),
  _Step('shuttle', 'En son; öncesinde en az 5 dk dinlenme', ShuttlePage()),
];

/// Test günü: testleri doğru sırayla yaptırır, bugün yapılanları işaretler.
class TestDayPage extends StatefulWidget {
  const TestDayPage({super.key});

  @override
  State<TestDayPage> createState() => _TestDayPageState();
}

class _TestDayPageState extends State<TestDayPage> {
  Map<String, List<Measurement>> today = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = AppState.I.current?.id;
    if (id == null) return;
    final list = await AppDb.measurementsSince(id, dayStart(DateTime.now()));
    final map = <String, List<Measurement>>{};
    for (final m in list) {
      map.putIfAbsent(m.type, () => []).add(m);
    }
    if (mounted) setState(() => today = map);
  }

  String _result(List<Measurement> list) {
    // Aynı testin alt türleri (CMJ, SJ...) kendi içinde en iyi sonuçla gösterilir.
    final best = <String, Measurement>{};
    for (final m in list) {
      final k = measurementKey(m);
      final b = best[k];
      if (b == null || (lowerIsBetter(m.type) ? m.value < b.value : m.value > b.value)) best[k] = m;
    }
    return best.values.map((m) {
      final v = variantName(m);
      return '${v.isEmpty ? '' : '$v: '}${fmt(m.value, typeDigits(m.type))} ${m.unit}';
    }).join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final done = _steps.where((s) => today.containsKey(s.type)).length;
    final next = _steps.indexWhere((s) => !today.containsKey(s.type));
    return Scaffold(
      appBar: AppBar(title: const Text('Test günü')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${AppState.I.current?.name ?? ''} · bugün $done / ${_steps.length} test',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                      value: done / _steps.length, minHeight: 6, color: C.lime, backgroundColor: C.line),
                  const SizedBox(height: 10),
                  const Text(
                    'Yoran testler sonrakini bozmasın diye sıra dinlenik testlerden dayanıklılığa gider. '
                    'Karşılaştırma için hep aynı saatte, aynı zeminde ve aynı ayakkabıyla ölçün. '
                    'Hepsini yapmanız gerekmez.',
                    style: TextStyle(fontSize: 12, color: C.muted, height: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < _steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  onTap: () async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => _steps[i].page));
                    _load();
                  },
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor:
                            today.containsKey(_steps[i].type) ? C.lime : (i == next ? C.orange : C.surface2),
                        foregroundColor: (today.containsKey(_steps[i].type) || i == next) ? C.bg : C.text,
                        child: today.containsKey(_steps[i].type)
                            ? const Icon(Icons.check, size: 18)
                            : Text('${i + 1}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(kTypeNames[_steps[i].type]!,
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 2),
                            Text(
                              today.containsKey(_steps[i].type) ? _result(today[_steps[i].type]!) : _steps[i].rest,
                              style: TextStyle(
                                  fontSize: 12, color: today.containsKey(_steps[i].type) ? C.lime : C.muted),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right, color: C.muted),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
