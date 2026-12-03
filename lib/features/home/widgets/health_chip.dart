import 'package:material_ui/material_ui.dart';

import '../../../core/plant_profile.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';

class HealthChip extends StatelessWidget {
  const HealthChip({super.key, required this.health});

  final PlantHealth health;

  static String label(AppLocalizations l10n, PlantHealth health) =>
      switch (health) {
        PlantHealth.healthy => l10n.healthHealthy,
        PlantHealth.needsWater => l10n.healthNeedsWater,
        PlantHealth.attention => l10n.healthAttention,
      };

  static String message(AppLocalizations l10n, PlantHealth health) =>
      switch (health) {
        PlantHealth.healthy => l10n.healthHealthyMsg,
        PlantHealth.needsWater => l10n.healthNeedsWaterMsg,
        PlantHealth.attention => l10n.healthAttentionMsg,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final color = StatusColors.forHealth(health);
    final icon = switch (health) {
      PlantHealth.healthy => Icons.favorite,
      PlantHealth.needsWater => Icons.water_drop,
      PlantHealth.attention => Icons.warning_amber_rounded,
    };
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            label(l10n, health),
            style: TextStyle(color: color, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
