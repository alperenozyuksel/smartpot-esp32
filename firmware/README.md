# Sensor monitoring and recovery

Wiring: DHT22 data GPIO4; BH1750 SDA GPIO21, SCL GPIO22; soil AOUT GPIO34. Use 3V3 and common GND. Keep BH1750 ADDR low/unconnected for 0x23; 0x5C is also probed.

- Sensor readings and the unchanged 20-byte BLE packet are published approximately every 2 seconds.
- DHT22 reads are retried each cycle.
- BH1750 initialization retries every 10 seconds after initialization/read failure. Both supported addresses are probed. A replacement on the same bus is discovered without reflashing. The first conversion is allowed at least 200 ms.
- Soil input has no permanent disable switch. Each cycle averages 16 ADC samples. All samples must be in 200–3900 and their span at most 120 counts. Three consecutive qualifying cycles with changes at most 180 counts are required. Invalid/noisy inputs immediately clear eligibility. Larger legitimate changes recover after settling.
- Invalid sensor channels have their validity bits cleared; the UI shows missing data, not fabricated values. Invalid soil output is also printed as `nan` over serial.
- This filter is not fault identification. GPIO34 has no internal pull-down on this ESP32. A 100 kΩ external pull-down from GPIO34 to GND makes an unplugged input read low. A faulty analog sensor with plausible stable output cannot be distinguished from a healthy one by this test alone.

## Calibration without reflashing

Open the serial monitor at 115200 baud with newline enabled and send:

```text
SOILCAL 3000 1200
```

Replace the values with measured dry and wet readings. Conditions: 200 <= wet < dry <= 3900, dry-wet >= 100. Settings are saved as one NVS entry and survive resets. Wait for `SOILCAL saved` to confirm persistence. Invalid commands do not change calibration. Calibrate with any external pull-down already installed.

The Android app needs no rebuild: validity bits and the BLE protocol are unchanged. The optional local USB preview also accepts the same output format. Disconnect the preview from COM5 before using the IDE serial monitor; only one program can own the serial port.

Power off before replacing sensor wiring. Automatic recovery also applies after powering back on; no new firmware upload is needed.
