import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../models/sensor_reading.dart';
import 'plant_profile.dart';

/// Locale-aware number and time formatting.
class Fmt {
  Fmt(this.locale);

  factory Fmt.of(BuildContext context) =>
      Fmt(Localizations.localeOf(context).toLanguageTag());

  final String locale;

  bool get _percentFirst => locale.startsWith('tr');

  String percent(num value) {
    final n = value.round().toString();
    return _percentFirst ? '%$n' : '$n%';
  }

  String number(num value, {int decimals = 0}) {
    final f = NumberFormat.decimalPattern(locale)
      ..minimumFractionDigits = decimals
      ..maximumFractionDigits = decimals;
    return f.format(value);
  }

  /// Bare number used inside sentences ("%{value}", "{value} °C").
  String valueOnly(Metric metric, double value) => switch (metric) {
    Metric.temperature => number(value, decimals: 1),
    Metric.light => number(value.roundToDouble()),
    Metric.soilMoisture || Metric.humidity => value.round().toString(),
  };

  String metric(Metric metric, double value) => !value.isFinite
      ? '—'
      : switch (metric) {
          Metric.soilMoisture || Metric.humidity => percent(value),
          Metric.temperature => '${number(value, decimals: 1)} °C',
          Metric.light => '${number(value.roundToDouble())} lx',
        };

  String idealRange(Metric metric) {
    final r = PlantProfile.rangeOf(metric);
    return switch (metric) {
      Metric.soilMoisture || Metric.humidity =>
        _percentFirst
            ? '%${r.idealMin.round()}–${r.idealMax.round()}'
            : '${r.idealMin.round()}–${r.idealMax.round()}%',
      Metric.temperature => '${r.idealMin.round()}–${r.idealMax.round()} °C',
      Metric.light => '${number(r.idealMin)}–${number(r.idealMax)} lx',
    };
  }

  String time(DateTime t) => DateFormat.Hm(locale).format(t);
  String timeWithSeconds(DateTime t) => DateFormat.Hms(locale).format(t);
  String dateTime(DateTime t) => DateFormat('d MMM, HH:mm', locale).format(t);
  String weekday(DateTime t) => DateFormat.E(locale).format(t);

  static String relative(AppLocalizations l10n, DateTime then, DateTime now) {
    final diff = now.difference(then);
    if (diff.inMinutes < 1) return l10n.justNow;
    if (diff.inHours < 1) return l10n.minutesAgo(diff.inMinutes);
    if (diff.inDays < 1) return l10n.hoursAgo(diff.inHours);
    return l10n.daysAgo(diff.inDays);
  }
}

extension MetricL10n on Metric {
  String label(AppLocalizations l10n) => switch (this) {
    Metric.soilMoisture => l10n.metricSoilMoisture,
    Metric.temperature => l10n.metricTemperature,
    Metric.light => l10n.metricLight,
    Metric.humidity => l10n.metricHumidity,
  };

  IconData get icon => switch (this) {
    Metric.soilMoisture => Icons.water_drop_outlined,
    Metric.temperature => Icons.thermostat,
    Metric.light => Icons.wb_sunny_outlined,
    Metric.humidity => Icons.cloud_outlined,
  };
}
