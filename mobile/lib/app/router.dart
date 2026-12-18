import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/auth/auth_controller.dart';
import '../core/auth/auth_state.dart';
import '../core/auth/models.dart';
import '../core/widgets/common.dart';
import '../features/auth/drivers_screen.dart';
import '../features/auth/enrol_screen.dart';
import '../features/auth/password_screen.dart';
import '../features/auth/pin_screen.dart';
import '../features/auth/welcome_screen.dart';
import '../features/home/home_screen.dart';

/// Where each sign-in state may be, and where it is sent otherwise.
/// Kept as a plain function so it can be tested without widgets.
String? authRedirect(AuthState auth, String location) {
  switch (auth) {
    case AuthStarting():
      return location == '/splash' ? null : '/splash';
    case SignedIn():
      return location.startsWith('/home') ? null : '/home';
    case SignedOut(:final device):
      if (device?.kind == DeviceKind.shared) {
        return location.startsWith('/drivers') ? null : '/drivers';
      }
      if (device?.kind == DeviceKind.personal) {
        return location == '/password' ? null : '/password';
      }
      const open = ['/welcome', '/enrol', '/password'];
      return open.contains(location) ? null : '/welcome';
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ValueNotifier<AuthState>(ref.read(authControllerProvider));
  ref.listen(authControllerProvider, (_, next) => auth.value = next);
  ref.onDispose(auth.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: auth,
    redirect: (context, state) =>
        authRedirect(auth.value, state.matchedLocation),
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const _Splash()),
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: '/enrol', builder: (_, _) => const EnrolScreen()),
      GoRoute(path: '/password', builder: (_, _) => const PasswordScreen()),
      GoRoute(
        path: '/drivers',
        builder: (_, _) => const DriversScreen(),
        routes: [
          GoRoute(
            path: 'pin',
            redirect: (_, state) => state.extra is Driver ? null : '/drivers',
            builder: (_, state) => PinScreen(driver: state.extra! as Driver),
          ),
        ],
      ),
      GoRoute(path: '/home', builder: (_, _) => const HomeScreen()),
    ],
  );
});

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) => const Scaffold(
    backgroundColor: Color(0xFF14130F),
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wordmark(size: 36),
          SizedBox(height: 24),
          SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: Color(0xFFEAAB3A),
            ),
          ),
        ],
      ),
    ),
  );
}
