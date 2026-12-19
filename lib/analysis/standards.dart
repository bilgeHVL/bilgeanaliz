/// Ölçüm protokolleri ve hedef aralıklar.
///
/// DİKKAT: Hedef aralıklar başlangıç değerleridir; antrenör/uzman onayıyla
/// güncellenmelidir. Protokol metni her ölçümle birlikte kaydedilir; böylece
/// aralıklar değişse bile eski ölçümlerin hangi kurala göre alındığı bilinir.
class Range {
  final double lo;
  final double hi;
  const Range(this.lo, this.hi);

  bool contains(double v) => v >= lo && v <= hi;
  double get width => hi - lo;

  double distance(double v) {
    if (v < lo) return lo - v;
    if (v > hi) return v - hi;
    return 0;
  }
}

class Standards {
  static const String jumpProtocol =
      'jump-v1 | yan çekim, tam boy | uçuş süresi yöntemi | 240 fps önerilir';
  static const String postureProtocol =
      'posture-v1 | yan çekim, telefon ~2 m, bel hizası | Apple Vision iskeleti';
  static const String reactionProtocol =
      'reaction-v1 | ekran uyaranı | 10 deneme | 1-4 sn rastgele bekleme';
  static const String agilityProtocol =
      'agility-v1 | 15 sn yan adım | işaretler 2,5 m arayla | ön çekim';

  // Hazır duruş hedef aralıkları (derece; baş ofseti gövde boyuna oran).
  static const Range kneeRange = Range(110, 140);
  static const Range hipRange = Range(90, 125);
  static const Range trunkRange = Range(15, 35);
  static const Range headRange = Range(0.0, 0.25);

  static const double gravity = 9.81;
}
