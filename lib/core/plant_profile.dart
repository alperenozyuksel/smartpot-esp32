import '../models/app_alert.dart';
import '../models/sensor_reading.dart';

/// Ideal and alert thresholds for one metric.
class MetricRange {
  const MetricRange({
    required this.idealMin,
    required this.idealMax,
    this.alertLow,
    this.alertHigh,
  });

  final double idealMin;
  final double idealMax;

  /// Below this value the metric is [MetricStatus.low]. Null: never too low.
  final double? alertLow;

  /// Above this value the metric is [MetricStatus.high]. Null: never too high.
  final double? alertHigh;
}

enum MetricStatus { ideal, slightlyLow, slightlyHigh, low, high }

enum PlantHealth { healthy, needsWater, attention }

/// Care profile for Haworthiopsis limifolia.
///
/// Single source of truth for the health chip, sensor card colours and
/// alerts.
class PlantProfile {
  PlantProfile._();

  static const soilMoisture = MetricRange(
    idealMin: 15,
    idealMax: 40,
    alertLow: 10,
    alertHigh: 60,
  );

  static const temperature = MetricRange(
    idealMin: 18,
    idealMax: 27,
    alertLow: 10,
    alertHigh: 32,
  );

  static const light = MetricRange(
    idealMin: 5000,
    idealMax: 20000,
    alertLow: 2000,
    alertHigh: 35000,
  );

  static const humidity = MetricRange(
    idealMin: 30,
    idealMax: 50,
    alertHigh: 70,
  );

  /// Hours (inclusive start, exclusive end) in which low light is a problem.
  /// At night darkness is expected and never alerts.
  static const daylightStartHour = 9;
  static const daylightEndHour = 17;

  static MetricRange rangeOf(Metric metric) => switch (metric) {
    Metric.soilMoisture => soilMoisture,
    Metric.temperature => temperature,
    Metric.light => light,
    Metric.humidity => humidity,
  };

  static bool isDaylight(DateTime time) =>
      time.hour >= daylightStartHour && time.hour < daylightEndHour;

  static MetricStatus statusOf(Metric metric, double value, {DateTime? at}) {
    final range = rangeOf(metric);
    if (range.alertHigh != null && value > range.alertHigh!) {
      return MetricStatus.high;
    }
    if (range.alertLow != null && value < range.alertLow!) {
      final darkIsExpected =
          metric == Metric.light && at != null && !isDaylight(at);
      return darkIsExpected ? MetricStatus.slightlyLow : MetricStatus.low;
    }
    if (value < range.idealMin) return MetricStatus.slightlyLow;
    if (value > range.idealMax) return MetricStatus.slightlyHigh;
    return MetricStatus.ideal;
  }

  /// Out-of-range conditions for a reading, as alert types.
  static Set<AlertType> alertsFor(SensorReading reading) {
    final alerts = <AlertType>{};
    for (final metric in Metric.values) {
      if (!reading.valueOf(metric).isFinite) continue;
      final status = statusOf(
        metric,
        reading.valueOf(metric),
        at: reading.time,
      );
      final type = switch ((metric, status)) {
        (Metric.soilMoisture, MetricStatus.low) => AlertType.lowMoisture,
        (Metric.soilMoisture, MetricStatus.high) => AlertType.highMoisture,
        (Metric.temperature, MetricStatus.low) => AlertType.lowTemperature,
        (Metric.temperature, MetricStatus.high) => AlertType.highTemperature,
        (Metric.light, MetricStatus.low) => AlertType.lowLight,
        (Metric.light, MetricStatus.high) => AlertType.highLight,
        (Metric.humidity, MetricStatus.high) => AlertType.highHumidity,
        _ => null,
      };
      if (type != null) alerts.add(type);
    }
    return alerts;
  }

  static PlantHealth evaluate(SensorReading reading) {
    if (Metric.values.any((m) => !reading.valueOf(m).isFinite)) {
      return PlantHealth.attention;
    }
    final alerts = alertsFor(reading);
    if (alerts.contains(AlertType.lowMoisture)) return PlantHealth.needsWater;
    if (alerts.isNotEmpty) return PlantHealth.attention;
    return PlantHealth.healthy;
  }

  /// 0..1, how lively the plant looks in the illustration. Drops as the soil
  /// dries out below the ideal range.
  static double vitality(double moisture) {
    if (!moisture.isFinite) return 0.6;
    const floor = 3.0;
    final v = (moisture - floor) / (soilMoisture.idealMin - floor);
    return v.clamp(0.35, 1.0).toDouble();
  }
}
