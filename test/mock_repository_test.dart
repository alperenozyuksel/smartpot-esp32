import 'package:flutter_test/flutter_test.dart';
import 'package:smartpot_app/data/mock_smart_pot_repository.dart';
import 'package:smartpot_app/models/watering_event.dart';

void main() {
  late MockSmartPotRepository repo;

  setUp(() {
    repo = MockSmartPotRepository(
      clock: () => DateTime(2026, 12, 3, 14, 30),
      tickInterval: null,
      pumpDuration: Duration.zero,
      latency: Duration.zero,
    );
  });

  tearDown(() => repo.dispose());

  test('builds 7 days of hourly history', () async {
    final week = await repo.fetchHistory(const Duration(days: 7));
    final day = await repo.fetchHistory(const Duration(hours: 24));
    // 168 hourly points (+ the live reading) for the week.
    expect(week.length, inInclusiveRange(168, 170));
    expect(day.length, inInclusiveRange(24, 26));
    for (var i = 1; i < week.length; i++) {
      expect(week[i].time.isBefore(week[i - 1].time), isFalse);
    }
  });

  test('history contains at least one past watering', () {
    expect(repo.events, isNotEmpty);
  });

  test('watering raises soil moisture and is logged', () async {
    final before = repo.current.soilMoisture;
    final logLength = repo.events.length;
    final event = await repo.water();
    expect(event.source, WateringSource.manual);
    expect(repo.current.soilMoisture, greaterThan(before));
    expect(repo.events.length, logLength + 1);
    expect(repo.events.first, same(event));
  });

  test('auto watering kicks in below the threshold', () async {
    final logLength = repo.events.length;
    repo.configureAutoWatering(enabled: true, threshold: 95);
    await Future<void>.delayed(Duration.zero);
    expect(repo.events.length, logLength + 1);
    expect(repo.events.first.source, WateringSource.auto);
  });

  test('live stream starts with the current reading', () async {
    final first = await repo.watchReadings().first;
    expect(first.soilMoisture, repo.current.soilMoisture);
  });
}
