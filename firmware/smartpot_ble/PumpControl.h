#pragma once
#include <stdint.h>

class PumpControl {
 public:
  enum Command { None, Start, Stop, WifiStart };
  static constexpr uint32_t limitMs = 10000;
  bool running = false;

  // Sample the active-low BOOT key as pressed=true. Require a stable release
  // after reset so that holding BOOT during a flash never starts the pump.
  bool update(uint32_t now, bool pressed, Command command) {
    if (pressed != rawPressed) {
      rawPressed = pressed;
      changedAt = now;
    }
    bool click = false;
    if (now - changedAt >= 50) {
      if (!pressed) armed = true;
      else if (armed) {
        armed = false;
        click = true;
      }
    }
    const bool before = running;
    if (command == Stop || (running && now - startedAt >= limitMs)) {
      running = false;
    } else if (click) {
      running = !running;
    } else if (command == Start || command == WifiStart) {
      running = true;
    }
    if (!before && running) startedAt = now;
    return before != running;
  }

 private:
  bool rawPressed = true, armed = false;
  uint32_t changedAt = 0, startedAt = 0;
};
