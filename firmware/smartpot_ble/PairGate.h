#pragma once
#include <stdint.h>

// Called under the pairing lock. Never treat an existing press as consent.
// Keep consuming GPIO0 through release, including on timeout/disconnect.
struct PairGate {
  enum Phase : uint8_t { Idle, Waiting, Approved, Joining, Online };
  Phase phase=Idle;
  uint16_t handle=0;
  uint32_t generation=0, since=0, edge=0;
  bool down=false, armed=false, guarded=false;
  void start(uint16_t h,uint32_t now) {
    ++generation;
    handle=h;
    phase=Waiting;
    guarded=true;
    down=true;
    armed=false;
    since=edge=now;
  }
  void close(uint32_t now) {
    phase=Idle;
    since=edge=now;
  }
  bool tick(uint32_t now,bool pressed) {
    if(!guarded) return false;
    if(pressed!=down){down=pressed;edge=now;}
    if(phase==Waiting && now-since>=45000) close(now);
    if(phase!=Idle && now-since>=120000) close(now);
    if(phase==Waiting){
      if(!down && now-edge>=150) armed=true;
      if(armed && down && now-edge>=2000){phase=Approved;since=now;}
    }
    if(phase==Idle && !down && now-edge>=150 && now-since>=3000) guarded=false;
    return true;
  }
};
