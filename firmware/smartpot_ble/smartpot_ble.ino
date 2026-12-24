#include <Wire.h>
#include <BH1750.h>
#include <Adafruit_VEML7700.h>
#include <DHT.h>
#include <NimBLEDevice.h>
#include <math.h>
#include <Preferences.h>
#include "SoilSignal.h"
#include "PumpControl.h"
#include <atomic>

// NodeMCU-32S: final wiring, with automatic sensor recovery.
#define DHTPIN 4
#define DHTTYPE DHT22
#define SOIL_PIN 34
constexpr int MOTOR_PIN = 26; // DRV8833 AIN1, AIN2 tied to GND
constexpr int BUTTON_PIN = 0;
std::atomic<PumpControl::Command> pumpCommand{PumpControl::None};
std::atomic<bool> pumpOn{false};
#include "Telemetry.h"
NimBLECharacteristic* pumpStatus = nullptr;
const char* PUMP_COMMAND_UUID = "7c6a1002-8e1f-4b4d-9c2a-6d8e9f001001";
const char* PUMP_STATUS_UUID = "7c6a1003-8e1f-4b4d-9c2a-6d8e9f001001";
int dryValue = 3000;
int wetValue = 1200;
SoilSignal soilSignal;
Preferences calibration;
bool storageReady = false;
// Only reserve the provisioning buffer while a USB command is being received.
static char* serialCommand = nullptr;
constexpr size_t commandCapacity = 4608;
size_t commandLength = 0;
bool commandOverflow = false;

const char* SERVICE_UUID = "7c6a1000-8e1f-4b4d-9c2a-6d8e9f001001";
const char* READING_UUID = "7c6a1001-8e1f-4b4d-9c2a-6d8e9f001001";
DHT dht(DHTPIN, DHTTYPE);
BH1750 lightMeter;
bool usingVeml = false;
Adafruit_VEML7700 veml;
bool vemlStarted = false;
NimBLECharacteristic* readingCharacteristic = nullptr;
bool lightReady = false;
std::atomic<bool> connected{false};
// Read and notify live data only for the QR-authenticated connection.
class LiveValues : public NimBLECharacteristicCallbacks {
  std::mutex mutex;
  uint8_t frame[20]={};
 public:
  void publish(NimBLECharacteristic* c,const uint8_t* data,size_t size){
    if(c==readingCharacteristic){
      std::lock_guard<std::mutex> guard(mutex);
      memcpy(frame,data,sizeof(frame));
    }
    if(!connected) return;
    uint16_t h=PairGate::none;
    if(portable::enabled){
      std::lock_guard<std::mutex> guard(phone::lock);
      h=phone::gate.authorized;
      if(h==PairGate::none) return;
    }
    c->notify(data,size,h);
  }
  void onRead(NimBLECharacteristic* c,NimBLEConnInfo& info) override {
    uint8_t state=pumpOn.load()?1:0;
    if(!phone::authorized(info.getConnHandle())){
      c->setValue(&state,0);
    }else if(c==pumpStatus){
      c->setValue(&state,1);
    }else{
      std::lock_guard<std::mutex> guard(mutex);
      c->setValue(frame,sizeof(frame));
    }
  }
};
LiveValues liveValues;
class ServerCallbacks : public NimBLEServerCallbacks {
  void onConnect(NimBLEServer*, NimBLEConnInfo&) override { connected = true; }
  void onDisconnect(NimBLEServer*, NimBLEConnInfo& info, int) override {
    phone::disconnect(info.getConnHandle());
    connected = false;
    pumpCommand.store(PumpControl::Stop);
  }
};
class PumpCallbacks : public NimBLECharacteristicCallbacks {
  void onWrite(NimBLECharacteristic* c, NimBLEConnInfo& info) override {
    if (!info.isEncrypted() || !phone::authorized(info.getConnHandle())) return;
    auto data = c->getValue();
    if (data.size()!=1) return;
    if (data[0] == 0) pumpCommand.store(PumpControl::Stop);
    if (data[0] == 1 && connected && !pumpOn.load()) {
      auto expected = PumpControl::None;
      pumpCommand.compare_exchange_strong(expected, PumpControl::Start);
    }
  }
};
ServerCallbacks serverCallbacks;
PumpCallbacks pumpCallbacks;
uint16_t sequenceNumber = 0;
uint32_t lastSample = 0;
uint32_t lastLightAttempt = 0;
uint32_t lightReadyAt = 0;

