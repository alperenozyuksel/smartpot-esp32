# SmartPot ESP32 — v1.1.0

ESP32'nin dahili Bluetooth Low Energy bağlantısıyla sıcaklık, hava nemi, ışık ve toprak nemini izleyen Flutter uygulaması. Türkçe ve İngilizce desteklenir. Uygulama ve kart yazılımında simülasyon modu yoktur; bağlantı kurulmadan örnek ölçüm gösterilmez.

## APK kurulumu

1. [Son sürümden](https://github.com/alperenozyuksel/smartpot-esp32/releases/latest) `SmartPot-1.1.0.apk` dosyasını indirip Android telefonda açın.
2. Android isterse dosyayı açtığınız uygulamaya bilinmeyen uygulama yükleme izni verin.
3. Aşağıdaki firmware'i ESP32'ye yükleyin. Telefonda Bluetooth'u açın.
4. **ESP32’ye bağlan** düğmesine basın; Bluetooth/yakındaki cihaz izinlerini verin. Eski Android sürümlerinde konum izni ve açık konum hizmeti gerekebilir.
5. Sağ üstteki dil menüsünden veya Ayarlar bölümünden Türkçe, English veya Sistem seçin. Tercih kaydedilir.

Android 7.0/API 24 ve sonrası hedeflenir. APK release modundadır; yerel kurulum için geliştirme anahtarıyla imzalanmıştır. Play Store yayını için kendi kalıcı yayın anahtarınızı yapılandırın.

## Donanım ve firmware

Kart: **NodeMCU-32S / ESP32**. Ek Bluetooth modülü gerekmez.

| Sensör | ESP32 pini |
| --- | --- |
| DHT22 veri | GPIO4 |
| BH1750 SDA / SCL | GPIO21 / GPIO22 |
| Kapasitif toprak sensörü AOUT | GPIO34 |
| Besleme | 3V3 ve ortak GND |

Arduino IDE'de [smartpot_ble.ino](firmware/smartpot_ble/smartpot_ble.ino) dosyasını açın. **Espressif ESP32 4.0.0**, **BH1750 1.3.0**, **DHT sensor library 1.4.7**, **Adafruit Unified Sensor 1.1.15** kullanın. NodeMCU-32S seçip yükleyin. Seri monitör: 115200. Firmware, core 4.0'ın `BLE.h` API'sini kullanır.

Verilen donanım notunda toprak sensörü arızalı olduğu için `SOIL_SENSOR_READY = false` bırakıldı. Sensörü değiştirip kuru/ıslak ADC değerlerini ölçün, `DRY_VALUE` / `WET_VALUE` değerlerini güncelleyin ve `SOIL_SENSOR_READY = true` yaparak tekrar yükleyin. Varsayılan 3000/1200 değerleri kendi sensörünüzün kalibrasyonunun yerine geçmez. Geçersiz kanallar **—** gösterilir; diğer sensörler bağımsız çalışır.

Pompa/röle donanımı tanımlı değildir; sulama komutu gönderilmez. Geçmiş yalnızca oturumdaki gerçek ölçümlerden oluşur; en fazla 43.200 kayıt bellekte tutulur ve uygulama kapanınca silinir. Sekiz saniye yeni paket gelmezse veri eski olarak işaretlenir.

## Kaynaktan derleme

Ortam: Flutter 3.50.2, Dart 3.14.2, JDK 21, Android SDK platform 37.0, NDK 28.2.13676358. Gradle ayarları depodadır. Makineye özel SDK yolları Git'e dahil edilmez.

```sh
flutter pub get
flutter gen-l10n
flutter analyze
flutter test
flutter build apk --release
```

Çıktı: `build/app/outputs/flutter-apk/app-release.apk`. SDK/JDK kurulumunun `flutter doctor` tarafından görülmesi gerekir. İmzalama ayarı: `android/app/build.gradle.kts`.

## Proje yapısı

- `lib/`: arayüz, BLE bağlantısı, paket çözümleme ve TR/EN çevirileri.
- `firmware/`: gerçek sensörleri okuyan Arduino kodu.
- `test/`: paket, bağlantı, zaman aşımı, arayüz ve dil testleri. Test taklitleri yalnızca `test/support/` içindedir; uygulamaya dahil edilmez.
- `android/`, `ios/`, `web/`: Flutter platform kaynakları. Bu teslimin dağıtım hedefi Android'dir; iOS paketi üretilmedi.
- `screenshots/`: önceki arayüzün referans görselleri ve test üreticisi; güncel fiziksel ölçüm kanıtı değildir.
- [BLE protokolü](BLUETOOTH_KURULUM.md) ve [doğrulama kapsamı](DOGRULAMA.md).

## Kaynak ve lisanslar

Başlangıç arayüzü: [selinalcinkaya74/smartpot_app](https://github.com/selinalcinkaya74/smartpot_app). Bu sürüm ESP32 BLE entegrasyonu, iki dil desteği ve Android teslimini içerir. Önceki Git geçmişi korunmuştur. Üst projede açık lisans dosyası bulunmadığından yeni lisans atanmadı; ilgili haklar sahiplerine aittir.

`flutter_blue_plus` bağlantısı `License.nonprofit` ile yapılandırılmıştır. Ticari kullanımda bağımlılığın lisans koşulları ayrıca uygulanmalıdır. Diğer bağımlılıklar kendi lisanslarını korur.

## English

SmartPot receives real ESP32 measurements over Bluetooth Low Energy and supports Turkish and English. No simulation mode or generated readings are included in the app or firmware. Install the APK from Releases, flash the firmware and tap **Connect to ESP32**. Change language in the home menu or Settings.

Replace and calibrate the soil sensor before enabling `SOIL_SENSOR_READY`. There is no pump control. History is stored in memory for the current session only. The APK is a release-mode build signed with a development key for sideloading. Physical ESP32-to-phone testing has not been performed; see the verification document for the exact scope.
