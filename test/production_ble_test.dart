import 'package:flutter_test/flutter_test.dart';
import 'package:smartpot_app/data/esp32_smart_pot_repository.dart';

void main() {
  testWidgets(
    'real-only repository rejects simulated frames and detects stale data',
    (tester) async {
      final repo = Esp32SmartPotRepository();
      final frame = <int>[
        1,
        7,
        42,
        0,
        208,
        7,
        0,
        0,
        96,
        9,
        148,
        17,
        192,
        212,
        1,
        0,
        240,
        10,
        192,
        9,
      ];
      expect(repo.state.live, false);
      repo.receivePacketForTest([...frame]..[1] = 15);
      expect(repo.state.status, PotStatus.invalidPacket);
      repo.receivePacketForTest(frame);
      expect(repo.state.live, true);
      await tester.pump(const Duration(seconds: 6));
      repo.receivePacketForTest(frame);
      await tester.pump(const Duration(seconds: 3));
      expect(repo.state.status, PotStatus.stale);
      expect((await repo.fetchHistory(const Duration(days: 1))).length, 1);
      repo.dispose();
    },
  );
}
