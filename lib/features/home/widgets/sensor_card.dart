import 'package:material_ui/material_ui.dart';

import '../../../core/formatters.dart';
import '../../../core/plant_profile.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/sensor_reading.dart';

class SensorCard extends StatelessWidget {
  const SensorCard({
    super.key,
    required this.metric,
    required this.reading,
    this.onTap,
  });

  final Metric metric;
  final SensorReading reading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final fmt = Fmt.of(context);
    final theme = Theme.of(context);
    final value = reading.valueOf(metric);
    final status = PlantProfile.statusOf(metric, value, at: reading.time);
    final color = StatusColors.forMetric(status);
    final isNight =
        metric == Metric.light &&
        status == MetricStatus.slightlyLow &&
        !PlantProfile.isDaylight(reading.time);

    final statusLabel = !value.isFinite
        ? l10n.sensorUnavailable
        : isNight
        ? l10n.statusDark
        : switch (status) {
            MetricStatus.ideal => l10n.statusIdeal,
            MetricStatus.slightlyLow => l10n.statusSlightlyLow,
            MetricStatus.slightlyHigh => l10n.statusSlightlyHigh,
            MetricStatus.low => l10n.statusLow,
            MetricStatus.high => l10n.statusHigh,
          };
    final statusColor = !value.isFinite || isNight
        ? theme.colorScheme.onSurfaceVariant
        : color;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      metric.icon,
                      size: 19,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                metric.label(l10n),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Text(
                    fmt.metric(metric, value),
                    key: ValueKey(fmt.metric(metric, value)),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                statusLabel,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: statusColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                l10n.idealRange(fmt.idealRange(metric)),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
