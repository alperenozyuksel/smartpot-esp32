#pragma once
#include "PairGate.h"
#include <mutex>

// Included by PortableWifi.h after the cloud config and setup state.
namespace phone {
static std::mutex lock;
static PairGate gate;
static uint8_t clientNonce[16], boardNonce[16], boardProof[16];
static uint16_t responseFor=PairGate::none;

// Bind the challenge and both role-specific proofs to fresh nonces.
// The QR secret stays on the phone and board. No secret is broadcast.
inline bool proof(uint8_t role,uint8_t* tag,bool verify,const uint8_t* secret=portable::cloud.owner) {
  uint8_t data[37]={'S','P','Q','2',role};
  memcpy(data+5,clientNonce,16);
  memcpy(data+21,boardNonce,16);
  psa_key_attributes_t attr=PSA_KEY_ATTRIBUTES_INIT;
  constexpr auto alg=PSA_ALG_TRUNCATED_MAC(PSA_ALG_HMAC(PSA_ALG_SHA_256),16);
  psa_set_key_type(&attr,PSA_KEY_TYPE_HMAC);
  psa_set_key_bits(&attr,256);
  psa_set_key_usage_flags(&attr,verify ? PSA_KEY_USAGE_VERIFY_MESSAGE : PSA_KEY_USAGE_SIGN_MESSAGE);
  psa_set_key_algorithm(&attr,alg);
  mbedtls_svc_key_id_t key{};
  if(psa_import_key(&attr,secret,32,&key)!=PSA_SUCCESS) return false;
  size_t used=0;
  bool ok=verify ? psa_mac_verify(key,alg,data,sizeof(data),tag,16)==PSA_SUCCESS :
    (psa_mac_compute(key,alg,data,sizeof(data),tag,16,&used)==PSA_SUCCESS && used==16);
  psa_destroy_key(key);
  return ok;
}
// Run before advertising. A trial image must support both QR proof operations.
static bool ready=false;
inline void checkProtocol(){
  if(!portable::enabled) return;
  uint8_t testKey[32],tag[16]={0xfb,0x2b,0x9f,0x53,0x08,0x7f,0x46,0x88,0xae,0x9f,0xbf,0xd3,0x6e,0xde,0xe6,0x30};
  const uint8_t expected[16]={0xe4,0xc3,0xea,0x44,0xea,0xad,0x8a,0x78,0xb5,0x9d,0xb2,0xcf,0x75,0xe8,0x70,0xaf};
  for(int i=0;i<32;i++) testKey[i]=i;
  memcpy(clientNonce,testKey,16);
  memcpy(boardNonce,testKey+16,16);
  ready=proof(1,tag,true,testKey) && proof(2,tag,false,testKey) && !memcmp(tag,expected,16);
  Serial.println(ready ? "SmartPot QR v2 ready" : "SmartPot QR self-test failed");
}
inline bool authorized(uint16_t h){
  if(!portable::enabled) return true;
  std::lock_guard<std::mutex> guard(lock);
  return gate.allowed(h);
}
static char id[33], credential[244];
static uint8_t page=0;

inline void wipe(){
  responseFor=PairGate::none;
  explicit_bzero(boardProof,sizeof(boardProof));
  explicit_bzero(credential,sizeof(credential));
  id[0]=0;
  page=0;
}
inline void disconnect(uint16_t handle){
  std::lock_guard<std::mutex> guard(lock);
  if(gate.handle==handle || responseFor==handle) wipe();
  gate.disconnect(handle,millis());
}
inline bool protect(bool pressed){
  std::lock_guard<std::mutex> guard(lock);
  const auto before=gate.phase;
  const bool blocked=gate.tick(millis(),pressed);
  if(before!=PairGate::Idle && gate.phase==PairGate::Idle) wipe();
  return blocked;
}
inline bool accept(uint16_t h){
  std::lock_guard<std::mutex> guard(lock);
  if(!gate.allowed(h) || gate.phase!=PairGate::Approved || gate.handle!=h) return false;
  gate.phase=PairGate::Joining;
  return true;
}
inline uint32_t pending(char* out){
  std::lock_guard<std::mutex> guard(lock);
  if(gate.phase!=PairGate::Joining || portable::state!=portable::Saved) return 0;
  strcpy(out,id);
  return gate.generation;
}
inline void online(uint32_t generation,const String& key){
  if(key.length()!=64) return;
  for(int i=0;i<64;i++) if(!isxdigit(key[i])) return;
  std::lock_guard<std::mutex> guard(lock);
  if(gate.phase!=PairGate::Joining || generation!=gate.generation) return;
  snprintf(credential,sizeof(credential),"%s|%s|%s",portable::cloud.host,id,key.c_str());
  gate.phase=PairGate::Online;
}

// v2: 03 challenge, 04 proof, 05 Wi-Fi setup, 02 page, 00 close setup.
// All messages fit the default BLE MTU.
class Callbacks : public NimBLECharacteristicCallbacks {
  void onWrite(NimBLECharacteristic* c,NimBLEConnInfo& info) override {
    if(!portable::enabled || !info.isEncrypted()) return;
    const auto cmd=c->getValue();
    auto h=info.getConnHandle();
    std::lock_guard<std::mutex> guard(lock);
    if(cmd.size()==17 && cmd[0]==3 && gate.phase==PairGate::Idle){
      wipe();
      memcpy(clientNonce,cmd.data()+1,16);
      esp_fill_random(boardNonce,16);
      gate.issue(h,millis());
      return;
    }
    if(cmd.size()==17 && cmd[0]==4 && gate.consume(h,millis())){
      uint8_t tag[16];
      memcpy(tag,cmd.data()+1,16);
      if(proof(1,tag,true) && proof(2,boardProof,false)){
        gate.authorized=h;
        responseFor=h;
      }
      return;
    }
    if(!gate.allowed(h)) return;
    if(cmd.size()==1 && cmd[0]==0){
      if(gate.handle==h) gate.close(millis());
      wipe();
      return;
    }
    if(cmd.size()==1 && cmd[0]==5 && portable::state!=portable::Trying &&
       !pumpOn.load() && gate.start(h,millis())){
      wipe();
      uint8_t bytes[16];
      esp_fill_random(bytes,sizeof(bytes));
      for(int i=0;i<16;i++) snprintf(id+2*i,3,"%02x",bytes[i]);
    } else if(cmd.size()==2 && cmd[0]==2 && gate.handle==h) page=cmd[1];
  }
  void onRead(NimBLECharacteristic* c,NimBLEConnInfo& info) override {
    uint8_t reply[20]={2,0,0,0};
    size_t count=0;
    {
      std::lock_guard<std::mutex> guard(lock);
      const auto h=info.getConnHandle();
      if(info.isEncrypted() && (gate.challenge==h || responseFor==h)){
        const bool challenge=gate.challenge==h;
        reply[1]=challenge ? 1 : 2;
        reply[3]=count=16;
        memcpy(reply+4,challenge ? boardNonce : boardProof,16);
      }else if(info.isEncrypted() && gate.allowed(h) && gate.handle==h){
        reply[1]=gate.phase;
        reply[2]=page;
        const bool ready=gate.phase==PairGate::Online;
        const size_t n=ready ? strlen(credential) : 0;
        reply[3]=n;
        const size_t offset=16u*page;
        if(offset<n){
          count=n-offset>16 ? 16 : n-offset;
          memcpy(reply+4,credential+offset,count);
        }
      }
    }
    c->setValue(reply,count+4);
    explicit_bzero(reply,sizeof(reply));
  }
};
static Callbacks callbacks;
}
