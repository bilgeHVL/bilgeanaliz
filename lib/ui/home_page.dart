import 'package:flutter/material.dart';

import '../data/db.dart';
import '../data/models.dart';
import '../state.dart';
import '../theme.dart';
import 'agility_page.dart';
import 'athletes_page.dart';
import 'backup_page.dart';
import 'history_page.dart';
import 'ideas_page.dart';
import 'jump_page.dart';
import 'lateral_page.dart';
import 'long_jump_page.dart';
import 'posture_page.dart';
import 'profile_page.dart';
import 'reaction_page.dart';
import 'report_page.dart';
import 'shuttle_page.dart';
import 'sit_reach_page.dart';
import 'sprint_page.dart';
import 'test_day_page.dart';
import 'training_page.dart';
import 'widgets.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final AppState app = AppState.I;
  List<Measurement> recent = [];
  int monthCount = 0;
  int openIdeas = 0;

  @override
  void initState() {
    super.initState();
    app.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    app.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    try {
      final ideas = await AppDb.ideas();
      final n = ideas.where((i) => i.status != 2).length;
      if (mounted && n != openIdeas) setState(() => openIdeas = n);
    } catch (_) {}
    final a = app.current;
    if (a?.id == null) {
      if (mounted) {
        setState(() {
          recent = [];
          monthCount = 0;
        });
      }
      return;
    }
    final all = await AppDb.measurements(a!.id!);
    final since = DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch;
    if (!mounted) return;
    setState(() {
      recent = all.take(4).toList();
      monthCount = all.where((m) => m.createdAt >= since).length;
    });
  }

  Future<void> _open(Widget page) async {
    if (app.current == null) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => const AthletesPage()));
      if (app.current == null) return;
    }
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    _reload();
  }

  Widget _testCard(String title, String sub, IconData icon, Color tint, Widget page) {
    return AppCard(
      onTap: () => _open(page),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: tint, size: 22),
          ),
          const SizedBox(height: 10),
          Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(sub, style: const TextStyle(fontSize: 12, color: C.muted)),
        ],
      ),
    );
  }

  /// Kart yüksekliği yazı boyutuna göre ayarlanır; küçük telefonda ve büyük yazıda taşmaz.
  Widget _grid(List<Widget> cards) {
    return GridView(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: MediaQuery.sizeOf(context).width > 600 ? 3 : 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        mainAxisExtent: 82 + MediaQuery.textScalerOf(context).scale(70),
      ),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      children: cards,
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = app.current;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: C.orange,
                  foregroundColor: C.bg,
                  child: Text(a?.initials ?? '?', style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(a?.name ?? 'Sporcu seçilmedi',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                      Text(
                        a == null ? 'Başlamak için sporcu ekleyin' : '${a.hand} el',
                        style: const TextStyle(fontSize: 13, color: C.muted),
                      ),
                    ],
                  ),
                ),
                Badge(
                  isLabelVisible: openIdeas > 0,
                  label: Text('$openIdeas'),
                  backgroundColor: C.orange,
                  textColor: C.bg,
                  child: IconButton(
                    tooltip: 'Fikir notları',
                    onPressed: () async {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => const IdeasPage()));
                      _reload();
                    },
                    icon: const Icon(Icons.lightbulb_outline, color: C.lime),
                    style: IconButton.styleFrom(
                      backgroundColor: C.surface,
                      minimumSize: const Size(44, 44),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Sporcu değiştir',
                  onPressed: () async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => const AthletesPage()));
                    _reload();
                  },
                  icon: const Icon(Icons.swap_horiz),
                  style: IconButton.styleFrom(
                    backgroundColor: C.surface,
                    minimumSize: const Size(44, 44),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            AppCard(
              child: Row(
                children: [
                  Text('$monthCount',
                      style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w800, color: C.orange)),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Text('Son 30 günde yapılan ölçüm',
                        style: TextStyle(fontSize: 14, color: C.muted)),
                  ),
                ],
              ),
            ),
            const SectionLabel('Testler'),
            _grid([
                _testCard('Sıçrama', 'CMJ, SJ, kollu', Icons.arrow_upward, C.orange, const JumpPage()),
                _testCard('Postür', 'Eklem açıları', Icons.accessibility_new, C.lime, const PosturePage()),
                _testCard('Reaksiyon', 'Ekran uyaranı', Icons.bolt, C.orange, const ReactionPage()),
                _testCard('Ayak çevikliği', 'İki nokta arası', Icons.swap_horiz, C.lime, const AgilityPage()),
                _testCard('5 m yana çıkış', 'Sesli komut', Icons.compare_arrows, C.orange, const LateralPage()),
                _testCard('10 m sprint', 'İki çizgi arası', Icons.directions_run, C.lime, const SprintPage()),
                _testCard('Uzun atlama', 'Durarak', Icons.straighten, C.orange, const LongJumpPage()),
                _testCard('Otur-uzan', 'Elle giriş', Icons.self_improvement, C.lime, const SitReachPage()),
                _testCard('20 m mekik', 'Sesli tempo', Icons.timer_outlined, C.orange, const ShuttlePage()),
            ]),
            const SectionLabel('Takip ve raporlar'),
            _grid([
                _testCard('Performans profili', 'Tüm testler · hedefler', Icons.radar, C.lime, const ProfilePage()),
                _testCard('Test günü', 'Doğru sırayla tüm testler', Icons.checklist, C.orange, const TestDayPage()),
                _testCard('Antrenman', 'Günlük kayıt · kombinasyon', Icons.event_note, C.orange, const TrainingPage()),
                _testCard('Rapor (PDF)', 'Haftalık · aylık', Icons.picture_as_pdf, C.lime, const ReportPage()),
            ]),
            const SizedBox(height: 12),
            AppCard(
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => const BackupPage()));
                _reload();
              },
              child: const Row(
                children: [
                  Icon(Icons.cloud_upload_outlined, color: C.lime),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text('Yedekle / geri yükle', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                  Icon(Icons.chevron_right, color: C.muted),
                ],
              ),
            ),
            const SectionLabel('Son ölçümler'),
            if (recent.isEmpty)
              const AppCard(
                child: Text('Henüz ölçüm yok.', style: TextStyle(color: C.muted)),
              ),
            for (final m in recent)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(measurementLabel(m),
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                            Text(fmtDate(m.createdAt), style: const TextStyle(fontSize: 12, color: C.muted)),
                          ],
                        ),
                      ),
                      Text('${fmt(m.value, typeDigits(m.type))} ${m.unit}',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: C.bg,
          border: Border(top: BorderSide(color: C.line)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 72,
            child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              const _NavItem(icon: Icons.home_outlined, label: 'Panel', active: true),
              GestureDetector(
                onTap: () => _open(const JumpPage()),
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(color: C.orange, shape: BoxShape.circle),
                  child: const Icon(Icons.add, color: C.bg, size: 28),
                ),
              ),
              GestureDetector(
                onTap: () => _open(const HistoryPage()),
                child: const _NavItem(icon: Icons.show_chart, label: 'Gelişim', active: false),
              ),
            ],
          ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  const _NavItem({required this.icon, required this.label, required this.active});

  @override
  Widget build(BuildContext context) {
    final color = active ? C.orange : C.muted;
    return SizedBox(
      width: 72,
      height: 56,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
        ],
      ),
    );
  }
}
