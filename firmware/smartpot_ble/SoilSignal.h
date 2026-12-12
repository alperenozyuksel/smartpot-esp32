#pragma once

// Signal-quality filter, not a proof of physical sensor presence.
// A disconnected ESP32 GPIO34 floats unless an external pull-down is fitted.
class SoilSignal {
 public:
  bool update(int average, int minimum, int maximum) {
    const bool plausible = minimum >= 200 && maximum <= 3900 && maximum - minimum <= 120;
    if (!plausible) { reset(); return false; }
    const int delta = average - previous;
    if (streak == 0 || delta > 180 || delta < -180) streak = 1;
    else if (streak < 3) ++streak;
    previous = average;
    return streak >= 3;
  }
  void reset() { streak = 0; previous = 0; }
 private:
  int streak = 0;
  int previous = 0;
};
