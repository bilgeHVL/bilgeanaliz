import 'package:flutter/material.dart';

import '../data/db.dart';
import '../data/models.dart';
import '../state.dart';

/// 80–250 cm arası geçerli boy; değilse null.
int? parseHeight(String text) {
  final v = int.tryParse(text.trim());
  return (v == null || v < 80 || v > 250) ? null : v;
}

/// Sporcunun boyunu sorar, kaydeder ve döndürür; vazgeçilirse null.
Future<int?> askHeight(BuildContext context, Athlete a) async {
  if (a.id == null) return null;
  final ctl = TextEditingController(text: a.heightCm?.toString() ?? '');
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('${a.name}: boy (cm)'),
      content: TextField(
        controller: ctl,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(helperText: '80–250 cm'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Kaydet')),
      ],
    ),
  );
  final h = parseHeight(ctl.text);
  if (ok != true || h == null) return null;
  await AppDb.setAthleteHeight(a.id!, h);
  await AppState.I.reload();
  return h;
}
