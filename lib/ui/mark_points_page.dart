import 'dart:typed_data';

import 'package:bilge_vision/bilge_vision.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import 'widgets.dart';

class MarkResult {
  final List<double> xs; // 0..1, etiket sırasıyla
  final double meters; // ilk iki çizgi arasındaki gerçek mesafe
  const MarkResult(this.xs, this.meters);
}

/// Videonun bir karesi üzerinde dikey çizgileri sürükleyerek nokta tanımlama.
/// İlk iki çizgi her zaman ölçek/işaret noktalarıdır.
class MarkPointsPage extends StatefulWidget {
  final String title;
  final String help;
  final String videoPath;
  final double duration;
  final double aspect; // görüntü genişlik / yükseklik
  final List<String> labels;
  final List<double> initial;
  final double meters;
  final double initialTime;

  const MarkPointsPage({
    super.key,
    required this.title,
    required this.help,
    required this.videoPath,
    required this.duration,
    required this.aspect,
    required this.labels,
    required this.initial,
    required this.meters,
    this.initialTime = 0,
  });

  @override
  State<MarkPointsPage> createState() => _MarkPointsPageState();
}

class _MarkPointsPageState extends State<MarkPointsPage> {
  static const List<Color> colors = [C.orange, Color(0xFFFFB27A), C.lime, Color(0xFF6FD3FF)];
  late final List<double> xs = List<double>.from(widget.initial);
  late final TextEditingController meters = TextEditingController(text: widget.meters.toString().replaceAll('.', ','));
  late double t = widget.initialTime.clamp(0, widget.duration).toDouble();
  Uint8List? img;
  int token = 0;
  int active = 0;

  @override
  void initState() {
    super.initState();
    _frame();
  }

  @override
  void dispose() {
    meters.dispose();
    super.dispose();
  }

  Future<void> _frame() async {
    final k = ++token;
    try {
      final b = await BilgeVision.frameAt(widget.videoPath, t, maxSize: 1280);
      if (mounted && k == token && b != null) setState(() => img = b);
    } catch (_) {}
  }

  void _done() {
    final m = double.tryParse(meters.text.trim().replaceAll(',', '.'));
    if (m == null || m <= 0 || m > 30) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Geçerli bir mesafe girin (m).')));
      return;
    }
    Navigator.pop(context, MarkResult(xs, m));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          children: [
            Text(widget.help, style: const TextStyle(fontSize: 12, color: C.muted, height: 1.4)),
            const SizedBox(height: 8),
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.55),
                child: AspectRatio(
                  aspectRatio: widget.aspect,
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final w = box.maxWidth;
                      return GestureDetector(
                        onHorizontalDragStart: (d) {
                          final x = d.localPosition.dx / w;
                          var best = 0;
                          for (var i = 1; i < xs.length; i++) {
                            if ((xs[i] - x).abs() < (xs[best] - x).abs()) best = i;
                          }
                          setState(() => active = best);
                        },
                        onHorizontalDragUpdate: (d) =>
                            setState(() => xs[active] = (xs[active] + d.delta.dx / w).clamp(0.0, 1.0).toDouble()),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Container(color: Colors.black),
                            if (img != null) Image.memory(img!, fit: BoxFit.fill, gaplessPlayback: true),
                            for (var i = 0; i < xs.length; i++)
                              Positioned(
                                left: xs[i] * w - 1.5,
                                top: 0,
                                bottom: 0,
                                child: Container(width: 3, color: colors[i % colors.length]),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
            if (widget.duration > 0)
              Slider(
                value: t,
                max: widget.duration,
                activeColor: C.orange,
                onChanged: (v) => setState(() => t = v),
                onChangeEnd: (_) => _frame(),
              ),
            // İnce ayar: seçili çizgiyi adım adım kaydır.
            Wrap(
              spacing: 8,
              children: [
                for (var i = 0; i < widget.labels.length; i++)
                  ChoiceChip(
                    label: Text(widget.labels[i]),
                    selected: active == i,
                    avatar: CircleAvatar(radius: 6, backgroundColor: colors[i % colors.length]),
                    showCheckmark: false,
                    onSelected: (_) => setState(() => active = i),
                  ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => setState(() => xs[active] = (xs[active] - 0.003).clamp(0.0, 1.0).toDouble()),
                ),
                const Text('ince ayar', style: TextStyle(color: C.muted, fontSize: 12)),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => setState(() => xs[active] = (xs[active] + 0.003).clamp(0.0, 1.0).toDouble()),
                ),
              ],
            ),
            TextField(
              controller: meters,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: '${widget.labels[0]} – ${widget.labels[1]} arası (m)'),
            ),
            const SizedBox(height: 12),
            BigButton(label: 'Noktaları kullan', icon: Icons.check, onPressed: _done),
          ],
        ),
      ),
    );
  }
}
