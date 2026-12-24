import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../data/pot_scanner.dart';
import '../../../data/phone_pairing.dart';
import '../../../l10n/app_localizations.dart';

final potScannerProvider = Provider<PotScanner Function()>(
  (ref) => PotScanner.new,
);

Future<NearbyPot?> pickPot(
  BuildContext context,
  PotScanner scanner,
  NearbyPot? current,
) async {
  try {
    return await showModalBottomSheet<NearbyPot>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _PotList(scanner, current),
    );
  } finally {
    await scanner.stop();
  }
}

class _PotList extends StatefulWidget {
  const _PotList(this.scanner, this.current);
  final PotScanner scanner;
  final NearbyPot? current;
  @override
  State<_PotList> createState() => _PotListState();
}

class _PotListState extends State<_PotList> {
  bool busy = true, failed = false;
  final devices = <String, NearbyPot>{};
  int generation = 0;
  @override
  void initState() {
    super.initState();
    start();
  }

  void start() {
    final epoch = ++generation;
    busy = true;
    failed = false;
    devices.clear();
    final current = widget.current;
    if (current != null) devices[current.id] = current;
    unawaited(
      widget.scanner.scan(
        (results) {
          if (!mounted || epoch != generation || !busy) return;
          setState(() {
            for (final item in results) {
              devices[item.id] = item;
            }
          });
        },
        (error) {
          if (!mounted || epoch != generation || !busy) return;
          setState(() {
            busy = false;
            failed = error;
          });
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.56,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 8, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(l.bleNearby, style: theme.textTheme.titleLarge),
                  ),
                  IconButton(
                    tooltip: l.cancel,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            if (busy) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
                children: [
                  if (devices.isEmpty || failed)
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        failed
                            ? l.bleConnectionFailed
                            : busy
                            ? l.bleScanning
                            : l.bleEmpty,
                      ),
                    ),
                  for (final pot in devices.values)
                    ListTile(
                      key: ValueKey(pot.id),
                      leading: CircleAvatar(
                        backgroundColor: theme.colorScheme.primaryContainer,
                        child: const Icon(Icons.bluetooth_rounded),
                      ),
                      title: Text(
                        pot.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(pot.id, style: theme.textTheme.bodySmall),
                      trailing: Text(
                        pot.id == widget.current?.id
                            ? l.uiConnected
                            : '${pot.rssi} dBm',
                      ),
                      onTap: () => Navigator.pop(context, pot),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.refresh),
                label: Text(busy ? l.bleScanning : l.bleRetry),
                onPressed: busy
                    ? null
                    : () async {
                        setState(() => busy = true);
                        await widget.scanner.stop();
                        if (mounted) setState(start);
                      },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<String?> scanLabel(BuildContext context, bool rejected) => Navigator.of(
  context,
).push<String>(MaterialPageRoute(builder: (_) => _LabelScanner(rejected)));

class _LabelScanner extends StatefulWidget {
  const _LabelScanner(this.rejected);
  final bool rejected;
  @override
  State<_LabelScanner> createState() => _LabelScannerState();
}

class _LabelScannerState extends State<_LabelScanner> {
  bool complete = false;
  late bool invalid = widget.rejected;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.qrTitle)),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                invalid ? l.qrWrong : l.qrHelp,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Expanded(
              child: MobileScanner(
                errorBuilder: (_, error) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(l.qrCamera),
                  ),
                ),
                onDetect: (capture) {
                  if (!mounted ||
                      complete ||
                      ModalRoute.of(context)?.isCurrent != true) {
                    return;
                  }
                  for (final code in capture.barcodes) {
                    final value = code.rawValue?.trim() ?? '';
                    if (code.format == BarcodeFormat.qrCode &&
                        PhonePairing.isLabel(value)) {
                      complete = true;
                      Navigator.pop(context, value);
                      return;
                    }
                  }
                  if (!invalid) setState(() => invalid = true);
                },
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l.cancel),
            ),
          ],
        ),
      ),
    );
  }
}
