# SmartPot ESP32

A Flutter app that monitors temperature, air humidity, light and soil moisture from a real ESP32 over Bluetooth Low Energy or HTTPS. The interface supports Turkish and English.

## Connecting over the internet

**Default deployment — Cloudflare only.** The ESP32 and phone connect to the same Worker. A Durable Object holds the latest reading and pending pump command. This mode works with the PC powered off and requires no local server, tunnel or port forwarding.

**SmartPot 1.7** lists nearby SmartPot devices when you tap **Bluetooth** or **Connect**. Choose the pot by its identifier, allow Bluetooth pairing and scan its private QR label in the app. No button press is required. Keep the label out of public view. Anyone who can scan it near the pot can configure Wi-Fi and operate the pump.

For remote access, start with a [commissioned ESP32 and compatible firmware](iot/cloud/README.md). Choose **Wi-Fi and internet setup** and enter your 2.4 GHz network name and password. After the first accepted upload, the app verifies a fresh signed reading and saves access to this pot on the phone. The app switches to Internet and reconnects on future launches. Choose Bluetooth again to change networks. **Settings → Forget pot on this phone** removes the local QR and internet credentials. BOOT remains a manual pump control.

**Guest access** is still available on an unpaired phone. Select Internet and enter a private SP3 invitation. Anyone with the invitation can view readings and operate the pump. Guest invitations last until you switch to Bluetooth or close the app process. Enable automatic time on the phone.

Earlier SP1 and SP2 invitations still work with the [temporary tunnel](iot/README.md#remote-access). This mode requires the PC, Docker and local service to stay online.

## APK installation

Manual watering requires the 1.3.0 app and matching ESP32 firmware. The 1.2.0 release supports monitoring only.

1. Build the APK below or download a compatible APK from [Releases](https://github.com/alperenozyuksel/smartpot-esp32/releases) and open it on your Android phone.
2. If prompted by Android, allow the app opening the file to install unknown apps.
3. For local Bluetooth use, flash the firmware described below onto the ESP32. Enable Bluetooth on your phone.
4. Tap **Connect** and grant Bluetooth/nearby device permissions. Older Android versions may also require location permission and enabled location services.
5. Choose Turkish, English, or System from the language menu in the top-right corner or from Settings. Your preference is saved.

Android 7.0/API 24 and later are supported. The APK is a release-mode build signed with a development key for sideloading. Configure your own permanent release signing key before publishing to the Play Store.

## iPhone installation

The iOS build targets physical ARM64 devices on iOS 15 or later. Download the `ios-device-unsigned` artifact from a successful [Actions run](https://github.com/alperenozyuksel/smartpot-esp32/actions/workflows/smartpot.yml), extract it, and verify the IPA against `SHA256SUMS` before signing. Use your own Apple account and a compatible local signing tool to install the IPA. The unsigned IPA cannot be installed by tapping it in Files. Personal Team provisioning expires after seven days. Never put signing credentials in the repository.

Allow Bluetooth access on first connection. Manual watering needs the corresponding SmartPot firmware. The standalone light sensor sketch cannot advertise the SmartPot BLE service.

## Hardware and firmware

Board: **NodeMCU-32S / ESP32**. No external Bluetooth module is required.

| Sensor | ESP32 pin |
| --- | --- |
| DHT22 data | GPIO4 |
| VEML7700 or BH1750 SDA / SCL | GPIO21 / GPIO22 |
| Analog soil moisture input | GPIO34, use a voltage divider for 5 V modules |
| DRV8833 AIN1 | GPIO26 |
| Manual control | BOOT (GPIO0) |
| Light and DHT sensors | 3V3 and common GND |

Build [smartpot_ble.ino](firmware/smartpot_ble/smartpot_ble.ino) with the [CI build commands](.github/workflows/smartpot.yml) for NodeMCU-32S and the 4 MB min_spiffs partition layout. Follow the [signed OTA setup and approval guide](firmware/ota/README.md) before migrating from the single-slot firmware. Back up your data and disconnect pump power. Set the serial monitor to 115200 baud.

The firmware uses `NimBLE-Arduino@2.6.0` to keep memory available for HTTPS while Bluetooth is active. Install it alongside the sensor libraries listed in the CI workflow.

See [Local SmartPot telemetry](iot/README.md) to run the Kubernetes service, configure the ESP32 over USB and use the PC dashboard for live readings and manual watering over Wi-Fi. Bluetooth and BOOT work without Wi-Fi provisioning.

The firmware uses the Adafruit VEML7700 library at `0x10` with the default gain and integration time. A BH1750 at `0x23` or `0x5C` is also supported. The firmware retries every 10 seconds on GPIO21 and GPIO22. GPIO26 is reserved for the pump.

Soil ADC readings are averaged over 16 samples and accepted after three consecutive stable, plausible measurement windows (about 6 seconds). Missing or rejected readings are displayed as **—**.

The soil filter checks signal quality; it cannot identify a physically connected or healthy analog sensor. An unplugged GPIO34 can float. For reliable unplugged detection, fit an external 100 kΩ resistor between GPIO34 and GND. A faulty sensor producing a stable voltage can still pass the filter.

Default soil calibration is dry=3000, wet=1200. To calibrate without reflashing, measure your sensor's endpoints and send `SOILCAL 3000 1200` with your measured values through the 115200-baud serial monitor with newline enabled. The first value is dry, the second wet; supported values satisfy `200 <= wet < dry <= 3900` with a gap of at least 100. Successful settings are saved in ESP32 nonvolatile memory. The defaults are not a substitute for actual calibration. See [firmware recovery notes](firmware/README.md).

History contains only real measurements received during the current session. Up to 43,200 records are kept in memory and cleared when the app closes. Data is marked as stale if no new packet arrives for eight seconds.

## Manual watering

Connect DRV8833 AIN1 to GPIO26 and AIN2 to GND. Use the A outputs for the pump, an appropriate separate 6 V motor supply, and a common ground. Check the driver enable pin and current rating for your module. Keep motor power disconnected while flashing or changing wires.

Tap **Water** / **Sula** or press BOOT once to start. Use **Stop** / **Durdur** or press BOOT again to stop. The ESP32 stops the output after 10 seconds or when BLE disconnects. Closing the PC tab does not stop the pump. Use BOOT for an immediate local stop. Release BOOT after flashing. The app reports the commanded output without measuring water flow. Automatic watering is disabled.

Android may prompt for Bluetooth pairing on the first command. Writes require encryption. Just Works pairing does not authenticate the owner, so operate under supervision in a trusted environment.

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
- `android/`, `ios/`, `web/`: Flutter platform sources. GitHub Actions builds an Android APK and an unsigned iOS IPA for local signing.
- `screenshots/`: reference images of the earlier interface and their test generator; these are not evidence of current physical sensor measurements.
- [BLE protocol](BLUETOOTH_KURULUM.md) and [verification scope](DOGRULAMA.md) (both documents are in Turkish).

## Verification scope

Physical phone-to-ESP32 control and water flow still need verification with the actual pump.

## Attribution and licenses

Original interface: [selinalcinkaya74/smartpot_app](https://github.com/selinalcinkaya74/smartpot_app). This version adds ESP32 BLE integration, bilingual support, and an Android release. The previous Git history has been preserved. No new license has been assigned because the upstream project did not contain an explicit license file; the respective rights remain with their owners.

The `flutter_blue_plus` connection is configured with `License.nonprofit`. Commercial use must comply with the dependency's applicable licensing terms. Other dependencies retain their own licenses.
