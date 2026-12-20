import 'dart:convert';

class Athlete {
  final int? id;
  final String name;
  final int? birthYear;
  final String hand; // 'Sağ' | 'Sol'
  final int createdAt;

  const Athlete({
    this.id,
    required this.name,
    this.birthYear,
    this.hand = 'Sağ',
    required this.createdAt,
  });

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'birth_year': birthYear,
        'hand': hand,
        'created_at': createdAt,
      };

  factory Athlete.fromMap(Map<String, Object?> m) => Athlete(
        id: m['id'] as int?,
        name: m['name'] as String,
        birthYear: m['birth_year'] as int?,
        hand: (m['hand'] as String?) ?? 'Sağ',
        createdAt: (m['created_at'] as int?) ?? 0,
      );
}

class Measurement {
  final int? id;
  final int athleteId;
  final String type; // jump | posture | reaction | agility
  final double value;
  final String unit;
  final String details; // JSON
  final String protocol;
  final int createdAt;

  const Measurement({
    this.id,
    required this.athleteId,
    required this.type,
    required this.value,
    required this.unit,
    this.details = '{}',
    required this.protocol,
    required this.createdAt,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'athlete_id': athleteId,
        'type': type,
        'value': value,
        'unit': unit,
        'details': details,
        'protocol': protocol,
        'created_at': createdAt,
      };

  factory Measurement.fromMap(Map<String, Object?> m) => Measurement(
        id: m['id'] as int?,
        athleteId: m['athlete_id'] as int,
        type: m['type'] as String,
        value: (m['value'] as num).toDouble(),
        unit: (m['unit'] as String?) ?? '',
        details: (m['details'] as String?) ?? '{}',
        protocol: (m['protocol'] as String?) ?? '',
        createdAt: (m['created_at'] as int?) ?? 0,
      );
}

const Map<String, String> kTypeNames = {
  'jump': 'Sıçrama',
  'posture': 'Postür',
  'reaction': 'Reaksiyon',
  'agility': 'Ayak çevikliği',
};

/// Reaksiyon için düşük değer daha iyidir.
bool lowerIsBetter(String type) => type == 'reaction';


/// Antrenman günlüğü kaydı.
class ComboMinutes {
  final String name;
  final int minutes;
  const ComboMinutes(this.name, this.minutes);

  Map<String, Object?> toJson() => {'name': name, 'min': minutes};

  factory ComboMinutes.fromJson(Map<String, dynamic> m) =>
      ComboMinutes((m['name'] as String?) ?? '', ((m['min'] as num?) ?? 0).toInt());
}

class Training {
  final int? id;
  final int athleteId;
  final int day; // yerel günün başlangıcı (ms)
  final String kind; // 'Masa başı' | 'Fiziksel' | 'Maç' | 'Turnuva'
  final int minutes; // toplam süre (dk)
  final int rpe; // 1..10, 0 = girilmedi
  final List<ComboMinutes> combos;
  final String notes;
  final int createdAt;

  /// Günlük form: uyku, stres, yorgunluk, kas ağrısı (1 iyi .. 5 kötü); boşsa girilmedi.
  final Map<String, int> wellness;

  const Training({
    this.id,
    required this.athleteId,
    required this.day,
    required this.kind,
    required this.minutes,
    this.rpe = 0,
    this.combos = const [],
    this.notes = '',
    this.wellness = const {},
    required this.createdAt,
  });

  /// Oturum yükü (sRPE) = süre × RPE. RPE girilmediyse 0.
  double get load => (rpe > 0 ? rpe * minutes : 0).toDouble();

  /// Hooper indeksi: dört maddenin toplamı (4..20); eksikse null.
  int? get hooper {
    const keys = ['sleep', 'stress', 'fatigue', 'soreness'];
    var sum = 0;
    for (final k in keys) {
      final v = wellness[k];
      if (v == null) return null;
      sum += v;
    }
    return sum;
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'athlete_id': athleteId,
        'day': day,
        'kind': kind,
        'minutes': minutes,
        'rpe': rpe,
        'combos': jsonEncode(combos.map((c) => c.toJson()).toList()),
        'notes': notes,
        'wellness': jsonEncode(wellness),
        'created_at': createdAt,
      };

