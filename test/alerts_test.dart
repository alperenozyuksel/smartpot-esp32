import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/mock_smart_pot_repository.dart';

import 'package:smartpot_app/models/app_alert.dart';
import 'package:smartpot_app/providers/providers.dart';
import 'package:smartpot_app/services/notification_service.dart';

class _SilentNotifications implements NotificationService {
  int shown = 0;

  @override
  Future<void> init() async {}
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
  }) async => shown++;
}

Future<ProviderContainer> _container(
  MockSmartPotRepository repo,
  NotificationService notifications,
) async {
  SharedPreferences.setMockInitialValues({'settings.autoWatering': false});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      notificationServiceProvider.overrideWithValue(notifications),
      repositoryProvider.overrideWith((ref) {
        ref.onDispose(repo.dispose);
        return repo;
      }),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Future<void> _settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

MockSmartPotRepository _repo({double? moisture}) => MockSmartPotRepository(
  clock: () => DateTime(2026, 12, 3, 14, 30),
  tickInterval: null,
  pumpDuration: Duration.zero,
  latency: Duration.zero,
  initialSoilMoisture: moisture,
);

void main() {
  test(
    'dry soil at launch is reported once, as unread, and notified',
    () async {
      final notifications = _SilentNotifications();
      final container = await _container(_repo(moisture: 6), notifications);
      final sub = container.listen(alertsProvider, (_, _) {});
      addTearDown(sub.close);
      await _settle();

      final dry = container
          .read(alertsProvider)
          .where((a) => a.type == AlertType.lowMoisture)
          .toList();
      expect(dry, hasLength(1));
      expect(dry.single.read, isFalse);
      expect(notifications.shown, 1);
      expect(container.read(unreadAlertCountProvider), 1);
    },
  );

  test('past waterings are listed as read, manual watering adds one', () async {
    final repo = _repo();
    final container = await _container(repo, _SilentNotifications());
    final sub = container.listen(alertsProvider, (_, _) {});
    addTearDown(sub.close);
    await _settle();

    final pastWaterings = container
        .read(alertsProvider)
        .where((a) => a.type.isWatering);
    expect(pastWaterings, isNotEmpty);
    expect(pastWaterings.every((a) => a.read), isTrue);
    expect(container.read(unreadAlertCountProvider), 0);

    await repo.water();
    await _settle();
    final manual = container
        .read(alertsProvider)
        .where((a) => a.type == AlertType.wateredManual);
    expect(manual, hasLength(1));
    expect(manual.single.read, isFalse);
  });
}
