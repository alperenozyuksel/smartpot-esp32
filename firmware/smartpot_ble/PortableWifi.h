#pragma once
#include <psa/crypto.h>
#include <esp_random.h>
#include <atomic>
#include <Preferences.h>
#include <NimBLEDevice.h>

namespace portable {
struct Credentials { char ssid[33], password[64]; };
struct Cloud { char host[144], token[65]; uint8_t owner[32]; };
static Cloud cloud{};
static bool enabled=false;
enum State : uint8_t { Idle, Trying, Saved, Rejected, Failed, Unconfigured, StorageError };
static std::atomic<uint8_t> state{Unconfigured};
struct Envelope { uint8_t nonce[12], data[112]; size_t size; uint8_t key[32]; bool paired; };
static QueueHandle_t jobs=nullptr;
static Envelope incoming{};
static size_t nextPart=0;

inline bool provision(char* input, Preferences& prefs) {
  char* host=strsep(&input,",");
  char* token=strsep(&input,",");
  if(!host || !token || !input || strlen(token)!=64 || strlen(input)!=64 ||
     strlen(host)>=sizeof(cloud.host) || !String(host).endsWith(".workers.dev")) return false;
  for(char* p=host;*p;p++) if(!isalnum(*p) && *p!='-' && *p!='.') return false;
  Cloud record{};
  for(size_t i=0;i<64;i++){
    if(!isxdigit(token[i]) || !isxdigit(input[i])) return false;
    if(i%2==0){
      char pair[]={input[i],input[i+1],0};
      record.owner[i/2]=(uint8_t)strtol(pair,nullptr,16);
    }
  }
  strcpy(record.host,host);
  strcpy(record.token,token);
  bool ok=prefs.putBytes("cloud_v1",&record,sizeof(record))==sizeof(record);
  explicit_bzero(&record,sizeof(record));
  return ok;
}

inline void init(Preferences& prefs) {
  if(prefs.getBytesLength("cloud_v1")!=sizeof(cloud) ||
     prefs.getBytes("cloud_v1",&cloud,sizeof(cloud))!=sizeof(cloud)) return;
  if(psa_crypto_init()!=PSA_SUCCESS) return;
  jobs=xQueueCreate(1,sizeof(Envelope));
  if(!jobs) return;
  enabled=true;
  state=Idle;
  esp_fill_random(incoming.nonce,sizeof(incoming.nonce));
}

inline bool decrypt(const Envelope& message, Credentials& target) {
  psa_key_attributes_t attr=PSA_KEY_ATTRIBUTES_INIT;
  psa_set_key_usage_flags(&attr, PSA_KEY_USAGE_DECRYPT);
  psa_set_key_type(&attr, PSA_KEY_TYPE_AES);
  psa_set_key_bits(&attr,256);
  psa_set_key_algorithm(&attr, PSA_ALG_GCM);
  mbedtls_svc_key_id_t key{};
  if(psa_import_key(&attr,message.paired ? message.key : cloud.owner,32,&key)!=PSA_SUCCESS) return false;
  uint8_t plain[112]={};
  size_t len=0;
  const auto result=psa_aead_decrypt(key,PSA_ALG_GCM,message.nonce,sizeof(message.nonce),
    nullptr,0,message.data,message.size,plain,sizeof(plain),&len);
  psa_destroy_key(key);
  const size_t n=plain[0];
  const bool ok=result==PSA_SUCCESS && n>0 && n<=32 && len>=n+9 &&
                len<=n+64 && !memchr(plain+1,0,len-1);
  if(ok) {
    target={};
    memcpy(target.ssid,plain+1,n);
    memcpy(target.password,plain+1+n,len-n-1);
  }
  explicit_bzero(plain,sizeof(plain));
  return ok;
}

}
#include "PhonePairing.h"
namespace portable {
// Each encrypted read returns version, latest setup result and a one-use GCM nonce.
// A write fits the default BLE MTU: 7-bit part number, final bit, up to 19 bytes.
class SetupCallbacks : public NimBLECharacteristicCallbacks {
  void onRead(NimBLECharacteristic* c,NimBLEConnInfo& info) override {
    uint8_t reply[14]={1,state.load()};
    if(enabled && info.isEncrypted()) memcpy(reply+2,incoming.nonce,12);
    c->setValue(reply,sizeof(reply));
  }
  void onWrite(NimBLECharacteristic* c,NimBLEConnInfo& info) override {
    if(!enabled || !info.isEncrypted() || state==Trying) return;
    const auto part=c->getValue();
    if(part.size()<2 || part.size()>20) return;
    const uint8_t index=part[0]&127;
    if(index==0){nextPart=0;incoming.size=0;}
    if(index!=nextPart || incoming.size+part.size()-1>sizeof(incoming.data)) {
      state=Rejected;
      return;
    }
    memcpy(incoming.data+incoming.size,part.data()+1,part.size()-1);
    incoming.size+=part.size()-1;
    nextPart++;
    if(part[0]&128){
      state=Trying;
      if(!phone::accept(info.getConnHandle(),incoming)){state=Rejected;return;}
      if(xQueueSend(jobs,&incoming,0)!=pdTRUE) state=Rejected;
      incoming={};
      nextPart=0;
      esp_fill_random(incoming.nonce,12);
    }
  }
};
static SetupCallbacks callbacks;
inline void install(NimBLEService* service){
  auto* c=service->createCharacteristic("7c6a1004-8e1f-4b4d-9c2a-6d8e9f001001",
    NIMBLE_PROPERTY::READ | NIMBLE_PROPERTY::READ_ENC |
    NIMBLE_PROPERTY::WRITE | NIMBLE_PROPERTY::WRITE_ENC,20);
  if(c) c->setCallbacks(&callbacks);
  auto* p=service->createCharacteristic("7c6a1005-8e1f-4b4d-9c2a-6d8e9f001001",
    NIMBLE_PROPERTY::READ | NIMBLE_PROPERTY::READ_ENC |
    NIMBLE_PROPERTY::WRITE | NIMBLE_PROPERTY::WRITE_ENC,20);
  if(p) p->setCallbacks(&phone::callbacks);
}
}
