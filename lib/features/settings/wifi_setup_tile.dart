import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/esp32_smart_pot_repository.dart';
import '../../data/wifi_setup.dart';
import '../../data/phone_pairing.dart';
import '../../data/phone_store.dart';
import '../../data/remote_client.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/providers.dart';

class WifiSetupTile extends ConsumerWidget {
  const WifiSetupTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final repo = ref.watch(repositoryProvider);
    if (!PhoneStore.supported ||
        repo is! Esp32SmartPotRepository ||
        (repo is PcRepository && !repo.remote)) {
      return const SizedBox.shrink();
    }
    final live =
        ref.watch(connectionProvider).asData?.value.live == true &&
        repo is! PcRepository;
    return ListTile(
      leading: const Icon(Icons.wifi_rounded),
      title: Text(l.wifiSetup),
      subtitle: Text(live ? l.wifiHelp : l.wifiNeedBle),
      trailing: const Icon(Icons.chevron_right),
      onTap: live
          ? () => showDialog<void>(
              context: context,
              barrierDismissible: false,
              builder: (_) => _SetupDialog(repo),
            )
          : null,
    );
  }
}

class _SetupDialog extends ConsumerStatefulWidget {
  const _SetupDialog(this.repo);
  final Esp32SmartPotRepository repo;
  @override
  ConsumerState<_SetupDialog> createState() => _SetupDialogState();
}

class _SetupDialogState extends ConsumerState<_SetupDialog> {
  SetupStep step = SetupStep.preparing;
  final network = TextEditingController(), password = TextEditingController();
  bool busy = false;
  WifiResult? result;

  @override
  void dispose() {
    network.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    if (!WifiSetup.validNetwork(network.text, password.text)) {
      setState(() => result = WifiResult.invalid);
      return;
    }
    setState(() {
      busy = true;
      result = null;
    });
    final answer = await widget.repo.pairPhone(network.text, password.text, (
      value,
    ) {
      if (mounted) setState(() => step = value);
    });
    if (!mounted) return;
    password.clear();
    var outcome = answer.result;
    final access = answer.access;
    if (access != null) {
      if (!await verifyPhone(RemoteClient(access))) {
        outcome = WifiResult.cloud;
      } else if (mounted) {
        setState(() => step = SetupStep.saving);
        try {
          await PhoneStore.save(access);
          await widget.repo.disconnect();
          if (!mounted) return;
          ref.read(savedPhoneProvider.notifier).change(access);
          ref.read(remoteModeProvider.notifier).change(access);
        } catch (_) {
          outcome = WifiResult.storage;
        }
      }
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      step = SetupStep.preparing;
      result = outcome;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final saved = result == WifiResult.saved;
    final message = switch (result) {
      WifiResult.saved => l.wifiSaved,
      WifiResult.failed => l.wifiFailed,
      WifiResult.rejected => l.wifiRejected,
      WifiResult.unavailable => l.wifiUnavailable,
      WifiResult.invalid => l.wifiInvalid,
      WifiResult.error => l.wifiError,
      WifiResult.cloud => l.pairCloudError,
      WifiResult.storage => l.pairStoreError,
      null =>
        !busy
            ? l.wifiHelp
            : switch (step) {
                SetupStep.preparing => l.pairStart,
                SetupStep.joining => l.wifiTrying,
                SetupStep.cloud => l.pairCloud,
                SetupStep.saving => l.pairSaving,
              },
    };
    Widget field(TextEditingController c, String title, {bool hide = false}) =>
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: TextField(
            controller: c,
            enabled: !busy,
            obscureText: hide,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: title,
              border: const OutlineInputBorder(),
            ),
          ),
        );
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        title: Text(l.wifiSetup),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy) const LinearProgressIndicator(),
            const SizedBox(height: 8),
            Text(
              message,
              style: TextStyle(
                color: result != null && !saved
                    ? Theme.of(context).colorScheme.error
                    : null,
              ),
            ),
            if (!saved && !busy) ...[
              field(network, l.wifiSsid),
              field(password, l.wifiPassword, hide: true),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: Text(
              saved
                  ? MaterialLocalizations.of(context).okButtonLabel
                  : l.cancel,
            ),
          ),
          if (!saved)
            FilledButton(
              onPressed: busy ? null : submit,
              child: Text(l.wifiJoin),
            ),
        ],
      ),
    );
  }
}

class ForgetPotTile extends ConsumerWidget {
  const ForgetPotTile({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(savedPhoneProvider) == null && !ref.watch(labelSavedProvider)) {
      return const SizedBox.shrink();
    }
    final l = AppLocalizations.of(context);
    return ListTile(
      leading: const Icon(Icons.link_off),
      title: Text(l.pairForget),
      onTap: () async {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(l.pairForget),
            content: Text(l.pairForgetInfo),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(l.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text(MaterialLocalizations.of(c).okButtonLabel),
              ),
            ],
          ),
        );
        if (confirmed != true || !context.mounted) return;
        try {
          await PhoneStore.forget();
          if (!context.mounted) return;
          final repo = ref.read(repositoryProvider);
          if (repo is Esp32SmartPotRepository && repo is! PcRepository) {
            await repo.disconnect();
          }
          if (!context.mounted) return;
          ref.read(labelSavedProvider.notifier).change(false);
          ref.read(savedPhoneProvider.notifier).change(null);
          if (ref.read(remoteModeProvider)?.phoneId != null) {
            ref.read(remoteModeProvider.notifier).change(null);
          }
        } catch (_) {
          if (context.mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(l.pairStoreError)));
          }
        }
      },
    );
  }
}
