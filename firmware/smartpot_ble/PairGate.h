#pragma once
#include <stdint.h>

// Only an authenticated BLE connection can start setup. GPIO0 remains
// a manual pump button. Consume any existing press until a stable release.
struct PairGate {
  enum Phase : uint8_t { Idle=0, Approved=2, Joining=3, Online=4 };
  static constexpr uint16_t none=0xffff;
  Phase phase=Idle;
  uint16_t handle=none, authorized=none, challenge=none;
  uint32_t generation=0, since=0, edge=0, issued=0;
  bool down=false, guarded=false;
  void issue(uint16_t h,uint32_t now){
    challenge=h;
    issued=now;
  }
  bool consume(uint16_t h,uint32_t now){
    if(challenge==none || challenge!=h) return false;
    challenge=none;
    return now-issued<15000;
  }
  bool allowed(uint16_t h) const { return h!=none && h==authorized; }
  bool start(uint16_t h,uint32_t now) {
    if(!allowed(h) || phase!=Idle) return false;
    ++generation;
    handle=h;
    phase=Approved;
    guarded=true;
    down=true;
    since=edge=now;
    return true;
  }
  void close(uint32_t now) {
    phase=Idle;
    handle=none;
    since=edge=now;
  }
  void disconnect(uint16_t h,uint32_t now){
    if(h==authorized) authorized=none;
    if(h==challenge) challenge=none;
    if(h==handle) close(now);
  }
  bool tick(uint32_t now,bool pressed) {
    if(!guarded) return false;
    if(pressed!=down){down=pressed;edge=now;}
    if(phase!=Idle && now-since>=120000) close(now);
    if(phase==Idle && !down && now-edge>=150 && now-since>=3000) guarded=false;
    return true;
  }
};
