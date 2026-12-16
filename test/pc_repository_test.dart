import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smartpot_app/data/esp32_smart_pot_repository.dart';

void main() {
  test(
    'PC requires fresh, capable firmware and real output acknowledgement',
    () async {
      var control = false, fresh = true, pump = false;
      var seq = 0;
      final sent = <String>[];
      final repo = PcRepository(
        base: Uri.parse('http://127.0.0.1:8767/'),
        client: MockClient((req) async {
          if (req.method == 'POST') {
            expect(req.headers['X-SmartPot-Control'], '1');
            sent.add(req.url.path);
            return http.Response('', 202);
          }
          return http.Response(
            jsonEncode({
              'fresh': fresh,
              'control': control,
              'pump': pump,
              'frame': [1, 0, ++seq, ...List.filled(17, 0)],
            }),
            200,
          );
        }),
      );
      addTearDown(repo.dispose);
      await repo.connect();
      await expectLater(repo.setPump(true), throwsA(isA<PotException>()));
      control = true;
      await repo.refresh();
      for (final next in [true, false]) {
        var completed = false;
        final ack = repo.setPump(next).then((_) {
          completed = true;
        });
        await Future<void>.delayed(Duration.zero);
        expect(completed, isFalse);
        pump = next;
        await repo.refresh();
        await ack;
        expect(await repo.watchPump().first, next);
      }
      fresh = false;
      await expectLater(repo.refresh(), throwsA(isA<PotException>()));
      await expectLater(repo.setPump(true), throwsA(isA<PotException>()));
      expect(sent, ['/api/pump/start', '/api/pump/stop']);
      await repo.disconnect();
    },
  );
}
