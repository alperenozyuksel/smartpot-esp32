import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/formatters.dart';
import '../../../core/plant_profile.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/sensor_reading.dart';
import '../../../models/watering_event.dart';
import '../../../providers/providers.dart';

class WateringCard extends ConsumerWidget {
  const WateringCard({super.key, required this.reading});

  final SensorReading reading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(supportsWateringProvider)) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(AppLocalizations.of(context).monitoringOnly),
        ),
      );
    }
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final settings = ref.watch(settingsProvider);
    final isWatering = ref.watch(wateringControllerProvider);
    final log = ref
        .watch(wateringLogProvider)
        .when(
          data: (log) => log,
          loading: () => const <WateringEvent>[],
          error: (_, _) => const <WateringEvent>[],
        );
    final last = log.isEmpty ? null : log.first;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppTheme.waterBlue.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.water_drop,
                    color: AppTheme.waterBlue,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.wateringTitle,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        last == null
                            ? l10n.neverWatered
                            : l10n.lastWatered(
                                Fmt.relative(l10n, last.time, reading.time),
                              ),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('waterNowButton'),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.waterBlue,
                foregroundColor: Colors.white,
                disabledBackgroundColor: AppTheme.waterBlue.withValues(
                  alpha: 0.55,
                ),
                disabledForegroundColor: Colors.white,
              ),
              onPressed: isWatering ? null : () => _water(context, ref),
              icon: isWatering
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.water_drop_outlined),
              label: Text(isWatering ? l10n.wateringInProgress : l10n.waterNow),
            ),
            const SizedBox(height: 4),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.autoWatering),
              subtitle: Text(
                l10n.autoWateringSubtitle(settings.autoWaterThreshold.round()),
              ),
              value: settings.autoWatering,
              onChanged: ref.read(settingsProvider.notifier).setAutoWatering,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _water(BuildContext context, WidgetRef ref) async {
    if (!ref.watch(supportsWateringProvider)) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (reading.soilMoisture > PlantProfile.soilMoisture.idealMax) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          icon: const Icon(Icons.water_drop, color: AppTheme.waterBlue),
          title: Text(l10n.overwaterTitle),
          content: Text(
            l10n.overwaterBody(
              Fmt.of(context)
                  .valueOnly(Metric.soilMoisture, reading.soilMoisture),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.waterAnyway),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    final event = await ref.read(wateringControllerProvider.notifier).water();
    if (event != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(l10n.wateredSnack),
          ),
        );
    }
  }
}
