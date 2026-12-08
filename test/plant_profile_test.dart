import 'package:flutter_test/flutter_test.dart';
import 'package:smartpot_app/core/plant_profile.dart';
import 'package:smartpot_app/models/app_alert.dart';
import 'package:smartpot_app/models/sensor_reading.dart';

SensorReading reading({
  double soil = 25,
  double temp = 22,
  double light = 12000,
  double humidity = 40,
  DateTime? time,
}) => SensorReading(
  time: time ?? DateTime(2026, 6, 1, 13),
  soilMoisture: soil,
  temperature: temp,
  light: light,
  humidity: humidity,
);

void main() {
  group('statusOf', () {
    test('soil moisture bands', () {
      expect(
        PlantProfile.statusOf(Metric.soilMoisture, 25),
        MetricStatus.ideal,
      );
      expect(
        PlantProfile.statusOf(Metric.soilMoisture, 12),
        MetricStatus.slightlyLow,
      );
      expect(PlantProfile.statusOf(Metric.soilMoisture, 8), MetricStatus.low);
      expect(
        PlantProfile.statusOf(Metric.soilMoisture, 50),
        MetricStatus.slightlyHigh,
      );
      expect(PlantProfile.statusOf(Metric.soilMoisture, 70), MetricStatus.high);
    });

    test('darkness only counts as low light during the day', () {
      final noon = DateTime(2026, 6, 1, 13);
      final night = DateTime(2026, 6, 1, 23);
      expect(
        PlantProfile.statusOf(Metric.light, 500, at: noon),
        MetricStatus.low,
      );
      expect(
        PlantProfile.statusOf(Metric.light, 500, at: night),
        MetricStatus.slightlyLow,
      );
    });

    test('humidity is never too low', () {
      expect(
        PlantProfile.statusOf(Metric.humidity, 5),
        MetricStatus.slightlyLow,
      );
    });
  });

  group('evaluate', () {
    test('healthy when everything is in range', () {
      expect(PlantProfile.evaluate(reading()), PlantHealth.healthy);
      expect(PlantProfile.alertsFor(reading()), isEmpty);
    });

    test('dry soil needs water', () {
      final r = reading(soil: 6);
      expect(PlantProfile.evaluate(r), PlantHealth.needsWater);
      expect(PlantProfile.alertsFor(r), {AlertType.lowMoisture});
    });

    test('heat needs attention', () {
      final r = reading(temp: 35);
      expect(PlantProfile.evaluate(r), PlantHealth.attention);
      expect(PlantProfile.alertsFor(r), {AlertType.highTemperature});
    });
  });

  test('vitality fades as the soil dries', () {
    expect(PlantProfile.vitality(30), 1);
    expect(PlantProfile.vitality(9), closeTo(0.5, 0.01));
    expect(PlantProfile.vitality(0), 0.35);
  });
}
