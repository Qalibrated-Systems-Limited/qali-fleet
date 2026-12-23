import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'fleet_store.dart';
import 'ui.dart';

/// One line at the top of the driver and office pages: whether this phone's
/// entries have reached the office. Shows nothing for the sample records.
class SyncBanner extends ConsumerWidget {
  const SyncBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(fleetSyncStatusProvider);
    if (!s.server) return const SizedBox.shrink();
    final store = ref.read(fleetProvider.notifier);
    final retry = IconButton(
      tooltip: 'Sync now',
      onPressed: s.syncing ? null : store.sync,
      icon: s.syncing
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.sync, color: Fx.brand),
    );
    final when = s.lastSynced == null
        ? null
        : DateFormat('HH:mm').format(s.lastSynced!);

    final lines = <Widget>[
      for (final r in s.refused)
        ErrBox(r, bold: 'The office did not accept an entry:'),
      if (s.refused.isNotEmpty)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: store.clearRefused,
            child: const Text('OK, hide this'),
          ),
        ),
    ];

    if (s.noSetup && s.problem == null) {
      lines.add(
        const ErrBox(
          "Your company's trucks and machines are not set up on the QaliFleet server yet. "
          'Ask the office to load the fleet setup.',
        ),
      );
    }

    final (Color bg, Color fg, String text) = s.problem != null
        ? (
            Fx.amberBg,
            Fx.amberText,
            '${s.problem}${s.pending > 0 ? ' Waiting to send: ${s.pending}.' : ''}',
          )
        : s.pending > 0
        ? (
            Fx.amberBg,
            Fx.amberText,
            'Sending ${s.pending} ${s.pending == 1 ? 'entry' : 'entries'} to the office…',
          )
        : (
            Fx.okBg,
            Fx.ok,
            when == null
                ? 'Connected to the office.'
                : 'Up to date with the office · $when',
          );

    lines.add(
      Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.only(left: 14),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  color: fg,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            retry,
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: lines,
    );
  }
}
