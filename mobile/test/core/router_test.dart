import 'package:flutter_test/flutter_test.dart';
import 'package:qalifleet/app/router.dart';
import 'package:qalifleet/core/auth/auth_state.dart';
import 'package:qalifleet/core/auth/models.dart';

const _company = Company(id: 'c', name: 'QSL');

DeviceRegistration _device(DeviceKind kind) => DeviceRegistration(
  kind: kind,
  deviceId: 'd',
  secret: 's',
  label: 'Phone',
  company: _company,
);

void main() {
  test('starting shows the splash only', () {
    expect(authRedirect(const AuthStarting(), '/home'), '/splash');
    expect(authRedirect(const AuthStarting(), '/splash'), isNull);
  });

  test('a new phone can choose how to set up', () {
    const s = SignedOut();
    expect(authRedirect(s, '/splash'), '/welcome');
    expect(authRedirect(s, '/enrol'), isNull);
    expect(authRedirect(s, '/password'), isNull);
    expect(authRedirect(s, '/drivers'), '/welcome');
  });

  test('a shared phone stays on the driver list and PIN', () {
    final s = SignedOut(device: _device(DeviceKind.shared));
    expect(authRedirect(s, '/welcome'), '/drivers');
    expect(authRedirect(s, '/drivers'), isNull);
    expect(authRedirect(s, '/drivers/pin'), isNull);
    expect(authRedirect(s, '/home'), '/drivers');
  });

  test('a personal phone goes to the password screen', () {
    final s = SignedOut(device: _device(DeviceKind.personal));
    expect(authRedirect(s, '/welcome'), '/password');
    expect(authRedirect(s, '/password'), isNull);
  });

  test('signed in goes home', () {
    final s = SignedIn(
      user: const AppUser(id: 'u', name: 'Jane Wanjiru', role: 'driver'),
      company: _company,
      device: null,
      sessionExpiresAt: DateTime(2030),
    );
    expect(authRedirect(s, '/drivers/pin'), '/home');
    expect(authRedirect(s, '/home'), isNull);
  });
}
