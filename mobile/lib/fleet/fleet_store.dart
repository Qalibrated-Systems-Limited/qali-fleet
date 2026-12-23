import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../core/api/api_exception.dart';
import '../core/auth/auth_api.dart';
import '../core/auth/auth_controller.dart';
import '../core/auth/auth_state.dart';
import 'fleet_api.dart';
import 'fleet_data.dart';
import 'fleet_events.dart';

/// Where the fleet records live on the phone: one JSON file in the app's
/// private folder, started from the prototype's sample data.
abstract class FleetFile {
  Future<Json?> read();
  Future<void> write(Json data);
  Future<void> delete();
}

class AppFleetFile implements FleetFile {
  AppFleetFile([this.name = 'fleet_data']);

  final String name;

  Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/$name.json');

  @override
  Future<Json?> read() async {
    final f = await _file();
    if (!await f.exists()) return null;
    try {
      return jsonDecode(await f.readAsString()) as Json;
    } on Object {
      return null; // unreadable: start again from the sample
    }
  }

  @override
  Future<void> write(Json data) async {
    final f = await _file();
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(data), flush: true);
    await tmp.rename(f.path); // whole file or nothing
  }

  @override
  Future<void> delete() async {
    final f = await _file();
    if (await f.exists()) await f.delete();
  }
}

class MemoryFleetFile implements FleetFile {
  Json? data;
  @override
  Future<Json?> read() async =>
      data == null ? null : jsonDecode(jsonEncode(data)) as Json;
  @override
  Future<void> write(Json value) async =>
      data = jsonDecode(jsonEncode(value)) as Json;
  @override
  Future<void> delete() async => data = null;
}

/// The file for the records kept on the phone only (no server).
final fleetFileProvider = Provider<FleetFile>((ref) => AppFleetFile());

/// The file for a company's records synced with the QaliFleet server.
final fleetSyncFileProvider = Provider<FleetFile Function(String companyId)>(
  (ref) =>
      (companyId) => AppFleetFile('fleet_sync_$companyId'),
);

final fleetApiProvider = Provider<FleetApi>(
  (ref) =>
      DioFleetApi(createMobileDio(ref.watch(appConfigProvider).mobileApiRoot)),
);

/// The sample records shipped with the app.
final sampleDataProvider = Provider<Future<Json> Function()>(
  (ref) =>
      () async =>
          jsonDecode(await rootBundle.loadString('assets/sample_data.json'))
              as Json,
);

final fleetClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// How often a signed-in phone checks for the company's new records.
final fleetSyncIntervalProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 45),
);

/// Which records the app shows: the company's (signed in to the server) or
/// the phone's own sample records (null).
final fleetModeProvider = Provider<String?>((ref) {
  final a = ref.watch(authControllerProvider);
  return a is SignedIn ? '${a.company.id}|${a.user.id}' : null;
});

/// Where syncing stands, for the line on the driver and office pages.
class FleetSyncStatus {
  const FleetSyncStatus({
    this.server = false,
    this.pending = 0,
    this.syncing = false,
    this.lastSynced,
    this.problem,
    this.noSetup = false,
    this.refused = const [],
  });

  /// Signed in to the server; false for the phone's own records.
  final bool server;

  /// This person's events not yet stored on the server.
  final int pending;
  final bool syncing;
  final DateTime? lastSynced;

  /// Why the last sync did not finish, in words for the driver.
  final String? problem;

  /// The company has no fleet setup on the server yet.
  final bool noSetup;

  /// What the server would not take, with its reason.
  final List<String> refused;

  FleetSyncStatus copyWith({
    int? pending,
    bool? syncing,
    DateTime? lastSynced,
    String? problem,
    bool clearProblem = false,
    bool? noSetup,
    List<String>? refused,
  }) => FleetSyncStatus(
    server: server,
    pending: pending ?? this.pending,
    syncing: syncing ?? this.syncing,
    lastSynced: lastSynced ?? this.lastSynced,
    problem: clearProblem ? null : (problem ?? this.problem),
    noSetup: noSetup ?? this.noSetup,
    refused: refused ?? this.refused,
  );
}

final fleetSyncStatusProvider =
    NotifierProvider<FleetSyncStatusController, FleetSyncStatus>(
      FleetSyncStatusController.new,
    );

