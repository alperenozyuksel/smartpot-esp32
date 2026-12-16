#pragma once
#include <stdint.h>
#include <string.h>

namespace ota {
constexpr uint32_t slotSize=0x1E0000;
constexpr size_t signedSize=48, manifestSize=signedSize+64;
struct Manifest {
  uint8_t bytes[manifestSize]{};
  uint32_t word(size_t offset) const {
    const uint8_t* p=bytes+offset;
    return uint32_t(p[0]) | uint32_t(p[1])<<8 | uint32_t(p[2])<<16 | uint32_t(p[3])<<24;
  }
  uint32_t build() const { return word(8); }
  uint32_t size() const { return word(12); }
  bool eligible(uint32_t current,uint32_t attempted,uint32_t available) const {
    return !memcmp(bytes,"SP32-AB1",8) && build()>current && build()>attempted &&
           available==slotSize && size()>=1024 && size()<=available;
  }
  bool matches(const uint8_t* digest,uint32_t written) const {
    return size()==written && !memcmp(bytes+16,digest,32);
  }
};
}
