import 'package:flutter/material.dart';

import '../theme.dart';
import 'reference_card.dart';
import 'test_common.dart';
import 'widgets.dart';

class SitReachPage extends StatefulWidget {
  const SitReachPage({super.key});

  @override
  State<SitReachPage> createState() => _SitReachPageState();
}

class _SitReachPageState extends State<SitReachPage> {
  final TextEditingController input = TextEditingController();
  double? value;
  bool saved = false;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final v = value;
    if (v == null) return;
    final ok = await saveMeasurement(context,
        type: 'sitreach', value: v, unit: 'cm', protocol: 'sitreach-v1 | sıfır: ayak tabanı | en iyi deneme');
    if (ok && mounted) setState(() => saved = true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Otur-uzan')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            const AppCard(
              child: Text(
                'Ayakkabısız oturun, dizler düz, ayak tabanları kutuya dayalı. İleri uzanıp 5 sn tutun. '
                '3 denemenin en iyisini girin. Ayak tabanını geçen mesafe artı, yetişemeyen eksi.',
                style: TextStyle(color: C.muted, height: 1.4),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: input,
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              decoration: const InputDecoration(labelText: 'Sonuç (cm)'),
              onChanged: (t) {
                final v = double.tryParse(t.trim().replaceAll(',', '.'));
                setState(() {
                  value = (v == null || v < -40 || v > 60) ? null : v;
                  saved = false;
                });
              },
            ),
            const SizedBox(height: 12),
            BigButton(
                label: saved ? 'Kaydedildi' : 'Ölçümü kaydet', onPressed: (value == null || saved) ? null : _save),
            const SizedBox(height: 10),
            const ReferenceCard(type: 'sitreach'),
          ],
        ),
      ),
    );
  }
}