class FleetSyncStatusController extends Notifier<FleetSyncStatus> {
  @override
  FleetSyncStatus build() => const FleetSyncStatus();

  // ignore: use_setters_to_change_properties
  void set(FleetSyncStatus s) => state = s;
}

/// The signed-in person's rights on the server, as the last sync said.
final fleetRightsProvider =
    NotifierProvider<FleetRightsController, FleetRights>(
      FleetRightsController.new,
    );

class FleetRightsController extends Notifier<FleetRights> {
  @override
  FleetRights build() => const FleetRights();

  // ignore: use_setters_to_change_properties
  void set(FleetRights r) => state = r;
}

final fleetProvider = AsyncNotifierProvider<FleetStore, FleetData>(
  FleetStore.new,
);

/// The fleet records, and the one way to change them: [record] an event.
///
/// Without a server session the records are the phone's own, started
/// from the sample data. With one, they are the company's: its setup and
/// event log from the server, cached on the phone so it works without
/// signal, plus this person's events not sent yet (the outbox), sent as soon
/// as there is a connection.
class FleetStore extends AsyncNotifier<FleetData> {
  _Synced? _synced;
  Timer? _timer;
  Future<void>? _syncing;

  DateTime Function() get _clock => ref.read(fleetClockProvider);

  @override
  Future<FleetData> build() async {
    final mode = ref.watch(fleetModeProvider);
    _synced = null;
    _timer?.cancel();
    ref.onDispose(() => _timer?.cancel());
    final status = ref.read(fleetSyncStatusProvider.notifier);

    if (mode == null) {
      unawaited(Future.microtask(() => status.set(const FleetSyncStatus())));
      final saved = await ref.read(fleetFileProvider).read();
      final s = saved ?? await ref.read(sampleDataProvider)();
      return FleetData(s, clock: _clock);
    }

    final auth = ref.read(authControllerProvider) as SignedIn;
    final file = ref.read(fleetSyncFileProvider)(auth.company.id);
    final synced = _Synced.fromJson(await file.read(), auth.user.id, file);
    _synced = synced;
    unawaited(
      Future.microtask(() {
        ref.read(fleetRightsProvider.notifier).set(synced.rights);
        _publishStatus();
      }),
    );
    _timer = Timer.periodic(
      ref.read(fleetSyncIntervalProvider),
      (_) => unawaited(sync()),
    );
    if (synced.setupVersion == 0) {
      // Nothing on this phone yet: wait for the first sync.
      await _syncNow();
    } else {
      unawaited(Future.microtask(sync));
    }
    return _view();
  }

  FleetData _view() {
    final x = _synced!;
    return FleetData(replayFleet(x.confirmed, x.outbox), clock: _clock);
  }

  /// Records what someone did, as the person signed in now.
  Future<void> record(String kind, Json payload) async {
    final d = await future;
    final actor = fleetUserFor(
      ref.read(authControllerProvider),
      local: ref.read(fleetUserProvider),
      data: d,
      rights: ref.read(fleetRightsProvider),
    );
    final e = FleetEvent(
      id: newEventId(),
      kind: kind,
      occurredAt: _clock().toUtc(),
      payload: jsonDecode(jsonEncode(payload)) as Json,
      userName: switch (actor) {
        DriverUser(:final name) => name,
        OfficeUser(:final name) => name,
        null => '',
      },
      actorRole: actor is OfficeUser ? actor.role : '',
    );
    final x = _synced;
    if (x == null) {
      applyFleetEvent(d.s, e);
      await ref.read(fleetFileProvider).write(d.s);
      state = AsyncData(FleetData(d.s, clock: _clock));
      return;
    }
    x.outbox.add(e);
    await x.save();
    state = AsyncData(_view());
    _publishStatus();
    unawaited(sync());
  }

  /// Sends this person's unsent events and fetches the company's new ones.
  /// Safe to call at any time; overlapping calls share one sync.
  Future<void> sync() =>
      _syncing ??= _syncNow().whenComplete(() => _syncing = null);

