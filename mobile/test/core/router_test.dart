import 'package:flutter_test/flutter_test.dart';
import 'package:qalifleet/app/router.dart';
import 'package:qalifleet/core/auth/auth_state.dart';
import 'package:qalifleet/core/auth/models.dart';
import 'package:qalifleet/fleet/fleet_store.dart';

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

  test('a new phone starts on the office-or-driver screen', () {
    const s = SignedOut();
    expect(authRedirect(s, '/splash'), '/start');
    expect(authRedirect(s, '/welcome'), isNull);
    expect(authRedirect(s, '/enrol'), isNull);
    expect(authRedirect(s, '/password'), isNull);
    expect(authRedirect(s, '/fleet/sign-in/pin'), isNull);
    expect(authRedirect(s, '/drivers'), '/start');
    expect(authRedirect(s, '/fleet/driver'), '/start');
    expect(authRedirect(s, '/fleet/office'), '/start');
  });

  test('a driver signed in on the phone stays in the driver portal', () {
    const s = SignedOut();
    const driver = DriverUser('John Banda');
    expect(authRedirect(s, '/start', fleetUser: driver), '/fleet/driver');
    expect(
      authRedirect(s, '/fleet/driver/form/trip', fleetUser: driver),
      isNull,
    );
    expect(
      authRedirect(s, '/fleet/office', fleetUser: driver),
      '/fleet/driver',
    );
  });

  test('an office user signed in on the phone stays on the office screen', () {
    const s = SignedOut();
    const office = OfficeUser({
      'name': 'Fleet manager',
      'role': 'Fleet manager',
    });
    expect(authRedirect(s, '/start', fleetUser: office), '/fleet/office');
    expect(
      authRedirect(s, '/fleet/driver', fleetUser: office),
      '/fleet/office',
    );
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
    expect(authRedirect(s, '/drivers/pin'), '/fleet/driver');
    expect(authRedirect(s, '/fleet/driver/form/trip'), isNull);
    const office = OfficeUser({
      'name': 'Jane Wanjiru',
      'role': 'Fleet manager',
    });
    expect(
      authRedirect(s, '/fleet/driver', fleetUser: office),
      '/fleet/office',
    );
    expect(authRedirect(s, '/fleet/office', fleetUser: office), isNull);
  });
}
