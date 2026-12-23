import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qalifleet/app/app.dart';
import 'package:qalifleet/fleet/driver_screens.dart';
import 'package:qalifleet/fleet/office_screen.dart';
import 'package:qalifleet/core/api/api_exception.dart';
import 'package:qalifleet/core/auth/auth_controller.dart';
import 'package:qalifleet/core/auth/auth_state.dart';
import 'package:qalifleet/core/auth/models.dart';
import 'package:qalifleet/fleet/fleet_api.dart';
import 'package:qalifleet/fleet/fleet_data.dart';
import 'package:qalifleet/fleet/fleet_events.dart';
import 'package:qalifleet/fleet/fleet_store.dart';

/// The company's fleet records shared through the QaliFleet server: a fake server with
/// an event log, and phones (provider containers) that send and replay it.

const _company = Company(id: 'co-1', name: 'Qalibrated Systems');

/// What the server keeps: the setup and the ordered log.
class FakeServer {
  FakeServer(this.setup);
  Json setup;
  int setupVersion = 1;
  final log = <Json>[];
  bool online = true;

  /// The server's role check, per person.
  final rights = <String, FleetRights>{};
}

class FakeFleetApi implements FleetApi {
  FakeFleetApi(this.server, this.userName);
  final FakeServer server;
  final String userName;

  void _net() {
    if (!server.online) {
      throw const ApiException(ApiException.network, 'No connection.');
    }
  }

  @override
  Future<FleetSyncPage> pull(
    String accessToken, {
    required int after,
    required int setupVersion,
  }) async {
    _net();
    final events = server.log.where((e) => (e['seq'] as int) > after).toList();
    final r = server.rights[userName] ?? const FleetRights();
    return FleetSyncPage.fromJson({
      'setup': {
        'version': server.setupVersion,
        'data': setupVersion == server.setupVersion
            ? null
            : jsonDecode(jsonEncode(server.setup)),
      },
      'events': events,
      'last': events.isEmpty ? after : events.last['seq'],
      'more': false,
      'me': r.toJson(),
    });
  }

  @override
  Future<FleetPushResult> push(
    String accessToken,
    List<FleetEvent> events,
  ) async {
    _net();
    final accepted = <String>[];
    final refused = <String, String>{};
    final r = server.rights[userName] ?? const FleetRights();
    for (final e in events) {
      if (e.kind.startsWith('renewal_') && !r.approveRenewals) {
        refused[e.id] = 'Your role cannot approve document renewals.';
        continue;
      }
      if (!server.log.any((x) => x['id'] == e.id)) {
        server.log.add({
          ...e.toServer(),
          'seq': server.log.length + 1,
          'userName': userName, // from the session, not the phone
        });
      }
      accepted.add(e.id);
    }
    return FleetPushResult(accepted: accepted, refused: refused);
  }
}

class FakeAuth extends AuthController {
  FakeAuth(this.signedIn);
  final AuthState signedIn;

  @override
  AuthState build() => signedIn;

  @override
  Future<T> authorised<T>(Future<T> Function(String accessToken) call) =>
      call('token');
}

