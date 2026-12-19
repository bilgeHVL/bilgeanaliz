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
