import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'models.dart';

class AppDb {
  static Database? _db;

  static Future<Database> get db async {
    final existing = _db;
    if (existing != null) return existing;
    final dir = await getDatabasesPath();
    final opened = await openDatabase(
      p.join(dir, 'bilgeanaliz.db'),
      version: 1,
      onCreate: (d, v) async {
        await d.execute(
          'CREATE TABLE athletes('
          'id INTEGER PRIMARY KEY AUTOINCREMENT, '
          'name TEXT NOT NULL, birth_year INTEGER, hand TEXT, created_at INTEGER)',
        );
        await d.execute(
          'CREATE TABLE measurements('
          'id INTEGER PRIMARY KEY AUTOINCREMENT, '
          'athlete_id INTEGER NOT NULL, type TEXT NOT NULL, value REAL NOT NULL, '
          'unit TEXT, details TEXT, protocol TEXT, created_at INTEGER)',
        );
      },
    );
    _db = opened;
    return opened;
  }

  // Sporcular

  static Future<List<Athlete>> athletes() async {
    final d = await db;
    final rows = await d.query('athletes', orderBy: 'name COLLATE NOCASE');
    return rows.map(Athlete.fromMap).toList();
  }

  static Future<int> insertAthlete(Athlete a) async {
    final d = await db;
    final map = a.toMap()..remove('id');
    return d.insert('athletes', map);
  }

  static Future<void> deleteAthlete(int id) async {
    final d = await db;
    await d.delete('measurements', where: 'athlete_id = ?', whereArgs: [id]);
    await d.delete('athletes', where: 'id = ?', whereArgs: [id]);
  }

  // Ölçümler

  static Future<int> insertMeasurement(Measurement m) async {
    final d = await db;
    final map = m.toMap()..remove('id');
    return d.insert('measurements', map);
  }

  static Future<List<Measurement>> measurements(int athleteId, {String? type, int? limit}) async {
    final d = await db;
    final rows = await d.query(
      'measurements',
      where: type == null ? 'athlete_id = ?' : 'athlete_id = ? AND type = ?',
      whereArgs: type == null ? [athleteId] : [athleteId, type],
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return rows.map(Measurement.fromMap).toList();
  }

  static Future<void> deleteMeasurement(int id) async {
    final d = await db;
    await d.delete('measurements', where: 'id = ?', whereArgs: [id]);
  }
}
