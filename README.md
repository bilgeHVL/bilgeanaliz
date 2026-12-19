# Bilge Analiz

Masa tenisi sporcuları için telefon kamerasıyla performans ölçüm uygulaması (iPhone 14 Pro Max hedefli).

| Modül | Ne ölçer | Nasıl |
|---|---|---|
| Sıçrama (CMJ / SJ) | Sıçrama yüksekliği, havada kalma süresi, kalkış hızı | 240 fps kayıt, Vision ile ayak bileği yörüngesi, **havada kalma süresi yöntemi** (h = g·t²/8). Kalkış/iniş karelerini otomatik önerir, kare kare ince ayar yapılır. |
| Postür | Diz, kalça, gövde eğimi, baş ofseti, skor | Fotoğraf veya videoda Apple Vision iskeleti, yan görünüm. Videoda kare kare ilerleme çubuğu, yavaş oynatma ve açı-zaman grafiği. |
| Reaksiyon | Ekran uyaranına tepki süresi (ms) | 10 deneme, 1–4 sn rastgele bekleme, erken dokunma tekrarı. |
| Ayak çevikliği | 15 sn yan adım: geçiş sayısı, dönüş süresi, sol/sağ farkı | Önden çekim, kalça yatay konumundan dönüş noktaları. |
| Gelişim | Her test için geçmiş, grafik, CSV dışa aktarma | Yalnızca cihazdaki yerel veritabanı (SQLite). |

Veriler cihazdan çıkmaz (bulut yok).

## Mimari

```
lib/                      Flutter arayüzü (Türkçe), analiz mantığı, yerel veritabanı
  analysis/               jump.dart, agility.dart, pose_math.dart, standards.dart (saf Dart, test edilebilir)
  ui/                     ekranlar
packages/bilge_vision/    Yerel iOS eklentisi (Swift)
  ios/Classes/CameraRecorder.swift   AVFoundation: 240 fps kayıt + önizleme (PlatformView)
  ios/Classes/PoseAnalyzer.swift     Vision: fotoğraf/video iskeleti, tek kare çıkarma
.github/workflows/ios-build.yml      macOS bulutunda derleme, imzasız .ipa üretir
tool/patch_ios.sh                    izin metinleri, iOS 15 hedefi
```

`ios/` klasörü depoda tutulmaz; her derlemede `flutter create` ile üretilip `tool/patch_ios.sh` ile yamalanır.

## Derleme (Windows'tan, Mac olmadan)

1. GitHub'da **private** bir depo açın (`bilgeanaliz`) ve bu klasörün içeriğini `main` dalına gönderin.
2. Repo > **Actions** > **ios-build** otomatik çalışır (ya da *Run workflow*).
3. Bittiğinde çalıştırma sayfasının altındaki **Artifacts** bölümünden `bilgeanaliz-unsigned-ipa` dosyasını indirin, zip'ten `bilgeanaliz-unsigned.ipa` çıkarın.
4. Sideloadly (veya benzeri) ile Apple kimliğinizle imzalayıp iPhone'a yükleyin.
   Ücretsiz Apple kimliğiyle imza 7 gün geçerlidir, sonra yeniden yüklemek gerekir.

> Bu kod Windows ortamında yazıldı; **henüz hiç derlenmedi**. İlk Actions çalıştırması derleme hatası verirse
> günlük çıktısını (Actions > başarısız adım > log) paylaşın, hatalar birlikte düzeltilir. `Analiz` ve `Birim testleri`
> adımları bilgi amaçlıdır, derlemeyi durdurmaz.

## Ölçüm protokolleri ve doğruluk

- **Sıçrama:** telefon sabit (sehpa/ayaklık), sporcu yandan ve tam boy, zemin kadrajda. 240 fps'te zaman çözünürlüğü ≈ 4 ms.
  Sıçrama yüksekliği hatası süre hatasından kaynaklanır; bu yüzden kalkış/iniş karelerini ekrandan doğrulayın.
  Apple Vision'da ayak parmağı noktası yoktur, ayak bileği kullanılır; topuk kalkışı otomatik öneriyi etkileyebilir (bu yüzden manuel doğrulama adımı var).
  Gerçek zamanlı olmayan (yavaşlatılmış) videolar yanlış süre verir.
- **Postür:** yandan çekim, telefon ~2 m, bel hizasında. Açılar piksel uzayında hesaplanır (en-boy oranı düzeltilmiş).
- **Reaksiyon:** ekran yenileme (≈8–17 ms) ve dokunma gecikmesi dahildir; sporcular arası değil, aynı cihazda zaman içinde karşılaştırma içindir.
- **Çeviklik:** işaretler arası 2,5 m, sporcu önden tam boy. "İlk hareket" ölçümü, geri sayım sinyali ile kayıt başlangıcı arasındaki küçük gecikme nedeniyle yaklaşıktır.

**Hedef aralıklar** (`lib/analysis/standards.dart`) başlangıç değerleridir. Yaş/seviye normları için antrenör veya spor bilimci onayı gerekir; uygulama şu an "seviye" etiketi (iyi/orta vb.) göstermez, yalnızca ölçüm, hedef aralığa uyum ve zaman içindeki değişimi gösterir. Her ölçüm, kaydedildiği protokol sürümüyle saklanır.

## Sonraki adımlar (v2 önerileri)

- Reaksiyon: sesli uyaran ve kamerayla hareket başlangıcı
- Sıçrama: temas süresi ve RSI-mod (drop jump)
- Postür: ön görünüm analizi, önce/sonra karşılaştırma
- PDF rapor, yaş grubu normları (uzman onayıyla)
- Doğruluk doğrulaması: kontak mat veya bilinen yükseklikle karşılaştırma
