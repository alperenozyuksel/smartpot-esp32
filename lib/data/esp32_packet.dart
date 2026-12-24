import 'dart:typed_data';

import '../models/sensor_reading.dart';

/// SmartPot v1: exactly 20 bytes, little endian, fits the default BLE MTU.
class Esp32Packet {
  static const serviceUuid = '7c6a1000-8e1f-4b4d-9c2a-6d8e9f001001';
  static const readingUuid = '7c6a1001-8e1f-4b4d-9c2a-6d8e9f001001';
  static const pumpCommandUuid = '7c6a1002-8e1f-4b4d-9c2a-6d8e9f001001';
  static const pumpStatusUuid = '7c6a1003-8e1f-4b4d-9c2a-6d8e9f001001';
  static const pairUuid = '7c6a1005-8e1f-4b4d-9c2a-6d8e9f001001';
  static const wifiUuid = '7c6a1004-8e1f-4b4d-9c2a-6d8e9f001001';

  Esp32Packet._(
    this.reading,
    this.sequence,
    this.uptimeMs,
    this.soilRaw,
    this.simulated,
  );

  final SensorReading reading;
  final int sequence, uptimeMs, soilRaw;
  final bool simulated;

  factory Esp32Packet.decode(List<int> bytes, {DateTime? receivedAt}) {
    if (bytes.length != 20 || bytes[0] != 1) {
      throw const FormatException('invalidPacket');
    }
    final b = ByteData.sublistView(Uint8List.fromList(bytes));
    final flags = b.getUint8(1);
    final temp = b.getInt16(8, Endian.little) / 100;
    final humidity = b.getUint16(10, Endian.little) / 100;
    final lux = b.getUint32(12, Endian.little) / 10;
    final soil = b.getUint16(16, Endian.little) / 100;
    final raw = b.getUint16(18, Endian.little);
    if ((flags & 0xf0) != 0 ||
        ((flags & 1) != 0 && (temp < -40 || temp > 80 || humidity > 100)) ||
        ((flags & 2) != 0 && lux > 100000) ||
        ((flags & 4) != 0 && (soil > 100 || raw > 4095))) {
      throw const FormatException('invalidValues');
    }
    return Esp32Packet._(
      SensorReading(
        time: receivedAt ?? DateTime.now(),
        temperature: flags & 1 != 0 ? temp : double.nan,
        humidity: flags & 1 != 0 ? humidity : double.nan,
        light: flags & 2 != 0 ? lux : double.nan,
        soilMoisture: flags & 4 != 0 ? soil : double.nan,
      ),
      b.getUint16(2, Endian.little),
      b.getUint32(4, Endian.little),
      raw,
      flags & 8 != 0,
    );
  }
}
