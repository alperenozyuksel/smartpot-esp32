import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartpot_app/app.dart';
import 'package:smartpot_app/providers/providers.dart';

void main() {
  for (final language in ['tr', 'en']) {
    testWidgets('production home waits for hardware in $language', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'settings.language': language});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: const SmartPotApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(language == 'tr' ? 'Bağlan' : 'Connect'),
        findsOneWidget,
      );
      final internet = language == 'tr' ? 'İnternet' : 'Internet';
      expect(find.text('Bluetooth'), findsOneWidget);
      await tester.tap(find.text(internet));
      await tester.pumpAndSettle();
      expect(
        find.text(language == 'tr' ? 'Davet kodu' : 'Invitation code'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'bad-code');
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(language == 'tr' ? 'Bağlan' : 'Connect'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('SP1'), findsOneWidget);
      await tester.tap(find.text(language == 'tr' ? 'Vazgeç' : 'Cancel'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          language == 'tr'
              ? 'Sensör verisi bekleniyor'
              : 'Waiting for sensor data',
        ),
        findsOneWidget,
      );
      expect(find.text('Simülasyon'), findsNothing);
      expect(find.text('Simulation'), findsNothing);
      expect(find.text('Şimdi Sula'), findsNothing);
      expect(find.text('Water now'), findsNothing);
      expect(find.text(language == 'tr' ? 'Sula' : 'Water'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('manualPump')))
            .onPressed,
        isNull,
      );
      await tester.pump(const Duration(seconds: 10));
      expect(
        find.textContaining(
          language == 'tr'
              ? 'Sensör verisi bekleniyor'
              : 'Waiting for sensor data',
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
