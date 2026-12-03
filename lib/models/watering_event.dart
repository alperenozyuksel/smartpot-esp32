enum WateringSource { manual, auto }

class WateringEvent {
  const WateringEvent({
    required this.time,
    required this.source,
    required this.moistureBefore,
    required this.moistureAfter,
  });

  final DateTime time;
  final WateringSource source;
  final double moistureBefore;
  final double moistureAfter;
}
