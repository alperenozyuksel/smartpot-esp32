#include <Wire.h>
#include <BH1750.h>
#include <DHT.h>
#include <BLE.h> // Espressif Arduino ESP32 core 4.0.0
#include <math.h>

// NodeMCU-32S: original wiring preserved.
#define DHTPIN 4
#define DHTTYPE DHT22
#define SOIL_PIN 34
const int DRY_VALUE = 3000;
const int WET_VALUE = 1200;
// The supplied hardware notes report a faulty soil sensor.
// Replace and calibrate it, then set this to true.
const bool SOIL_SENSOR_READY = false;

const char* SERVICE_UUID = "7c6a1000-8e1f-4b4d-9c2a-6d8e9f001001";
const char* READING_UUID = "7c6a1001-8e1f-4b4d-9c2a-6d8e9f001001";
DHT dht(DHTPIN, DHTTYPE);
BH1750 lightMeter;
BLECharacteristic readingCharacteristic;
bool lightReady = false;
volatile bool connected = false;
volatile bool restartAdvertising = false;
uint16_t sequenceNumber = 0;
uint32_t lastSample = 0;

void put16(uint8_t* p, uint16_t v) { p[0] = v; p[1] = v >> 8; }
void put32(uint8_t* p, uint32_t v) {
  for (int i = 0; i < 4; ++i) p[i] = v >> (8 * i);
}

void sampleAndPublish() {
  float temperature, humidity, lux;
  int soilRaw;
  uint8_t flags = 0;
  humidity = dht.readHumidity();
  temperature = dht.readTemperature();
  lux = lightReady ? lightMeter.readLightLevel() : -1;
  soilRaw = analogRead(SOIL_PIN);
  if (isfinite(temperature) && isfinite(humidity) &&
      temperature >= -40 && temperature <= 80 && humidity >= 0 && humidity <= 100) flags |= 1;
  if (isfinite(lux) && lux >= 0 && lux <= 100000) flags |= 2;
  if (SOIL_SENSOR_READY && DRY_VALUE > WET_VALUE && soilRaw > 0 && soilRaw < 4095) flags |= 4;
  float soil = DRY_VALUE > WET_VALUE
      ? constrain(100.0f * (DRY_VALUE - soilRaw) / (DRY_VALUE - WET_VALUE), 0.0f, 100.0f)
      : 0.0f;
  uint8_t packet[20] = {};
  packet[0] = 1;
  packet[1] = flags;
  put16(packet + 2, ++sequenceNumber);
  put32(packet + 4, millis());
  put16(packet + 8, flags & 1 ? (uint16_t)(int16_t)lroundf(temperature * 100) : 0);
  put16(packet + 10, flags & 1 ? lroundf(humidity * 100) : 0);
  put32(packet + 12, flags & 2 ? lroundf(lux * 10) : 0);
  put16(packet + 16, flags & 4 ? lroundf(soil * 100) : 0);
  put16(packet + 18, soilRaw);
  readingCharacteristic.setValue(packet, sizeof(packet));
  if (connected && readingCharacteristic.getSubscribedCount() > 0) readingCharacteristic.notify();
  Serial.printf("#%u flags=%u T=%.2f C H=%.2f %% L=%.1f lx Soil=%.2f %% ADC=%d\n",
    sequenceNumber, flags, temperature, humidity, lux, soil, soilRaw);
}

void setup() {
  Serial.begin(115200);
  dht.begin();
  Wire.begin(21, 22);
  analogReadResolution(12);
  lightReady = lightMeter.begin(BH1750::CONTINUOUS_HIGH_RES_MODE);
  if (!BLE.begin("SmartPot-ESP32")) {
    Serial.println("BLE init failed");
    while (true) delay(1000);
  }
  BLEServer server = BLE.createServer();
  server.onConnect([](BLEServer, const BLEConnInfo&) { connected = true; });
  server.onDisconnect([](BLEServer, const BLEConnInfo&, uint8_t) {
    connected = false;
    restartAdvertising = true;
  });
  BLEService service = server.createService(BLEUUID(SERVICE_UUID));
  readingCharacteristic = service.createCharacteristic(BLEUUID(READING_UUID),
    BLEProperty::Read | BLEProperty::Notify, BLEPermission::ReadOpen);
  // Core 4 creates the CCCD (0x2902) automatically for Notify.
  if (!server || !service || !readingCharacteristic) {
    Serial.println("BLE GATT creation failed");
    while (true) delay(1000);
  }
  delay(2000); // DHT22 initial settling, only at boot.
  sampleAndPublish();
  lastSample = millis();
  if (!server.start()) {
    Serial.println("BLE server start failed");
    while (true) delay(1000);
  }
  BLEAdvertising advertising = BLE.getAdvertising();
  advertising.addServiceUUID(BLEUUID(SERVICE_UUID));
  advertising.setScanResponse(true);
  if (!advertising.start()) {
    Serial.println("BLE advertising failed");
    while (true) delay(1000);
  }
  Serial.println("SmartPot-ESP32 BLE ready; sampling every 2 seconds.");
}

void loop() {
  if (restartAdvertising) {
    restartAdvertising = false;
    BLE.startAdvertising();
  }
  uint32_t now = millis();
  if ((uint32_t)(now - lastSample) >= 2000) {
    lastSample = now;
    sampleAndPublish();
  }
  delay(5);
}
