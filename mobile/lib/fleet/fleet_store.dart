import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'fleet_data.dart';

/// Where the fleet records live on the phone: one JSON file in the app's
/// private folder, started from the prototype's sample data.
abstract class FleetFile {
  Future<Json?> read();
  Future<void> write(Json data);
  Future<void> delete();
}

class AppFleetFile implements FleetFile {
  Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/fleet_data.json');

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

final fleetFileProvider = Provider<FleetFile>((ref) => AppFleetFile());

/// The sample records shipped with the app.
final sampleDataProvider = Provider<Future<Json> Function()>(
  (ref) =>
      () async =>
          jsonDecode(await rootBundle.loadString('assets/sample_data.json'))
              as Json,
);

final fleetClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final fleetProvider = AsyncNotifierProvider<FleetStore, FleetData>(
  FleetStore.new,
);

class FleetStore extends AsyncNotifier<FleetData> {
  @override
  Future<FleetData> build() async {
    final saved = await ref.read(fleetFileProvider).read();
    final s = saved ?? await ref.read(sampleDataProvider)();
    return FleetData(s, clock: ref.read(fleetClockProvider));
  }

  /// Applies [change] to the records, saves them, and redraws.
  Future<void> change(void Function(FleetData d) change) async {
    final d = await future;
    change(d);
    await ref.read(fleetFileProvider).write(d.s);
    state = AsyncData(FleetData(d.s, clock: ref.read(fleetClockProvider)));
  }

  /// Back to the sample data: everything entered on this phone is lost.
  Future<void> reset() async {
    await ref.read(fleetFileProvider).delete();
    ref.invalidateSelf();
    await future;
  }
}

/// Who is signed in to the fleet records on this phone: a driver (by name)
/// or an office user (their record), never both.
sealed class FleetUser {
  const FleetUser();
}

class DriverUser extends FleetUser {
  const DriverUser(this.name);
  final String name;
}

class OfficeUser extends FleetUser {
  const OfficeUser(this.record);
  final Json record;
  String get name => '${record['name']}';
  String get role => '${record['role']}';
  bool get canApprove => approvers.contains(role);
  bool get canConfirmCash => confirmers.contains(role);
}

final fleetUserProvider = NotifierProvider<FleetUserController, FleetUser?>(
  FleetUserController.new,
);

class FleetUserController extends Notifier<FleetUser?> {
  @override
  FleetUser? build() => null;

  void signIn(FleetUser user) => state = user;

  void signOut() => state = null;
}
