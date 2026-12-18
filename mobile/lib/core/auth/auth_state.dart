import 'models.dart';

/// Where the app stands on sign-in. The router reads this to pick the screen.
sealed class AuthState {
  const AuthState();
}

/// Reading secure storage and refreshing the stored session at launch.
class AuthStarting extends AuthState {
  const AuthStarting();
}

/// No session. [device] is set when this phone is registered: a shared phone
/// goes to the driver list, a personal one to the password screen.
class SignedOut extends AuthState {
  const SignedOut({this.device, this.notice});

  final DeviceRegistration? device;

  /// Why the last session ended, when it was not the person's own choice.
  final String? notice;

  bool get isSharedPhone => device?.kind == DeviceKind.shared;
}

class SignedIn extends AuthState {
  const SignedIn({
    required this.user,
    required this.company,
    required this.device,
    required this.sessionExpiresAt,
    this.offline = false,
  });

  final AppUser user;
  final Company company;
  final DeviceRegistration? device;

  /// End of the shift on a shared phone; end of the 30 days on a personal one.
  final DateTime sessionExpiresAt;

  /// Opened from storage without reaching the server. The server checks the
  /// session again on the next call that gets through.
  final bool offline;

  bool get isSharedPhone => device?.kind == DeviceKind.shared;

  SignedIn copyWith({
    DateTime? sessionExpiresAt,
    bool? offline,
    AppUser? user,
    Company? company,
  }) => SignedIn(
    user: user ?? this.user,
    company: company ?? this.company,
    device: device,
    sessionExpiresAt: sessionExpiresAt ?? this.sessionExpiresAt,
    offline: offline ?? this.offline,
  );
}
