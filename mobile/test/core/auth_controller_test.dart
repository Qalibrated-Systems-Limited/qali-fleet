import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qalifleet/core/api/api_exception.dart';
import 'package:qalifleet/core/auth/auth_api.dart';
import 'package:qalifleet/core/auth/auth_controller.dart';
import 'package:qalifleet/core/auth/auth_state.dart';
import 'package:qalifleet/core/auth/models.dart';
import 'package:qalifleet/core/auth/session_store.dart';
import 'package:qalifleet/core/device/device_details.dart';

final _now = DateTime.utc(2026, 12, 18, 8);
const _company = Company(
  id: '11111111-1111-1111-1111-111111111111',
  name: 'QSL',
);
const _driver = Driver(id: 'u1', name: 'Jane Wanjiru');

TokenGrant _grant(
  int n, {
  String? deviceSecret,
  Duration access = const Duration(minutes: 15),
}) => TokenGrant(
  accessToken: 'access-$n',
  accessTokenExpiresAt: _now.add(access),
  refreshToken: 'qfr_refresh-$n',
  refreshTokenExpiresAt: _now.add(const Duration(hours: 12)),
  user: const AppUser(id: 'u1', name: 'Jane Wanjiru', role: 'driver'),
  company: _company,
  deviceId: 'dev-1',
  deviceSecret: deviceSecret,
);

const _shared = DeviceRegistration(
  kind: DeviceKind.shared,
  deviceId: 'dev-1',
  secret: 'qfd_shared',
  label: 'Truck KDA 123A',
  company: _company,
);

class FakeAuthApi implements AuthApi {
  final calls = <String>[];
  int _n = 0;
  Future<TokenGrant> Function(String refreshToken)? onRefresh;
  Future<MeResult> Function(String accessToken)? onMe;
  String? lastPasswordSecret;

  TokenGrant next({String? deviceSecret}) =>
      _grant(++_n, deviceSecret: deviceSecret);

  @override
  Future<EnrolResult> enrol(String code, DeviceDetails device) async {
    calls.add('enrol $code');
    return const EnrolResult(
      deviceId: 'dev-1',
      label: 'Truck KDA 123A',
      secret: 'qfd_shared',
      company: _company,
    );
  }

  @override
  Future<DriverList> drivers(String deviceSecret) async {
    calls.add('drivers');
    return const DriverList(
      label: 'Truck KDA 123A',
      company: _company,
      drivers: [_driver],
    );
  }

  @override
  Future<TokenGrant> signInWithPin({
    required String deviceSecret,
    required String userId,
    required String pin,
    required String appVersion,
  }) async {
    calls.add('pin $userId $pin');
    if (pin != '1234') {
      throw const ApiException('INVALID_CREDENTIALS', 'no', status: 401);
    }
    return next();
  }

  @override
  Future<TokenGrant> signInWithPassword({
    required String email,
    required String password,
    String? deviceSecret,
    required DeviceDetails device,
  }) async {
    calls.add('password $email');
    lastPasswordSecret = deviceSecret;
    return next(deviceSecret: deviceSecret == null ? 'qfd_personal' : null);
  }

  @override
  Future<TokenGrant> refresh(String refreshToken) async {
    calls.add('refresh $refreshToken');
    return onRefresh != null ? onRefresh!(refreshToken) : next();
  }

  @override
  Future<MeResult> me(String accessToken) async {
    calls.add('me $accessToken');
    if (onMe != null) return onMe!(accessToken);
    return MeResult(
      user: const AppUser(id: 'u1', name: 'Jane Wanjiru', role: 'driver'),
      company: _company,
      method: 'pin',
      expiresAt: _now.add(const Duration(hours: 12)),
    );
  }

  @override
  Future<void> signOut(String accessToken) async =>
      calls.add('sign-out $accessToken');
}