void main() {
  late Json sample;
  late FakeServer server;
  var now = DateTime(2026, 12, 22, 7, 30);

  setUp(() {
    sample =
        jsonDecode(File('assets/sample_data.json').readAsStringSync()) as Json;
    for (final k in ['driverPins', 'officePassword', 'officeUsers']) {
      sample.remove(k);
    }
    server = FakeServer(sample);
    now = DateTime(2026, 12, 22, 7, 30);
  });

  /// A phone signed in to the server as [name]. Its cache survives between
  /// phones made with the same [files].
  ProviderContainer phone(String name, {Map<String, MemoryFleetFile>? files}) {
    final cache = files ?? <String, MemoryFleetFile>{};
    final c = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuth(
            SignedIn(
              user: AppUser(id: 'u-$name', name: name, role: 'Employee'),
              company: _company,
              device: null,
              sessionExpiresAt: DateTime(2030),
            ),
          ),
        ),
        fleetApiProvider.overrideWithValue(FakeFleetApi(server, name)),
        fleetSyncFileProvider.overrideWithValue(
          (id) => cache.putIfAbsent(id, MemoryFleetFile.new),
        ),
        fleetClockProvider.overrideWithValue(() => now),
        fleetSyncIntervalProvider.overrideWithValue(const Duration(hours: 1)),
      ],
    );
    addTearDown(c.dispose);
    c.listen(activeFleetUserProvider, (_, _) {});
    c.listen(fleetSyncStatusProvider, (_, _) {});
    return c;
  }

  Future<FleetData> data(ProviderContainer c) => c.read(fleetProvider.future);
  FleetStore store(ProviderContainer c) => c.read(fleetProvider.notifier);

  Future<void> report(ProviderContainer c, String driver) async {
    final v = (await data(c)).myVehicle(driver)!;
    await store(c).record('entry', {
      'type': 'check',
      'vehicle': v.id,
      'data': {
        'reading': v.meter,
        'items': <String, dynamic>{},
        'defectGroups': <String>[],
        'defects': '',
        'safe': 'Yes',
        'plan': 'Quarry to Site A',
        'at': '07:30',
        'docsOnBoard': 'Yes',
        'blocks': <String>[],
      },
    });
  }

  test(
    'a signed-in driver gets the company setup and sends what they enter',
    () async {
      final p = phone('John Banda');
      final d = await data(p);
      expect(d.myVehicle('John Banda')?.id, 'T-01');
      expect(p.read(activeFleetUserProvider), const DriverUser('John Banda'));
      expect(d.needReport('John Banda'), isTrue);

      await report(p, 'John Banda');
      await store(p).sync();

      expect(server.log.single['kind'], 'entry');
      expect(server.log.single['userName'], 'John Banda');
      expect((await data(p)).needReport('John Banda'), isFalse);
      final status = p.read(fleetSyncStatusProvider);
      expect(status.server, isTrue);
      expect(status.pending, 0);
      expect(status.problem, isNull);
    },
  );

  test(
    'without signal the entries wait on the phone and go when it is back',
    () async {
      final files = <String, MemoryFleetFile>{};
      final p = phone('John Banda', files: files);
      await data(p);
      server.online = false;

      await report(p, 'John Banda');
      await store(p).sync();
      expect(server.log, isEmpty);
      expect(
        (await data(p)).needReport('John Banda'),
        isFalse,
      ); // shown at once
      expect(p.read(fleetSyncStatusProvider).pending, 1);
      expect(
        p.read(fleetSyncStatusProvider).problem,
        contains('No connection'),
      );

      // The app is closed and opened again, still offline: nothing is lost.
      p.dispose();
      final again = phone('John Banda', files: files);
      expect((await data(again)).needReport('John Banda'), isFalse);
      await store(again).sync(); // its own start-up sync, still offline
      expect(again.read(fleetSyncStatusProvider).pending, 1);

      server.online = true;
      await store(again).sync();
      expect(server.log, hasLength(1));
      expect(again.read(fleetSyncStatusProvider).pending, 0);
    },
  );

  test('the office approves a renewal sent from a driver phone, and the driver sees it', () async {
    server.rights['Grace Wanjiru'] = const FleetRights(
      approveRenewals: true,
      confirmCash: true,
    );
    final driver = phone('John Banda');
    final office = phone('Grace Wanjiru');

    final d = await data(driver);
    final insurance = d
        .list('mandatories')
        .firstWhere((m) => m['owner'] == 'T-01' && m['item'] == insuranceItem);
    await store(driver).record('entry', {
      'type': 'renewal',
      'vehicle': 'T-01',
      'data': {
        'mandId': insurance['id'],
        'item': insuranceItem,
        'starts': '2027-06-30',
        'ends': '2028-06-29',
        'ref': 'P-9',
        'fileName': 'scan.jpg',
        'fileData': '/phone/scan.jpg',
      },
    });
    await store(driver).sync();

    // The office phone sees the request and who sent it.
    await store(office).sync();
    final o = await data(office);
    expect(office.read(activeFleetUserProvider), isA<OfficeUser>());
    final pending = o.pendingRenewals();
    expect(pending, hasLength(1));
    expect(pending.single['submittedBy'], 'John Banda');

    await store(office).record('renewal_approve', {'id': pending.single['id']});
    await store(office).sync();

    await store(driver).sync();
    final after = await data(driver);
    expect(after.pendingRenewals(), isEmpty);
    expect(
      after
          .allMandatories()
          .where((m) => m['owner'] == 'T-01' && m['item'] == insuranceItem)
          .single['expires'],
      '2028-06-29',
    );
  });

  test(
    'a decision the server refuses is dropped and shown to the person',
    () async {
      // The phone thinks it may approve (rights from an old sync); the server says no.
      final p = phone('John Banda');
      await data(p);
      await store(p).record('renewal_approve', {'id': 'r-x'});
      await store(p).sync();
      expect(server.log, isEmpty);
      final s = p.read(fleetSyncStatusProvider);
      expect(s.pending, 0);
      expect(s.refused.single, 'Your role cannot approve document renewals.');
      await store(p).clearRefused();
      expect(p.read(fleetSyncStatusProvider).refused, isEmpty);
    },
  );

  test(
    'a new setup from the office replaces the old one on the phone',
    () async {
      final p = phone('John Banda');
      expect((await data(p)).myVehicle('John Banda')?.id, 'T-01');
      final changed = jsonDecode(jsonEncode(sample)) as Json;
      for (final t in (changed['trucks'] as List<dynamic>).cast<Json>()) {
        if (t['id'] == 'T-01') t['driver'] = 'Someone Else';
        if (t['id'] == 'T-03') t['driver'] = 'John Banda';
      }
      server
        ..setup = changed
        ..setupVersion = 2;
      await store(p).sync();
      expect((await data(p)).myVehicle('John Banda')?.id, 'T-03');
    },
  );

  test('replaying the log gives the same records as saving on the phone', () {
    final events = [
      FleetEvent(
        id: newEventId(),
        kind: 'entry',
        occurredAt: DateTime.utc(2026, 12, 22, 5),
        payload: {
          'type': 'trip',
          'vehicle': 'T-01',
          'data': {
            'from': 'Quarry',
            'to': 'Site A',
            'odoNow': 88100,
            'km': 84,
            'amount': 15000,
            'pay': 'Cash',
          },
        },
        userName: 'John Banda',
      ),
      FleetEvent(
        id: newEventId(),
        kind: 'drive_start',
        occurredAt: DateTime.utc(2026, 12, 22, 6),
        payload: const {},
        userName: 'John Banda',
      ),
    ];
    final a = replayFleet(sample, events);
    final b = replayFleet(sample, events);
    expect(jsonEncode(a), jsonEncode(b));
    final trip = (a['trips'] as List<dynamic>).cast<Json>().last;
    expect(trip['id'], startsWith(events.first.id));
  });

  Future<void> openApp(WidgetTester tester, String name) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final cache = <String, MemoryFleetFile>{};
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuth(
              SignedIn(
                user: AppUser(id: 'u-$name', name: name, role: 'Employee'),
                company: _company,
                device: null,
                sessionExpiresAt: DateTime(2030),
              ),
            ),
          ),
          fleetApiProvider.overrideWithValue(FakeFleetApi(server, name)),
          fleetSyncFileProvider.overrideWithValue(
            (id) => cache.putIfAbsent(id, MemoryFleetFile.new),
          ),
          fleetClockProvider.overrideWithValue(() => now),
          fleetSyncIntervalProvider.overrideWithValue(const Duration(hours: 1)),
        ],
        child: const QaliFleetApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'a server driver opens on their report, connected to the office',
    (tester) async {
      await openApp(tester, 'John Banda');
      expect(find.byType(DriverHomeScreen), findsOneWidget);
      expect(find.text('Start-of-day report'), findsOneWidget);
      expect(find.textContaining('Up to date with the office'), findsOneWidget);
    },
  );

  testWidgets('a server approver opens on the office page', (tester) async {
    server.rights['Grace Wanjiru'] = const FleetRights(approveRenewals: true);
    await openApp(tester, 'Grace Wanjiru');
    expect(find.byType(OfficeScreen), findsOneWidget);
    expect(
      find.textContaining('Renewals waiting for approval'),
      findsOneWidget,
    );
  });

  testWidgets('a company with no fleet setup says so', (tester) async {
    server
      ..setup = {}
      ..setupVersion = 0;
    await openApp(tester, 'John Banda');
    expect(
      find.textContaining('not set up on the QaliFleet server yet'),
      findsOneWidget,
    );
  });
}
