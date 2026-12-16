#pragma once
#include "OtaPolicy.h"
#include "OtaKey.h"
#include <esp_ota_ops.h>
#include <esp_timer.h>
#include <esp_system.h>
#include <HTTPClient.h>
#include <NetworkClientSecure.h>
#include <Preferences.h>
#include <psa/crypto.h>
#include <atomic>

#ifndef CONFIG_BOOTLOADER_APP_ROLLBACK_ENABLE
#error SmartPot requires bootloader rollback support
#endif
#if __has_include("OtaBuild.h")
#include "OtaBuild.h"
#else
#define SMARTPOT_BUILD 0
#endif
#define OTA_STR_1(x) #x
#define OTA_STR(x) OTA_STR_1(x)

// Override Arduino's weak hook, which otherwise confirms before setup().
extern "C" bool verifyRollbackLater() { return true; }

namespace ota {
static std::atomic<bool> hold{false}, parked{false}, pending{false}, workerReady{false};
static esp_timer_handle_t deadline=nullptr;
static const char marker[]="SmartPot/esp32-ab1/" OTA_STR(SMARTPOT_BUILD);
static constexpr uint32_t build=SMARTPOT_BUILD;
inline void onBoot(){
  Serial.println(marker);
  esp_ota_img_states_t state;
  if(esp_ota_get_state_partition(esp_ota_get_running_partition(),&state)!=ESP_OK ||
     state!=ESP_OTA_IMG_PENDING_VERIFY) return;
  hold=true;
  pending=true;
  esp_timer_create_args_t args{};
  args.callback=[](void*){if(pending.load()) esp_restart();};
  args.name="ota_trial";
  if(esp_timer_create(&args,&deadline)!=ESP_OK ||
     esp_timer_start_once(deadline,60000000ULL)!=ESP_OK) esp_restart();
}
inline void health(bool samples,bool storage){
  // Called from loop only after BLE advertising started. Missing sensors or
  // an offline router must not prevent a healthy firmware from starting.
  if(!pending || !samples || !storage || !workerReady || !parked) return;
  if(esp_ota_mark_app_valid_cancel_rollback()!=ESP_OK) esp_restart();
  pending=false;
  esp_timer_stop(deadline);
  esp_timer_delete(deadline);
  deadline=nullptr;
  hold=false;
  Serial.println("OTA trial confirmed");
}

inline bool signedManifest(const Manifest& m){
  psa_key_attributes_t attr=PSA_KEY_ATTRIBUTES_INIT;
  psa_set_key_usage_flags(&attr,PSA_KEY_USAGE_VERIFY_HASH);
  psa_set_key_type(&attr,PSA_KEY_TYPE_ECC_PUBLIC_KEY(PSA_ECC_FAMILY_SECP_R1));
  psa_set_key_bits(&attr,256);
  constexpr auto alg=PSA_ALG_ECDSA(PSA_ALG_SHA_256);
  psa_set_key_algorithm(&attr,alg);
  uint8_t digest[32]; size_t length=0;
  if(psa_hash_compute(PSA_ALG_SHA_256,m.bytes,signedSize,digest,sizeof(digest),&length)!=PSA_SUCCESS ||
     length!=sizeof(digest)) return false;
  mbedtls_svc_key_id_t key{};
  if(psa_import_key(&attr,otaPublicKey,sizeof(otaPublicKey),&key)!=PSA_SUCCESS) return false;
  const bool good=psa_verify_hash(key,alg,digest,sizeof(digest),m.bytes+signedSize,64)==PSA_SUCCESS;
  psa_destroy_key(key);
  return good;
}

inline bool request(HTTPClient& http, NetworkClientSecure& tls, const String& url, uint32_t expected){
  tls.useBuiltinCACertBundle();
  tls.setHandshakeTimeout(10);
  http.setConnectTimeout(6000);
  http.setTimeout(8000);
  http.setAcceptEncoding("identity");
  http.setFollowRedirects(HTTPC_DISABLE_FOLLOW_REDIRECTS);
  return http.begin(tls,url) && http.GET()==200 && http.getSize()==int(expected);
}
inline bool fetch(const String& base, Manifest& m){
  NetworkClientSecure tls;
  HTTPClient http;
  return request(http,tls,base+"stable.bin",sizeof(m.bytes)) &&
    http.getStream().readBytes(m.bytes,sizeof(m.bytes))==sizeof(m.bytes);
}

inline bool download(const String& base,const Manifest& m,const esp_partition_t* slot){
  NetworkClientSecure tls;
  HTTPClient http;
  if(!request(http,tls,base+String(m.build())+".bin",m.size())) return false;
  esp_ota_handle_t handle;
  if(esp_ota_begin(slot,OTA_WITH_SEQUENTIAL_WRITES,&handle)!=ESP_OK) return false;
  psa_hash_operation_t hash=PSA_HASH_OPERATION_INIT;
  bool good=psa_hash_setup(&hash,PSA_ALG_SHA_256)==PSA_SUCCESS;
  uint8_t buffer[1024], digest[32];
  size_t length=0;
  uint32_t written=0, started=millis(), progress=started;
  auto& stream=http.getStream();
  while(good && written<m.size() && millis()-started<120000 && millis()-progress<10000){
    int available=stream.available();
    if(available<=0){
      if(!http.connected()) break;
      vTaskDelay(pdMS_TO_TICKS(10)+1);
      continue;
    }
    const size_t remain=m.size()-written;
    size_t amount=remain<sizeof(buffer)?remain:sizeof(buffer);
    if(size_t(available)<amount) amount=available;
    const int n=stream.read(buffer,amount);
    if(n<=0) break;
    good=(written || buffer[0]==0xe9) &&
         psa_hash_update(&hash,buffer,n)==PSA_SUCCESS &&
         esp_ota_write(handle,buffer,n)==ESP_OK;
    written+=n;
    progress=millis();
  }
  good=good && psa_hash_finish(&hash,digest,sizeof(digest),&length)==PSA_SUCCESS &&
       length==sizeof(digest) && m.matches(digest,written);
  psa_hash_abort(&hash);
  if(!good){esp_ota_abort(handle);return false;}
  return esp_ota_end(handle)==ESP_OK;
}

inline void check(const char* host){
  static uint32_t last=0, waitMs=60000+(esp_random()%30000);
  if(pending || millis()-last<waitMs || pumpOn.load() || portable::state==portable::Trying) return;
  last=millis();
  waitMs=1800000+(esp_random()%120000);
  const auto* next=esp_ota_get_next_update_partition(nullptr);
  const auto* running=esp_ota_get_running_partition();
  if(!next || !running || next->address==running->address ||
     running->size!=slotSize || next->size!=slotSize) return;
  const char* suffix=strchr(host,'.');
  if(!suffix || !String(suffix).endsWith(".workers.dev")) return;
  const String base=String("https://smartpot-ota")+suffix+"/";
  Manifest m;
  if(!fetch(base,m) || m.build()<=build) return;
  Preferences prefs;
  if(!prefs.begin("smartpot",false)) return;
  if(!m.eligible(build,prefs.getUInt("ota_attempt",0),next->size) || !signedManifest(m)) return;
  if(pumpOn.load() || portable::state==portable::Trying) return;
  // The pump task acknowledges only after the GPIO is off. It drains all
  // commands during the transfer, including physical button presses.
  hold=true;
  for(int i=0;i<50 && !parked;i++) vTaskDelay(pdMS_TO_TICKS(10)+1);
  if(parked && !pumpOn.load() && download(base,m,next)){
    // A failed trial must not be offered again on the next boot.
    if(prefs.putUInt("ota_attempt",m.build())==sizeof(uint32_t) &&
       esp_ota_set_boot_partition(next)==ESP_OK){
      Serial.printf("Verified OTA build %u. Restarting.\n",m.build());
      esp_restart();
    }
  }
  hold=false;
  Serial.println("OTA cancelled. Keeping current image.");
}
}
