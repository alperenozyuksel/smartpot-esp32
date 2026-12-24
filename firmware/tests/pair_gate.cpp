#include "../smartpot_ble/PairGate.h"
#include "../smartpot_ble/PumpControl.h"
#include <cassert>
int main(){
  PairGate g;
  PumpControl p;
  auto button=[&](uint32_t t,bool pressed) {
    bool guarded=g.tick(t,pressed);
    p.update(t,pressed,guarded?PumpControl::Stop:PumpControl::None);
    assert(!p.running);
  };
  button(0,false); button(60,false);
  g.start(7,100);
  button(110,true); button(3000,true);
  assert(g.phase==PairGate::Waiting);
  button(3100,false); button(3300,false);
  button(3400,true);button(5399,true);
  assert(g.phase==PairGate::Waiting);
  button(5400,true);assert(g.phase==PairGate::Approved);
  g.close(5500);button(10000,true);button(10100,false);button(10300,false);
  assert(!g.guarded);
  g.start(8,10400);
  button(10500,false);button(10700,false);
  button(55400,true);button(60000,true);
  assert(g.phase==PairGate::Idle && g.guarded);
  button(60100,false);button(60300,false);
  assert(!g.guarded);
  p.update(61000,true,PumpControl::None);
  p.update(61100,true,PumpControl::None);
  assert(p.running);
}
