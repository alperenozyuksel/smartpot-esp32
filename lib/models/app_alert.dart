enum AlertType {
  lowMoisture,
  highMoisture,
  lowTemperature,
  highTemperature,
  lowLight,
  highLight,
  highHumidity,
  wateredManual,
  wateredAuto;

  bool get isWatering => this == wateredManual || this == wateredAuto;

  /// Critical alerts also trigger a system notification.
  bool get isCritical =>
      this == lowMoisture ||
      this == highMoisture ||
      this == lowTemperature ||
      this == highTemperature;
}

class AppAlert {
  const AppAlert({
    required this.id,
    required this.type,
    required this.time,
    required this.value,
    this.read = false,
  });

  final String id;
  final AlertType type;
  final DateTime time;

  /// The sensor value that caused the alert (moisture after watering for
  /// watering alerts).
  final double value;
  final bool read;

  AppAlert copyWith({bool? read}) => AppAlert(
        id: id,
        type: type,
        time: time,
        value: value,
        read: read ?? this.read,
      );
}
