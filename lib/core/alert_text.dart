import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../models/app_alert.dart';
import '../models/sensor_reading.dart';
import 'formatters.dart';
import 'theme/app_theme.dart';

/// Localised text, icon and colour for an [AppAlert].
class AlertText {
  AlertText._();

  static String title(AppLocalizations l10n, AlertType type) => switch (type) {
        AlertType.lowMoisture => l10n.alertLowMoistureTitle,
        AlertType.highMoisture => l10n.alertHighMoistureTitle,
        AlertType.lowTemperature => l10n.alertLowTemperatureTitle,
        AlertType.highTemperature => l10n.alertHighTemperatureTitle,
        AlertType.lowLight => l10n.alertLowLightTitle,
        AlertType.highLight => l10n.alertHighLightTitle,
        AlertType.highHumidity => l10n.alertHighHumidityTitle,
        AlertType.wateredManual ||
        AlertType.wateredAuto =>
          l10n.alertWateredTitle,
      };

  static String body(AppLocalizations l10n, Fmt fmt, AppAlert alert) {
    String v(Metric m) => fmt.valueOnly(m, alert.value);
    return switch (alert.type) {
      AlertType.lowMoisture => l10n.alertLowMoistureBody(v(Metric.soilMoisture)),
      AlertType.highMoisture =>
        l10n.alertHighMoistureBody(v(Metric.soilMoisture)),
      AlertType.lowTemperature =>
        l10n.alertLowTemperatureBody(v(Metric.temperature)),
      AlertType.highTemperature =>
        l10n.alertHighTemperatureBody(v(Metric.temperature)),
      AlertType.lowLight => l10n.alertLowLightBody(v(Metric.light)),
      AlertType.highLight => l10n.alertHighLightBody(v(Metric.light)),
      AlertType.highHumidity => l10n.alertHighHumidityBody(v(Metric.humidity)),
      AlertType.wateredManual =>
        l10n.alertWateredManualBody(v(Metric.soilMoisture)),
      AlertType.wateredAuto =>
        l10n.alertWateredAutoBody(v(Metric.soilMoisture)),
    };
  }

  static IconData icon(AlertType type) => switch (type) {
        AlertType.lowMoisture => Icons.water_drop_outlined,
        AlertType.highMoisture => Icons.flood_outlined,
        AlertType.lowTemperature => Icons.ac_unit,
        AlertType.highTemperature => Icons.local_fire_department_outlined,
        AlertType.lowLight => Icons.wb_cloudy_outlined,
        AlertType.highLight => Icons.wb_sunny,
        AlertType.highHumidity => Icons.cloud_outlined,
        AlertType.wateredManual => Icons.water_drop,
        AlertType.wateredAuto => Icons.autorenew,
      };

  static Color color(AlertType type) => switch (type) {
        AlertType.wateredManual || AlertType.wateredAuto => AppTheme.waterBlue,
        AlertType.lowMoisture ||
        AlertType.highMoisture ||
        AlertType.lowTemperature ||
        AlertType.highTemperature =>
          const Color(0xFFD64545),
        _ => const Color(0xFFE0A526),
      };
}
