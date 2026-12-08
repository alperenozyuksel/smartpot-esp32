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
