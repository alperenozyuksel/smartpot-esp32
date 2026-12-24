import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/esp32_smart_pot_repository.dart';
import '../../../data/remote_client.dart';
import '../../../data/phone_store.dart';
import '../../../providers/providers.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/pot_text.dart';
import '../../settings/wifi_setup_tile.dart';
import 'bluetooth_picker.dart';

class ConnectionCard extends ConsumerWidget {
  const ConnectionCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final repo = ref.watch(repositoryProvider);
    if (repo is! Esp32SmartPotRepository) return const SizedBox.shrink();
    final state = ref.watch(connectionProvider).asData?.value ?? repo.state;
    final theme = Theme.of(context);
    final saved = ref.watch(savedPhoneProvider);
    final remote = repo is PcRepository && repo.remote;
    final canDisconnect = state.live || (remote && repo.polling && !state.busy);
    Future<void> chooseBluetooth() async {
      final selected = await pickPot(
        context,
        ref.read(potScannerProvider)(),
        repo.selectedPot,
      );
      if (selected == null || !context.mounted) return;
      if (repo.selectedPot?.id == selected.id && repo.state.live) return;
      if (remote) {
        await repo.disconnect();
        if (!context.mounted) return;
        ref.read(remoteModeProvider.notifier).change(null);
      }
      final local = ref.read(repositoryProvider);
      if (local is! Esp32SmartPotRepository || local is PcRepository) return;
      await local.connectPot(selected, (wrong) async {
        if (!context.mounted) return null;
        return scanLabel(context, wrong);
      });
      if (context.mounted &&
          local.selectedPot != null &&
          await PhoneStore.hasLabel() &&
          context.mounted) {
        ref.read(labelSavedProvider.notifier).change(true);
      }
    }

    final remoteError = const {
      PotStatus.remoteOffline,
      PotStatus.remoteTime,
      PotStatus.remoteDenied,
    }.contains(state.status);
    final hasError = switch (state.status) {
      PotStatus.remoteOffline ||
      PotStatus.remoteTime ||
      PotStatus.remoteDenied ||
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (repo is! PcRepository || remote) ...[
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  const ButtonSegment(
                    value: false,
                    label: Text('Bluetooth'),
                    icon: Icon(Icons.bluetooth),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text(l10n.internetMode),
                    icon: const Icon(Icons.public),
                  ),
                ],
                selected: {remote},
                emptySelectionAllowed: true,
                onSelectionChanged: state.busy
                    ? null
                    : (value) async {
                        final internet = value.isEmpty ? remote : value.single;
                        if (!internet) {
                          await chooseBluetooth();
                          return;
                        }
                        if (remote) return;
                        final invite =
                            saved ??
                            await showDialog<RemoteInvite>(
                              context: context,
                              builder: (_) => const _InviteDialog(),
                            );
                        if (!context.mounted || invite == null) return;
                        await repo.disconnect();
                        if (context.mounted) {
                          ref.read(remoteModeProvider.notifier).change(invite);
                        }
                      },
              ),
            ),
            if (remote && saved == null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  icon: const Icon(Icons.key_rounded, size: 16),
                  label: Text(l10n.inviteLabel),
                  onPressed: () async {
                    final invite = await showDialog<RemoteInvite>(
                      context: context,
                      builder: (_) => const _InviteDialog(),
                    );
                    if (context.mounted && invite != null) {
                      ref.read(remoteModeProvider.notifier).change(invite);
                    }
                  },
                ),
              ),
          ],
          Row(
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                ),
                onPressed: state.busy
                    ? null
                    : canDisconnect
                    ? repo.disconnect
                    : repo is PcRepository
                    ? repo.connect
                    : chooseBluetooth,
                icon: state.busy
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        canDisconnect
                            ? Icons.link_off_rounded
                            : Icons.link_rounded,
                        size: 18,
                      ),
                label: Text(canDisconnect ? l10n.uiDisconnect : l10n.uiConnect),
              ),
            ],
          ),
          if (!remote && state.live) const WifiSetupTile(),
          if (remoteError)
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                PotText.connection(l10n, state),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _InviteDialog extends StatefulWidget {
  const _InviteDialog();
  @override
  State<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<_InviteDialog> {
  final code = TextEditingController();
  bool invalid = false;
  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  void submit() {
    final invite = RemoteInvite.parse(code.text);
    if (invite == null) {
      setState(() => invalid = true);
      return;
    }
    Navigator.pop(context, invite);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(l.inviteTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l.inviteHelp),
          const SizedBox(height: 16),
          TextField(
            controller: code,
            autocorrect: false,
            enableSuggestions: false,
            obscureText: true,
            autofocus: true,
            onSubmitted: (_) => submit(),
            decoration: InputDecoration(
              labelText: l.inviteLabel,
              errorMaxLines: 3,
              errorText: invalid ? l.inviteInvalid : null,
              border: const OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(onPressed: submit, child: Text(l.uiConnect)),
      ],
    );
  }
}
