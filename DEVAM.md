# Devam Notu — Akıllı Saksı (SmartPot) Flutter Frontend

> Yeni oturumda önce bu dosyayı oku. Son güncelleme: 2026-12-03 (3. oturum).

## ⏩ GÜNCEL DURUM (3. oturum sonu)
- ✅ Adım 1–7 tamam. `flutter analyze` temiz, `flutter test` **17/17** geçiyor.
- 🚫 **Simülatör/emülatör KULLANMA** — kullanıcının Mac'ini çok yavaşlatıyor. Ekranları şu komutla kontrol et (≈3 sn, PNG üretir):
  `~/development/flutter/bin/flutter test screenshots/` → `build/screenshots/01_home_tr.png … 08_notifications.png`
  (Gerçek Roboto + Material Icons fontları SDK'dan yüklenir; ekran görüntülerini Read ile açıp bak.)
- ⚠️ Flutter 3.47+ `package:flutter/material.dart`'ı kullanımdan kaldırdı → tüm importlar `package:material_ui/material_ui.dart`. `app.dart`'ta `AppLocalizations.localizationsDelegates` YERİNE `[AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates]` (aksi halde "No MaterialLocalizations found"). Üretilen `lib/l10n/app_localizations*.dart` analizden hariç.
- ⚠️ Temada özel `TextStyle` yazarken `ThemeData(...).textTheme`'den türet; çıplak `TextStyle` font ailesi taşımaz.
- iOS: CocoaPods gerekmedi (Swift Package Manager). Bir kez simülatörde açılıp doğrulandı.
- 3. oturumda yapılanlar: limifolia yaprakları genişletildi; AppBar başlığı/buton fontu düzeltildi; başlangıçta aynı uyarının iki kez düşmesi hatası düzeltildi (+ `test/alerts_test.dart`); grafik ekseni yuvarlak adımlar (`_niceStep`); seçili çipte tik kaldırıldı; "→" yerine ikon; kartlarda "İdeal …" → "Hedef …"; bildirim zamanları pot saatine göre; mock'a `initialSoilMoisture` parametresi.
- ✅ Adım 8 (Android): Android Studio YOK; sadece komut satırı SDK'sı `~/Library/Android/sdk` (cmdline-tools 24 — `sdkmanager` artık `android sdk install <paket> --sdk=...`; platform-tools, platforms android-36 + android-37.0, build-tools 36.1.0; lisans kullanıcı onayıyla kabul edildi). `flutter config --android-sdk` ayarlandı. `android/app/build.gradle.kts`'te `compileSdk = 37` (androidx.core 1.19 istiyor; minSdk 24, targetSdk 36 değişmedi).
  - `flutter build apk --debug` ✓ (161 MB), `flutter build apk --release` ✓ (`build/app/outputs/flutter-apk/app-release.apk`, 49 MB, debug anahtarıyla imzalı — mağaza için kendi imza ayarı gerekir). İlk Gradle derlemesi ~20 dk, sonrakiler ~1,5 dk.
- Kalan: yok (plan tamam). Sonraki olası işler: gerçek cihaz/backend bağlantısı, mağaza imzası, ikon/açılış ekranı, kullanıcının yeni istekleri.

> Onaylı planın tamamı: `~/.claude/plans/imdi-bir-proje-yapaca-z-joyful-whistle-of-6fad7e5d-70b9-4fa0-a8ba-55cfcf732103.md`
> (Bu not, plan dosyası olmadan da devam edebilecek şekilde yazıldı.)

## 1. Proje ve kullanıcı kararları
- Android + iOS için akıllı saksı uygulamasının **yalnızca frontend'i**.
- Bitki: ad **"Succulent plant"** (iki dilde de aynen yazılır, çevrilmez), tür *Haworthiopsis limifolia* (italik). Anasayfada gösterilir.
- Teknoloji: **Flutter**, state: **Riverpod**, grafik: **fl_chart**, ayarlar: **shared_preferences**, yerel bildirim: **flutter_local_notifications**, çeviri: **gen-l10n** (ARB).
- Ekranlar: sensör kartları, sulama kontrolü, geçmiş grafikleri, bakım rehberi, bildirimler, ayarlar.
- Dil: **Türkçe + İngilizce** (ayarlardan seçilebilir; varsayılan sistem dili).
- Veri: **mock** (backend/donanım yok). Tek arayüz `SmartPotRepository`; gerçek API/BLE gelince sadece yeni implementasyon yazılır.
- Bitki görseli: **kodla çizilmiş illüstrasyon** (CustomPainter). Tema: **doğal yeşil + terrakota, açık ve koyu mod**.

## 2. Ortam durumu (bu Mac)
| Araç | Durum |
|---|---|
| Xcode | Kurulu (`/Applications/Xcode.app`) |
| Flutter SDK | `~/development/flutter` içine **klonlandı** (stable, 3.50.1). İlk `flutter --version` (Dart SDK indirme/bootstrap) **yarıda kesildi** → yeniden çalıştırılmalı. |
| PATH | **Eklenmedi.** `~/.zshrc` değişikliği otomatik izinle reddedildi. Kullanıcı kendisi eklemeli: `export PATH="$HOME/development/flutter/bin:$PATH"` — o zamana kadar komutlarda tam yol kullan: `~/development/flutter/bin/flutter` |
| CocoaPods | Yok. Gerekirse kullanıcı çalıştırır: `sudo gem install cocoapods` (sudo'yu Claude çalıştırmaz) |
| Android Studio / SDK | Yok. Kullanıcı GUI ile kurar; iOS simülatöründe geliştirmeyi engellemez. |
| Node, brew | Yok (gerekmiyor) |

## 3. Yapılanlar (kod yazıldı, HENÜZ DERLENMEDİ/TEST EDİLMEDİ)
`flutter create` henüz çalışmadı → `android/`, `ios/`, `analysis_options.yaml`, `.gitignore` yok. Git deposu yok.

```
pubspec.yaml          # sadece SDK bağımlılıkları; 3. parti paketler henüz eklenmedi (bkz. 4.2)
l10n.yaml             # arb-dir/output-dir: lib/l10n, template app_en.arb, nullable-getter: false
README.md
lib/
  main.dart           # SharedPreferences + NotificationService init, ProviderScope override'ları
  app.dart            # MaterialApp: tema, themeMode, locale, l10n
  core/plant_profile.dart   # ideal/uyarı eşikleri, statusOf, alertsFor, evaluate, vitality
  core/theme/app_theme.dart # AppTheme (light/dark), StatusColors
  core/formatters.dart      # Fmt (TR'de %26, EN'de 26%), relative time, Metric.label/icon
  core/alert_text.dart      # uyarı başlık/metin/ikon/renk
  models/             # plant.dart (myPlant sabiti), sensor_reading.dart (Metric enum), watering_event.dart, app_alert.dart
  data/smart_pot_repository.dart       # soyut arayüz
  data/mock_smart_pot_repository.dart  # 7 gün saatlik geçmiş (seed 42), 3 sn'de bir canlı veri, water(), otomatik sulama
  providers/settings.dart   # AppSettings + SettingsNotifier (prefs anahtarları 'settings.*')
  providers/providers.dart  # repositoryProvider, readingProvider, wateringLogProvider, historyProvider(family),
                            # shellTabProvider, historySelectionProvider, wateringControllerProvider,
                            # alertsProvider (AlertsNotifier), unreadAlertCountProvider, notificationServiceProvider
  services/notification_service.dart   # flutter_local_notifications sarmalayıcı (hatalar yutulur)
  features/shell/main_shell.dart       # NavigationBar: Anasayfa · Geçmiş · Bakım · Ayarlar (IndexedStack)
  features/home/home_screen.dart       # bitki kartı, 2x2 sensör kartları, sulama kartı, bildirim zili
  features/home/widgets/plant_illustration.dart  # Haworthiopsis limifolia çizimi: rozet, beyaz enine çizgiler,
                                                 # sallanma, susuzlukta solma/sarkma, sulama damlaları, saksıda durum LED'i
  features/home/widgets/{sensor_card,watering_card,health_chip}.dart
  features/history/history_screen.dart # 24s/7g, metrik seçimi, ideal bant, sulama çizgileri, min/ort/max, sulama kayıtları
  features/care/care_screen.dart       # bakım rehberi (ExpansionTile'lar)
  features/notifications/notifications_screen.dart
  features/settings/settings_screen.dart
  l10n/app_en.arb, app_tr.arb          # tüm metinler
test/
  plant_profile_test.dart, mock_repository_test.dart,
  home_screen_test.dart   # TR anasayfa metinleri, "Şimdi Sula" akışı, EN'e geçiş (Key: 'waterNowButton')
```

Tasarım notları:
- Bitki profili eşikleri: toprak nemi ideal %15–40 (<%10 su gerekiyor, >%60 çürüme riski); sıcaklık 18–27 °C (<10 / >32); ışık 5.000–20.000 lx (<2.000 sadece 09–17 arası uyarı, >35.000); hava nemi %30–50 (>%70).
- Mock'ta toprak demo için hızlı kurur (~%1/dk). Otomatik sulama varsayılan **açık**, eşik %10.
- Nem >%40 iken "Şimdi Sula" önce fazla sulama uyarısı diyaloğu açar.
- Testlerde animasyonlar sonsuz döndüğü için `pumpAndSettle` KULLANMA; `pump(Duration)` kullan.

## 4. Yapılacaklar (sırayla)
1. **Flutter bootstrap:** `~/development/flutter/bin/flutter --version` (uzun sürebilir, yarıda kalmıştı), sonra `flutter doctor`.
2. **Paketleri ekle** (proje kökünde):
   `flutter pub add flutter_riverpod fl_chart shared_preferences flutter_local_notifications intl`
   Sonra `pubspec.yaml`'daki `environment.sdk` kısıtını kurulu Dart sürümüne göre güncelle.
3. **Platform klasörlerini oluştur:**
   `flutter create --org com.smartpot --project-name smartpot_app --platforms android,ios .`
   Var olan dosyaların üzerine yazmaz; oluşturduğu `test/widget_test.dart`'ı **sil** (var olmayan MyApp'e atıf yapar).
4. **`flutter gen-l10n` + `flutter analyze`** → hataları düzelt. Kod paket sürümlerini görmeden yazıldı; kontrol edilecek riskli noktalar:
   - Riverpod 3.x ise: `valueOrNull` kullanılmadı (iyi); `Notifier`/`NotifierProvider`/`FutureProvider.family`/`overrideWith` imzalarını doğrula.
   - fl_chart: `LineTouchTooltipData.getTooltipColor`, `SideTitles.getTitlesWidget` imzası.
   - flutter_local_notifications: yeni sürümlerde `initialize(...)` / `show(...)` parametreleri **named** olmuş olabilir → `lib/services/notification_service.dart`'ı pub cache'teki gerçek API'ye göre düzelt.
   - l10n: import yolu `package:smartpot_app/l10n/app_localizations.dart` (output-dir lib/l10n). `lookupAppLocalizations` providers.dart'ta kullanılıyor.
   - Lint: `(_, __)` → yeni Dart'ta `(_, _)` olabilir; `dart:ui` importu gereksiz uyarısı.
5. **Platform ayarları:**
   - Android `AndroidManifest.xml`: `<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>`, `android:label="Akıllı Saksı"`.
   - Android `app/build.gradle.kts`: flutter_local_notifications için core library desugaring (`isCoreLibraryDesugaringEnabled = true` + `coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:...")`) — paket README'sine göre.
   - iOS `Info.plist`: `CFBundleDisplayName` = "Akıllı Saksı"; deployment target ≥ 13. Paket README'si AppDelegate'e `UNUserNotificationCenter` delegesi istiyorsa ekle.
6. **`flutter test`** → 3 test dosyası geçmeli.
7. **iOS simülatörde çalıştır:** `open -a Simulator` → `flutter run`. Anasayfa, sulama, grafikler, bakım, bildirimler, dil (TR/EN) ve koyu modu kontrol et; `xcrun simctl io booted screenshot <dosya>` ile ekran görüntüsü alıp bitki çizimini görsel olarak değerlendir/iyileştir.
8. Android: kullanıcı Android Studio'yu kurunca emülatörde aynı kontroller.
9. Bitince README'yi güncelle, bu dosyadaki durumu işaretle. (Kullanıcı istemedikçe git commit yapma.)

## 5. Kullanıcının kendisinin yapması gerekenler
- `~/.zshrc`'ye Flutter PATH satırını eklemek (yukarıda).
- İstenirse `sudo gem install cocoapods` ve `sudo xcodebuild -runFirstLaunch`.
- Android için Android Studio + Android SDK kurulumu.
