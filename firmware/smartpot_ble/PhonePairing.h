#pragma once
#include "PairGate.h"
#include <mutex>

// Included by PortableWifi.h after the cloud config and setup state.
namespace phone {
static std::mutex lock;
static PairGate gate;
static uint8_t wifiKey[32];
static char id[33], credential[244];
static uint8_t page=0;

inline void wipe(){
  explicit_bzero(wifiKey,sizeof(wifiKey));
  explicit_bzero(credential,sizeof(credential));
  id[0]=0;
  page=0;
}
inline void close(uint16_t handle){
  std::lock_guard<std::mutex> guard(lock);
  if(gate.phase!=PairGate::Idle && gate.handle==handle){
    gate.close(millis());
    wipe();
  }
}
inline bool protect(uint32_t now,bool pressed){
  std::lock_guard<std::mutex> guard(lock);
  const auto before=gate.phase;
  const bool blocked=gate.tick(now,pressed);
  if(before!=PairGate::Idle && gate.phase==PairGate::Idle) wipe();
  return blocked;
}
inline bool accept(uint16_t h, portable::Envelope& job){
  std::lock_guard<std::mutex> guard(lock);
  if(gate.phase==PairGate::Idle) return true; // legacy encrypted owner setup
  if(gate.phase!=PairGate::Approved || gate.handle!=h) return false;
  memcpy(job.key,wifiKey,32);
  job.paired=true;
  gate.phase=PairGate::Joining;
  explicit_bzero(wifiKey,32);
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

// 01 begin, 02 select page, 00 cancel. Replies: version, phase, page,
// total byte count, then <=16 bytes. Only the initiating encrypted link can read.
class Callbacks : public NimBLECharacteristicCallbacks {
  void onWrite(NimBLECharacteristic* c,NimBLEConnInfo& info) override {
    if(!portable::enabled || !info.isEncrypted()) return;
    const auto cmd=c->getValue();
    auto h=info.getConnHandle();
    if(cmd.size()==1 && cmd[0]==0){close(h);return;}
    std::lock_guard<std::mutex> guard(lock);
    if(cmd.size()==1 && cmd[0]==1 && gate.phase==PairGate::Idle &&
       portable::state!=portable::Trying && !pumpOn.load()){
      wipe();
      esp_fill_random(wifiKey,sizeof(wifiKey));
      uint8_t bytes[16];
      esp_fill_random(bytes,sizeof(bytes));
      for(int i=0;i<16;i++) snprintf(id+2*i,3,"%02x",bytes[i]);
      gate.start(h,millis());
    } else if(cmd.size()==2 && cmd[0]==2 && gate.handle==h) page=cmd[1];
  }
  void onRead(NimBLECharacteristic* c,NimBLEConnInfo& info) override {
    uint8_t reply[20]={1,0,0,0};
    size_t count=0;
    {
      std::lock_guard<std::mutex> guard(lock);
      if(info.isEncrypted() && gate.handle==info.getConnHandle()){
        reply[1]=gate.phase;
        reply[2]=page;
        const bool ready=gate.phase==PairGate::Online;
        const size_t n=ready ? strlen(credential) : gate.phase==PairGate::Approved ? 32 : 0;
        reply[3]=n;
        const size_t offset=16u*page;
        if(offset<n){
          count=n-offset>16 ? 16 : n-offset;
          memcpy(reply+4,ready ? (uint8_t*)credential+offset : wifiKey+offset,count);
        }
      }
    }
    c->setValue(reply,count+4);
    explicit_bzero(reply,sizeof(reply));
  }
};
static Callbacks callbacks;
}
