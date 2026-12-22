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
      'posture-v2 | yan çekim, telefon ~2 m, bel hizası | Apple Vision iskeleti';
  static const String reactionProtocol =
      'reaction-v1 | ekran uyaranı | 10 deneme | 1-4 sn rastgele bekleme';
  static const String reactionVoiceProtocol =
      'reaction-voice-v1 | sesli renk komutu | çok renkli ekran | 10 deneme | süre konuşma başlangıcından';
  static const String reactionQuadProtocol =
      'reaction-quad-v1 | 4 bölge, renksiz ekran | yanan bölgeye dokunma | 10 deneme';

  // Hazır duruş hedef aralıkları (derece; baş ofseti gövde boyuna oran).
  static const Range kneeRange = Range(110, 140);
  static const Range hipRange = Range(90, 125);
  static const Range trunkRange = Range(15, 35);
  static const Range headRange = Range(0.0, 0.25);

  // İdeal (örnek) hazır duruş: hedef aralıkların içinde kalan referans değerler.
  // Sporcunun kendi kemik uzunluklarıyla çizilir; hedef duruşu göstermek içindir.
  static const double idealKnee = 120; // diz iç açısı
  static const double idealShank = 20; // kaval kemiğinin düşeyden öne eğimi
  static const double idealTrunk = 28; // gövde eğimi
  static const double idealHead = 0.10; // baş ofseti (gövde boyu oranı)

  /// Bundan hızlı dokunuş tepki değil tahmindir (atletizmde hatalı çıkış sınırı da 0,1 sn).
  static const int minReactionMs = 100;

  static const double gravity = 9.81;
}
