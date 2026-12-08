import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/alert_text.dart';
import '../../core/formatters.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/providers.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final fmt = Fmt.of(context);
    final alerts = ref.watch(alertsProvider);
    final notifier = ref.read(alertsProvider.notifier);
    // Relative times use the pot's clock (the latest reading).
    final now = ref.watch(readingProvider).value?.time ?? DateTime.now();

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.notificationsTitle),
        actions: [
          IconButton(
            tooltip: l10n.markAllRead,
            icon: const Icon(Icons.done_all),
            onPressed: alerts.any((a) => !a.read) ? notifier.markAllRead : null,
          ),
          IconButton(
            tooltip: l10n.clearAll,
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: alerts.isEmpty ? null : notifier.clear,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: alerts.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.spa_outlined,
                    size: 56,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.noNotifications,
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              itemCount: alerts.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final a = alerts[i];
                final color = AlertText.color(a.type);
                return Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    onTap: a.read ? null : () => notifier.markRead(a.id),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: color.withValues(alpha: 0.14),
                      foregroundColor: color,
                      child: Icon(AlertText.icon(a.type)),
                    ),
                    title: Text(
                      AlertText.title(l10n, a.type),
                      style: TextStyle(
                        fontWeight: a.read ? FontWeight.w500 : FontWeight.w800,
                      ),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        '${AlertText.body(l10n, fmt, a)}\n'
                        '${Fmt.relative(l10n, a.time, now)}',
                      ),
                    ),
                    isThreeLine: true,
                    trailing: a.read
                        ? null
                        : Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                  ),
                );
              },
            ),
    );
  }
}
