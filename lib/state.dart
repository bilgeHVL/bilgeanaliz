import 'package:flutter/foundation.dart';

import 'data/db.dart';
import 'data/models.dart';

class AppState extends ChangeNotifier {
  AppState._();
  static final AppState I = AppState._();

  /// Tam ekran testlerde tablet genişlik sınırı kaldırılır.
  final ValueNotifier<bool> fullBleed = ValueNotifier<bool>(false);

  List<Athlete> athletes = [];
  Athlete? current;

  Future<void> init() async {
    await reload();
  }

  Future<void> reload() async {
    athletes = await AppDb.athletes();
    final cur = current;
    // Seçili kaydı da tazele (ad, boy gibi alanlar değişmiş olabilir).
    final same = athletes.where((a) => a.id == cur?.id);
    current = same.isNotEmpty ? same.first : (athletes.isEmpty ? null : athletes.first);
    notifyListeners();
  }

  void select(Athlete a) {
    current = a;
    notifyListeners();
  }
}
