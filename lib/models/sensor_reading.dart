enum Metric { soilMoisture, temperature, light, humidity }

/// One snapshot of every sensor in the pot.
class SensorReading {
  const SensorReading({
    required this.time,
    required this.soilMoisture,
    required this.temperature,
    required this.light,
    required this.humidity,
  });

  final DateTime time;

  /// Calibrated relative soil wetness, percent; NaN when unavailable.
  final double soilMoisture;

  /// Air temperature, °C.
  final double temperature;

  /// Illuminance, lux.
  final double light;

  /// Relative air humidity, percent.
  final double humidity;

  double valueOf(Metric metric) => switch (metric) {
    Metric.soilMoisture => soilMoisture,
    Metric.temperature => temperature,
    Metric.light => light,
    Metric.humidity => humidity,
  };

  SensorReading copyWith({
    DateTime? time,
    double? soilMoisture,
    double? temperature,
    double? light,
    double? humidity,
  }) {
    return SensorReading(
      time: time ?? this.time,
      soilMoisture: soilMoisture ?? this.soilMoisture,
      temperature: temperature ?? this.temperature,
      light: light ?? this.light,
      humidity: humidity ?? this.humidity,
    );
  }
}
