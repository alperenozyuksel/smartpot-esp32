import '../models/sensor_reading.dart';
import '../models/watering_event.dart';

/// Everything the app needs from the pot. The UI only talks to this
/// interface; swap [MockSmartPotRepository] for a real API/BLE
/// implementation when the hardware is ready.
abstract class SmartPotRepository {
  /// Live sensor readings. Emits the latest reading immediately on listen.
  Stream<SensorReading> watchReadings();

  /// Watering log, newest first. Emits the current log immediately on listen.
  Stream<List<WateringEvent>> watchWateringLog();

  /// Readings in the last [range], oldest first.
  Future<List<SensorReading>> fetchHistory(Duration range);

  /// Asks the pot for a fresh reading.
  Future<SensorReading> refresh();

  /// Runs the pump. Completes when watering is finished.
  Future<WateringEvent> water({WateringSource source = WateringSource.manual});

  /// Lets the pot water by itself when soil moisture drops below
  /// [threshold] percent.
  void configureAutoWatering({
    required bool enabled,
    required double threshold,
  });

  void dispose();
}
