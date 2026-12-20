# Atlas Perform

> Eski çalışma adı: Bilge Analiz. Depo adı (`bilgeanaliz`) ve yedek dosya biçimi (`bilgeanaliz-yedek`) eski yedeklerle uyumluluk için aynı bırakıldı.

Masa tenisi sporcuları için telefon kamerasıyla performans ölçüm uygulaması (iPhone 14 Pro Max hedefli).

| Modül | Ne ölçer / yapar | Nasıl |
|---|---|---|
| Sıçrama (CMJ / SJ) | Sıçrama yüksekliği, havada kalma süresi, kalkış hızı | 240 fps kayıt, Vision ile ayak bileği yörüngesi, **havada kalma süresi yöntemi** (h = g·t²/8). Kalkış/iniş karelerini otomatik önerir, kare kare ince ayar yapılır. **Animasyonlu rehber**: CMJ/SJ evreleri, telefon konumu, sık hatalar. |
| Postür | Diz, kalça, gövde eğimi, baş ofseti, skor | Fotoğraf veya videoda Apple Vision iskeleti. **Ayrıntılı analiz**: madde madde yorum, "senin değerin ↔ hedef" tablosu, düzeltme sırası, videoda hedefte kalma yüzdesi. **Hedef duruş**, sporcunun kendi kemik uzunluklarıyla fotoğrafın üzerine beyaz kesikli çizgiyle çizilir. |
| Reaksiyon | 3 mod: **Basit** (ekran yeşile dönünce dokun), **Sesli renk** (4/6 renkli ekran, telefon rengi söyler, o renge dokun; konuşma motoru `flutter_tts`), **4 bölge** (renksiz 4 bölge, yanan bölgeye dokun) | 10 deneme, rastgele bekleme, erken dokunma tekrarı, hata sayısı. Modlar birbirinden ayrı izlenir. |
| Ayak çevikliği | 15 sn yan adım: geçiş sayısı, dönüş süresi, sol/sağ farkı | Önden çekim, kalça yatay konumundan dönüş noktaları. **Animasyonlu örnek uygulama** (simülasyon + saha kurulumu). |
| Antrenman günlüğü | Süre, kombinasyon başına dakika (FH-BH geçişli, servis, multiball, random vb.), RPE, yük (RPE × dk), isteğe bağlı günlük form (Hooper) | Haftalık süre grafiği, 30 günlük kombinasyon dağılımı, akut/kronik yük oranı, monotoni. |
| Gelişim / Geçmiş | Her test için geçmiş, grafik, **ölçüm detay sayfası** (postür analizi, denemeler, sıçramalar), CSV dışa aktarma | Yalnızca cihazdaki yerel veritabanı (SQLite). |
| Yedekle / geri yükle | Seçilen bir ya da birden çok profilin tüm verisi tek JSON dosyasına; aynı dosyadan geri yükleme | Aynı ad + doğum yılı varsa üzerine yazmaz, eksik kayıtları ekler. Fotoğraf/video yedeğe dahil değil. |
| Rapor (PDF) | Haftalık (7 gün) / aylık (30 gün), bir ya da birden çok profil | Test özeti, önceki döneme göre değişim, grafikler, postür yorumu, antrenman özeti. Türkçe karakterler için DejaVu Sans gömülüdür (`assets/fonts`). |

Veriler cihazdan çıkmaz (bulut yok).

## Mimari

