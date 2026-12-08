import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/providers.dart';

class LanguageMenu extends ConsumerWidget {
  const LanguageMenu({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return PopupMenuButton<String>(
      key: const Key('languageMenu'),
      tooltip: l10n.language,
      icon: const Icon(Icons.translate),
      initialValue: ref.watch(settingsProvider).languageCode ?? 'system',
      onSelected: (value) => ref
          .read(settingsProvider.notifier)
          .setLanguage(value == 'system' ? null : value),
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'tr', child: Text('Türkçe')),
        const PopupMenuItem(value: 'en', child: Text('English')),
        PopupMenuItem(value: 'system', child: Text(l10n.languageSystem)),
      ],
    );
  }
}
