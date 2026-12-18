import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/api/error_text.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_state.dart';
import '../../core/auth/models.dart';
import '../../core/widgets/common.dart';

/// Checks the session with the server each time home opens or is pulled.
final meProvider = FutureProvider.autoDispose<MeResult>(
  (ref) => ref.read(authControllerProvider.notifier).me(),
);

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    if (auth is! SignedIn) return const SizedBox.shrink();
    final me = ref.watch(meProvider);
    final shared = auth.isSharedPhone;

    return Scaffold(
      appBar: AppBar(
        title: const Wordmark(size: 22),
        actions: [
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: () => _signOut(context, ref, shared),
            icon: const Icon(Icons.logout),
            label: Text(shared ? 'End shift' : 'Sign out'),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () =>
              ref.refresh(meProvider.future).then((_) {}, onError: (_) {}),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            children: [
              if (auth.offline || me.hasError)
                MessageBox(
                  me.hasError ? errorText(me.error!) : 'Offline. Your work will be sent when the network is back.',
                  isError: false,
                ),
              _Header(auth: auth),
              const SizedBox(height: 24),
              const Text(
                'WHAT YOU CAN DO',
                style: TextStyle(
                  color: Brand.muted,
                  fontSize: 12,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              _Grid(tiles: shared ? _driverTiles : _officeTiles),
              const SizedBox(height: 16),
              const Text(
                'These open as each part is released. Signing in, shifts and phone registration work now.',
                style: TextStyle(color: Brand.muted, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _signOut(
    BuildContext context,
    WidgetRef ref,
    bool shared,
  ) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(shared ? 'End your shift?' : 'Sign out?'),
        content: Text(
          shared
              ? 'The next driver can then sign in on this phone with their PIN.'
              : 'You will need your password to sign in again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(shared ? 'End shift' : 'Sign out'),
          ),
        ],
      ),
    );
    if (yes == true) await ref.read(authControllerProvider.notifier).signOut();
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.auth});

  final SignedIn auth;

  @override
  Widget build(BuildContext context) {
    final until = DateFormat('EEE d MMM, HH:mm')
        .format(auth.sessionExpiresAt.toLocal());
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Hello, ${auth.user.firstName}',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              '${auth.company.name} · ${_roleLabel(auth.user.role)}',
              style: const TextStyle(color: Brand.muted),
            ),
            const Divider(height: 24),
            Row(
              children: [
                const Icon(Icons.schedule, size: 18, color: Brand.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    auth.isSharedPhone
                        ? 'Shift session ends $until'
                        : 'Signed in until $until',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _roleLabel(String role) {
  if (role.isEmpty) return '';
  final spaced = role.replaceAll(RegExp(r'[_-]'), ' ');
  return spaced[0].toUpperCase() + spaced.substring(1);
}

class _Tile {
  const _Tile(this.icon, this.label);
  final IconData icon;
  final String label;
}

const _driverTiles = [
  _Tile(Icons.fact_check_outlined, 'Start-of-day report'),
  _Tile(Icons.play_circle_outline, 'Start driving'),
  _Tile(Icons.route_outlined, 'Trips'),
  _Tile(Icons.local_gas_station_outlined, 'Fuel'),
  _Tile(Icons.receipt_long_outlined, 'Expenses'),
  _Tile(Icons.description_outlined, 'Documents'),
];

const _officeTiles = [
  _Tile(Icons.approval_outlined, 'Approvals'),
  _Tile(Icons.notifications_none, 'Reminders'),
  _Tile(Icons.autorenew, 'Renewals'),
  _Tile(Icons.event_available_outlined, 'Inspections'),
  _Tile(Icons.gavel_outlined, 'Fines'),
  _Tile(Icons.description_outlined, 'Documents'),
];

class _Grid extends StatelessWidget {
  const _Grid({required this.tiles});

  final List<_Tile> tiles;

  @override
  Widget build(BuildContext context) => GridView.count(
    crossAxisCount: 2,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    mainAxisSpacing: 10,
    crossAxisSpacing: 10,
    childAspectRatio: 1.5,
    children: [
      for (final t in tiles)
        Card(
          child: Opacity(
            opacity: 0.55,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(t.icon, color: Brand.black),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.label,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const Text(
                        'Coming soon',
                        style: TextStyle(color: Brand.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}
