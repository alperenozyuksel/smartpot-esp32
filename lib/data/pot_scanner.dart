import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'esp32_packet.dart';

class NearbyPot {
  const NearbyPot(this.device, this.name, this.rssi);
  final BluetoothDevice device;
  final String name;
  final int rssi;
  String get id => device.remoteId.str;
}

class PotScanner {
  StreamSubscription<List<ScanResult>>? _results;
  Timer? _timer;
  Future<void>? _start;
  Future<void> scan(
    void Function(List<NearbyPot>) update,
    void Function(bool) finish,
  ) async {
    final uuid = Guid(Esp32Packet.serviceUuid);
    final found = <String, NearbyPot>{};
    _results = FlutterBluePlus.onScanResults.listen((results) {
      for (final r in results) {
        final device = r.device;
        final name = r.advertisementData.advName;
        final pot = NearbyPot(
          device,
          name.isNotEmpty
              ? name
              : device.platformName.isNotEmpty
              ? device.platformName
              : 'SmartPot-ESP32',
          r.rssi,
        );
        found[pot.id] = pot;
      }
      update(found.values.toList());
    }, onError: (Object _) => finish(true));
    try {
      _start = FlutterBluePlus.startScan(
        withServices: [uuid],
        webOptionalServices: [uuid],
        timeout: const Duration(seconds: 12),
      );
      await _start;
      if (_results != null) {
        _timer = Timer(const Duration(seconds: 12), () => finish(false));
      }
    } catch (_) {
      finish(true);
    }
  }

  Future<void> stop() async {
    _timer?.cancel();
    final sub = _results;
    _results = null;
    final pending = _start;
    _start = null;
    await sub?.cancel();
    if (pending != null) {
      try {
        await pending;
      } catch (_) {}
      try {
        await FlutterBluePlus.stopScan();
      } catch (_) {}
    }
  }
}
