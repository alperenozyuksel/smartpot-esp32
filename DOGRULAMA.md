# Doğrulama — 8 Aralık 2026

- Flutter 3.50.2 / Dart 3.14.2: `flutter analyze` hatasız.
- `flutter test`: 24 test geçti. Paket çözümleme, geçersiz kanallar, yinelenen paketler, 8 saniyelik zaman aşımı, simülasyon paketlerinin reddi ve dil değişimi kapsanır.
- Gerçek repository kullanılan Türkçe ve İngilizce açılış testleri: uygulama sensör bağlantısını bekliyor, simülasyon ve sulama düğmeleri bulunmuyor, zaman geçince sahte veri oluşmuyor.
- Test taklitleri `test/support/` içine taşındı; uygulama kaynağında veri üreticisi yok.
- ESP32 firmware'i yalnızca gerçek sensörleri okur; simülasyon seçeneği kaldırıldı.

Fiziksel ESP32 karta yükleme ve ESP32–Android uçtan uca radyo testi yapılmadı. ADB taramasında bağlı telefon bulunmadı. Toprak sensörü, verilen arıza notu nedeniyle kalibrasyona kadar kapalıdır. Pompa kontrolü yoktur.

NodeMCU-32S / Espressif core 4.0.0 firmware derlemesi başarılı: 1.160.273 bayt flash (%88), 43.872 bayt RAM (%13).

Android APK doğrulaması:
- `flutter build apk --release` başarılı.
- `apksigner verify --verbose`: imza geçerli (APK Signature Scheme v2).
- Paket: `com.smartpot.smartpot_app`, sürüm `1.1.0`, versionCode `2`.
- minSdk 24, targetSdk 36; ARM64, ARMv7 ve x86_64 içerir.
- APK geliştirme anahtarıyla imzalanmıştır; fiziksel telefonda kurulum/çalıştırma testi yapılmadı.
- APK ve SHA-256 dosyası GitHub v1.1.0 sürümüne eklenmiştir.

## 10 Aralık 2026 — GPIO18/GPIO19 fiziksel bağlantı testi

- BH1750 bağlantısı SDA=GPIO18, SCL=GPIO19 olarak değiştirildi ve firmware karta yazıldı; yazma hash kontrolü geçti.
- Başlatma ve yeniden bağlantı denemelerinde SDA/SCL seviyeleri 1/1 olarak okundu.
- 0x23 ve 0x5C adresleri adres onayı vermedi (Wire.endTransmission sonucu 2).
- BH1750 bu bağlantıda doğrulanamadı. Firmware her 10 saniyede yeniden deniyor; geçersiz ışık ölçümleri uygulamada gösterilmiyor.
- DHT22 gerçek sıcaklık/nem ölçümleri seri port üzerinden yerel web önizlemesinde doğrulandı. Bu test fiziksel BLE radyo bağlantısını doğrulamaz.
- Önceki firmware: outputs/smartpot-before-i2c-pin-change.bin (yerel çalışma alanında).

## 11 Aralık 2026 — Otomatik sensör kurtarma firmware’i

- Son pinler: DHT22 GPIO4, toprak ADC GPIO34, BH1750 SDA GPIO21 / SCL GPIO22.
- Arduino derlemesi başarılı: 1.162.233 bayt flash, 43.984 bayt RAM. Firmware COM5 üzerinden yüklendi ve flash hash doğrulaması geçti.
- BH1750 0x23/0x5C adreslerinde her 10 saniyede yeniden arandı; mevcut donanım yanıt vermedi. Yeni sağlam sensör takılarak uçtan uca test henüz yapılamadı.
- Toprak kalıcı olarak kapalı değil: 16 örnekli sinyal filtresi ve 3 ardışık kararlı ölçüm koşulu aktif. Mevcut kararsız ADC değerleri geçersiz olarak işaretlendi. Analog sensör arızası/varlığı yalnızca yazılımla kesin ayırt edilemez; sökülme tespiti için harici 100 kΩ pull-down önerilir.
- SoilSignal C++ testleri: sınır değerleri, gürültü, ilk kararlı sinyal, kopma/yeniden bağlanma ve ani değişim sonrası toparlanma kontrolleri geçti.
- SOILCAL 100 200 reddedildi; SOILCAL 3000 1200 başarıyla NVS'ye yazıldı. Bunlar varsayılan değerlerdir, sensör üzerinde yapılmış kalibrasyon değildir.
- DHT22 seri çıktıda gerçek sıcaklık/nem döndürdü; tek geçersiz okuma sonrası otomatik toparlandı.
- BLE protokolü değişmedi, mevcut APK uyumlu. USB web önizlemesi yeniden başlatıldı; fiziksel telefon BLE testi yapılmadı.
