/// 20 m mekik koşusu (Léger, 1 dakikalık seviyeler; 8,5 km/sa başlar, her seviye +0,5).
class Shuttle {
  static double speedKmh(int level) => 8 + 0.5 * level;

  /// Bir 20 m'lik koşunun süresi (sn).
  static double interval(int level) => 20 / (speedKmh(level) / 3.6);

  /// Seviyedeki koşu sayısı: yaklaşık 60 sn'yi dolduran tam sayı.
  static int shuttlesIn(int level) => (60 / interval(level)).round();

  /// Léger ve ark. (1988) denklemi; yetişkinlerde yaş 18 alınır.
  static double vo2max(int level, int? age) {
    final a = (age == null || age > 18) ? 18.0 : age.toDouble();
    final x = speedKmh(level);
    return 31.025 + 3.238 * x - 3.248 * a + 0.1536 * a * x;
  }
}