Future<(ProviderContainer, AuthController)> _start(
  FakeAuthApi api,
  MemorySessionStore store,
) async {
  final container = ProviderContainer(
    overrides: [
      authApiProvider.overrideWithValue(api),
      sessionStoreProvider.overrideWithValue(store),
      clockProvider.overrideWithValue(() => _now),
      deviceDetailsProvider.overrideWithValue(
        () async => const DeviceDetails(
          platform: 'android',
          model: 'Test Phone',
          appVersion: '1.0.0+1',
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  container.listen(authControllerProvider, (_, _) {});
  final controller = container.read(authControllerProvider.notifier);
  await controller.ready;
  return (container, controller);
}

void main() {
  late FakeAuthApi api;
  late MemorySessionStore store;

  setUp(() {
    api = FakeAuthApi();
    store = MemorySessionStore();
  });

  test('a new phone opens signed out with no registration', () async {
    final (c, _) = await _start(api, store);
    final s = c.read(authControllerProvider);
    expect(s, isA<SignedOut>().having((s) => s.device, 'device', isNull));
    expect(api.calls, isEmpty);
  });

  test('enrolling stores the shared registration; a bad code never reaches the server', () async {
    final (c, auth) = await _start(api, store);
    await expectLater(auth.enrol('12345'), throwsA(isA<ApiException>()));
    expect(api.calls, isEmpty);

    await auth.enrol('7k3qd m9x2p');
    expect(api.calls, ['enrol 7K3QD-M9X2P']);
    expect(store.device?.secret, 'qfd_shared');
    expect((c.read(authControllerProvider) as SignedOut).isSharedPhone, isTrue);
  });

  test('a driver signs in with a PIN; a wrong PIN stays signed out', () async {
    store.device = _shared;
    final (c, auth) = await _start(api, store);

    await expectLater(
      auth.signInWithPin(_driver, '0000'),
      throwsA(
        isA<ApiException>().having(
          (e) => e.code,
          'code',
          'INVALID_CREDENTIALS',
        ),
      ),
    );
    expect(c.read(authControllerProvider), isA<SignedOut>());

    await auth.signInWithPin(_driver, '1234');
    final s = c.read(authControllerProvider) as SignedIn;
    expect(s.user.firstName, 'Jane');
    expect(s.isSharedPhone, isTrue);
    expect(store.session?.refreshToken, 'qfr_refresh-1');
  });

  test(
    'at launch a stored session is refreshed and the new refresh token kept',
    () async {
      store
        ..device = _shared
        ..session = StoredSession.fromGrant(_grant(0));
      final (c, _) = await _start(api, store);
      expect(api.calls, ['refresh qfr_refresh-0']);
      expect(
        c.read(authControllerProvider),
        isA<SignedIn>().having((s) => s.offline, 'offline', false),
      );
      expect(store.session?.refreshToken, 'qfr_refresh-1');
    },
  );

  test(
    'at launch with no network the app opens offline and keeps the session',
    () async {
      store
        ..device = _shared
        ..session = StoredSession.fromGrant(_grant(0));
      api.onRefresh = (_) async =>
          throw const ApiException(ApiException.network, 'down');
      final (c, _) = await _start(api, store);
      expect(
        c.read(authControllerProvider),
        isA<SignedIn>().having((s) => s.offline, 'offline', true),
      );
      expect(store.session?.refreshToken, 'qfr_refresh-0');
    },
  );

  test('a session the server ended signs out with a reason, and keeps the phone registered', () async {
    store
      ..device = _shared
      ..session = StoredSession.fromGrant(_grant(0));
    api.onRefresh = (_) async => throw const ApiException(
      'SESSION_ENDED',
      'ended',
      status: 401,
      details: {'reason': 'revoked'},
    );
    final (c, _) = await _start(api, store);
    final s = c.read(authControllerProvider) as SignedOut;
    expect(s.notice, 'You were signed out by the office.');
    expect(s.device, isNotNull);
    expect(store.session, isNull);
  });

  test('a revoked phone forgets its registration', () async {
    store
      ..device = _shared
      ..session = StoredSession.fromGrant(_grant(0));
    api.onRefresh = (_) async => throw const ApiException(
      'SESSION_ENDED',
      'ended',
      status: 401,
      details: {'reason': 'device_revoked'},
    );
    final (c, _) = await _start(api, store);
    expect((c.read(authControllerProvider) as SignedOut).device, isNull);
    expect(store.device, isNull);
  });

  test(
    'an expired access token is refreshed once and the call retried',
    () async {
      store.device = _shared;
      final (_, auth) = await _start(api, store);
      await auth.signInWithPin(_driver, '1234');
      var first = true;
      api.onMe = (token) async {
        if (first) {
          first = false;
          throw const ApiException('TOKEN_EXPIRED', 'expired', status: 401);
        }
        return MeResult(
          user: const AppUser(id: 'u1', name: 'J', role: 'driver'),
          company: _company,
          method: 'pin',
          expiresAt: _now,
        );
      };
      await auth.me();
      expect(api.calls.where((c) => c.startsWith('me ')), [
        'me access-1',
        'me access-2',
      ]);
      expect(api.calls.where((c) => c.startsWith('refresh')), [
        'refresh qfr_refresh-1',
      ]);
    },
  );

  test(
    'calls that need a refresh at the same time share one refresh',
    () async {
      store.device = _shared;
      final (_, auth) = await _start(api, store);
      await auth.signInWithPin(_driver, '1234');
      // Make the token due for refresh.
      final gate = Completer<void>();
      api.onRefresh = (_) async {
        await gate.future;
        return api.next();
      };
      store.session = StoredSession.fromGrant(_grant(1));
      final futures = [
        auth.authorised(
          (t) async => throw const ApiException('TOKEN_EXPIRED', 'x'),
        ),
        auth.authorised(
          (t) async => throw const ApiException('TOKEN_EXPIRED', 'x'),
        ),
      ];
      gate.complete();
      await Future.wait(futures.map((f) => f.then((_) {}, onError: (_) {})));
      expect(api.calls.where((c) => c.startsWith('refresh')).length, 1);
    },
  );

  test(
    'password sign-in registers a personal phone and reuses it next time',
    () async {
      final (c, auth) = await _start(api, store);
      await auth.signInWithPassword(' md@qsl.co.ke ', 'secret1');
      expect(api.lastPasswordSecret, isNull);
      expect(store.device?.kind, DeviceKind.personal);
      expect(store.device?.secret, 'qfd_personal');

      await auth.signOut();
      expect(
        c.read(authControllerProvider),
        isA<SignedOut>().having(
          (s) => s.device?.kind,
          'kind',
          DeviceKind.personal,
        ),
      );
      expect(store.session, isNull);

      await auth.signInWithPassword('md@qsl.co.ke', 'secret1');
      expect(api.lastPasswordSecret, 'qfd_personal');
      expect(api.calls, contains('password md@qsl.co.ke'));
    },
  );

  test(
    'ending a shift signs out on the server and keeps the shared phone',
    () async {
      store.device = _shared;
      final (c, auth) = await _start(api, store);
      await auth.signInWithPin(_driver, '1234');
      await auth.signOut();
      expect(api.calls.last, 'sign-out access-1');
      expect(
        c.read(authControllerProvider),
        isA<SignedOut>().having((s) => s.isSharedPhone, 'shared', true),
      );
    },
  );
}
