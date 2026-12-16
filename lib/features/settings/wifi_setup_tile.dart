import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/esp32_smart_pot_repository.dart';
import '../../data/wifi_setup.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/providers.dart';

class WifiSetupTile extends ConsumerWidget {
  const WifiSetupTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final repo = ref.watch(repositoryProvider);
    if (repo is! Esp32SmartPotRepository ||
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

class _SetupDialog extends StatefulWidget {
  const _SetupDialog(this.repo);
  final Esp32SmartPotRepository repo;
  @override
  State<_SetupDialog> createState() => _SetupDialogState();
}

class _SetupDialogState extends State<_SetupDialog> {
  final owner = TextEditingController(),
      network = TextEditingController(),
      password = TextEditingController();
  bool busy = false;
  WifiResult? result;

  @override
  void dispose() {
    owner.dispose();
    network.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    if (!WifiSetup.valid(owner.text, network.text, password.text)) {
      setState(() => result = WifiResult.invalid);
      return;
    }
    setState(() {
      busy = true;
      result = null;
    });
    final answer = await widget.repo.configureNetwork(
      owner.text,
      network.text,
      password.text,
    );
    if (!mounted) return;
    password.clear();
    if (answer == WifiResult.saved) owner.clear();
    setState(() {
      busy = false;
      result = answer;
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
      null => busy ? l.wifiTrying : l.wifiHelp,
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
            if (!saved) ...[
              field(owner, l.wifiOwner, hide: true),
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
