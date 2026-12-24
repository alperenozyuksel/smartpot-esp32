import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smartpot_app/data/phone_pairing.dart';
import 'package:smartpot_app/data/phone_store.dart';
import 'package:smartpot_app/data/remote_client.dart';
import 'package:smartpot_app/data/wifi_setup.dart';
import 'package:smartpot_app/providers/providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final id = '5' * 32, key = 'c' * 64;
  final record = 'pot.example.workers.dev|$id|$key';
  final access = RemoteInvite.paired(record)!;
  test(
    'confirmed BLE setup exchanges pages, waits for Wi-Fi, then cloud',
    () async {
      var phase = 0, page = 0;
      final packets = <List<int>>[];
      final steps = <SetupStep>[];
      final pair = PhonePairing(
        write: (p) async {
          if (p.first == 2) {
            page = p.last;
          } else {
            phase = p.first;
          }
        },
        read: () async {
          if (phase == 1) {
            phase = 2;
            return [1, 1, 0, 0];
          }
          final data = phase == 2
              ? List.filled(32, 0x24)
              : ascii.encode(record);
          return [
            1,
            phase,
            page,
            data.length,
            ...data.skip(page * 16).take(16),
          ];
        },
        readWifi: () async => [
          1,
          packets.isEmpty ? 0 : 2,
          ...List.filled(12, 3),
        ],
        writeWifi: (p) async {
          expect(phase, 2);
          packets.add(p);
          if (p.first >= 128) phase = 4;
        },
      );
      final result = await pair.run('house', 'password', steps.add);
      expect(steps, [SetupStep.confirm, SetupStep.joining, SetupStep.cloud]);
      expect(result.access?.phoneRecord, record);
      expect(result.result, WifiResult.saved);
      expect(phase, 0);
      expect(packets.every((p) => p.length <= 20), isTrue);
    },
  );
  test('no BOOT prompt or Wi-Fi write on unsupported firmware', () async {
    final pair = PhonePairing(
      write: (_) async {},
      read: () async => [1, 0, 0, 0],
      readWifi: () async => fail('no Wi-Fi read'),
      writeWifi: (_) async => fail('no Wi-Fi write'),
    );
    expect(
      (await pair.run('house', 'password', (_) => fail('no prompt'))).result,
      WifiResult.unavailable,
    );
    expect(
      RemoteInvite.paired(record.replaceFirst('workers.dev', 'other.test')),
      isNull,
    );
    expect(RemoteInvite.paired(record.replaceFirst(id, 'short')), isNull);
  });
  test('only fresh signed cloud data verifies, no secret sent', () async {
    for (final fresh in [true, false]) {
      final client = RemoteClient(
        access,
        transport: MockClient((req) async {
          expect(req.headers['X-Pot-Phone'], id);
          expect(req.headers.toString(), isNot(contains(key)));
          final body = jsonEncode({
            'frame': List.filled(20, 0),
            'fresh': fresh,
            'control': true,
          });
          final message = [req.headers['X-Pot-Nonce'], '200', body].join('\n');
          final proof = Hmac(
            sha256,
            utf8.encode(key),
          ).convert(utf8.encode(message)).toString();
          return http.Response(body, 200, headers: {'x-pot-reply': proof});
        }),
      );
      expect(await verifyPhone(client), fresh);
    }
  });
  test('saved phone survives restart and Bluetooth switch, guest access never persists', () async {
    FlutterSecureStorage.setMockInitialValues({});
    await PhoneStore.save(access);
    final saved = await PhoneStore.load();
    final scope = ProviderContainer(
      overrides: [initialPhoneProvider.overrideWithValue(saved)],
    );
    addTearDown(scope.dispose);
    expect(scope.read(remoteModeProvider)?.phoneRecord, record);
    scope.read(remoteModeProvider.notifier).change(null);
    expect(scope.read(savedPhoneProvider)?.phoneRecord, record);
    final guest = RemoteInvite.parse('SP3.pot.example.$key')!;
    await expectLater(PhoneStore.save(guest), throwsStateError);
    expect((await PhoneStore.load())?.phoneRecord, record);
    await PhoneStore.forget();
    expect(await PhoneStore.load(), isNull);
  });
}