// Keep the button and timeout responsive during I2C retries and BLE operations.
void pumpTask(void*) {
  PumpControl control;
  for (;;) {
    auto cmd = pumpCommand.exchange(PumpControl::None);
    if (ota::hold.load() && !control.running) {
      control.update(millis(), digitalRead(BUTTON_PIN) == LOW, PumpControl::Stop);
      ota::parked=true;
      vTaskDelay(pdMS_TO_TICKS(5)+1);
      continue;
    }
    ota::parked=false;
    if (cmd == PumpControl::Start && !connected.load()) cmd = PumpControl::None;
    const bool pressed=digitalRead(BUTTON_PIN)==LOW;
    if(phone::protect(pressed)) cmd=PumpControl::Stop;
    if (control.update(millis(), pressed, cmd)) {
      digitalWrite(MOTOR_PIN, control.running ? HIGH : LOW);
      pumpOn.store(control.running);
      telemetry::pumpRevision.fetch_add(1);
    }
    vTaskDelay(pdMS_TO_TICKS(5) + 1);
  }
}

void publishPump(bool force = false) {
  static bool previous = false;
  const bool on = pumpOn.load();
  if (!force && previous == on) return;
  if (previous != on) Serial.printf("PUMP GPIO26=%d\n", int(on));
  previous = on;
  uint8_t state = on ? 1 : 0;
  liveValues.publish(pumpStatus,&state,1);
}

void handleSerial() {
  while (Serial.available()) {
    const char c = Serial.read();
    if (c == '\r') continue;
    if (!serialCommand && !commandOverflow) {
      serialCommand = static_cast<char*>(malloc(commandCapacity));
      if (!serialCommand) commandOverflow = true;
    }
    if (!serialCommand) {
      if (c == '\n') {
        Serial.println("USB buffer unavailable");
        commandOverflow = false;
      }
      continue;
    }
    if (c != '\n') {
      if (commandLength < commandCapacity - 1) serialCommand[commandLength++] = c;
      else commandOverflow = true;
      continue;
    }
    serialCommand[commandLength] = 0;
    if (!commandOverflow && (!strncmp(serialCommand,"IOT1 ",5) || !strncmp(serialCommand,"CLOUD1 ",7))) {
      const bool cloud = serialCommand[0]=='C';
      const bool saved = cloud ? portable::provision(serialCommand+7,calibration) :
                                telemetry::provision(serialCommand+5,calibration);
      explicit_bzero(serialCommand,commandCapacity);
      free(serialCommand);
      serialCommand = nullptr;
      commandLength = 0;
      Serial.print(cloud ? "CLOUD1" : "IOT1");
      Serial.println(saved ? " saved; reboot to apply" : " rejected");
      continue;
    }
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
    explicit_bzero(serialCommand,commandCapacity);
    free(serialCommand);
    serialCommand = nullptr;
    commandLength = 0;
    commandOverflow = false;
  }
}

bool vemlPresent() {
  Wire.beginTransmission(VEML7700_I2CADDR_DEFAULT);
  return Wire.endTransmission() == 0;
}

bool startVeml() {
  if (!vemlPresent()) return false;
  // BusIO objects are allocated by begin(). Reuse them after a reconnect.
  if (!vemlStarted) {
    vemlStarted = veml.begin();
    return vemlStarted;
  }
  veml.enable(false);
  veml.setGain(VEML7700_GAIN_1_8);
  veml.setIntegrationTime(VEML7700_IT_100MS);
  veml.powerSaveEnable(false);
  veml.enable(true);
  return vemlPresent();
}

float readVemlLux() {
  if (!vemlPresent()) return -1;
  float lux = veml.readLux();
  return vemlPresent() ? lux : -1;
}

void tryLightPins(int sda, int scl, bool &scanned, uint32_t hz) {
  Wire.end();
  bool busReady = Wire.begin(sda, scl, hz);
  Wire.setTimeOut(50);
  delay(10);
  Serial.printf("I2C SDA=%d SCL=%d Hz=%lu init=%d levels=%d/%d\n",
    sda, scl, (unsigned long)hz, busReady, digitalRead(sda), digitalRead(scl));
  if (!busReady) return;
  usingVeml = startVeml();
  if (usingVeml) {
    lightReady = true;
    lightReadyAt = millis();
    Serial.println("Adafruit VEML7700 initialized at 0x10");
    return;
  }
  Serial.println("VEML7700 unavailable at 0x10; checking BH1750");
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
  if (hz == 100000 && !scanned && digitalRead(sda) && digitalRead(scl)) {
    scanned = true;
    Serial.printf("I2C scan SDA=%d SCL=%d 0x08-0x77:", sda, scl);
    for (uint8_t addr = 8; addr <= 0x77; ++addr) {
      Wire.beginTransmission(addr);
      uint8_t result = Wire.endTransmission();
      if (result == 0) Serial.printf(" 0x%02X", addr);
      if (result == 5) { Serial.print(" timeout"); break; }
    }
    Serial.println(" done");
  }
}

