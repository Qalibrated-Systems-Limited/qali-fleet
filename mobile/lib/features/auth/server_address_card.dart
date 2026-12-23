import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/server_address.dart';
import '../../app/theme.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_state.dart';
import '../../core/widgets/common.dart';

/// Which QaliFleet server this phone uses, and a way to change it before the
/// phone is set up. The office gives the address.
class ServerAddressCard extends ConsumerWidget {
  const ServerAddressCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final address = ref.watch(serverAddressProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Row(
          children: [
            const Icon(Icons.dns_outlined, color: Brand.muted),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'QaliFleet server',
                    style: TextStyle(color: Brand.muted, fontSize: 12),
                  ),
                  Text(
                    _shown(address),
                    key: const Key('server-address'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const ServerAddressDialog(),
              ),
              child: const Text('Change'),
            ),
          ],
        ),
      ),
    );
  }

  static String _shown(String address) =>
      address.replaceFirst(RegExp(r'^https://'), '');
}

class ServerAddressDialog extends ConsumerStatefulWidget {
  const ServerAddressDialog({super.key});

  @override
  ConsumerState<ServerAddressDialog> createState() =>
      _ServerAddressDialogState();
}

class _ServerAddressDialogState extends ConsumerState<ServerAddressDialog> {
  late final TextEditingController _field = TextEditingController(
    text: ref.read(serverAddressProvider),
  );
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _save(String typed) async {
    final auth = ref.read(authControllerProvider);
    if (auth is SignedIn) {
      setState(
        () => _error = 'Sign out first: the server cannot change while someone is signed in.',
      );
      return;
    }
    final address = normaliseServerAddress(typed);
    if (address == null) {
      setState(
        () => _error = 'Write the address the office gave you, e.g. qalifleet.qalibrated.com.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final check = await ref.read(serverCheckerProvider)(address);
    if (!mounted) return;
    if (check is ServerProblem) {
      setState(() {
        _busy = false;
        _error = check.message;
      });
      return;
    }
    final changed = address != ref.read(serverAddressProvider);
    if (changed && auth is SignedOut && auth.device != null) {
      // The phone's registration belongs to the old server.
      await ref.read(authControllerProvider.notifier).forgetDevice();
    }
    await ref.read(serverAddressProvider.notifier).set(address);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final notifier = ref.read(serverAddressProvider.notifier);
    final auth = ref.watch(authControllerProvider);
    final registered = auth is SignedOut && auth.device != null;
    return AlertDialog(
      title: const Text('QaliFleet server'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) MessageBox(_error!),
            const Text(
              'The address of your company\'s QaliFleet server. The office gives it to you.',
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('server-address-field'),
              controller: _field,
              keyboardType: TextInputType.url,
              autocorrect: false,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'Server address',
                hintText: 'qalifleet.qalibrated.com',
              ),
              onSubmitted: _busy ? null : _save,
            ),
            if (registered) ...[
              const SizedBox(height: 12),
              const Text(
                'This phone is registered with the current server. Changing it forgets that, and the phone is set up again.',
                style: TextStyle(color: Brand.muted, fontSize: 13),
              ),
            ],
            if (!notifier.isDefault) ...[
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _busy
                      ? null
                      : () => _field.text = notifier.buildDefault,
                  child: const Text('Use the default'),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        BusyButton(
          label: 'Check and save',
          busy: _busy,
          onPressed: () => _save(_field.text),
        ),
      ],
    );
  }
}
