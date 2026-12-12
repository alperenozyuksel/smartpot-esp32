import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/esp32_smart_pot_repository.dart';
import '../../../providers/providers.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/pot_text.dart';

class ConnectionCard extends ConsumerWidget {
  const ConnectionCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final repo = ref.watch(repositoryProvider);
    if (repo is! Esp32SmartPotRepository) return const SizedBox.shrink();
    final state = ref.watch(connectionProvider).asData?.value ?? repo.state;
    final theme = Theme.of(context);
    final hasError = switch (state.status) {
      PotStatus.connectionFailed ||
      PotStatus.dataError ||
      PotStatus.invalidPacket ||
      PotStatus.invalidValues => true,
      _ => false,
    };
    final label = state.busy
        ? l10n.uiConnecting
        : state.live
        ? l10n.uiConnected
        : state.status == PotStatus.stale
        ? l10n.uiStale
        : hasError
        ? l10n.uiConnectionIssue
        : l10n.uiDisconnected;
    final color = state.live
        ? theme.colorScheme.primary
        : hasError || state.status == PotStatus.stale
        ? theme.colorScheme.error
        : theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Tooltip(
              message: hasError ? PotText.connection(l10n, state) : label,
              child: Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(color: color),
              ),
            ),
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size(120, 44),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            ),
            onPressed: state.busy
                ? null
                : () => state.live ? repo.disconnect() : repo.connect(),
            icon: state.busy
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    state.live ? Icons.link_off_rounded : Icons.link_rounded,
                    size: 18,
                  ),
            label: Text(state.live ? l10n.uiDisconnect : l10n.uiConnect),
          ),
        ],
      ),
    );
  }
}
