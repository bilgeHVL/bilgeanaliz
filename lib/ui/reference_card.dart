import 'package:flutter/material.dart';

import '../analysis/references.dart';
import '../state.dart';
import '../theme.dart';
import 'widgets.dart';

/// Yayımlanmış ortalamalar; sporcunun yaşına uyan satır vurgulanır.
class ReferenceCard extends StatelessWidget {
  final String type;
  final String variant;
  const ReferenceCard({super.key, required this.type, this.variant = ''});

  @override
  Widget build(BuildContext context) {
    final tables = referencesFor(type, variant);
    if (tables.isEmpty) return const SizedBox.shrink();
    final birth = AppState.I.current?.birthYear;
    final age = birth == null ? null : DateTime.now().year - birth;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Referans ortalamalar (norm değildir)',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          for (final t in tables) ...[
            const SizedBox(height: 8),
            Text(t.title, style: const TextStyle(fontSize: 12, color: C.lime, fontWeight: FontWeight.w600)),
            for (final r in t.rows)
              Row(
                children: [
                  Expanded(
                    child: Text(r.group,
                        style: TextStyle(
                            fontSize: 12,
                            color: (age != null && age >= r.minAge && age <= r.maxAge) ? C.orange : C.muted)),
                  ),
                  Text(r.value,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: (age != null && age >= r.minAge && age <= r.maxAge) ? C.orange : C.text)),
                ],
              ),
            const SizedBox(height: 4),
            Text('${t.note}\nKaynak: ${t.source}', style: const TextStyle(fontSize: 10, color: C.muted, height: 1.4)),
          ],
        ],
      ),
    );
  }
}