  Future<void> _syncNow() async {
    final x = _synced;
    if (x == null) return;
    final status = ref.read(fleetSyncStatusProvider.notifier);
    status.set(ref.read(fleetSyncStatusProvider).copyWith(syncing: true));
    final auth = ref.read(authControllerProvider.notifier);
    final api = ref.read(fleetApiProvider);
    String? problem;
    try {
      // Send first, so what this phone did is in the log it fetches.
      while (x.outbox.isNotEmpty) {
        final batch = x.outbox.take(100).toList();
        final result = await auth.authorised((t) => api.push(t, batch));
        final done = {...result.accepted, ...result.refused.keys};
        x.outbox.removeWhere((e) => done.contains(e.id));
        for (final r in result.refused.values) {
          x.refused.add(r);
        }
        await x.save();
        if (done.isEmpty) break; // nothing moved: do not loop forever
      }
      var more = true;
      while (more) {
        final page = await auth.authorised(
          (t) => api.pull(t, after: x.last, setupVersion: x.setupVersion),
        );
        x.rights = page.rights;
        x.applyPage(page);
        more = page.more;
      }
      x.lastSynced = _clock();
      await x.save();
      if (_synced == x) {
        ref.read(fleetRightsProvider.notifier).set(x.rights);
        state = AsyncData(_view());
      }
    } on ApiException catch (e) {
      problem = e.code == ApiException.network
          ? 'No connection. Entries are kept on this phone and sent when there is signal.'
          : e.message;
    } on Object catch (e) {
      problem = 'Could not sync: $e';
    }
    if (_synced == x) _publishStatus(problem: problem);
  }

  void _publishStatus({String? problem}) {
    final x = _synced;
    if (x == null) return;
    ref
        .read(fleetSyncStatusProvider.notifier)
        .set(
          FleetSyncStatus(
            server: true,
            pending: x.outbox.length,
            lastSynced: x.lastSynced,
            problem: problem,
            noSetup: x.setupVersion == 0,
            refused: List.unmodifiable(x.refused),
          ),
        );
  }

  /// Forgets what the server refused, once the driver has seen it.
  Future<void> clearRefused() async {
    final x = _synced;
    if (x == null) return;
    x.refused.clear();
    await x.save();
    _publishStatus();
  }

  /// Back to the sample data: everything entered on this phone is lost.
  /// Only for the phone's own records; the company's are kept on the server.
  Future<void> reset() async {
    if (_synced != null) return;
    await ref.read(fleetFileProvider).delete();
    ref.invalidateSelf();
  }
}

/// A company's records as cached on the phone.
class _Synced {
  _Synced({
    required this.file,
    required this.userId,
    required this.setupVersion,
    required this.setup,
    required this.events,
    required this.last,
    required this.outboxes,
    required this.rightsByUser,
    required this.refusedByUser,
    this.lastSynced,
  }) : confirmed = replayFleet(setup, events);

  factory _Synced.fromJson(Json? j, String userId, FleetFile file) {
    List<FleetEvent> events(Object? x) => [
      for (final e in (x as List<dynamic>? ?? const []))
        FleetEvent.fromJson(
          (e as Map<dynamic, dynamic>).cast<String, dynamic>(),
        ),
    ];
    Json obj(Object? x) =>
        (x as Map<dynamic, dynamic>? ?? const {}).cast<String, dynamic>();
    return _Synced(
      file: file,
      userId: userId,
      setupVersion: (j?['setupVersion'] as num?)?.toInt() ?? 0,
      setup: obj(j?['setup']),
      events: events(j?['events']),
      last: (j?['last'] as num?)?.toInt() ?? 0,
      outboxes: {
        for (final o in obj(j?['outboxes']).entries) o.key: events(o.value),
      },
      rightsByUser: {
        for (final r in obj(j?['rights']).entries)
          r.key: FleetRights.fromJson(obj(r.value)),
      },
      refusedByUser: {
        for (final r in obj(j?['refused']).entries)
          r.key: [for (final x in (r.value as List<dynamic>)) '$x'],
      },
      lastSynced: j?['lastSynced'] == null
          ? null
          : DateTime.tryParse('${j!['lastSynced']}'),
    );
  }

  final FleetFile file;
  final String userId;
  int setupVersion;
  Json setup;
  final List<FleetEvent> events;
  int last;

  /// Unsent events by person: on a shared phone each driver's wait for them
  /// to sign in again, because the server records who sent them.
  final Map<String, List<FleetEvent>> outboxes;
  final Map<String, FleetRights> rightsByUser;
  final Map<String, List<String>> refusedByUser;
  DateTime? lastSynced;

