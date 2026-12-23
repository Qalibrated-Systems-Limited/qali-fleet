// Runs the app's API client against a real QaliFleet server (`server/`).
// Skipped unless QALI_LIVE_URL is set. On the office pages: register a
// company phone (Phones & PINs) for QALI_LIVE_CODE, and give a PIN to the
// person who comes FIRST on that phone's list (QALI_LIVE_PIN). The email and
// password are an office person's:
//
//   QALI_LIVE_URL=http://localhost:3100 QALI_LIVE_CODE=VAMTM-6NA7T \
//   QALI_LIVE_PIN=4821 QALI_LIVE_EMAIL=you@example.test QALI_LIVE_PASSWORD=... \
//   flutter test test/live
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qalifleet/app/config.dart';
import 'package:qalifleet/core/api/api_exception.dart';
import 'package:qalifleet/core/auth/auth_api.dart';
import 'package:qalifleet/core/device/device_details.dart';

void main() {
  final env = Platform.environment;
  final url = env['QALI_LIVE_URL'];
  const phone = DeviceDetails(
    platform: 'android',
    model: 'Live test',
    appVersion: '0.0.0+0',
  );

  group('live QaliFleet server', () {
    late DioAuthApi api;
    setUpAll(() {
      api = DioAuthApi(
        createMobileDio(
          AppConfig(flavor: 'dev', apiBaseUrl: url!).mobileApiRoot,
        ),
      );
    });

    test(
      'shared phone: enrol, list drivers, PIN, me, refresh, sign out',
      () async {
        final enrolled = await api.enrol(env['QALI_LIVE_CODE']!, phone);
        expect(enrolled.secret, startsWith('qfd_'));

        // The code works once.
        await expectLater(
          api.enrol(env['QALI_LIVE_CODE']!, phone),
          throwsA(
            isA<ApiException>().having((e) => e.code, 'code', 'INVALID_CODE'),
          ),
        );

        final list = await api.drivers(enrolled.secret);
        expect(list.drivers, isNotEmpty);
        final driver = list.drivers.first;

        await expectLater(
          api.signInWithPin(
            deviceSecret: enrolled.secret,
            userId: driver.id,
            pin: '000000',
            appVersion: '',
          ),
          throwsA(
            isA<ApiException>().having(
              (e) => e.code,
              'code',
              'INVALID_CREDENTIALS',
            ),
          ),
        );

        final grant = await api.signInWithPin(
          deviceSecret: enrolled.secret,
          userId: driver.id,
          pin: env['QALI_LIVE_PIN']!,
          appVersion: '',
        );
        expect(grant.user.id, driver.id);
        expect(grant.deviceSecret, isNull);

        final me = await api.me(grant.accessToken);
        expect(me.method, 'pin');
        expect(me.company.id, enrolled.company.id);

        final next = await api.refresh(grant.refreshToken);
        expect(next.refreshToken, isNot(grant.refreshToken));
        // A shared-phone session does not slide.
        expect(next.refreshTokenExpiresAt, grant.refreshTokenExpiresAt);

        await api.signOut(next.accessToken);
        await expectLater(
          api.me(next.accessToken),
          throwsA(
            isA<ApiException>().having((e) => e.code, 'code', 'SESSION_ENDED'),
          ),
        );
      },
    );

    test('personal phone: password sign-in registers the phone once', () async {
      final email = env['QALI_LIVE_EMAIL']!;
      final password = env['QALI_LIVE_PASSWORD']!;
      await expectLater(
        api.signInWithPassword(
          email: email,
          password: 'wrong password',
          device: phone,
        ),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'INVALID_CREDENTIALS',
          ),
        ),
      );
      final first = await api.signInWithPassword(
        email: email,
        password: password,
        device: phone,
      );
      expect(first.deviceSecret, startsWith('qfd_'));
      final second = await api.signInWithPassword(
        email: email,
        password: password,
        deviceSecret: first.deviceSecret,
        device: phone,
      );
      expect(second.deviceId, first.deviceId);
      expect(second.deviceSecret, isNull);
      expect((await api.me(second.accessToken)).method, 'password');
    });
  }, skip: url == null ? 'Set QALI_LIVE_URL to run against a server.' : null);
}