void initializeLight() {
  static bool scannedOriginal = false;
  lightReady = false;
  tryLightPins(21, 22, scannedOriginal, 100000);
  lastLightAttempt = millis();
  if (!lightReady) Serial.println("No light sensor on 21/22; retry in 10 seconds");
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
  lux = lightConversionReady ? (usingVeml ? readVemlLux() : lightMeter.readLightLevel()) : -1;
  if (lightConversionReady && (!isfinite(lux) || lux < 0 || (!usingVeml && lux > 100000))) {
    lightReady = false;
    Serial.println("Light reading failed; reconnect pending");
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
  telemetry::send(packet, pumpOn.load());
  liveValues.publish(readingCharacteristic,packet,sizeof(packet));
  Serial.printf("#%u flags=%u T=%.2f C H=%.2f %% L=%.1f lx Soil=%.2f %% ADC=%d\n",
    sequenceNumber, flags, temperature, humidity, lux, soil, soilRaw);
}

void setup() {
  pinMode(MOTOR_PIN, OUTPUT);
  digitalWrite(MOTOR_PIN, LOW);
  pinMode(BUTTON_PIN, INPUT_PULLUP);
  Serial.setRxBufferSize(1024);
  Serial.begin(115200);
  ota::onBoot();
  if (xTaskCreate(pumpTask, "pump", 3072, nullptr, 2, nullptr) != pdPASS) {
    Serial.println("Pump task failed; output disabled");
    while (true) delay(1000);
  }
  dht.begin();
  analogReadResolution(12);
  pinMode(SOIL_PIN, INPUT);
  storageReady = calibration.begin("smartpot", false);
  uint32_t endpoints = calibration.getUInt("endpoints", (3000UL << 16) | 1200UL);
  int savedDry = endpoints >> 16, savedWet = endpoints & 0xffff;
  if (savedWet >= 200 && savedDry <= 3900 && savedDry - savedWet >= 100) {
    dryValue = savedDry; wetValue = savedWet;
  }
  Serial.printf("SmartPot DHT=4 SOIL=34 SDA/SCL=21/22 PUMP=26 BOOT=0; soil calibration %d/%d\n", dryValue, wetValue);
  delay(500);
  initializeLight();
  if (!NimBLEDevice::init("SmartPot-ESP32")) {
    Serial.println("BLE init failed");
    while (true) delay(1000);
  }
  NimBLEDevice::setSecurityAuth(true,false,true);
  NimBLEServer* server = NimBLEDevice::createServer();
  server->setCallbacks(&serverCallbacks,false);
  server->advertiseOnDisconnect(true);
  NimBLEService* service = server->createService(SERVICE_UUID);
  portable::init(calibration);
  phone::checkProtocol();
  portable::install(service);
  readingCharacteristic = service->createCharacteristic(READING_UUID,
    NIMBLE_PROPERTY::READ | NIMBLE_PROPERTY::NOTIFY, 20);
  NimBLECharacteristic* command = service->createCharacteristic(PUMP_COMMAND_UUID,
    NIMBLE_PROPERTY::WRITE | NIMBLE_PROPERTY::WRITE_ENC, 1);
  pumpStatus = service->createCharacteristic(PUMP_STATUS_UUID,
    NIMBLE_PROPERTY::READ | NIMBLE_PROPERTY::NOTIFY, 1);
  if (!readingCharacteristic || !command || !pumpStatus) {
    Serial.println("BLE GATT creation failed");
    while (true) delay(1000);
  }
  readingCharacteristic->setCallbacks(&liveValues);
  pumpStatus->setCallbacks(&liveValues);
  command->setCallbacks(&pumpCallbacks);
  publishPump(true);
  delay(2000); // DHT22 initial settling, only at boot.
  sampleAndPublish();
  lastSample = millis();
  if (!server->start()) {
    Serial.println("BLE server start failed");
    while (true) delay(1000);
  }
  NimBLEAdvertising* advertising = NimBLEDevice::getAdvertising();
  advertising->enableScanResponse(true);
  advertising->addServiceUUID(SERVICE_UUID);
  advertising->setName("SmartPot-ESP32");
  if (!advertising->start()) {
    Serial.println("BLE advertising failed");
    while (true) delay(1000);
  }
  Serial.println("SmartPot-ESP32 BLE ready; sampling every 2 seconds.");
  telemetry::begin(calibration);
}

void loop() {
  ota::health(sequenceNumber>=4,storageReady && portable::enabled && phone::ready);
  publishPump();
  handleSerial();
  uint32_t now = millis();
  if (!lightReady && (uint32_t)(now - lastLightAttempt) >= 10000) {
    initializeLight();
    now = millis();
  }
  if ((uint32_t)(now - lastSample) >= 2000) {
    lastSample = now;
    sampleAndPublish();
    publishPump(true);
  }
  delay(5);
}