```
lib/                      Flutter arayüzü (Türkçe), analiz mantığı, yerel veritabanı
  analysis/               jump.dart, agility.dart, pose_math.dart, standards.dart (saf Dart, test edilebilir)
  ui/                     ekranlar
  report/                 report_data.dart (saf Dart), pdf_report.dart (PDF üretimi)
  data/                   modeller, SQLite (sürüm 2: antrenman tablosu), backup.dart (yedek biçimi)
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

### Codemagic ile derleme (alternatif)

Depoda `codemagic.yaml` hazır. codemagic.io'da GitHub ile giriş yapın, *Add application* ile `bilgeanaliz` deposunu seçin
(proje türü: Flutter), yapılandırma olarak **codemagic.yaml** seçili olsun, `ios-unsigned` iş akışını **Start new build** ile başlatın.
Bitince build sayfasındaki **Artifacts** bölümünden `bilgeanaliz-unsigned.ipa` dosyasını indirin.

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


## Dünyadaki uygulamalardan alınan fikirler

- **Oturum-RPE yükü, akut/kronik oran (ACWR), monotoni, günlük form (Hooper)**: Training Feel, Welltra, Athletrics gibi sporcu izleme uygulamalarının ortak özelliği; antrenman günlüğüne uyarlandı.
- **PDF/Excel dışa aktarım**: aynı uygulamalarda raporlama; burada haftalık/aylık PDF ve CSV.
- **Masa tenisi alıştırma kategorileri** (sabit/yarı sabit/rastgele alıştırmalar, multiball, servis-karşılama, masadan uzak fiziksel çalışma): kombinasyon listesi buna göre hazırlandı.
- v2 fikirleri: vücut haritası (ağrı bölgesi), seri/rozet, hatırlatıcı bildirimler, yaş-cinsiyet normları, temas matı ile doğrulama.

## Bilinen sınırlar

- Kod henüz derlenmedi (geliştirme ortamında Flutter/Swift yok); ilk CI çalıştırmasında derleme hatası çıkabilir, log'u paylaşın.
- Sesli reaksiyonda süre, konuşmanın başladığı andan ölçülür (kelime süresi dahil); yalnızca aynı mod içinde karşılaştırın.
- Postür hedef aralıkları ve ACWR eşikleri başlangıç değerleridir; antrenör onayıyla güncellenmelidir.


## Tam ekran reaksiyon ve yatay kayıt
- **Reaksiyon → "Tam ekran"**: test alanı tüm ekranı kaplar (durum çubuğu gizli, yatay döndürme açık). Bekleme sırasında çıkış düğmesi gizlenir; test durumu kaybolmaz.
- **Yatay video kaydı** (sıçrama ve çeviklik): kayıt ekranında sağ üstteki simge dikey/yatay arasında geçiş yapar. Kayıt yönü arayüz yönünü izler; analiz videonun dönüş bilgisinden okunur.
- `tool/patch_ios.sh` Info.plist'e dikey + yatay yönleri ekler.


## Android (telefon ve tablet)
- `packages/bilge_vision/android`: Kotlin eklentisi. Kamera/kayıt **CameraX**, iskelet **ML Kit Pose Detection**; Dart tarafındaki arayüz iOS ile aynıdır.
- Derleme: Codemagic `android-apk` iş akışı veya `.github/workflows/android-build.yml` → `app-release.apk` (debug imzalı, doğrudan kurulur; Play Store için ayrıca imzalanmalı).
- **Sınırlar**: Android'de kare hızı çoğu cihazda en çok 60 fps (iPhone: 240). Gerçek fps dosyadan ölçülüp ölçüme yazılır. iOS ve Android sonuçlarını birbirine karşılaştırmayın. Video analizi iOS'tan yavaştır (kare kare çözme).
- Tablet: dikeyde içerik 720 dp genişlikte ortalanır; yatay ve tam ekran testlerde sınır yoktur.

## Logo
Simge: turuncu masa tenisi topu, altında sıçrama yörüngesini gösteren limon yeşili yay ve zemin çizgisi. Kaynak `assets/logo_1024.png`; iOS/Android boyutları `tool/icons/` altında, derleme betikleri otomatik kopyalar.

## Fikir notları
Panelin sağ üstündeki ampul simgesi: özellik/iyileştirme/hata notları (tür, modül, öncelik, durum). "Panoya kopyala" veya "Dosya olarak paylaş" ile Markdown sürüm planı çıkar; yeni sürüm bu plana göre geliştirilir. Veriler cihazda (SQLite, `ideas` tablosu, DB sürümü 3). Yedek dosyasına henüz dahil değil.
