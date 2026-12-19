import 'package:flutter/foundation.dart';

import 'data/db.dart';
import 'data/models.dart';

class AppState extends ChangeNotifier {
  AppState._();
  static final AppState I = AppState._();

  List<Athlete> athletes = [];
  Athlete? current;

  Future<void> init() async {
    await reload();
  }

  Future<void> reload() async {
    athletes = await AppDb.athletes();
    final cur = current;
    if (cur == null || !athletes.any((a) => a.id == cur.id)) {
      current = athletes.isEmpty ? null : athletes.first;
    }
    notifyListeners();
  }

  void select(Athlete a) {
    current = a;
    notifyListeners();
  }
}
