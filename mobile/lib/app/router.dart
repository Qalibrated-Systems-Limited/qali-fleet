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
import '../fleet/driver_screens.dart';
import '../fleet/fleet_store.dart';
import '../fleet/office_screen.dart';
import '../fleet/sign_in_screens.dart';

/// Where each sign-in state may be, and where it is sent otherwise.
/// Kept as a plain function so it can be tested without widgets.
///
/// Two ways in: the server (a registered company phone, or a personal phone
/// signed in with email and password), and the fleet records kept on the
/// phone (driver PIN or office sign-in from the start screen, as in the
/// prototype). A phone registered with the server uses only the server.
String? authRedirect(AuthState auth, String location, {FleetUser? fleetUser}) {
  switch (auth) {
    case AuthStarting():
      return location == '/splash' ? null : '/splash';
    case SignedIn():
      // Signed in to the QaliFleet server: the company's fleet records.
      if (fleetUser is OfficeUser) {
        return location.startsWith('/fleet/office') ? null : '/fleet/office';
      }
      return location.startsWith('/fleet/driver') ? null : '/fleet/driver';
    case SignedOut(:final device):
      if (device?.kind == DeviceKind.shared) {
        return location.startsWith('/drivers') ? null : '/drivers';
      }
      if (device?.kind == DeviceKind.personal) {
        return location == '/password' ? null : '/password';
      }
      switch (fleetUser) {
        case DriverUser():
          return location.startsWith('/fleet/driver') ? null : '/fleet/driver';
        case OfficeUser():
          return location.startsWith('/fleet/office') ? null : '/fleet/office';
        case null:
          const open = ['/start', '/welcome', '/enrol', '/password'];
          if (open.contains(location) ||
              location.startsWith('/fleet/sign-in')) {
            return null;
          }
          return '/start';
      }
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ValueNotifier<AuthState>(ref.read(authControllerProvider));
  final fleetUser = ValueNotifier<FleetUser?>(
    ref.read(activeFleetUserProvider),
  );
  ref.listen(authControllerProvider, (_, next) => auth.value = next);
  ref.listen(activeFleetUserProvider, (_, next) => fleetUser.value = next);
  ref.onDispose(auth.dispose);
  ref.onDispose(fleetUser.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: Listenable.merge([auth, fleetUser]),
    redirect: (context, state) => authRedirect(
      auth.value,
      state.matchedLocation,
      fleetUser: fleetUser.value,
    ),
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
      // The fleet records on the phone, as in the prototype.
      GoRoute(path: '/start', builder: (_, _) => const StartScreen()),
      GoRoute(
        path: '/fleet/sign-in/drivers',
        builder: (_, _) => const DriverNamesScreen(),
      ),
      GoRoute(
        path: '/fleet/sign-in/pin',
        redirect: (_, state) =>
            state.extra is String ? null : '/fleet/sign-in/drivers',
        builder: (_, state) => DriverPinScreen(name: state.extra! as String),
      ),
      GoRoute(
        path: '/fleet/sign-in/office',
        builder: (_, _) => const OfficeSignInScreen(),
      ),
      GoRoute(
        path: '/fleet/driver',
        builder: (_, _) => const DriverHomeScreen(),
        routes: [
          GoRoute(path: 'entries', builder: (_, _) => const MyEntriesScreen()),
          GoRoute(
            path: 'form/:kind',
            builder: (_, state) =>
                EntryFormScreen(kind: state.pathParameters['kind']!),
          ),
          GoRoute(
            path: 'renew',
            builder: (_, _) => const RenewListScreen(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (_, state) => RenewFormScreen(
                  mandId: state.pathParameters['id']!,
                  newItem: state.extra is String
                      ? state.extra! as String
                      : null,
                ),
              ),
            ],
          ),
          GoRoute(
            path: 'book',
            builder: (_, _) => const BookInspectionScreen(),
          ),
          GoRoute(path: 'cash', builder: (_, _) => const CashScreen()),
        ],
      ),
      GoRoute(path: '/fleet/office', builder: (_, _) => const OfficeScreen()),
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