  factory Training.fromMap(Map<String, Object?> m) {
    final comboList = <ComboMinutes>[];
    try {
      final raw = jsonDecode((m['combos'] as String?) ?? '[]') as List<dynamic>;
      for (final e in raw) {
        comboList.add(ComboMinutes.fromJson(e as Map<String, dynamic>));
      }
    } catch (_) {}
    final w = <String, int>{};
    try {
      final raw = jsonDecode((m['wellness'] as String?) ?? '{}') as Map<String, dynamic>;
      raw.forEach((k, v) {
        if (v is num) w[k] = v.toInt();
      });
    } catch (_) {}
    return Training(
      id: m['id'] as int?,
      athleteId: m['athlete_id'] as int,
      day: (m['day'] as int?) ?? 0,
      kind: (m['kind'] as String?) ?? 'Masa başı',
      minutes: (m['minutes'] as int?) ?? 0,
      rpe: (m['rpe'] as int?) ?? 0,
      combos: comboList,
      notes: (m['notes'] as String?) ?? '',
      wellness: w,
      createdAt: (m['created_at'] as int?) ?? 0,
    );
  }
}

/// Yerel günün başlangıcı.
int dayStart(DateTime d) => DateTime(d.year, d.month, d.day).millisecondsSinceEpoch;

/// Reaksiyon protokolünden mod adı; diğer testlerde boş.
String modeName(String protocol) {
  if (protocol.startsWith('reaction-voice')) return 'Sesli renk';
  if (protocol.startsWith('reaction-quad')) return '4 bölge';
  if (protocol.startsWith('reaction')) return 'Basit';
  return '';
}


/// Uygulama için fikir / geliştirme notu. Yeni sürüm planı bu notlardan çıkarılır.
class Idea {
  static const List<String> kinds = ['Yeni özellik', 'İyileştirme', 'Hata'];
  static const List<String> modules = [
    'Genel',
    'Sıçrama',
    'Postür',
    'Reaksiyon',
    'Çeviklik',
    'Antrenman',
    'Rapor',
  ];
  static const List<String> priorities = ['Düşük', 'Orta', 'Yüksek'];
  static const List<String> statuses = ['Yeni', 'Planlandı', 'Yapıldı'];

  final int? id;
  final String title;
  final String detail;
  final int kind; // kinds indeksi
  final int module; // modules indeksi
  final int priority; // 0 düşük, 1 orta, 2 yüksek
  final int status; // 0 yeni, 1 planlandı, 2 yapıldı
  final int createdAt;

  const Idea({
    this.id,
    required this.title,
    this.detail = '',
    this.kind = 0,
    this.module = 0,
    this.priority = 1,
    this.status = 0,
    required this.createdAt,
  });

  Idea copyWith({String? title, String? detail, int? kind, int? module, int? priority, int? status}) => Idea(
        id: id,
        title: title ?? this.title,
        detail: detail ?? this.detail,
        kind: kind ?? this.kind,
        module: module ?? this.module,
        priority: priority ?? this.priority,
        status: status ?? this.status,
        createdAt: createdAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'detail': detail,
        'kind': kind,
        'module': module,
        'priority': priority,
        'status': status,
        'created_at': createdAt,
      };

  factory Idea.fromMap(Map<String, Object?> m) {
    int clampIdx(Object? v, int max) {
      final n = (v as int?) ?? 0;
      return n < 0 ? 0 : (n > max ? max : n);
    }

    return Idea(
      id: m['id'] as int?,
      title: (m['title'] as String?) ?? '',
      detail: (m['detail'] as String?) ?? '',
      kind: clampIdx(m['kind'], kinds.length - 1),
      module: clampIdx(m['module'], modules.length - 1),
      priority: clampIdx(m['priority'], 2),
      status: clampIdx(m['status'], 2),
      createdAt: (m['created_at'] as int?) ?? 0,
    );
  }
}
