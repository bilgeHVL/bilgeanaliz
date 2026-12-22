import 'dart:convert';

class Athlete {
  final int? id;
  final String name;
  final int? birthYear;
  final String hand; // 'Sağ' | 'Sol'
  final int? heightCm;
  final int createdAt;

  const Athlete({
    this.id,
    required this.name,
    this.birthYear,
    this.hand = 'Sağ',
    this.heightCm,
    required this.createdAt,
  });

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    String up(String s) => s.substring(0, 1).replaceAll('i', 'İ').toUpperCase();
    if (parts.length == 1) return up(parts.first);
    return up(parts.first) + up(parts.last);
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'birth_year': birthYear,
        'hand': hand,
        'height_cm': heightCm,
        'created_at': createdAt,
      };

  factory Athlete.fromMap(Map<String, Object?> m) => Athlete(
        id: m['id'] as int?,
        name: m['name'] as String,
        birthYear: m['birth_year'] as int?,
        hand: (m['hand'] as String?) ?? 'Sağ',
        heightCm: (m['height_cm'] as num?)?.toInt(),
        createdAt: (m['created_at'] as int?) ?? 0,
      );
}

class Measurement {
  final int? id;
  final int athleteId;
  final String type; // kTypeNames anahtarlarından biri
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
  'lateral': '5 m yana çıkış',
  'longjump': 'Uzun atlama',
  'sprint': '10 m sprint',
  'sitreach': 'Otur-uzan',
  'shuttle': '20 m mekik',
};

/// Gösterimde ondalık basamak sayısı.
int typeDigits(String type) {
  if (type == 'reaction' || type == 'agility' || type == 'shuttle') return 0;
  if (type == 'lateral' || type == 'longjump' || type == 'sprint') return 2;
  return 1;
}

/// Yalnızca birbiriyle karşılaştırılabilen ölçümleri ayıran alt tür.
String variantName(Measurement m) {
  const measured = ['reaction', 'jump', 'agility', 'sprint', 'lateral'];
  if (!measured.contains(m.type)) return '';
  Map<String, dynamic> d = const {};
  try {
    final raw = jsonDecode(m.details);
    if (raw is Map<String, dynamic>) d = raw;
  } catch (_) {}
  if (m.type == 'reaction') {
    // Renk sayısı arttıkça seçim süresi uzar; 4 ve 6 renk ayrı izlenir.
    final six = m.protocol.startsWith('reaction-voice') && d['tiles'] == 6;
    return modeName(m.protocol) + (six ? ' (6)' : '');
  }
  if (m.type == 'jump') return (d['test'] as String?) ?? 'CMJ';
  final w = (d[m.type == 'agility' ? 'widthM' : 'distanceM'] as num?)?.toDouble() ??
      (m.type == 'agility' ? 2.5 : (m.type == 'sprint' ? 10.0 : 5.0));
  return '${w.toStringAsFixed(1).replaceAll('.', ',')} m';
}

/// Karşılaştırılabilir ölçüm grubunun anahtarı ('jump:CMJ', 'posture', ...).
String measurementKey(Measurement m) {
  final v = variantName(m);
  return v.isEmpty ? m.type : '${m.type}:$v';
}

/// Grubun ekranda görünen adı.
String measurementLabel(Measurement m) {
  final v = variantName(m);
  final name = kTypeNames[m.type] ?? m.type;
  return v.isEmpty ? name : '$name · $v';
}

/// Süre ölçümlerinde düşük değer daha iyidir.
bool lowerIsBetter(String type) => type == 'reaction' || type == 'sprint' || type == 'lateral';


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
    'Yeni testler',
    'Profil / hedef',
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
