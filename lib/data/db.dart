import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'backup.dart';
import 'models.dart';

class AppDb {
  static Database? _db;

  static Future<Database> get db async {
    final existing = _db;
    if (existing != null) return existing;
    final dir = await getDatabasesPath();
    final opened = await openDatabase(
      p.join(dir, 'bilgeanaliz.db'),
      version: 3,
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
        await _createTrainings(d);
        await _createIdeas(d);
      },
      onUpgrade: (d, oldV, newV) async {
        if (oldV < 2) await _createTrainings(d);
        if (oldV < 3) await _createIdeas(d);
      },
    );
    _db = opened;
    return opened;
  }

  static Future<void> _createTrainings(Database d) async {
    await d.execute(
      'CREATE TABLE IF NOT EXISTS trainings('
      'id INTEGER PRIMARY KEY AUTOINCREMENT, '
      'athlete_id INTEGER NOT NULL, day INTEGER, kind TEXT, minutes INTEGER, rpe INTEGER, '
      'combos TEXT, notes TEXT, wellness TEXT, created_at INTEGER)',
    );
  }

  static Future<void> _createIdeas(Database d) async {
    await d.execute(
      'CREATE TABLE IF NOT EXISTS ideas('
      'id INTEGER PRIMARY KEY AUTOINCREMENT, '
      'title TEXT NOT NULL, detail TEXT, kind INTEGER, module INTEGER, '
      'priority INTEGER, status INTEGER, created_at INTEGER)',
    );
  }

  // Fikir notları

  static Future<List<Idea>> ideas() async {
    final d = await db;
    final rows = await d.query('ideas', orderBy: 'created_at DESC');
    return rows.map(Idea.fromMap).toList();
  }

  static Future<int> insertIdea(Idea i) async {
    final d = await db;
    final map = i.toMap()..remove('id');
    return d.insert('ideas', map);
  }

  static Future<void> updateIdea(Idea i) async {
    final d = await db;
    await d.update('ideas', i.toMap()..remove('id'), where: 'id = ?', whereArgs: [i.id]);
  }

  static Future<void> deleteIdea(int id) async {
    final d = await db;
    await d.delete('ideas', where: 'id = ?', whereArgs: [id]);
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
    await d.delete('trainings', where: 'athlete_id = ?', whereArgs: [id]);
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

  // Antrenmanlar

  static Future<int> insertTraining(Training t) async {
    final d = await db;
    final map = t.toMap()..remove('id');
    return d.insert('trainings', map);
  }

  static Future<List<Training>> trainings(int athleteId, {int? sinceDay}) async {
    final d = await db;
    final rows = await d.query(
      'trainings',
      where: sinceDay == null ? 'athlete_id = ?' : 'athlete_id = ? AND day >= ?',
      whereArgs: sinceDay == null ? [athleteId] : [athleteId, sinceDay],
      orderBy: 'day DESC, created_at DESC',
    );
    return rows.map(Training.fromMap).toList();
  }

  static Future<void> deleteTraining(int id) async {
    final d = await db;
    await d.delete('trainings', where: 'id = ?', whereArgs: [id]);
  }

  static Future<List<Measurement>> measurementsSince(int athleteId, int sinceMs, {String? type}) async {
    final d = await db;
    final rows = await d.query(
      'measurements',
      where: type == null ? 'athlete_id = ? AND created_at >= ?' : 'athlete_id = ? AND created_at >= ? AND type = ?',
      whereArgs: type == null ? [athleteId, sinceMs] : [athleteId, sinceMs, type],
      orderBy: 'created_at ASC',
    );
    return rows.map(Measurement.fromMap).toList();
  }

  // Yedekleme / geri yükleme

  /// Seçilen sporcuların tüm verisini JSON metni olarak döndürür.
  static Future<String> exportBackup(List<int> athleteIds) async {
    final d = await db;
    final data = <Map<String, Object?>>[];
    for (final id in athleteIds) {
      final a = await d.query('athletes', where: 'id = ?', whereArgs: [id]);
      if (a.isEmpty) continue;
      final m = await d.query('measurements', where: 'athlete_id = ?', whereArgs: [id], orderBy: 'created_at ASC');
      final t = await d.query('trainings', where: 'athlete_id = ?', whereArgs: [id], orderBy: 'day ASC');
      data.add({'athlete': a.first, 'measurements': m, 'trainings': t});
    }
    return BackupCodec.encode(data);
  }

  /// Yedeği birleştirerek içe aktarır. Aynı sporcu (ad + doğum yılı) varsa üzerine yazmaz,
  /// yalnızca eksik kayıtları ekler. Dönüş: eklenen/atlanan sayıları.
  static Future<ImportReport> importBackup(String jsonText) async {
    final entries = BackupCodec.decode(jsonText);
    final database = await db;
    var newAthletes = 0;
    var addedM = 0;
    var skippedM = 0;
    var addedT = 0;
    var skippedT = 0;
    await database.transaction((d) async {
    for (final e in entries) {
      final a = e.athlete;
      final name = (a['name'] as String?) ?? '';
      if (name.isEmpty) continue;
      final birth = a['birth_year'] as int?;
      final existing = await d.query('athletes');
      int? targetId;
      for (final r in existing) {
        final sameName = ((r['name'] as String?) ?? '').trim().toLowerCase() == name.trim().toLowerCase();
        if (sameName && (r['birth_year'] as int?) == birth) {
          targetId = r['id'] as int?;
          break;
        }
      }
      if (targetId == null) {
        targetId = await d.insert('athletes', {
          'name': name,
          'birth_year': birth,
          'hand': a['hand'] ?? 'Sağ',
          'created_at': a['created_at'] ?? DateTime.now().millisecondsSinceEpoch,
        });
        newAthletes++;
      }
      for (final m in e.measurements) {
        final createdAt = m['created_at'] as int? ?? 0;
        final type = m['type'] as String? ?? '';
        final dup = await d.query(
          'measurements',
          where: 'athlete_id = ? AND type = ? AND created_at = ?',
          whereArgs: [targetId, type, createdAt],
        );
        if (dup.isNotEmpty) {
          skippedM++;
          continue;
        }
        await d.insert('measurements', {
          'athlete_id': targetId,
          'type': type,
          'value': m['value'],
          'unit': m['unit'],
          'details': m['details'],
          'protocol': m['protocol'],
          'created_at': createdAt,
        });
        addedM++;
      }
      for (final t in e.trainings) {
        final createdAt = t['created_at'] as int? ?? 0;
        final dup = await d.query(
          'trainings',
          where: 'athlete_id = ? AND day = ? AND created_at = ?',
          whereArgs: [targetId, t['day'], createdAt],
        );
        if (dup.isNotEmpty) {
          skippedT++;
          continue;
        }
        await d.insert('trainings', {
          'athlete_id': targetId,
          'day': t['day'],
          'kind': t['kind'],
          'minutes': t['minutes'],
          'rpe': t['rpe'],
          'combos': t['combos'],
          'notes': t['notes'],
          'wellness': t['wellness'],
          'created_at': createdAt,
        });
        addedT++;
      }
    }
    });
    return ImportReport(
      athletes: entries.length,
      newAthletes: newAthletes,
      addedMeasurements: addedM,
      skippedMeasurements: skippedM,
      addedTrainings: addedT,
      skippedTrainings: skippedT,
    );
  }
}
