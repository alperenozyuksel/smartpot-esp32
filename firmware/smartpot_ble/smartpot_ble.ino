#include <Wire.h>
#include <BH1750.h>
#include <DHT.h>
#include <BLE.h> // Espressif Arduino ESP32 core 4.0.0
#include <math.h>
#include <Preferences.h>
#include "SoilSignal.h"

// NodeMCU-32S: final wiring, with automatic sensor recovery.
#define DHTPIN 4
#define DHTTYPE DHT22
#define SOIL_PIN 34
const int I2C_SDA_PIN = 21;
const int I2C_SCL_PIN = 22;
int dryValue = 3000;
int wetValue = 1200;
SoilSignal soilSignal;
Preferences calibration;
char serialCommand[64];
size_t commandLength = 0;
bool commandOverflow = false;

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
uint32_t lastLightAttempt = 0;
uint32_t lightReadyAt = 0;

void handleSerial() {
  while (Serial.available()) {
    const char c = Serial.read();
    if (c == '\r') continue;
    if (c != '\n') {
      if (commandLength < sizeof(serialCommand) - 1) serialCommand[commandLength++] = c;
      else commandOverflow = true;
      continue;
    }
    serialCommand[commandLength] = 0;
    int dry, wet;
    char trailing;
    if (!commandOverflow && sscanf(serialCommand, "SOILCAL %d %d %c", &dry, &wet, &trailing) == 2 &&
        wet >= 200 && dry <= 3900 && dry - wet >= 100) {
      // Store both endpoints in one NVS entry; no firmware upload required.
      uint32_t endpoints = ((uint32_t)dry << 16) | (uint32_t)wet;
      if (calibration.putUInt("endpoints", endpoints) == sizeof(endpoints)) {
        dryValue = dry; wetValue = wet; soilSignal.reset();
        Serial.printf("SOILCAL saved dry=%d wet=%d\n", dryValue, wetValue);
      } else Serial.println("SOILCAL save failed");
    } else if (commandLength > 0) {
      Serial.println("Use SOILCAL <dryADC> <wetADC>; 200<=wet<dry<=3900, gap>=100");
    }
    commandLength = 0;
    commandOverflow = false;
  }
}

void initializeLight() {
  lastLightAttempt = millis();
  lightReady = false;
  Wire.end();
  bool busReady = Wire.begin(I2C_SDA_PIN, I2C_SCL_PIN, 100000);
  Wire.setTimeOut(50);
  delay(10);
  Serial.printf("I2C SDA=%d SCL=%d init=%d levels=%d/%d\n",
    I2C_SDA_PIN, I2C_SCL_PIN, busReady, digitalRead(I2C_SDA_PIN), digitalRead(I2C_SCL_PIN));
  if (!busReady) return;
  const uint8_t addresses[] = {0x23, 0x5C};
  for (uint8_t address : addresses) {
    Wire.beginTransmission(address);
    uint8_t error = Wire.endTransmission();
    Serial.printf("BH1750 probe address=0x%02X result=%u\n", address, error);
    if (error == 0 && lightMeter.begin(BH1750::CONTINUOUS_HIGH_RES_MODE, address, &Wire)) {
      lightReady = true;
      lightReadyAt = millis();
      Serial.printf("BH1750 initialized at 0x%02X\n", address);
      return;
    }
  }
  Serial.println("BH1750 unavailable; retrying in 10 seconds");
}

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
  const bool lightConversionReady = lightReady && (uint32_t)(millis() - lightReadyAt) >= 200;
  lux = lightConversionReady ? lightMeter.readLightLevel() : -1;
  if (lightConversionReady && (!isfinite(lux) || lux < 0 || lux > 100000)) {
    lightReady = false;
    Serial.println("BH1750 reading failed; reconnect pending");
  }
  int minimum = 4095, maximum = 0, sum = 0;
  for (int i = 0; i < 16; ++i) {
    int raw = analogRead(SOIL_PIN);
    sum += raw;
    if (raw < minimum) minimum = raw;
    if (raw > maximum) maximum = raw;
    delay(2);
  }
  soilRaw = sum / 16;
  bool soilValid = soilSignal.update(soilRaw, minimum, maximum);
  if (isfinite(temperature) && isfinite(humidity) &&
      temperature >= -40 && temperature <= 80 && humidity >= 0 && humidity <= 100) flags |= 1;
  if (isfinite(lux) && lux >= 0 && lux <= 100000) flags |= 2;
  if (soilValid) flags |= 4;
  float soil = soilValid
      ? constrain(100.0f * (dryValue - soilRaw) / (dryValue - wetValue), 0.0f, 100.0f)
      : NAN;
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
  analogReadResolution(12);
  pinMode(SOIL_PIN, INPUT);
  calibration.begin("smartpot", false);
  uint32_t endpoints = calibration.getUInt("endpoints", (3000UL << 16) | 1200UL);
  int savedDry = endpoints >> 16, savedWet = endpoints & 0xffff;
  if (savedWet >= 200 && savedDry <= 3900 && savedDry - savedWet >= 100) {
    dryValue = savedDry; wetValue = savedWet;
  }
  Serial.printf("SmartPot reconnect firmware: DHT=4 SOIL=34 SDA=21 SCL=22; soil calibration %d/%d\n", dryValue, wetValue);
  delay(500);
  initializeLight();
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
  handleSerial();
  if (restartAdvertising) {
    restartAdvertising = false;
    BLE.startAdvertising();
  }
  uint32_t now = millis();
  if (!lightReady && (uint32_t)(now - lastLightAttempt) >= 10000) {
    initializeLight();
    now = millis();
  }
  if ((uint32_t)(now - lastSample) >= 2000) {
    lastSample = now;
    sampleAndPublish();
  }
  delay(5);
}
