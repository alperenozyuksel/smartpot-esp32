import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:http/http.dart' as http;

import '../models/sensor_reading.dart';
import '../models/watering_event.dart';
import 'esp32_packet.dart';
import 'remote_client.dart';
import 'smart_pot_repository.dart';
import 'wifi_setup.dart';
import 'phone_pairing.dart';
import 'phone_store.dart';
import 'pot_scanner.dart';

part 'pc_repository.dart';

enum PotStatus {
  disconnected,
  connected,
  stale,
  invalidPacket,
  invalidValues,
  scanning,
  connecting,
  connectionLost,
  dataError,
  connectionFailed,
  waiting,
  connectFirst,
  noReading,
  noPump,
  remoteDenied,
  remoteOffline,
  remoteTime,
}

class PotException implements Exception {
  const PotException(this.status);
  final PotStatus status;
}

class PotConnection {
  const PotConnection(
    this.status, {
    this.busy = false,
    this.live = false,
    this.sequence,
    this.soilRaw,
  });
  final PotStatus status;
  final bool busy, live;
  final int? sequence, soilRaw;
}

/// Receives real measurements from the ESP32 BLE peripheral.
class Esp32SmartPotRepository implements SmartPotRepository {
  Esp32SmartPotRepository();

  final _readings = StreamController<SensorReading>.broadcast();
  final _states = StreamController<PotConnection>.broadcast();
  final _history = <SensorReading>[];
  PotConnection state = const PotConnection(PotStatus.disconnected);
  SensorReading? _current;
  BluetoothDevice? _device;
  BluetoothCharacteristic? _characteristic;
  BluetoothCharacteristic? _pumpCommand;
  BluetoothCharacteristic? _wifi, _pair;
  bool _configuring = false;
  String? _label;
  NearbyPot? selectedPot;
  Duration get staleAfter => const Duration(seconds: 8);

  Future<SetupAnswer> pairPhone(
    String ssid,
    String password,
    void Function(SetupStep) progress,
  ) async {
    final wifi = _wifi, pair = _pair;
    final label = _label;
    final epoch = _epoch;
    if (label == null ||
        wifi == null ||
        pair == null ||
        !state.live ||
        _configuring ||
        _running == true) {
      return (result: WifiResult.unavailable, access: null);
    }
    void check() {
      if (epoch != _epoch || _wifi != wifi || _pair != pair) {
        throw StateError('Disconnected');
      }
    }

    ReadPart reader(BluetoothCharacteristic c) => () async {
      check();
      final bytes = await c.read(timeout: 5);
      check();
      return bytes;
    };
    WritePart writer(BluetoothCharacteristic c) => (bytes) async {
      check();
      await c.write(bytes, timeout: bytes.first == 1 ? 20 : 6);
      check();
    };
    _configuring = true;
    try {
      return await PhonePairing(
        read: reader(pair),
        write: writer(pair),
        readWifi: reader(wifi),
        writeWifi: writer(wifi),
      ).run(label, ssid, password, progress);
    } finally {
      _configuring = false;
    }
  }

  StreamSubscription<List<int>>? _pumpSubscription;
  final _pump = StreamController<bool?>.broadcast();
  bool? _running;
  Timer? _pumpWatchdog;
  bool _sending = false;

  Stream<bool?> watchPump() async* {
    yield _running;
    yield* _pump.stream;
  }

  void _setPumpState(bool? value) {
    _pumpWatchdog?.cancel();
    if (_disposed) return;
    if (value != null) {
      _pumpWatchdog = Timer(
        const Duration(seconds: 6),
        () => _setPumpState(null),
      );
    }
    if (value == _running) return;
    _running = value;
    _pump.add(value);
  }

  void _receivePump(List<int> bytes) {
    _setPumpState(switch (bytes) {
      [1] => true,
      [0] => false,
      _ => null,
    });
  }

  Future<void> setPump(bool on) async {
    final command = _pumpCommand;
    if (command == null ||
        _sending ||
        (on && (!state.live || _running != false))) {
      throw const PotException(PotStatus.noPump);
    }
    if (_running == on) return;
    _sending = true;
    final epoch = _epoch;
    final ack = Completer<void>();
    final subscription = _pump.stream.listen((value) {
      if (value == on && !ack.isCompleted) ack.complete();
    });
    try {
      await command.write([on ? 1 : 0], timeout: 8);
      await ack.future.timeout(const Duration(seconds: 3));
      if (epoch != _epoch || _running != on) {
        throw const PotException(PotStatus.dataError);
      }
    } finally {
      await subscription.cancel();
      _sending = false;
    }
  }

