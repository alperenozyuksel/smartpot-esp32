# SmartPot ESP32

A Flutter app that monitors temperature, air humidity, light, and soil moisture using the ESP32's built-in Bluetooth Low Energy connection. Turkish and English are supported. Neither the app nor the firmware includes a simulation mode; no sample readings are shown before a sensor connection is established.

## APK installation

The published v1.1.0 APK uses the original connection panel. The current source on `main` includes a compact **Connect** / **Disconnect** button and updated firmware with automatic sensor recovery. Build from source to use the updated interface.

1. Download `SmartPot-1.1.0.apk` from the [latest release](https://github.com/alperenozyuksel/smartpot-esp32/releases/latest) and open it on your Android phone.
2. If prompted by Android, allow the app opening the file to install unknown apps.
3. Flash the firmware described below onto the ESP32. Enable Bluetooth on your phone.
4. Tap **Connect to ESP32** and grant Bluetooth/nearby device permissions. Older Android versions may also require location permission and enabled location services.
5. Choose Turkish, English, or System from the language menu in the top-right corner or from Settings. Your preference is saved.

Android 7.0/API 24 and later are supported. The APK is a release-mode build signed with a development key for sideloading. Configure your own permanent release signing key before publishing to the Play Store.

## Hardware and firmware

Board: **NodeMCU-32S / ESP32**. No external Bluetooth module is required.

| Sensor | ESP32 pin |
| --- | --- |
| DHT22 data | GPIO4 |
| BH1750 SDA / SCL | GPIO21 / GPIO22 |
| Capacitive soil moisture sensor AOUT | GPIO34 |
| Power | 3V3 and common GND |

Open [smartpot_ble.ino](firmware/smartpot_ble/smartpot_ble.ino) in the Arduino IDE. Use **Espressif ESP32 4.0.0**, **BH1750 1.3.0**, **DHT sensor library 1.4.7**, and **Adafruit Unified Sensor 1.1.15**. Select NodeMCU-32S and upload the sketch. Set the serial monitor to 115200 baud. The firmware uses the `BLE.h` API from ESP32 core 4.0.

The firmware continuously monitors all sensor inputs. BH1750 initialization is retried every 10 seconds at addresses `0x23` and `0x5C`, including after failed reads. Soil ADC readings are averaged over 16 samples and accepted after three consecutive stable, plausible measurement windows (about 6 seconds). Missing or rejected readings are displayed as **—**. Replacing a sensor on the same pins does not require another firmware upload.

The soil filter checks signal quality; it cannot identify a physically connected or healthy analog sensor. An unplugged GPIO34 can float. For reliable unplugged detection, fit an external 100 kΩ resistor between GPIO34 and GND. A faulty sensor producing a stable voltage can still pass the filter.

Default soil calibration is dry=3000, wet=1200. To calibrate without reflashing, measure your sensor's endpoints and send `SOILCAL 3000 1200` with your measured values through the 115200-baud serial monitor with newline enabled. The first value is dry, the second wet; supported values satisfy `200 <= wet < dry <= 3900` with a gap of at least 100. Successful settings are saved in ESP32 nonvolatile memory. The defaults are not a substitute for actual calibration. See [firmware recovery notes](firmware/README.md).

No pump/relay hardware is configured, and no watering commands are sent. History contains only real measurements received during the current session. Up to 43,200 records are kept in memory and cleared when the app closes. Data is marked as stale if no new packet arrives for eight seconds.

## Building from source

Build environment: Flutter 3.50.2, Dart 3.14.2, JDK 21, Android SDK platform 37.0, and NDK 28.2.13676358. Gradle configuration is included in the repository. Machine-specific SDK paths are excluded from Git.

```sh
flutter pub get
flutter gen-l10n
flutter analyze
flutter test
flutter build apk --release
```

Output: `build/app/outputs/flutter-apk/app-release.apk`. Your SDK/JDK installation must be detected by `flutter doctor`. Signing configuration is in `android/app/build.gradle.kts`.

## Project structure

- `lib/`: UI, BLE connection, packet decoding, and Turkish/English translations.
- `firmware/`: Arduino code that reads the physical sensors.
- `test/`: packet, connection, timeout, UI, and language tests. Test doubles are stored only in `test/support/` and are not included in the app.
- `android/`, `ios/`, `web/`: Flutter platform sources. Android is the distribution target for this release. No iOS `.ipa` has been built or published to TestFlight or the App Store.
- `screenshots/`: reference images of the earlier interface and their test generator; these are not evidence of current physical sensor measurements.
- [BLE protocol](BLUETOOTH_KURULUM.md) and [verification scope](DOGRULAMA.md) (both documents are in Turkish).

## Verification scope

Physical ESP32-to-phone BLE testing has not been performed. DHT22 readings have been verified over USB in the local web preview. The reported faulty light and soil sensors have not been validated as healthy; replacement-sensor recovery still requires a physical check. See the verification document for the completed checks and limitations. Pump control is not available.

## Attribution and licenses

Original interface: [selinalcinkaya74/smartpot_app](https://github.com/selinalcinkaya74/smartpot_app). This version adds ESP32 BLE integration, bilingual support, and an Android release. The previous Git history has been preserved. No new license has been assigned because the upstream project did not contain an explicit license file; the respective rights remain with their owners.

The `flutter_blue_plus` connection is configured with `License.nonprofit`. Commercial use must comply with the dependency's applicable licensing terms. Other dependencies retain their own licenses.
