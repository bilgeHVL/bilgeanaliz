import 'dart:convert';

/// Yedek dosyası biçimi (JSON). Sürüm numarası ileride uyumluluk için tutulur.
class BackupEntry {
  final Map<String, dynamic> athlete;
  final List<Map<String, dynamic>> measurements;
  final List<Map<String, dynamic>> trainings;
  final List<Map<String, dynamic>> goals;
  const BackupEntry(this.athlete, this.measurements, this.trainings, [this.goals = const []]);
}

class ImportReport {
  final int athletes;
  final int newAthletes;
  final int addedMeasurements;
  final int skippedMeasurements;
  final int addedTrainings;
  final int skippedTrainings;
  final int addedIdeas;
  const ImportReport({
    required this.athletes,
    required this.newAthletes,
    required this.addedMeasurements,
    required this.skippedMeasurements,
    required this.addedTrainings,
    required this.skippedTrainings,
    this.addedIdeas = 0,
  });
}

class BackupFormatException implements Exception {
  final String message;
  const BackupFormatException(this.message);
  @override
  String toString() => message;
}

class BackupCodec {
  static const String format = 'bilgeanaliz-yedek';
  static const int version = 1;

  static String encode(List<Map<String, Object?>> data,
      {DateTime? now, List<Map<String, Object?>> ideas = const []}) {
    final out = {
      'format': format,
      'version': version,
      'exportedAt': (now ?? DateTime.now()).toIso8601String(),
      'profiles': data,
      'ideas': ideas,
    };
    return const JsonEncoder.withIndent(' ').convert(out);
  }

  /// Yedekteki fikir notları; eski yedeklerde yoktur.
  static List<Map<String, dynamic>> decodeIdeas(String text) {
    try {
      final root = jsonDecode(text);
      final raw = root is Map<String, dynamic> ? root['ideas'] : null;
      if (raw is List) return raw.whereType<Map<String, dynamic>>().toList();
    } catch (_) {}
    return [];
  }

  static List<BackupEntry> decode(String text) {
    dynamic root;
    try {
      root = jsonDecode(text);
    } catch (_) {
      throw const BackupFormatException('Dosya geçerli bir yedek dosyası değil.');
    }
    if (root is! Map<String, dynamic>) {
      throw const BackupFormatException('Bu dosya Atlas Perform yedeği değil.');
    }
    final Map<String, dynamic> map = root;
    if (map['format'] != format) {
      throw const BackupFormatException('Bu dosya Atlas Perform yedeği değil.');
    }
    final v = map['version'];
    if (v is! int || v > version) {
      throw const BackupFormatException('Yedek daha yeni bir sürümle alınmış; uygulamayı güncelleyin.');
    }
    final profiles = map['profiles'];
    if (profiles is! List) {
      throw const BackupFormatException('Yedekte profil bulunamadı.');
    }
    final out = <BackupEntry>[];
    for (final p in profiles) {
      if (p is! Map<String, dynamic>) continue;
      final a = p['athlete'];
      if (a is! Map<String, dynamic>) continue;
      List<Map<String, dynamic>> list(dynamic raw) {
        if (raw is! List) return [];
        return raw.whereType<Map<String, dynamic>>().toList();
      }

      out.add(BackupEntry(a, list(p['measurements']), list(p['trainings']), list(p['goals'])));
    }
    return out;
  }
}
