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
  assert(!g.start(7,80));
  g.issue(7,100);
  assert(!g.consume(8,150));
  assert(g.consume(7,200));
  assert(!g.consume(7,201));
  g.issue(7,250);
  assert(!g.consume(7,15250));
  g.authorized=7;
  assert(!g.start(8,16000));
  assert(g.start(7,16000));
  assert(g.phase==PairGate::Approved);
  button(16100,false); button(16300,true); button(19000,true);
  g.disconnect(7,19100);
  assert(!g.allowed(7) && g.phase==PairGate::Idle);
  button(23000,true); button(23100,false);button(23300,false);
  assert(!g.guarded);
  g.authorized=8;
  assert(g.start(8,24000));
  button(144000,true);button(148000,true);
  assert(g.phase==PairGate::Idle && g.guarded);
  button(148100,false);button(148300,false);
  assert(!g.guarded);
  p.update(149000,true,PumpControl::None);
  p.update(149100,true,PumpControl::None);
  assert(p.running);
}
