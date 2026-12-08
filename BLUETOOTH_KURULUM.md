# BLE protokolü v1

Kurulum ve pinler için [README](README.md) dosyasına bakın. Cihaz adı `SmartPot-ESP32`; klasik seri port eşleştirmesi gerekmez.

- Servis: `7c6a1000-8e1f-4b4d-9c2a-6d8e9f001001`
- READ + NOTIFY: `7c6a1001-8e1f-4b4d-9c2a-6d8e9f001001`
- Örnekleme: 2 saniye. Paket: tam 20 bayt, little endian.

| Bayt | Tür | İçerik |
| --- | --- | --- |
| 0 | uint8 | Sürüm = 1 |
| 1 | bit alanı | bit0 DHT geçerli, bit1 ışık geçerli, bit2 toprak geçerli |
| 2–3 | uint16 | Paket sırası; 65535 sonrası 0 |
| 4–7 | uint32 | Kart çalışma süresi, ms |
| 8–9 | int16 | Sıcaklık × 100 |
| 10–11 | uint16 | Hava nemi × 100 |
| 12–15 | uint32 | Lux × 10 |
| 16–17 | uint16 | Toprak yüzdesi × 100 |
| 18–19 | uint16 | Ham ADC |

Eski simülasyon biti (bit3) işaretli paketler reddedilir; firmware bu biti üretmez. Üst dört bit sıfır olmalıdır. Geçersiz kanallar sıfır ölçüm olarak gösterilmez. Sıra ve çalışma süresi aynı paketler geçmişi çoğaltmaz veya zaman aşımını sıfırlamaz. Sekiz saniye yeni paket gelmezse veri eski olarak işaretlenir.

Android 12 ve sonrasında Bluetooth izinleri, eski sürümlerde konum izni gerekir. Veriler BLE üzerinden yerel alınır; buluta gönderilmez. Karakteristik şifreli eşleştirme zorunluluğu olmadan okunabilir.
