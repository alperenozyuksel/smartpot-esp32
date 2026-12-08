import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../models/plant.dart';
import '../home/widgets/plant_illustration.dart';

class CareScreen extends StatelessWidget {
  const CareScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    final topics = [
      (Icons.wb_sunny_outlined, l10n.careLightTitle, l10n.careLightBody),
      (Icons.water_drop_outlined, l10n.careWaterTitle, l10n.careWaterBody),
      (Icons.grass, l10n.careSoilTitle, l10n.careSoilBody),
      (Icons.thermostat, l10n.careTempTitle, l10n.careTempBody),
      (Icons.cloud_outlined, l10n.careHumidityTitle, l10n.careHumidityBody),
      (
        Icons.science_outlined,
        l10n.careFertilizerTitle,
        l10n.careFertilizerBody,
      ),
      (Icons.call_split, l10n.carePropagationTitle, l10n.carePropagationBody),
      (Icons.pets, l10n.carePetsTitle, l10n.carePetsBody),
      (Icons.healing_outlined, l10n.careProblemsTitle, l10n.careProblemsBody),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(l10n.careTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const SizedBox(
                        width: 92,
                        height: 92,
                        child: PlantIllustration(animate: false),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.plantDisplayName,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              myPlant.species,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontStyle: FontStyle.italic,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(l10n.careIntro, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 12),
                  _Fact(label: l10n.careFamily, value: myPlant.family),
                  _Fact(label: l10n.careOrigin, value: l10n.careOriginValue),
                  _Fact(
                    label: l10n.careCommonName,
                    value: l10n.plantCommonName,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (final (icon, title, body) in topics)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: Theme(
                  data: theme.copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    leading: CircleAvatar(
                      backgroundColor: theme.colorScheme.primaryContainer,
                      foregroundColor: theme.colorScheme.onPrimaryContainer,
                      child: Icon(icon, size: 20),
                    ),
                    title: Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [Text(body, style: theme.textTheme.bodyMedium)],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
