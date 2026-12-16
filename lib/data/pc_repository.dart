part of 'esp32_smart_pot_repository.dart';

/// Local Wi-Fi dashboard. No controller secret is sent to the browser.
class PcRepository extends Esp32SmartPotRepository {
  PcRepository({http.Client? client, Uri? base})
    : _client = client ?? http.Client(),
      _base = base ?? Uri.base;

  final http.Client _client;
  final Uri _base;
  Timer? _poll;
  bool _fetching = false;

  Future<void> _fetch() async {
    if (_fetching || _disposed || _poll == null) return;
    _fetching = true;
    final epoch = _epoch;
    try {
      final response = await _client
          .get(_base.resolve('/api/reading'))
          .timeout(const Duration(seconds: 2));
      if (_disposed || epoch != _epoch) return;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode != 200 || data['fresh'] != true) {
        _setPumpState(null);
        _status(const PotConnection(PotStatus.stale));
        return;
      }
      _accept(List<int>.from(data['frame'] as List));
      _setPumpState(
        state.live && data['control'] == true ? data['pump'] as bool : null,
      );
    } catch (_) {
      if (!_disposed && epoch == _epoch) {
        _setPumpState(null);
        _status(const PotConnection(PotStatus.connectionLost));
      }
    } finally {
      _fetching = false;
    }
  }

  @override
  Future<void> connect() async {
    if (_disposed) return;
    _poll ??= Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _fetch(),
    );
    await _fetch();
  }

  @override
  Future<void> setPump(bool on) async {
    if (_sending ||
        _disposed ||
        _poll == null ||
        !state.live ||
        _running != !on) {
      throw const PotException(PotStatus.noPump);
    }
    _sending = true;
    final epoch = _epoch;
    try {
      final response = await _client
          .post(
            _base.resolve(on ? '/api/pump/start' : '/api/pump/stop'),
            headers: {'X-SmartPot-Control': '1'},
          )
          .timeout(const Duration(seconds: 3));
      if (response.statusCode != 202 || epoch != _epoch || _disposed) {
        throw const PotException(PotStatus.dataError);
      }
      // A queued command is not an acknowledgement from GPIO26.
      if (_running != on) {
        await _pump.stream
            .firstWhere((v) => v == on)
            .timeout(const Duration(seconds: 7));
      }
      if (epoch != _epoch || _running != on) {
        throw const PotException(PotStatus.dataError);
      }
    } finally {
      _sending = false;
    }
  }

  @override
  Future<SensorReading> refresh() async {
    await _fetch();
    if (_current == null || !state.live) {
      throw const PotException(PotStatus.noReading);
    }
    return _current!;
  }

  @override
  Future<void> disconnect() async {
    _poll?.cancel();
    _poll = null;
    _lastSequence = _lastUptime = null;
    await super.disconnect();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _client.close();
    super.dispose();
  }
}
