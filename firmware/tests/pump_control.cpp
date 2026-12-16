#include "../smartpot_ble/PumpControl.h"
#include <cassert>

int main() {
  using P = PumpControl;
  P p;
  assert(!p.update(0, true, P::None));
  assert(!p.update(5000, true, P::None));
  p.update(5100, false, P::None);
  p.update(5150, false, P::None);
  p.update(5200, true, P::None);
  p.update(5210, false, P::None);
  p.update(5220, true, P::None);
  assert(!p.update(5269, true, P::None));
  assert(p.update(5270, true, P::None) && p.running);
  assert(!p.update(5500, true, P::None));
  p.update(5600, false, P::None);
  p.update(5650, false, P::None);
  p.update(5700, true, P::None);
  assert(p.update(5750, true, P::None) && !p.running);
  assert(p.update(6000, false, P::Start) && p.running);
  assert(!p.update(15999, false, P::Start));
  assert(p.update(16000, false, P::Start) && !p.running);
  assert(p.update(17000, false, P::Start));
  assert(p.update(17010, false, P::Stop) && !p.running);
  assert(p.update(UINT32_MAX-4999, false, P::Start));
  assert(p.update(5000, false, P::None) && !p.running);
  assert(p.update(6000, false, P::WifiStart) && p.running);
  assert(!p.update(15999, false, P::WifiStart));
  assert(p.update(16000, false, P::None) && !p.running);
  assert(p.update(17000, false, P::WifiStart));
  assert(p.update(17010, false, P::Stop) && !p.running);
}