  StreamSubscription<List<int>>? _notifications;
  StreamSubscription<BluetoothConnectionState>? _connection;
  Timer? _watchdog;
  bool _disposed = false;
  int _epoch = 0;
  int? _lastSequence, _lastUptime;

  Stream<PotConnection> watchConnection() async* {
    yield state;
    yield* _states.stream;
  }

  void _status(PotConnection next) {
    if (_disposed) return;
    state = next;
    _states.add(next);
  }

  void _accept(List<int> bytes) {
    if (_disposed) return;
    try {
      final packet = Esp32Packet.decode(bytes);
      if (packet.simulated) {
        throw const FormatException('invalidPacket');
      }
      // READ and NOTIFY may deliver the same sample. A repeated READ must not
      // make a stalled peripheral look fresh or duplicate its history.
      if (packet.sequence == _lastSequence && packet.uptimeMs == _lastUptime) {
        return;
      }
      _lastSequence = packet.sequence;
      _lastUptime = packet.uptimeMs;
      _current = packet.reading;
      _history.add(packet.reading);
      // Bounded in-memory session history: maximum 24 h at a 2 s cadence.
      if (_history.length > 43200) _history.removeAt(0);
      _readings.add(packet.reading);
      _status(
        PotConnection(
          PotStatus.connected,
          live: true,
          sequence: packet.sequence,
          soilRaw: packet.soilRaw,
        ),
      );
      _watchdog?.cancel();
      _watchdog = Timer(staleAfter, () {
        _status(const PotConnection(PotStatus.stale));
      });
    } on FormatException catch (e) {
      _status(
        PotConnection(
          e.message == 'invalidValues'
              ? PotStatus.invalidValues
              : PotStatus.invalidPacket,
        ),
      );
    }
  }