  /// The setup with the server's events applied.
  Json confirmed;

  List<FleetEvent> get outbox => outboxes.putIfAbsent(userId, () => []);
  List<String> get refused => refusedByUser.putIfAbsent(userId, () => []);
  FleetRights get rights => rightsByUser[userId] ?? const FleetRights();
  set rights(FleetRights r) => rightsByUser[userId] = r;

  void applyPage(FleetSyncPage page) {
    if (page.setupVersion != setupVersion && page.setup != null) {
      setupVersion = page.setupVersion;
      setup = page.setup!;
      events.addAll(page.events);
      confirmed = replayFleet(setup, events);
    } else {
      if (page.setupVersion == 0) setupVersion = 0;
      for (final e in page.events) {
        applyFleetEvent(confirmed, e);
      }
      events.addAll(page.events);
    }
    last = page.last;
  }

  Future<void> save() => file.write({
    'setupVersion': setupVersion,
    'setup': setup,
    'events': [for (final e in events) e.toJson()],
    'last': last,
    'outboxes': {
      for (final o in outboxes.entries)
        if (o.value.isNotEmpty) o.key: [for (final e in o.value) e.toJson()],
    },
    'rights': {for (final r in rightsByUser.entries) r.key: r.value.toJson()},
    'refused': {
      for (final r in refusedByUser.entries)
        if (r.value.isNotEmpty) r.key: r.value,
    },
    'lastSynced': lastSynced?.toIso8601String(),
  });
}

/// Who is signed in to the fleet records on this phone: a driver (by name)
/// or an office user (their record), never both.
sealed class FleetUser {
  const FleetUser();
}

class DriverUser extends FleetUser {
  const DriverUser(this.name);
  final String name;

  @override
  bool operator ==(Object other) => other is DriverUser && other.name == name;

  @override
  int get hashCode => name.hashCode;
}

class OfficeUser extends FleetUser {
  const OfficeUser(this.record);
  final Json record;
  String get name => '${record['name']}';
  String get role => '${record['role']}';
  bool get canApprove => approvers.contains(role);
  bool get canConfirmCash => confirmers.contains(role);

  @override
  bool operator ==(Object other) =>
      other is OfficeUser && other.name == name && other.role == role;

  @override
  int get hashCode => Object.hash(name, role);
}

/// Who signed in from the start screen, for the phone's own records.
final fleetUserProvider = NotifierProvider<FleetUserController, FleetUser?>(
  FleetUserController.new,
);

class FleetUserController extends Notifier<FleetUser?> {
  @override
  FleetUser? build() => null;

  void signIn(FleetUser user) => state = user;

  void signOut() => state = null;
}

/// Who the fleet pages are for. Signed in to the server: the person is a
/// driver when the company's setup names them as a vehicle's driver or a
/// machine's operator, otherwise office when the server lets them decide
/// renewals or cash. Without the server: whoever signed in on the start screen.
final activeFleetUserProvider = Provider<FleetUser?>(
  (ref) => fleetUserFor(
    ref.watch(authControllerProvider),
    local: ref.watch(fleetUserProvider),
    data: ref.watch(fleetProvider).value,
    rights: ref.watch(fleetRightsProvider),
  ),
);

/// See [activeFleetUserProvider].
FleetUser? fleetUserFor(
  AuthState auth, {
  required FleetUser? local,
  required FleetData? data,
  required FleetRights rights,
}) {
  if (auth is! SignedIn) return local;
  final name = auth.user.name;
  if (data?.myVehicle(name) != null) return DriverUser(name);
  if (rights.approveRenewals || rights.confirmCash) {
    return OfficeUser({
      'name': name,
      'role': rights.approveRenewals && rights.confirmCash
          ? officeRoleForDecisions
          : rights.approveRenewals
          ? 'Managing Director'
          : 'Accountant',
    });
  }
  return DriverUser(name);
}

/// Signs out of whichever sign-in the fleet pages are using.
Future<void> signOutOfFleet(WidgetRef ref) async {
  if (ref.read(authControllerProvider) is SignedIn) {
    await ref.read(authControllerProvider.notifier).signOut();
  } else {
    ref.read(fleetUserProvider.notifier).signOut();
  }
}
