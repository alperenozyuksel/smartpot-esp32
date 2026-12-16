part of 'esp32_smart_pot_repository.dart';

/// The local PC bridge and the signed remote gateway return the same frames.
class PcRepository extends Esp32SmartPotRepository {
  PcRepository({http.Client? client, Uri? base})
    : _client = client ?? http.Client(),
      _base = base ?? Uri.base;

  PcRepository.remote(RemoteInvite invite)
    : _client = RemoteClient(invite),
      _base = invite.origin;
  bool get remote => _client is RemoteClient;
  bool get cloud => remote && _base.host.endsWith('.workers.dev');
  @override
  Duration get staleAfter =>
      cloud ? const Duration(seconds: 14) : super.staleAfter;
  bool get polling => _poll != null;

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
          .timeout(Duration(seconds: remote ? 5 : 2));
      if (_disposed || epoch != _epoch) return;
      if (remote && response.statusCode != 200) {
        _setPumpState(null);
        final status = switch (response.statusCode) {
          401 => PotStatus.remoteDenied,
          408 => PotStatus.remoteTime,
          _ => PotStatus.remoteOffline,
        };
        _watchdog?.cancel();
        _status(PotConnection(status));
        if (status != PotStatus.remoteOffline) {
          _poll?.cancel();
          _poll = null;
        }
        return;
      }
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
        _status(
          PotConnection(
            remote ? PotStatus.remoteOffline : PotStatus.connectionLost,
          ),
        );
      }
    } finally {
      _fetching = false;
    }
  }

  @override
  Future<void> connect() async {
    if (_disposed) return;
    if (remote && _poll == null) {
      _status(const PotConnection(PotStatus.connecting, busy: true));
    }
    _poll ??= Timer.periodic(
      Duration(
        milliseconds: cloud
            ? 3500
            : remote
            ? 1500
            : 500,
      ),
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
          .timeout(Duration(seconds: remote ? 5 : 3));
      if (response.statusCode != 202 || epoch != _epoch || _disposed) {
        throw const PotException(PotStatus.dataError);
      }
      // A queued command is not an acknowledgement from GPIO26.
      if (_running != on) {
        await _pump.stream
            .firstWhere((v) => v == on)
            .timeout(Duration(seconds: cloud ? 12 : 7));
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
