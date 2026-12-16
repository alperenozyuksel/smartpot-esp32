import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartpot_app/data/wifi_setup.dart';

void main() {
  final owner = 'SPW1.${'aa' * 32}';
  final nonce = List.generate(12, (i) => i + 1);

  test('sends authenticated network settings within default BLE MTU', () async {
    final ssid = 'ü' * 16;
    final password = 'x' * 63;
    final parts = <List<int>>[];
    final result = await WifiSetup.send(
      owner,
      ssid,
      password,
      read: () async => [1, parts.isEmpty ? 0 : 2, ...nonce],
      write: (part) async {
        parts.add(part);
      },
    );
    expect(result, WifiResult.saved);
    expect(parts.map((p) => p.first), [0, 1, 2, 3, 4, 133]);
    expect(parts.every((p) => p.length <= 20), isTrue);
    final data = parts.expand((p) => p.skip(1)).toList();
    final box = SecretBox(
      data.sublist(0, 96),
      nonce: nonce,
      mac: Mac(data.sublist(96)),
    );
    final decoded = await AesGcm.with256bits().decrypt(
      box,
      secretKey: SecretKey(List.filled(32, 0xaa)),
    );
    expect(decoded, [32, ...utf8.encode(ssid), ...utf8.encode(password)]);
  });

  test('rejects invalid credentials and unprovisioned boards', () async {
    expect(WifiSetup.valid(owner, 'ü' * 17, '12345678'), isFalse);
    expect(WifiSetup.valid(owner, 'test', '1234567'), isFalse);
    expect(
      WifiSetup.valid('SP3.a.b.${'aa' * 32}', 'test', '12345678'),
      isFalse,
    );
    for (final status in [1, 5]) {
      expect(
        await WifiSetup.send(
          owner,
          'test',
          '12345678',
          read: () async => [1, status, ...nonce],
          write: (_) async => fail('Should not write'),
        ),
        WifiResult.unavailable,
      );
    }
  });

  test('reports a rejected key and a failed Wi-Fi join separately', () async {
    for (final status in {
      3: WifiResult.rejected,
      4: WifiResult.failed,
    }.entries) {
      var sent = false;
      expect(
        await WifiSetup.send(
          owner,
          'test',
          '12345678',
          read: () async => [1, sent ? status.key : 0, ...nonce],
          write: (_) async {
            sent = true;
          },
        ),
        status.value,
      );
    }
  });
}
