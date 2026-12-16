#pragma once
#include <WiFi.h>
#include <HTTPClient.h>
#include <NetworkClientSecure.h>
#include <Preferences.h>
#include <time.h>
#include <esp_random.h>

// Provision locally over USB. Keep Wi-Fi credentials and device keys out of builds.
namespace telemetry {
struct Config {
  char ssid[33], password[65], endpoint[192], token[65], ca[1800];
};
static Config config{};
static QueueHandle_t queue = nullptr;
static std::atomic<uint32_t> pumpRevision{0};
struct Sample { uint8_t bytes[21]; uint32_t revision; };

inline bool hexField(const char* hex, char* dest, size_t capacity) {
  const size_t count = strlen(hex);
  if (count % 2 || count / 2 >= capacity) return false;
  for (size_t i = 0; i < count; i += 2) {
    if (!isxdigit(hex[i]) || !isxdigit(hex[i+1])) return false;
    char pair[3] = {hex[i],hex[i+1],0};
    dest[i/2] = char(strtol(pair, nullptr, 16));
    if (!dest[i/2]) return false;
  }
  return true;
}

inline bool provision(char* line, Preferences& prefs) {
  Config next{};
  char* fields[] = {next.ssid,next.password,next.endpoint,next.token,next.ca};
  const size_t sizes[] = {sizeof(next.ssid),sizeof(next.password),sizeof(next.endpoint),
                          sizeof(next.token),sizeof(next.ca)};
  for (int i=0; i<5; ++i) {
    char* part = strsep(&line, ",");
    if (!part || !hexField(part, fields[i], sizes[i])) return false;
  }
  if (line || !next.ssid[0] || strlen(next.password)<8 ||
      strncmp(next.endpoint, "https://", 8) || strlen(next.token)!=64 ||
      !strstr(next.ca,"-----BEGIN CERTIFICATE-----")) return false;
  return prefs.putBytes("iot1",&next,sizeof(next)) == sizeof(next);
}

inline void worker(void*) {
  const String session = String(esp_random(), HEX) + "-" + String(esp_random(), HEX);
  const char* keys[] = {"X-SmartPot-Pump"};
  WiFi.persistent(false);
  WiFi.mode(WIFI_STA);
  WiFi.setAutoReconnect(true);
  WiFi.begin(config.ssid, config.password);
  configTime(0, 0, "pool.ntp.org", "time.google.com");
  Sample sample;
  for (;;) {
    if (WiFi.status() != WL_CONNECTED) {
      vTaskDelay(pdMS_TO_TICKS(15000));
      if (WiFi.status() != WL_CONNECTED) WiFi.reconnect();
      continue;
    }
    if (time(nullptr) < 1700000000) {
      vTaskDelay(pdMS_TO_TICKS(2000));
      continue;
    }
    if (xQueueReceive(queue, &sample, portMAX_DELAY) != pdTRUE) continue;
    {
      NetworkClientSecure client;
      client.setCACert(config.ca);
      HTTPClient http;
      http.setConnectTimeout(4000);
      http.setTimeout(4000);
      if (http.begin(client, config.endpoint)) {
        http.collectHeaders(keys, 1);
        http.addHeader("X-SmartPot-Session", session);
        http.addHeader("X-SmartPot-Revision", String(sample.revision));
        http.addHeader("Authorization", String("Bearer ") + config.token);
        http.addHeader("Content-Type", "application/octet-stream");
        const auto heap = ESP.getFreeHeap();
        const auto block = ESP.getMaxAllocHeap();
        const uint32_t sentAt = millis();
        int status = http.POST(sample.bytes, sizeof(sample.bytes));
        // Only accept one-shot commands in the authenticated HTTPS response.
        if (status == 204) {
          const String command = http.header(keys[0]);
          if (command == "stop") pumpCommand.store(PumpControl::Stop);
          if (command == "start" && millis() - sentAt < 2000 &&
              !sample.bytes[20] && !pumpOn.load() && sample.revision == pumpRevision.load()) {
            auto expected = PumpControl::None;
            pumpCommand.compare_exchange_strong(expected, PumpControl::WifiStart);
          }
        }
        if (status != 204) {
          char why[96] = {};
          int tls = client.lastError(why, sizeof(why));
          Serial.printf("IoT HTTPS status=%d TLS=%d %s heap=%u block=%u min=%u\n",
            status,tls,why,heap,block,ESP.getMinFreeHeap());
        } else {
          Serial.printf("IoT HTTPS 204 heap=%u block=%u min=%u\n",heap,block,ESP.getMinFreeHeap());
        }
        http.end();
      }
    }
    // The sensor task supplies a new frame every two seconds.
    vTaskDelay(pdMS_TO_TICKS(100));
  }
}

inline void begin(Preferences& prefs) {
  if (prefs.getBytesLength("iot1") != sizeof(config) ||
      prefs.getBytes("iot1",&config,sizeof(config)) != sizeof(config)) {
    Serial.println("IoT: waiting for USB provisioning");
    return;
  }
  queue = xQueueCreate(1,sizeof(Sample));
  if (queue && xTaskCreate(worker,"telemetry",8192,nullptr,1,nullptr)!=pdPASS) {
    vQueueDelete(queue);
    queue = nullptr;
  }
  Serial.println(queue ? "IoT: Wi-Fi enabled" : "IoT: task unavailable");
}
inline void send(const uint8_t* packet, bool running) {
  if (!queue) return;
  Sample sample{};
  memcpy(sample.bytes,packet,20);
  sample.bytes[20]=running;
  sample.revision=pumpRevision.load();
  xQueueOverwrite(queue,&sample);
}
}
