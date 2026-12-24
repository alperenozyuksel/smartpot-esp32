import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'remote_client.dart';

class PhoneStore {
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );
  static const _key = 'smartpot.phone.v1';
  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static Future<RemoteInvite?> load() async {
    if (!supported) return null;
    try {
      return RemoteInvite.paired(await _storage.read(key: _key) ?? '');
    } catch (_) {
      // A locked or reset key store must not block local Bluetooth use.
      return null;
    }
  }

  static Future<void> save(RemoteInvite access) async {
    if (!supported) throw UnsupportedError('Phone storage unavailable');
    await _storage.write(key: _key, value: access.phoneRecord);
    if ((await load())?.phoneRecord != access.phoneRecord) {
      throw StateError('Phone access was not saved');
    }
  }

  static Future<void> forget() async {
    await _storage.delete(key: _key);
    if (await _storage.read(key: _key) != null) {
      throw StateError('Access still saved');
    }
  }
}
