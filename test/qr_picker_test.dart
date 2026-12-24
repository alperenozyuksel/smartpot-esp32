import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smartpot_app/data/esp32_smart_pot_repository.dart';
import 'package:smartpot_app/data/phone_pairing.dart';
import 'package:smartpot_app/data/phone_store.dart';
import 'package:smartpot_app/data/pot_scanner.dart';
import 'package:smartpot_app/features/home/widgets/bluetooth_picker.dart';
import 'package:smartpot_app/features/home/widgets/connection_card.dart';
import 'package:smartpot_app/l10n/app_localizations.dart';
import 'package:smartpot_app/providers/providers.dart';

class _Scanner extends PotScanner {
  int stops = 0;
  @override
  Future<void> scan(
    void Function(List<NearbyPot>) update,
    void Function(bool) finish,
  ) async {
    final a = NearbyPot(BluetoothDevice.fromId('AA:01'), 'SmartPot-ESP32', -45);
    final b = NearbyPot(BluetoothDevice.fromId('AA:02'), 'SmartPot-ESP32', -60);
    update([a]);
    update([a, b]);
    finish(false);
  }

  @override
  Future<void> stop() async {
    stops++;
  }
}

class _Repo extends Esp32SmartPotRepository {
  String? picked;
  @override
  Future<void> connectPot(
    NearbyPot pot,
    Future<String?> Function(bool) requestLabel,
  ) async {
    picked = pot.id;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final label = 'SPW1.${'ab' * 32}';
  test(
    'label is checked locally and never sent, both proofs required',
    () async {
      for (final correct in [true, false]) {
        final board = List.filled(16, 9);
        late List<int> client;
        var stage = 0;
        List<int> sign(int role) => Hmac(sha256, List.filled(32, 0xab))
            .convert([...ascii.encode('SPQ2'), role, ...client, ...board])
            .bytes
            .take(16)
            .toList();
        final ok = await PhonePairing.authenticate(
          label,
          () async => [
            2,
            stage,
            0,
            16,
            ...(stage == 1 ? board : sign(correct ? 2 : 1)),
          ],
          (packet) async {
            expect(packet.length, 17);
            if (packet.first == 3) {
              client = packet.sublist(1);
              stage = 1;
            } else {
              expect(packet, [4, ...sign(1)]);
              stage = 2;
            }
          },
        );
        expect(ok, correct);
      }
      expect(PhonePairing.isLabel('https://example.org'), false);
      expect(PhonePairing.isLabel('SPW1.123'), false);
    },
  );
  test('saved pairing is scoped to the device and forgotten', () async {
    FlutterSecureStorage.setMockInitialValues({});
    await PhoneStore.saveLabel('a', label);
    expect(await PhoneStore.readLabel('a'), label);
    expect(await PhoneStore.readLabel('b'), isNull);
    await PhoneStore.forget();
    expect(await PhoneStore.hasLabel(), isFalse);
  });
  for (final button in ['Bluetooth', 'Bağlan']) {
    testWidgets(
      '$button shows two distinct pots and connects only the selected one',
      (tester) async {
        final repo = _Repo();
        final scanner = _Scanner();
        addTearDown(repo.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              repositoryProvider.overrideWithValue(repo),
              potScannerProvider.overrideWithValue(() => scanner),
            ],
            child: const MaterialApp(
              locale: Locale('tr'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: Scaffold(body: ConnectionCard()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(button));
        await tester.pumpAndSettle();
        expect(find.text('Yakındaki saksılar'), findsOneWidget);
        expect(find.text('SmartPot-ESP32'), findsNWidgets(2));
        expect(repo.picked, isNull);
        await tester.tap(find.text('AA:02'));
        await tester.pumpAndSettle();
        expect(repo.picked, 'AA:02');
        expect(scanner.stops, 1);
      },
    );
  }
}
