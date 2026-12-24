import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'data/phone_store.dart';
import 'providers/providers.dart';
import 'services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final notifications = NotificationService();
  await notifications.init();

  final savedPhone = await PhoneStore.load();
  final hasLabel = await PhoneStore.hasLabel();
  runApp(
    ProviderScope(
      overrides: [
        initialLabelProvider.overrideWithValue(hasLabel),
        initialPhoneProvider.overrideWithValue(savedPhone),
        sharedPreferencesProvider.overrideWithValue(prefs),
        notificationServiceProvider.overrideWithValue(notifications),
      ],
      child: const SmartPotApp(),
    ),
  );
}
