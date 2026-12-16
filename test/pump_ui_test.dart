import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smartpot_app/data/esp32_smart_pot_repository.dart';
import 'package:smartpot_app/features/home/widgets/watering_card.dart';
import 'package:smartpot_app/l10n/app_localizations.dart';
import 'package:smartpot_app/providers/providers.dart';

class _Board extends Esp32SmartPotRepository {
  final commands = <bool>[];
  final output = StreamController<bool?>.broadcast();
  @override
  Stream<bool?> watchPump() => output.stream;
  @override
  Future<void> setPump(bool on) async {
    commands.add(on);
  }
}

void main() {
  testWidgets('manual commands wait for the board and follow physical BOOT', (
    tester,
  ) async {
    final board = _Board()
      ..state = const PotConnection(PotStatus.connected, live: true);
    addTearDown(board.dispose);
    addTearDown(board.output.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositoryProvider.overrideWithValue(board)],
        child: const MaterialApp(
          locale: Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(body: ManualPumpBar()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    const key = Key('manualPump');
    expect(tester.widget<FilledButton>(find.byKey(key)).onPressed, isNull);
    board.output.add(false);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sula'));
    await tester.pumpAndSettle();
    expect(board.commands, [true]);
    expect(find.text('Durdur'), findsNothing);
    board.output.add(true);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Durdur'));
    await tester.pumpAndSettle();
    expect(board.commands, [true, false]);
    board.output.add(false);
    await tester.pumpAndSettle();
    expect(find.text('Sula'), findsOneWidget);
    board.output.add(true);
    await tester.pumpAndSettle();
    expect(find.text('Durdur'), findsOneWidget);
    expect(board.commands.length, 2);
  });
}
