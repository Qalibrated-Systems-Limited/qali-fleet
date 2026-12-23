import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/pin_pad.dart';
import 'fleet_store.dart';
import 'ui.dart';

/// The first screen, as in the prototype: who is signing in, office or driver.
class StartScreen extends ConsumerWidget {
  const StartScreen({super.key});

  Future<void> _reset(BuildContext context, WidgetRef ref) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Start again with the sample data?'),
        content: const Text('Everything entered on this phone is deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Start again'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    await ref.read(fleetProvider.notifier).reset();
    if (context.mounted) toast(context, 'Sample data restored');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: Fx.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Image.asset(
                'assets/images/qalifleet_logo.png',
                width: 260,
              ),
            ),
            const SizedBox(height: 10),
            const Muted('Qalibrated Systems (sample)', size: 14),
            const SizedBox(height: 18),
            const Muted('Who is signing in?', size: 14),
            const SizedBox(height: 8),
            _StartButton(
              label: 'Office',
              dark: true,
              onTap: () => context.go('/fleet/sign-in/office'),
            ),
            const SizedBox(height: 12),
            _StartButton(
              label: 'Driver',
              onTap: () => context.go('/fleet/sign-in/drivers'),
            ),
            const SizedBox(height: 28),
            const Divider(color: Fx.line),
            TextButton(
              onPressed: () => context.go('/welcome'),
              child: const Text(
                'Connect this phone to the QaliFleet server',
                style: TextStyle(color: Fx.brand),
              ),
            ),
            TextButton(
              onPressed: () => _reset(context, ref),
              child: const Text(
                'Start again with the sample data',
                style: TextStyle(color: Fx.muted),
              ),
            ),
            const SizedBox(height: 24),
            const Align(alignment: Alignment.centerRight, child: PoweredBy()),
          ],
        ),
      ),
    );
  }
}

class _StartButton extends StatelessWidget {
  const _StartButton({
    required this.label,
    required this.onTap,
    this.dark = false,
  });
  final String label;
  final VoidCallback onTap;
  final bool dark;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: 60,
    child: dark
        ? FilledButton(
            onPressed: onTap,
            style: FilledButton.styleFrom(
              backgroundColor: Fx.brand,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              textStyle: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Text(label),
          )
        : OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Fx.brand,
              side: const BorderSide(color: Fx.brand, width: 2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              textStyle: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Text(label),
          ),
  );
}

class _SignInFrame extends StatelessWidget {
  const _SignInFrame({
    required this.title,
    required this.subtitle,
    required this.children,
    required this.onBack,
  });
  final String title;
  final String subtitle;
  final List<Widget> children;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Fx.bg,
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: Fx.ink,
            ),
          ),
          const SizedBox(height: 4),
          Muted(subtitle),
          const SizedBox(height: 18),
          ...children,
          LinkButton('Back', onPressed: onBack),
        ],
      ),
    ),
  );
}

/// "Driver sign in: tap your name".
class DriverNamesScreen extends ConsumerWidget {
  const DriverNamesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fleet = ref.watch(fleetProvider);
    return _SignInFrame(
      title: 'Driver sign in',
      subtitle: 'Tap your name',
      onBack: () => context.go('/start'),
      children: fleet.when(
        loading: () => const [Center(child: CircularProgressIndicator())],
        error: (e, _) => [ErrBox('Could not open the records: $e')],
        data: (d) => [
          for (final name in d.signInNames())
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _StartButton(
                label: name,
                onTap: () => context.go('/fleet/sign-in/pin', extra: name),
              ),
            ),
        ],
      ),
    );
  }
}

class DriverPinScreen extends ConsumerStatefulWidget {
  const DriverPinScreen({super.key, required this.name});
  final String name;

  @override
  ConsumerState<DriverPinScreen> createState() => _DriverPinState();
}

class _DriverPinState extends ConsumerState<DriverPinScreen> {
  String _pin = '';
  String? _error;

  Future<void> _submit() async {
    final d = await ref.read(fleetProvider.future);
    if (!d.checkPin(widget.name, _pin)) {
      setState(() {
        _pin = '';
        _error = 'That PIN is not right. Try again.';
      });
      return;
    }
    ref.read(fleetUserProvider.notifier).signIn(DriverUser(widget.name));
  }

  @override
  Widget build(BuildContext context) => _SignInFrame(
    title: widget.name,
    subtitle: 'Enter your PIN',
    onBack: () => context.go('/fleet/sign-in/drivers'),
    children: [
      if (_error != null) ErrBox(_error!),
      const SizedBox(height: 16),
      PinPad(
        length: _pin.length,
        onDigit: (x) => setState(() => _pin += x),
        onDelete: () => setState(
          () => _pin = _pin.isEmpty ? '' : _pin.substring(0, _pin.length - 1),
        ),
      ),
      MainButton('Sign in', onPressed: _pin.length >= 4 ? _submit : null),
    ],
  );
}

/// "Office sign in": username and password.
class OfficeSignInScreen extends ConsumerStatefulWidget {
  const OfficeSignInScreen({super.key});

  @override
  ConsumerState<OfficeSignInScreen> createState() => _OfficeSignInState();
}

class _OfficeSignInState extends ConsumerState<OfficeSignInScreen> {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final d = await ref.read(fleetProvider.future);
    final u = d.officeUser(_user.text, _pass.text);
    if (u == null) {
      setState(
        () => _error = 'That username or password is not right. Try again.',
      );
      return;
    }
    ref.read(fleetUserProvider.notifier).signIn(OfficeUser(u));
  }

  @override
  Widget build(BuildContext context) => _SignInFrame(
    title: 'Office sign in',
    subtitle: 'Enter your username and password',
    onBack: () => context.go('/start'),
    children: [
      TextField(
        controller: _user,
        autocorrect: false,
        textInputAction: TextInputAction.next,
        style: const TextStyle(fontSize: 20),
        decoration: fieldDecoration(hint: 'Username'),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _pass,
        obscureText: true,
        style: const TextStyle(fontSize: 20),
        decoration: fieldDecoration(hint: 'Password'),
        onSubmitted: (_) => _submit(),
      ),
      if (_error != null) ErrBox(_error!),
      MainButton('Sign in', onPressed: _submit),
    ],
  );
}
