import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/api/error_text.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_state.dart';
import '../../core/auth/models.dart';
import '../../core/widgets/common.dart';

/// On a shared phone: who is driving? Lists the company's drivers who have a
/// PIN. Tapping a name asks for the PIN.
final driverListProvider = FutureProvider.autoDispose<DriverList>(
  (ref) => ref.read(authControllerProvider.notifier).loadDrivers(),
);

class DriversScreen extends ConsumerStatefulWidget {
  const DriversScreen({super.key});

  @override
  ConsumerState<DriversScreen> createState() => _DriversScreenState();
}

class _DriversScreenState extends ConsumerState<DriversScreen> {
  String _filter = '';

  Future<void> _confirmForget() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this phone?'),
        content: const Text(
          'Drivers will not be able to sign in on it until the office gives a new code. '
          'Only do this if the office asked you to.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (yes == true) {
      await ref.read(authControllerProvider.notifier).forgetDevice();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final device = auth is SignedOut ? auth.device : null;
    final notice = auth is SignedOut ? auth.notice : null;
    final list = ref.watch(driverListProvider);

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Wordmark(size: 22),
        actions: [
          PopupMenuButton<String>(
            onSelected: (_) => _confirmForget(),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'forget', child: Text('Remove this phone')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.refresh(driverListProvider.future),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
            children: [
              Text(
                'Who is signing in?',
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                [
                  device?.company.name,
                  device?.label,
                ].where((s) => s != null && s.isNotEmpty).join(' · '),
                style: const TextStyle(color: Brand.muted),
              ),
              const SizedBox(height: 20),
              if (notice != null) MessageBox(notice, isError: false),
              ...list.when(
                loading: () => const [
                  Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ],
                error: (e, _) => [
                  MessageBox(errorText(e)),
                  OutlinedButton(
                    onPressed: () => ref.invalidate(driverListProvider),
                    child: const Text('Try again'),
                  ),
                ],
                data: (data) => _drivers(data.drivers),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _drivers(List<Driver> drivers) {
    if (drivers.isEmpty) {
      return const [
        MessageBox(
          'No drivers have a PIN yet. Ask the office to set PINs on Phones & PINs.',
          isError: false,
        ),
      ];
    }
    final shown = _filter.isEmpty
        ? drivers
        : drivers
              .where(
                (d) => d.name.toLowerCase().contains(_filter.toLowerCase()),
              )
              .toList();
    return [
      if (drivers.length > 8) ...[
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Find your name',
          ),
          onChanged: (v) => setState(() => _filter = v.trim()),
        ),
        const SizedBox(height: 12),
      ],
      Card(
        child: Column(
          children: [
            for (var i = 0; i < shown.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: Brand.black,
                  foregroundColor: Brand.mustard,
                  child: Text(_initials(shown[i].name)),
                ),
                title: Text(
                  shown[i].name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/drivers/pin', extra: shown[i]),
              ),
            ],
          ],
        ),
      ),
    ];
  }
}

String _initials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  final first = parts.first[0];
  final last = parts.length > 1 ? parts.last[0] : '';
  return (first + last).toUpperCase();
}
