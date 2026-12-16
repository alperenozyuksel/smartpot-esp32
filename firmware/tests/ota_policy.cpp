#include <cassert>
#include "../smartpot_ble/OtaPolicy.h"

int main(){
  ota::Manifest m{};
  assert(sizeof(m.bytes)==112);
  memcpy(m.bytes,"SP32-AB1",8);
  m.bytes[8]=42;
  m.bytes[14]=30;
  assert(m.size()==1966080 && m.build()==42);
  assert(m.eligible(41,0,ota::slotSize));
  assert(!m.eligible(42,0,ota::slotSize));  // same
  assert(!m.eligible(43,0,ota::slotSize));  // downgrade
  assert(!m.eligible(41,42,ota::slotSize)); // failed trial
  assert(!m.eligible(41,0,0x300000));       // single-slot board
  m.bytes[12]=1;
  assert(!m.eligible(41,0,ota::slotSize));
  m.bytes[12]=0;
  m.bytes[14]=0;
  assert(!m.eligible(41,0,ota::slotSize));
  m.bytes[14]=22;
  m.bytes[7]='2';
  assert(!m.eligible(41,0,ota::slotSize));
  unsigned char hash[32]{};
  assert(m.matches(hash,m.size()));
  assert(!m.matches(hash,m.size()-1));
  hash[15]=1;
  assert(!m.matches(hash,m.size()));
}
