# Test raporu (20.12.2026)

Kapsam: kaynak kod incelemesi, sözdizimi ayrıştırma (Dart, Kotlin, Swift), içe aktarma denetimi,
analiz algoritmalarının sentetik veriyle benzetimi (Python eşleniği). **Derleme ve cihaz testi yapılmadı**
(ortamda Flutter, Xcode, Android SDK yok).

## Bulgular ve düzeltmeler
| # | Önem | Bulgu | Durum |
|---|------|-------|-------|
| 1 | Yüksek | ACWR, ilk 4 haftada yapay yüksek çıkıyordu (14 günlük düzenli yükte 2,0 → "ani yük artışı" uyarısı). Kronik pencere veri olan gün sayısına göre hesaplanıyor; düzenli yükte 1,0. | Düzeltildi + test |
| 2 | Yüksek | Yedek içe aktarma tek işlemde değildi; yarıda hata olursa kısmi veri kalırdı. | Düzeltildi (transaction) |
| 3 | Orta | Basit reaksiyon testinde 10. denemeden hemen sonra hızlı dokunuş testi yeniden başlatıp kaydedilmemiş sonucu siliyordu. | Düzeltildi (1,5 sn koruma) |
| 4 | Orta | Android'de kare hızı uyarısı "240 fps ile kaydedin" diyordu; Android'de mümkün değil. Metinler kare hızına göre güncellendi. | Düzeltildi |
| 5 | Orta | Android: seçilen kare hızı aralığı çözünürlükle desteklenmezse kamera hiç açılmazdı. Aralıksız yeniden deneme eklendi. | Düzeltildi |
| 6 | Bilgi | Sıçrama: 60 fps ve üstünde süre hatası ≈ +3 ms (≈ +0,3 cm); 30 fps'te ≈ +24 ms (≈ +2,8 cm); %30 kare kaybında 60 fps'te ≈ +2 cm. Uyarı metni eklendi. | Belgelendi |
| 7 | Bilgi | Çeviklik: geçiş sayısı ±1 hassasiyetli; pencerenin son 0,3 sn'sindeki dönüş sayılmayabilir. Başlangıç işareti ile video zamanı arasındaki gecikme (~0,1 sn) "harekete geçiş süresi"ni etkiler. | Belgelendi |

## Açık riskler (cihazda doğrulanmalı)
- Hiçbir kod derlenmedi: flutter_tts, file_picker, pdf API'leri ve Android CameraX/ML Kit çağrıları ilk derlemede hata verebilir.
- Android'de MediaMetadataRetriever kare döndürmesinin yatay videoda doğruluğu.
- iOS yatay kayıtta Vision yönü (preferredTransform) gerçek videoyla denenmeli.
