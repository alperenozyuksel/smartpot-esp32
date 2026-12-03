# Akıllı Saksı (SmartPot)

Android ve iOS için Flutter ile yazılmış akıllı saksı uygulamasının arayüzü.
Saksıdaki bitki: **Succulent plant** — *Haworthiopsis limifolia*.

## Ekranlar
- **Anasayfa:** kodla çizilmiş bitki illüstrasyonu, sağlık durumu, 4 sensör kartı
  (toprak nemi, sıcaklık, ışık, hava nemi), "Şimdi Sula" ve otomatik sulama.
- **Geçmiş:** 24 saat / 7 gün grafikleri, ideal aralık bandı, sulama kayıtları.
- **Bakım:** Haworthiopsis limifolia bakım rehberi.
- **Bildirimler:** eşik dışı değerler ve sulamalar (zil simgesi).
- **Ayarlar:** dil (TR/EN), tema (açık/koyu), sulama eşiği, bildirimler.

## Çalıştırma
```bash
flutter pub get
flutter run            # açık simülatör/emülatör ya da bağlı telefonda
flutter test
flutter test screenshots/   # tüm ekranların PNG görüntüsü → build/screenshots/
```

## Veri
Donanım/backend henüz yok; veriler `lib/data/mock_smart_pot_repository.dart`
tarafından üretilir (demo için toprak dakikada ~%1 kurur). Gerçek cihaz
geldiğinde `SmartPotRepository` arayüzünün yeni bir uygulaması yazılıp
`lib/providers/providers.dart` içindeki `repositoryProvider`'da değiştirilir.

## Klasör yapısı
```
lib/
  core/          bitki profili (ideal aralıklar), tema, biçimlendirme
  data/          repository arayüzü + mock
  models/        Plant, SensorReading, WateringEvent, AppAlert
  providers/     Riverpod state
  features/      home, history, care, notifications, settings, shell
  l10n/          app_tr.arb, app_en.arb
```
