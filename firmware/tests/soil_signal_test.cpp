#include <cassert>
#include "../smartpot_ble/SoilSignal.h"
int main() {
  SoilSignal s;
  assert(!s.update(0,0,0));
  assert(!s.update(4095,4095,4095));
  assert(!s.update(2000,0,4000));
  assert(!s.update(2500,2480,2520));
  assert(!s.update(2510,2490,2530));
  assert(s.update(2505,2490,2520));
  assert(!s.update(0,0,0));
  assert(!s.update(1500,1480,1520));
  assert(!s.update(1510,1490,1530));
  assert(s.update(1505,1490,1520));
  assert(!s.update(3000,2990,3010));
  assert(!s.update(3010,3000,3020));
  assert(s.update(3005,2995,3015));
  s.reset();
  assert(!s.update(3000,2990,3010));
}
