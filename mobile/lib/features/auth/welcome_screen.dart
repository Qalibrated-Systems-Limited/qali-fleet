import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_state.dart';
import '../../core/widgets/common.dart';
import 'server_address_card.dart';

/// First launch: is this a company phone or the person's own?
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final notice = auth is SignedOut ? auth.notice : null;
    return SignInFrame(
      title: 'Set up this phone',
      subtitle: 'Connect this phone to your company\'s QaliFleet server.',
      onBack: () => context.go('/start'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (notice != null) MessageBox(notice, isError: false),
          const ServerAddressCard(),
          const SizedBox(height: 16),
          _Choice(
            icon: Icons.local_shipping_outlined,
            title: 'Company phone',
            body:
                'Shared by drivers and operators. Enter the code the office gave you, '
                'then each driver signs in with a PIN.',
            onTap: () => context.go('/enrol'),
          ),
          const SizedBox(height: 12),
          _Choice(
            icon: Icons.person_outline,
            title: 'My own phone',
            body: 'For office staff and managers. Sign in with your QaliFleet email and password.',
            onTap: () => context.go('/password'),
          ),
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.icon,
    required this.title,
    required this.body,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: Brand.mustard.withValues(alpha: 0.2),
              foregroundColor: Brand.black,
              child: Icon(icon),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(body, style: const TextStyle(color: Brand.muted)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Brand.muted),
          ],
        ),
      ),
    ),
  );
}
