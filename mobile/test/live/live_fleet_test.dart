// Runs the app's fleet sync against a real QaliFleet server (`server/`): a
// driver's phone and an office phone share records through it. Skipped unless
// QALI_LIVE_URL and the two codes are set. On the office pages:
//
//   Fleet setup: a truck driven by QALI_LIVE_DRIVER (PIN 4821), with a
//     "Third-party insurance (DMVIC)" document;
//   Phones & PINs: PIN 4822 for QALI_LIVE_OFFICE, someone who approves
//     renewals (Admin, Fleet Manager, Operations Manager, Managing Director);
//     and two company phones, for the two codes.
//
//   QALI_LIVE_URL=http://localhost:3100 QALI_LIVE_DRIVER_CODE=... QALI_LIVE_OFFICE_CODE=... \
//   QALI_LIVE_DRIVER=<driver name> QALI_LIVE_OFFICE=<approver name> flutter test test/live/live_fleet_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qalifleet/app/config.dart';
import 'package:qalifleet/core/auth/auth_api.dart';
import 'package:qalifleet/core/device/device_details.dart';
import 'package:qalifleet/fleet/fleet_api.dart';
import 'package:qalifleet/fleet/fleet_data.dart';
import 'package:qalifleet/fleet/fleet_events.dart';

void main() {
  final env = Platform.environment;
  final url = env['QALI_LIVE_URL'];
  final ready =
      url != null &&
      env['QALI_LIVE_DRIVER_CODE'] != null &&
      env['QALI_LIVE_OFFICE_CODE'] != null;
  const phone = DeviceDetails(
    platform: 'android',
    model: 'Live test',
    appVersion: '0.0.0+0',
  );

  test(
    'a driver sends a renewal, the office approves it, the driver sees it',
    () async {
      final root = AppConfig(flavor: 'dev', apiBaseUrl: url!).mobileApiRoot;
      final auth = DioAuthApi(createMobileDio(root));
      final fleet = DioFleetApi(createMobileDio(root));

      Future<String> signIn(String code, String name, String pin) async {
        final device = await auth.enrol(code, phone);
        final people = await auth.drivers(device.secret);
        final me = people.drivers.firstWhere((d) => d.name == name);
        final grant = await auth.signInWithPin(
          deviceSecret: device.secret,
          userId: me.id,
          pin: pin,
          appVersion: '',
        );
        return grant.accessToken;
      }

      final driverName = env['QALI_LIVE_DRIVER'] ?? 'John Banda';
      final officeName = env['QALI_LIVE_OFFICE'] ?? 'Grace Wanjiru';
      final driver = await signIn(
        env['QALI_LIVE_DRIVER_CODE']!,
        driverName,
        '4821',
      );
      final office = await signIn(
        env['QALI_LIVE_OFFICE_CODE']!,
        officeName,
        '4822',
      );

      // The driver's phone: setup, then what it already has.
      Future<(Json, int, FleetRights)> load(String token) async {
        final first = await fleet.pull(token, after: 0, setupVersion: 0);
        expect(first.setup, isNotNull, reason: 'load the fleet setup first');
        final events = [...first.events];
        var last = first.last;
        var more = first.more;
        while (more) {
          final p = await fleet.pull(
            token,
            after: last,
            setupVersion: first.setupVersion,
          );
          events.addAll(p.events);
          last = p.last;
          more = p.more;
        }
        return (replayFleet(first.setup!, events), last, first.rights);
      }

      final (s0, _, driverRights) = await load(driver);
      expect(driverRights.approveRenewals, isFalse);
      final d0 = FleetData(s0);
      final v = d0.myVehicle(driverName)!;
      final insurance = d0.allMandatories().firstWhere(
        (m) => m['owner'] == v.id && m['item'] == insuranceItem,
      );

      final renewal = FleetEvent(
        id: newEventId(),
        kind: 'entry',
        occurredAt: DateTime.now().toUtc(),
        payload: {
          'type': 'renewal',
          'vehicle': v.id,
          'data': {
            'mandId': insurance['id'],
            'item': insuranceItem,
            'starts': '2028-07-01',
            'ends': '2029-06-30',
            'ref': 'LIVE-${DateTime.now().millisecondsSinceEpoch}',
            'fileName': 'scan.jpg',
            'fileData': '/phone/scan.jpg',
          },
        },
        userName: driverName,
      );
      final sent = await fleet.push(driver, [renewal]);
      expect(sent.accepted, [renewal.id]);

      // A driver cannot approve it.
      final cheat = FleetEvent(
        id: newEventId(),
        kind: 'renewal_approve',
        occurredAt: DateTime.now().toUtc(),
        payload: {'id': '${renewal.id}-0'},
        userName: driverName,
      );
      expect((await fleet.push(driver, [cheat])).refused.keys, [cheat.id]);

      // The office phone sees it, sent by the driver, and approves it.
      final (s1, _, officeRights) = await load(office);
      expect(officeRights.approveRenewals, isTrue);
      final pending = FleetData(s1)
          .pendingRenewals()
          .where((r) => r['id'] == '${renewal.id}-0')
          .toList();
      expect(pending, hasLength(1));
      expect(pending.single['submittedBy'], driverName);
      final approve = FleetEvent(
        id: newEventId(),
        kind: 'renewal_approve',
        occurredAt: DateTime.now().toUtc(),
        payload: {'id': pending.single['id']},
        userName: officeName,
      );
      expect((await fleet.push(office, [approve])).accepted, [approve.id]);

      // Back on the driver's phone.
      final (s2, _, _) = await load(driver);
      final d2 = FleetData(s2);
      expect(
        d2.pendingRenewals().where((r) => r['id'] == '${renewal.id}-0'),
        isEmpty,
      );
      expect(
        d2
            .allMandatories()
            .where((m) => m['owner'] == v.id && m['item'] == insuranceItem)
            .single['expires'],
        '2029-06-30',
      );
    },
    skip: ready ? false : 'set QALI_LIVE_URL and the two codes',
  );
}
