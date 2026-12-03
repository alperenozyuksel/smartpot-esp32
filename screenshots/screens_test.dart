// Renders every screen to PNG without a simulator or emulator.
//
//   flutter test screenshots/
//
// Output: build/screenshots/*.png (phone width 390 pt, 2x). Uses the Roboto
// and Material Icons fonts that ship with the Flutter SDK so text is real
// text, not test boxes. Kept outside test/ so `flutter test` stays fast.

// Test-only APIs are fine here: this file is run by `flutter test`.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartpot_app/app.dart';
import 'package:smartpot_app/data/mock_smart_pot_repository.dart';
import 'package:smartpot_app/features/care/care_screen.dart';
import 'package:smartpot_app/providers/providers.dart';
import 'package:smartpot_app/services/notification_service.dart';

const _shotKey = Key('screenshot');
const _outDir = 'build/screenshots';

class _SilentNotifications implements NotificationService {
  @override
  Future<void> init() async {}
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
  }) async {}
}

Future<void> _loadFonts() async {
  final sdk = Platform.environment['FLUTTER_ROOT'] ??
      '${Platform.environment['HOME']}/development/flutter';
  final dir = '$sdk/bin/cache/artifacts/material_fonts';
  Future<ByteData> bytes(String f) async =>
      ByteData.sublistView(await File('$dir/$f').readAsBytes());

  final roboto = FontLoader('Roboto');
  for (final f in [
    'Roboto-Regular.ttf',
    'Roboto-Italic.ttf',
    'Roboto-Medium.ttf',
    'Roboto-MediumItalic.ttf',
    'Roboto-Bold.ttf',
    'Roboto-Black.ttf',
  ]) {
    roboto.addFont(bytes(f));
  }
  await roboto.load();
  await (FontLoader('MaterialIcons')..addFont(bytes('MaterialIcons-Regular.otf')))
      .load();
}

Future<void> _pumpApp(
  WidgetTester tester, {
  String language = 'tr',
  String theme = 'light',
  double height = 844,
  double? moisture,
}) async {
  tester.view.physicalSize = Size(390 * 2, height * 2);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({
    'settings.language': language,
    'settings.themeMode': theme == 'dark' ? ThemeMode.dark.index : ThemeMode.light.index,
  });
  final prefs = await SharedPreferences.getInstance();
  final repo = MockSmartPotRepository(
    clock: () => DateTime(2026, 12, 3, 14, 30),
    tickInterval: null,
    pumpDuration: Duration.zero,
    latency: Duration.zero,
    initialSoilMoisture: moisture,
  );

  await tester.pumpWidget(
    RepaintBoundary(
      key: _shotKey,
      child: ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          notificationServiceProvider.overrideWithValue(_SilentNotifications()),
          repositoryProvider.overrideWith((ref) {
            ref.onDispose(repo.dispose);
            return repo;
          }),
        ],
        child: const SmartPotApp(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 1200));
}

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pump(const Duration(milliseconds: 1200));
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_shotKey));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_outDir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('home', (tester) async {
    await _pumpApp(tester, height: 1450);
    await _shot(tester, '01_home_tr');
  });

  testWidgets('home thirsty', (tester) async {
    await _pumpApp(tester, moisture: 6);
    await _shot(tester, '02_home_thirsty');
  });

  testWidgets('home dark en', (tester) async {
    await _pumpApp(tester, language: 'en', theme: 'dark', height: 1450);
    await _shot(tester, '03_home_dark_en');
  });

  testWidgets('history', (tester) async {
    await _pumpApp(tester, height: 1300);
    await _openTab(tester, 'Geçmiş');
    await _shot(tester, '04_history_24h');
    await tester.tap(find.text('7 gün'));
    await tester.pump(const Duration(milliseconds: 300));
    await _shot(tester, '05_history_7d');
  });

  testWidgets('care', (tester) async {
    await _pumpApp(tester, height: 1300);
    await _openTab(tester, 'Bakım');
    await tester.tap(find.descendant(
      of: find.byType(CareScreen),
      matching: find.text('Sulama'),
    ));
    await _shot(tester, '06_care');
  });

  testWidgets('settings', (tester) async {
    await _pumpApp(tester, height: 1150);
    await _openTab(tester, 'Ayarlar');
    await _shot(tester, '07_settings');
  });

  testWidgets('notifications', (tester) async {
    await _pumpApp(tester, moisture: 6);
    await tester.tap(find.byKey(const Key('notificationBell')));
    await tester.pump(const Duration(milliseconds: 600));
    await _shot(tester, '08_notifications');
  });
}