  Future<void> connectPot(
    NearbyPot pot,
    Future<String?> Function(bool) requestLabel,
  ) async {
    if (state.busy || _disposed) return;
    await disconnect();
    final epoch = _epoch;
    _history.clear();
    _current = null;
    _lastSequence = _lastUptime = null;
    _readings.add(
      SensorReading(
        time: DateTime.now(),
        soilMoisture: double.nan,
        temperature: double.nan,
        light: double.nan,
        humidity: double.nan,
      ),
    );
    try {
      final device = pot.device;
      _device = device;
      _status(const PotConnection(PotStatus.connecting, busy: true));
      await device.connect(
        license: License.nonprofit,
        timeout: const Duration(seconds: 15),
        mtu: kIsWeb ? null : 23,
      );
      if (_disposed || epoch != _epoch) {
        await device.disconnect();
        return;
      }
      final services = await device.discoverServices();
      final service = services.firstWhere(
        (s) => s.uuid == Guid(Esp32Packet.serviceUuid),
      );
      final characteristic = service.characteristics.firstWhere(
        (c) => c.uuid == Guid(Esp32Packet.readingUuid),
      );
      if (_disposed || epoch != _epoch) return;
      _characteristic = characteristic;
      _pair = service.characteristics
          .where(
            (c) =>
                c.uuid == Guid(Esp32Packet.pairUuid) &&
                c.properties.read &&
                c.properties.write,
          )
          .firstOrNull;
      _wifi = service.characteristics
          .where(
            (c) =>
                c.uuid == Guid(Esp32Packet.wifiUuid) &&
                c.properties.read &&
                c.properties.write,
          )
          .firstOrNull;
      selectedPot = pot;
      _connection = device.connectionState.listen((s) {
        if (s == BluetoothConnectionState.disconnected) {
          _watchdog?.cancel();
          selectedPot = null;
          _label = null;
          _characteristic = null;
          _wifi = null;
          _pair = null;
          _pumpCommand = null;
          _setPumpState(null);
          _status(const PotConnection(PotStatus.connectionLost));
        }
      });
      final pair = _pair;
      if (pair != null) {
        void check() {
          if (_disposed || epoch != _epoch || _pair != pair) {
            throw StateError('Disconnected');
          }
        }

        Future<List<int>> read() async {
          check();
          return pair.read(timeout: 20);
        }

        Future<void> write(List<int> p) async {
          check();
          await pair.write(p, timeout: 10);
        }

        final initial = await read();
        if (initial.isNotEmpty && initial.first == 2) {
          var label = await PhoneStore.readLabel(pot.id);
          var rejected = false;
          while (true) {
            check();
            label ??= await requestLabel(rejected);
            check();
            if (label == null) {
              await disconnect();
              return;
            }
            if (await PhonePairing.authenticate(label, read, write)) break;
            rejected = true;
            label = null;
          }
          check();
          await PhoneStore.saveLabel(pot.id, label);
          check();
          _label = label;
        }
      }
      _notifications = characteristic.onValueReceived.listen(
        _accept,
        onError: (Object e) => _status(PotConnection(PotStatus.dataError)),
      );
      await characteristic.setNotifyValue(true);
      _accept(await characteristic.read());
      if (_disposed || epoch != _epoch || _characteristic == null) return;
      final command = service.characteristics
          .where(
            (c) =>
                c.uuid == Guid(Esp32Packet.pumpCommandUuid) &&
                c.properties.write,
          )
          .firstOrNull;
      final status = service.characteristics
          .where(
            (c) =>
                c.uuid == Guid(Esp32Packet.pumpStatusUuid) &&
                c.properties.notify &&
                c.properties.read,
          )
          .firstOrNull;
      if (command != null && status != null) {
        // A missing pump service must never block sensor monitoring.
        try {
          await status.setNotifyValue(true);
          if (_disposed || epoch != _epoch || _characteristic == null) return;
          _pumpCommand = command;
          _pumpSubscription = status.onValueReceived.listen((bytes) {
            if (epoch == _epoch && _pumpCommand != null) _receivePump(bytes);
          }, onError: (Object _) => _setPumpState(null));
          final initial = await status.read();
          if (epoch == _epoch && _pumpCommand != null) _receivePump(initial);
        } catch (_) {
          if (epoch == _epoch) _setPumpState(null);
        }
      }
    } catch (e) {
      if (epoch == _epoch && !_disposed) {
        await _releaseBle();
        _status(PotConnection(PotStatus.connectionFailed));
      }
    }
  }

  Future<void> _releaseBle() async {
    selectedPot = null;
    _label = null;
    final pumpSubscription = _pumpSubscription;
    _pumpSubscription = null;
    _pumpCommand = null;
    _wifi = null;
    _pair = null;
    _setPumpState(null);
    final notifications = _notifications;
    final connection = _connection;
    final device = _device;
    _notifications = null;
    _connection = null;
    _characteristic = null;
    _device = null;
    await pumpSubscription?.cancel();
    await notifications?.cancel();
    await connection?.cancel();
    try {
      await device?.disconnect();
    } catch (_) {}
  }

  Future<void> disconnect() async {
    _epoch++;
    _watchdog?.cancel();
    await _releaseBle();
    _status(const PotConnection(PotStatus.waiting));
  }

  @override
  Stream<SensorReading> watchReadings() async* {
    if (_current != null) yield _current!;
    yield* _readings.stream;
  }

  @visibleForTesting
  void receivePacketForTest(List<int> bytes) => _accept(bytes);

  @override
  Stream<List<WateringEvent>> watchWateringLog() => Stream.value(const []);
  @override
  Future<List<SensorReading>> fetchHistory(Duration range) async {
    final cutoff = DateTime.now().subtract(range);
    return _history.where((r) => !r.time.isBefore(cutoff)).toList();
  }

  @override
  Future<SensorReading> refresh() async {
    final c = _characteristic;
    if (c == null) throw const PotException(PotStatus.connectFirst);
    _accept(await c.read());
    if (_current == null) throw const PotException(PotStatus.noReading);
    return _current!;
  }

  @override
  Future<WateringEvent> water({
    WateringSource source = WateringSource.manual,
  }) => Future.error(const PotException(PotStatus.noPump));
  @override
  void configureAutoWatering({
    required bool enabled,
    required double threshold,
  }) {}
  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    _watchdog?.cancel();
    unawaited(_releaseBle());
    _readings.close();
    _states.close();
    _pump.close();
  }
}
