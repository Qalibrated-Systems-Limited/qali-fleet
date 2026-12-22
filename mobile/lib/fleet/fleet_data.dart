import 'package:intl/intl.dart';

/// The fleet records the phone works on, and the rules over them.
///
/// Ported from the QaliFleet prototype (prototype/QSL_Fleet_Prototype_v44.html):
/// the same record shapes (`S` in the prototype), the same blocking rules,
/// cash rules and driving-hours limits. The function names match the
/// prototype's so the two can be compared line by line.
///
/// Records are plain JSON maps, as in the prototype, so the sample data and
/// later the server's data load without a mapping layer.
typedef Json = Map<String, dynamic>;

const insuranceItem = 'Third-party insurance (DMVIC)';
const speedItem = 'Speed-limiter certificate (KS 2295)';
const inspectionItem = 'Annual inspection (NTSA)';
const blockingItems = [insuranceItem, speedItem, inspectionItem];

/// Roles that may approve document renewals, and confirm cash.
const approvers = ['Fleet manager', 'Managing Director'];
const confirmers = ['Fleet manager', 'Accountant'];

const truckCheckItems = [
  ('Fluids', 'Engine oil, coolant, brake and clutch fluid, washer water'),
  (
    'Tyres & wheels',
    'Pressure, cuts and bulges, tread depth, wheel nuts, spare tyre present',
  ),
  (
    'Brakes & air',
    'Air pressure builds normally, no audible leaks, parking brake holds, tanks drained',
  ),
  (
    'Lights & signals',
    'Headlights, indicators, brake lights, reflectors, reverse alarm',
  ),
  (
    'Leaks & underbody',
    'No fresh oil, fuel, coolant or water drops; exhaust and propeller shaft',
  ),
  (
    'Cab & documents',
    'Seat belt, horn, wipers, mirrors, fire extinguisher, triangles, first-aid kit, vehicle papers',
  ),
  ('Cargo & body', 'Tarpaulin, straps, seals, door locks, load distribution'),
];

const equipmentCheckItems = [
  ('Hydraulics', 'Hoses and rams free of leaks; hydraulic oil level'),
  ('Tracks & tyres', 'Track tension or tyre pressure and damage; wheel nuts'),
  ('Brakes & steering', 'Service and parking brake hold; steering responds'),
  ('Lights & alarms', 'Work lights, reverse alarm, horn and indicators'),
  (
    'Guards & ROPS',
    'Guards in place; roll-over protection and seat belt intact',
  ),
  ('Fire & first aid', 'Fire extinguisher charged; first-aid kit present'),
  (
    'Attachments & lifting',
    'Bucket, blade or hook pins secure; lifting gear within its DOSHS examination date',
  ),
];

/// The truck or machine a driver is assigned.
class Vehicle {
  const Vehicle({
    required this.kind,
    required this.id,
    required this.name,
    required this.meter,
    this.capacity,
  });

  final VehicleKind kind;
  final String id;
  final String name;
  final double meter;
  final double? capacity;

  bool get isTruck => kind == VehicleKind.truck;

  /// "Odometer now (km)" or "Hour meter now".
  String get meterLabel => isTruck ? 'Odometer now (km)' : 'Hour meter now';
}

enum VehicleKind { truck, equipment }

/// A reason the vehicle may not be driven today.
class DriveBlock {
  const DriveBlock({
    required this.key,
    required this.item,
    required this.reason,
    this.date,
    required this.text,
  });

  final String key; // INSURANCE | SPEED | INSPECTION
  final String item;
  final String reason; // missing | expired | future
  final String? date;
  final String text;
}

/// A document's state: [c] is due | soon | none | ok.
class DocStatus {
  const DocStatus(this.c, this.t, [this.left = '']);

  final String c;
  final String t;
  final String left;

  static const rank = {'due': 0, 'soon': 1, 'none': 2, 'ok': 3};
}

class DocReminder {
  const DocReminder(this.m, this.d);

  final Json m;
  final int d; // days to expiry; negative when expired
}

class DriveInfo {
  const DriveInfo({
    required this.open,
    required this.openHours,
    required this.totalHours,
  });

  final Json? open;
  final double openHours;
  final double totalHours;
}

class ValidationError implements Exception {
  const ValidationError(this.message);

  final String message;

  @override
  String toString() => message;
}

class FleetData {
  FleetData(this.s, {DateTime Function()? clock, String Function()? ids})
    : _clock = clock ?? DateTime.now,
      // ignore: prefer_initializing_formals
      _ids = ids;

  /// The whole record set, as in the prototype's `S`.
  final Json s;
  final DateTime Function() _clock;

  /// Where new record ids come from. Replaying an event uses ids made from
  /// the event's own id, so every phone gives a record the same id.
  final String Function()? _ids;

  DateTime get now => _clock();

  // ── access ─────────────────────────────────────────────────────────────────

  List<Json> list(String key) {
    final value = s.putIfAbsent(key, () => <dynamic>[]);
    return (value as List<dynamic>).cast<Json>();
  }

  Json map(String key) =>
      (s.putIfAbsent(key, () => <String, dynamic>{}) as Map<dynamic, dynamic>)
          .cast<String, dynamic>();

  Json get settings => map('settings');

  List<String> strings(String key) =>
      ((s[key] as List<dynamic>?) ?? const []).map((e) => '$e').toList();

  List<String> settingStrings(String key) =>
      ((settings[key] as List<dynamic>?) ?? const []).map((e) => '$e').toList();

  // ── dates and numbers ──────────────────────────────────────────────────────

  static double n(Object? x) {
    if (x == null || x == '') return 0;
    if (x is num) return x.toDouble();
    return double.tryParse('$x') ?? 0;
  }

  static String? str(Json m, String key) {
    final v = m[key];
    if (v == null) return null;
    final s = '$v';
    return s.isEmpty ? null : s;
  }

  static bool truthy(Object? v) => v != null && v != '' && v != false;

  static String isoDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String todayIso() => isoDate(now);

  String nowTime() => DateFormat('HH:mm').format(now);

  DateTime get today => DateTime(now.year, now.month, now.day);

  int? daysTo(String? iso) {
    if (iso == null || iso.isEmpty) return null;
    final d = DateTime.tryParse(iso);
    if (d == null) return null;
    final t = now;
    return DateTime.utc(
      d.year,
      d.month,
      d.day,
    ).difference(DateTime.utc(t.year, t.month, t.day)).inDays;
  }

  int daysSince(String? iso) {
    final d = daysTo(iso);
    return d == null ? 0 : (d < 0 ? -d : 0);
  }

  static String fmtDate(String? iso) {
    if (iso == null || iso.isEmpty) return '—';
    final d = DateTime.tryParse(iso);
    return d == null ? iso : DateFormat('dd MMM yyyy').format(d);
  }

  static final _fmt = NumberFormat('#,##0.#', 'en_GB');

  static String fmt(num value) => _fmt.format(value);

  String newId() =>
      _ids?.call() ?? now.microsecondsSinceEpoch.toRadixString(36);

  // ── vehicles ───────────────────────────────────────────────────────────────

  Json? truckBy(String? id) =>
      list('trucks').where((t) => t['id'] == id).firstOrNull;

  Json? equipOf(String? id) =>
      list('equipment').where((e) => e['id'] == id).firstOrNull;

  String equipLabel(String? id) {
    final e = equipOf(id);
    if (e == null) return id ?? '—';
    final make = str(e, 'make');
    return '${e['id']} · ${e['type']}${make == null ? '' : ' $make'}';
  }

  String ownerName(String? owner) {
    final t = truckBy(owner);
    if (t != null) return '${t['id']} · ${t['reg']}';
    if (strings('drivers').contains(owner)) return 'Driver: $owner';
    if (owner == 'Company') return 'QSL company';
    return equipLabel(owner);
  }

  double lastTruckOdo(String id) {
    final values = <double>[
      for (final x in list('trips'))
        if (x['truck'] == id && x['odoEnd'] != null) n(x['odoEnd']),
      for (final f in list('fuel'))
        if (f['truck'] == id && f['odo'] != null) n(f['odo']),
      for (final c in list('checks'))
        if (c['vehicle'] == id && c['reading'] != null) n(c['reading']),
    ];
    return values.isEmpty ? 0 : values.reduce((a, b) => a > b ? a : b);
  }

  /// Hour meter of a machine. The prototype reads only the usage log; the
  /// readings drivers enter on the phone are counted too, so a reading the
  /// driver just gave is not refused as too low a moment later.
  double equipMeter(String id) {
    final values = <double>[
      for (final u in list('usage'))
        if (u['equipment'] == id && u['closing'] != null) n(u['closing']),
      for (final c in list('checks'))
        if (c['vehicle'] == id && c['reading'] != null) n(c['reading']),
      for (final f in list('fuel'))
        if (f['truck'] == id && f['odo'] != null) n(f['odo']),
    ];
    return values.isEmpty ? 0 : values.reduce((a, b) => a > b ? a : b);
  }

  double _mandOdo(String id) {
    final values = <double>[
      0,
      for (final x in list('trips'))
        if (x['truck'] == id) n(x['odoEnd']),
      for (final f in list('fuel'))
        if (f['truck'] == id) n(f['odo']),
      for (final m in list('maint'))
        if (m['truck'] == id) n(m['odo']),
    ];
    return values.reduce((a, b) => a > b ? a : b);
  }

  double _curKm(String? id) =>
      truckBy(id) != null ? _mandOdo(id!) : equipMeter(id ?? '');

  /// Everyone who can sign in as a driver: drivers and machine operators.
  List<String> signInNames() {
    final names = <String>[];
    for (final d in strings('drivers')) {
      if (!names.contains(d)) names.add(d);
    }
    for (final e in list('equipment')) {
      final op = str(e, 'operator');
      if (op != null && !names.contains(op)) names.add(op);
    }
    return names;
  }

  bool checkPin(String name, String pin) {
    final stored = map('driverPins')[name];
    return pin.isNotEmpty && stored != null && '$stored' == pin;
  }

  Json? officeUser(String username, String password) {
    final u = list('officeUsers')
        .where(
          (x) =>
              '${x['username']}'.toLowerCase() == username.trim().toLowerCase(),
        )
        .firstOrNull;
    return (u != null && u['password'] == password) ? u : null;
  }

  Vehicle? myVehicle(String driver) {
    final t = list('trucks').where((x) => x['driver'] == driver).firstOrNull;
    if (t != null) return _truckVehicle(t);
    final e = list('equipment')
        .where((x) => x['operator'] == driver)
        .firstOrNull;
    if (e != null) return _equipmentVehicle(e);
    return null;
  }

  /// A truck or machine by its id, whoever drives it.
  Vehicle? vehicleById(String? id) {
    final t = truckBy(id);
    if (t != null) return _truckVehicle(t);
    final e = equipOf(id);
    if (e != null) return _equipmentVehicle(e);
    return null;
  }

  Vehicle _truckVehicle(Json t) {
    final id = '${t['id']}';
    return Vehicle(
      kind: VehicleKind.truck,
      id: id,
      name: '$id · ${t['reg']}',
      meter: lastTruckOdo(id),
      capacity: t['capacity'] == null || t['capacity'] == ''
          ? null
          : n(t['capacity']),
    );
  }

  Vehicle _equipmentVehicle(Json e) {
    final id = '${e['id']}';
    final make = str(e, 'make');
    return Vehicle(
      kind: VehicleKind.equipment,
      id: id,
      name: '$id · ${e['type']}${make == null ? '' : ' $make'}',
      meter: equipMeter(id),
    );
  }

  // ── documents and blocking ─────────────────────────────────────────────────

  static bool isDormant(Json m) =>
      truthy(m['dormant']) ||
      RegExp(r'\(dormant\)').hasMatch('${m['item'] ?? ''}');

  List<Json> allMandatories() =>
      list('mandatories').where((m) => !truthy(m['retiredOn'])).toList();

  List<String> _hiredMissing(String? id) => [insuranceItem]
      .where(
        (t) => !list('mandatories').any(
          (x) =>
              x['owner'] == id &&
              x['item'] == t &&
              !truthy(x['retiredOn']) &&
              (x['expires'] == null || (daysTo(str(x, 'expires')) ?? 0) >= 0),
        ),
      )
      .toList();

  /// A certificate is in force when it has an end date not yet passed and a
  /// start date that has come. A renewal waiting for approval, with its scan,
  /// counts as proof while it is pending.
  ({String reason, String? date})? certBlock(String vehicleId, String item) {
    final recs = allMandatories()
        .where(
          (x) =>
              !truthy(x['hired']) &&
              x['owner'] == vehicleId &&
              x['item'] == item,
        )
        .toList();
    final cover = recs.any(
      (x) =>
          str(x, 'expires') != null &&
          daysTo(str(x, 'expires'))! >= 0 &&
          (str(x, 'starts') == null || daysTo(str(x, 'starts'))! <= 0),
    );
    if (cover) return null;
    final pendingProof = list('renewRequests').any(
      (r) =>
          r['status'] == 'Pending' &&
          r['owner'] == vehicleId &&
          r['item'] == item &&
          truthy(r['fileData']) &&
          str(r, 'expires') != null &&
          daysTo(str(r, 'expires'))! >= 0 &&
          (str(r, 'starts') == null || daysTo(str(r, 'starts'))! <= 0),
    );
    if (pendingProof) return null;
    final dated = recs.where((x) => str(x, 'expires') != null).toList()
      ..sort((a, b) => '${b['expires']}'.compareTo('${a['expires']}'));
    if (dated.isEmpty) return (reason: 'missing', date: null);
    final latest = dated.first;
    if (daysTo(str(latest, 'expires'))! < 0) {
      return (reason: 'expired', date: str(latest, 'expires'));
    }
    return (reason: 'future', date: str(latest, 'starts'));
  }

  /// An annual inspection is relaxed while a booking with proof is on file
  /// for a date that has not passed.
  Json? bookingCover(String id) {
    final grace = n(settings['inspGraceDays']);
    return list('inspBookings')
        .where(
          (x) =>
              !truthy(x['retiredOn']) &&
              x['vehicle'] == id &&
              str(x, 'bookedFor') != null &&
              truthy(x['fileData']) &&
              daysTo(str(x, 'bookedFor'))! >= -grace,
        )
        .firstOrNull;
  }

  static String _blockText(String name, ({String reason, String? date}) b) =>
      switch (b.reason) {
        'missing' => '$name: no certificate on file',
        'expired' => '$name: certificate expired ${fmtDate(b.date)}',
        _ => '$name: certificate not in force until ${fmtDate(b.date)}',
      };

  /// Everything that stops a truck being driven today. Machines are not
  /// blocked: their insurance is not mandatory by law.
  List<DriveBlock> blockedFor(String id) {
    final out = <DriveBlock>[];
    void add(String key, String name, String item) {
      final b = certBlock(id, item);
      if (b != null) {
        out.add(
          DriveBlock(
            key: key,
            item: item,
            reason: b.reason,
            date: b.date,
            text: _blockText(name, b),
          ),
        );
      }
    }

    if (truckBy(id) != null) {
      add('INSURANCE', 'Insurance', insuranceItem);
      add('SPEED', 'Speed governor', speedItem);
      if (bookingCover(id) == null) {
        add('INSPECTION', 'Annual inspection', inspectionItem);
      }
    }
    return out;
  }

  DocStatus mandStatus(Json m) {
    if (isDormant(m)) return const DocStatus('ok', 'Dormant', 'not required');
    if (truthy(m['hired'])) {
      final miss = _hiredMissing(str(m, 'owner'));
      return miss.isNotEmpty
          ? DocStatus('due', 'NOT ON FILE', 'missing: ${miss.join(', ')}')
          : const DocStatus('ok', 'On file');
    }
    final parts = <DocStatus>[];
    final lead = n(settings['docAlertDays']) == 0
        ? 7
        : n(settings['docAlertDays']);
    final starts = str(m, 'starts');
    if (starts != null && daysTo(starts)! > 0) {
      parts.add(
        DocStatus(
          'ok',
          'Starts ${fmtDate(starts)}',
          '${daysTo(starts)} days to start',
        ),
      );
    }
    final expires = str(m, 'expires');
    if (expires != null) {
      final d = daysTo(expires)!;
      if (d < 0) {
        parts.add(
          DocStatus(
            'due',
            blockingItems.contains(m['item'])
                ? 'EXPIRED: BLOCKS DRIVING'
                : 'EXPIRED',
            '${-d} days ago',
          ),
        );
      } else if (d <= lead) {
        parts.add(
          DocStatus('soon', 'EXPIRES SOON', d == 0 ? 'ends today' : '$d days'),
        );
      } else {
        parts.add(DocStatus('ok', 'Valid', '$d days'));
      }
    }
    if (m['dueKm'] != null && m['dueKm'] != '') {
      final left = n(m['dueKm']) - _curKm(str(m, 'owner'));
      final alert = n(settings['serviceAlertKm']);
      if (left < 0) {
        parts.add(
          DocStatus('due', 'OVERDUE', '${fmt(-left)} km or hours over'),
        );
      } else if (left <= alert) {
        parts.add(DocStatus('soon', 'DUE SOON', '${fmt(left)} left'));
      } else {
        parts.add(DocStatus('ok', 'Valid', '${fmt(left)} left'));
      }
    }
    if (parts.isEmpty) return const DocStatus('none', 'NO END DATE SET');
    parts.sort((a, b) => DocStatus.rank[a.c]!.compareTo(DocStatus.rank[b.c]!));
    return parts.first;
  }

  /// Documents ending within the reminder window, and expired ones not yet
  /// renewed. Shown every day until renewed.
  List<DocReminder> docReminders() {
    final lead = n(settings['docAlertDays']) == 0
        ? 7
        : n(settings['docAlertDays']);
    final out = <DocReminder>[
      for (final m in allMandatories())
        if (!truthy(m['hired']) &&
            !isDormant(m) &&
            str(m, 'expires') != null &&
            daysTo(str(m, 'expires'))! <= lead)
          DocReminder(m, daysTo(str(m, 'expires'))!),
    ]..sort((a, b) => a.d.compareTo(b.d));
    return out;
  }

  List<Json> docsForMe(String driver) {
    final v = myVehicle(driver);
    if (v == null) return const [];
    return allMandatories()
        .where(
          (m) =>
              !truthy(m['hired']) &&
              !isDormant(m) &&
              (m['owner'] == v.id || m['owner'] == driver),
        )
        .toList();
  }

  List<DocReminder> myDocReminders(String driver) {
    final v = myVehicle(driver);
    if (v == null) return const [];
    return docReminders()
        .where((x) => x.m['owner'] == v.id || x.m['owner'] == driver)
        .toList();
  }

  List<Json> pendingRenewalsFor(String vehicleId) =>
      list('renewRequests')
          .where((r) => r['status'] == 'Pending' && r['owner'] == vehicleId)
          .toList();

  // ── routes and loads ───────────────────────────────────────────────────────

  static String _routeKey(String? f, String? t) =>
      '${(f ?? '').trim().toLowerCase()}>${(t ?? '').trim().toLowerCase()}';

  double? routeRate(String? from, String? to, double? size) {
    final r = list('routes')
        .where(
          (x) => _routeKey(str(x, 'from'), str(x, 'to')) == _routeKey(from, to),
        )
        .firstOrNull;
    if (r == null) return null;
    final rates = r['rates'];
    if (rates is Map) {
      if (size == null) return null;
      final key = size == size.roundToDouble() ? '${size.round()}' : '$size';
      final v = rates[key];
      return v == null || v == '' ? null : n(v);
    }
    return r['rate'] != null ? n(r['rate']) : null;
  }

  /// The load this truck is still carrying today, if not yet back empty.
  Json? openLoadFor(Vehicle v) {
    final today = todayIso();
    return list('loads')
        .where(
          (l) =>
              !truthy(l['closed']) && l['date'] == today && l['truck'] == v.id,
        )
        .firstOrNull;
  }

  // ── cash ───────────────────────────────────────────────────────────────────

  List<Json> _declsOf(Json t) =>
      list('cashLog').where((c) => c['tripId'] == t['id']).toList();

  bool declared(Json t) => _declsOf(t).isNotEmpty;

  double _cashInOf(Json t) => declared(t)
      ? _declsOf(t).fold(0, (a, c) => a + n(c['cash']))
      : (t['payMode'] == 'Cash' ? n(t['revenue']) : 0);

  double _directOf(Json t) => _declsOf(t).fold(0, (a, c) => a + n(c['direct']));

  /// Still owed on a delivery. Until declared, cash-on-delivery trips count as paid.
  double balanceOf(Json t) {
    if (t['revenue'] == null || n(t['revenue']) <= 0) return 0;
    if (declared(t)) {
      final left = n(t['revenue']) - _cashInOf(t) - _directOf(t);
      return left > 0 ? left : 0;
    }
    if (t['paid'] == 'Yes' || t['payMode'] == 'Cash') return 0;
    return n(t['revenue']);
  }

  String? expectedOf(Json t) {
    if (balanceOf(t) <= 0) return null;
    final d = _declsOf(t)
      ..sort(
        (a, b) => '${a['date']}${a['at']}'.compareTo('${b['date']}${b['at']}'),
      );
    return d.isEmpty ? null : str(d.last, 'expected');
  }

  /// What the driver still owes on a delivery: the bill before any
  /// declaration, the balance after.
  double baseOwed(Json t) => declared(t) ? balanceOf(t) : n(t['revenue']);

  /// Deliveries a driver must declare: undeclared ones from today or entered
  /// by the driver, plus declared ones still owed, and none waiting already.
  List<Json> cashDue(String driver) {
    final today = todayIso();
    return list('trips')
        .where(
          (t) =>
              t['driver'] == driver &&
              n(t['revenue']) > 0 &&
              (declared(t)
                  ? balanceOf(t) > 0
                  : (t['end'] == today || t['src'] == 'driver')) &&
              !list(
                'cashPending',
              ).any((e) => e['tripId'] == t['id'] && e['status'] == 'Pending'),
        )
        .toList()
      ..sort((a, b) => '${a['end']}'.compareTo('${b['end']}'));
  }

  int cashWaiting(String driver) =>
      list('cashPending')
          .where((e) => e['submittedBy'] == driver && e['status'] == 'Pending')
          .length;

  /// Rejected declarations the driver has not sent again since.
  List<Json> cashRejected(String driver) {
    final all = list('cashPending');
    return [
      for (var i = 0; i < all.length; i++)
        if (all[i]['submittedBy'] == driver &&
            all[i]['status'] == 'Rejected' &&
            !all
                .skip(i + 1)
                .any(
                  (y) =>
                      y['tripId'] == all[i]['tripId'] &&
                      y['submittedBy'] == driver,
                ))
          all[i],
    ];
  }

  // ── start-of-day report and driving hours ──────────────────────────────────

  Json? todayCheck(String driver) {
    final today = todayIso();
    return list('checks')
        .where((c) => c['date'] == today && c['driver'] == driver)
        .firstOrNull;
  }

  bool needReport(String driver) =>
      myVehicle(driver) != null && todayCheck(driver) == null;

  double get maxDriveHours =>
      n(settings['maxDriveHours']) == 0 ? 8 : n(settings['maxDriveHours']);

  double get breakAfterHours =>
      n(settings['breakAfterHours']) == 0 ? 4 : n(settings['breakAfterHours']);

  DriveInfo driveInfo(String driver) {
    final t = now;
    final open = map('driveOpen')[driver] as Map<dynamic, dynamic>?;
    final openStart = open == null
        ? null
        : DateTime.tryParse('${open['startIso']}');
    final openH = openStart == null
        ? 0.0
        : t.difference(openStart).inSeconds / 3600;
    final doneH = list('driveLog')
        .where((x) {
          final end = DateTime.tryParse('${x['endIso']}');
          return x['driver'] == driver &&
              end != null &&
              t.difference(end).inSeconds < 86400;
        })
        .fold<double>(0, (a, x) => a + n(x['hours']));
    return DriveInfo(
      open: open?.cast<String, dynamic>(),
      openHours: openH,
      totalHours: doneH + openH,
    );
  }

  void startDriving(String driver) {
    final v = myVehicle(driver);
    if (v == null || needReport(driver) || blockedFor(v.id).isNotEmpty) return;
    map('driveOpen')[driver] = {
      'startIso': now.toUtc().toIso8601String(),
      'vehicle': v.id,
      'date': todayIso(),
    };
  }

  void stopDriving(String driver) {
    final open = map('driveOpen');
    final o = open[driver] as Map<dynamic, dynamic>?;
    if (o == null) return;
    final end = now;
    final start = DateTime.parse('${o['startIso']}');
    list('driveLog').add({
      'id': newId(),
      'driver': driver,
      'vehicle': o['vehicle'],
      'date': o['date'],
      'startIso': o['startIso'],
      'endIso': end.toUtc().toIso8601String(),
      'hours': (end.difference(start).inSeconds / 3600 * 100).round() / 100,
    });
    open.remove(driver);
  }

  // ── driver entries ─────────────────────────────────────────────────────────

  /// What a driver sent from this phone, newest first.
  List<Json> entriesOf(String driver) =>
      list('myEntries').where((e) => e['driver'] == driver).toList();

  /// Saves a driver entry into the same records the office uses, as the
  /// prototype's driverSave does, and keeps it in the driver's own list.
  void driverSave(String type, String driver, Vehicle? v, Json d) {
    final date = todayIso();
    final id = newId();
    final rec = <String, dynamic>{
      'id': id,
      'type': type,
      'driver': driver,
      'vehicle': v?.id ?? '',
      'date': date,
      'data': d,
    };
    list('myEntries').insert(0, rec);
    final isTruck = v?.isTruck ?? false;

    switch (type) {
      case 'trip':
        var ld = d['loadId'] == null
            ? null
            : list('loads').where((x) => x['id'] == d['loadId']).firstOrNull;
        if (ld == null) {
          ld = {
            'id': id,
            'date': date,
            'truck': v!.id,
            'driver': driver,
            'from': d['from'],
            'closed': false,
          };
          list('loads').add(ld);
        }
        if (d['backEmpty'] == true) {
          ld['closed'] = true;
          if (d['homeReading'] != null) {
            final km = (n(d['homeReading']) - n(d['odoNow'])).clamp(
              0,
              double.infinity,
            );
            ld['emptyKm'] = km;
            list(
              'emptyLegs',
            ).add({'date': date, 'truck': v!.id, 'km': km, 'loadId': ld['id']});
          }
        }
        list('trips').add({
          'id': id,
          'src': 'driver',
          'start': date,
          'end': date,
          'loadId': ld['id'],
          'truck': v!.id,
          'driver': driver,
          'from': ld['from'],
          'to': d['to'],
          'customer': d['customer'],
          'cargo': '',
          'tonnes': null,
          'odoStart': d['odoStart'],
          'odoEnd': d['odoNow'],
          'load': 'Loaded',
          'revenue': d['amount'],
          'invoice': d['note'] ?? '',
          'pod': '',
          'paid': d['pay'] == 'Cash' ? 'Yes' : 'No',
          'payMode': d['pay'] ?? 'Invoice',
          'collectedBy': d['pay'] == 'Cash' ? driver : '',
          'otif': '',
        });
      case 'fuel':
        list('fuel').add({
          'date': date,
          'truck': v!.id,
          'driver': driver,
          'station': d['station'],
          'odo': d['reading'],
          'litres': d['litres'],
          'price': n(settings['diesel']),
          'receipt': '',
          'photos': d['photo'] != null ? 'Yes' : 'No',
          'pay': 'Driver',
        });
      case 'expense':
        list('expenses').add({
          'date': date,
          'truck': isTruck ? v!.id : null,
          'category': d['category'],
          'desc': d['note'] ?? '',
          'amount': d['amount'],
          'pay': 'Driver',
          'ref': '',
          'receipt': d['photo'] != null ? 'Yes' : 'No',
        });
      case 'problem':
        list('problems').insert(0, {
          'id': id,
          'date': date,
          'vehicle': v?.id,
          'driver': driver,
          'kind': d['kind'],
          'safe': d['safe'],
          'desc': d['desc'] ?? '',
          'status': 'Open',
        });
      case 'check':
        final blocks = (d['blocks'] as List<dynamic>? ?? const [])
            .map((e) => '$e')
            .toList();
        final defectGroups = (d['defectGroups'] as List<dynamic>? ?? const [])
            .map((e) => '$e')
            .toList();
        list('checks').insert(0, {
          'date': date,
          'vehicle': v!.id,
          'driver': driver,
          'reading': d['reading'],
          'items': d['items'],
          'defects': d['defects'],
          'defectGroups': defectGroups,
          'safe': d['safe'],
          'plan': d['plan'],
          'at': d['at'],
          'docsOnBoard': d['docsOnBoard'],
          'drivingBlocked': blocks.isNotEmpty,
        });
        if (blocks.isNotEmpty) {
          list('problems').insert(0, {
            'id': '$id-i',
            'date': date,
            'vehicle': v.id,
            'driver': driver,
            'kind': 'Do not drive',
            'safe': 'No',
            'desc': blocks.join('; '),
            'status': 'Open',
          });
        }
        if (d['docsOnBoard'] == 'No') {
          list('problems').insert(0, {
            'id': '$id-p',
            'date': date,
            'vehicle': v.id,
            'driver': driver,
            'kind': 'Papers not on board',
            'safe': 'Check',
            'desc': 'Papers not on board at start of day',
            'status': 'Open',
          });
        }
        if (defectGroups.isNotEmpty) {
          final defects = str(d, 'defects');
          list('problems').insert(0, {
            'id': id,
            'date': date,
            'vehicle': v.id,
            'driver': driver,
            'kind': 'Daily check defect',
            'safe': d['safe'],
            'desc':
                defectGroups.join(', ') + (defects == null ? '' : ': $defects'),
            'status': 'Open',
          });
        }
      case 'cash':
        final items = (d['items'] as List<dynamic>).cast<Json>();
        for (var k = 0; k < items.length; k++) {
          final it = items[k];
          if (!list('trips').any((x) => x['id'] == it['tripId'])) continue;
          list('cashPending').add({
            'id': '$id-$k',
            'status': 'Pending',
            'tripId': it['tripId'],
            'submittedOn': date,
            'submittedAt': nowTime(),
            'submittedBy': driver,
            'cash': it['cash'],
            'direct': it['direct'],
            'mode': it['mode'] ?? '',
            'expected': it['expected'],
          });
        }
      case 'renewal':
        final base = d['mandId'] != null
            ? list('mandatories')
                  .where((x) => x['id'] == d['mandId'])
                  .firstOrNull
            : {'owner': v?.id, 'item': d['item']};
        if (base != null) {
          list('renewRequests').add({
            'id': id,
            'status': 'Pending',
            'mandId': d['mandId'],
            'owner': base['owner'],
            'item': base['item'],
            'ref': d['ref'] ?? '',
            'starts': d['starts'],
            'expires': d['ends'],
            'fileName': d['fileName'],
            'fileData': d['fileData'],
            'submittedBy': driver,
            'submittedOn': date,
          });
        }
      case 'booking':
        list('inspBookings').add({
          'id': 'B-$id',
          'vehicle': v?.id,
          'bookedFor': d['bookedFor'],
          'venue': d['venue'] ?? '',
          'ref': d['ref'] ?? '',
          'notes': '',
          'fileName': d['fileName'],
          'fileData': d['fileData'],
          'enteredBy': driver,
          'enteredOn': date,
        });
      case 'project':
        list('projectDays').add({
          'date': date,
          'project': d['projectId'],
          'asset': v?.id,
          'hours': d['hours'],
          'breakdown': d['breakdown'],
          'output': d['output'],
          'unit': d['unit'],
          'by': driver,
          'notes': '',
        });
    }
  }

  /// One line about an entry, for "My entries".
  String summary(Json e) {
    final d = (e['data'] as Map<dynamic, dynamic>).cast<String, dynamic>();
    switch (e['type']) {
      case 'renewal':
        return 'Renewal · ends ${fmtDate(str(d, 'ends'))}';
      case 'booking':
        return 'Inspection booked for ${fmtDate(str(d, 'bookedFor'))}';
      case 'check':
        final groups = (d['defectGroups'] as List<dynamic>? ?? const []).length;
        return '${d['plan']} · ${groups > 0 ? '$groups defect(s)' : 'no defects'} · safe: ${d['safe']}';
      case 'cash':
        return '${(d['items'] as List<dynamic>).length} deliveries declared';
      case 'trip':
        return '${d['from']} to ${d['to']} · ${fmt(n(d['km']))} km';
      case 'fuel':
        return '${fmt(n(d['litres']))} litres · ${d['station']}';
      case 'expense':
        return '${d['category']} · ${fmt(n(d['amount']))}';
      case 'project':
        final p = list('projects')
            .where((x) => x['id'] == d['projectId'])
            .firstOrNull;
        return '${p == null ? d['projectId'] : p['name']} · ${fmt(n(d['hours']))} hours';
      default:
        return '${d['kind']} · safe to keep working: ${d['safe']}';
    }
  }

  static const entryLabels = {
    'renewal': 'Document renewal',
    'booking': 'Inspection booking',
    'trip': 'Trip',
    'fuel': 'Fuel',
    'expense': 'Expense',
    'problem': 'Problem',
    'project': 'Project day',
    'check': 'Daily report',
    'cash': 'End-of-day cash',
  };

  // ── lists the forms choose from ────────────────────────────────────────────

  List<String> customers() {
    final set = <String>{
      for (final t in list('trips'))
        if (str(t, 'customer') != null) '${t['customer']}',
      for (final p in list('projects'))
        if (str(p, 'client') != null) '${p['client']}',
    }..removeAll(['None', 'Mixed customers']);
    return set.toList()..sort();
  }

  List<String> stations() => {
    for (final f in list('fuel'))
      if (str(f, 'station') != null) '${f['station']}',
  }.toList()..sort();

  List<Json> activeProjects() =>
      list('projects').where((p) => p['status'] != 'Completed').toList();

  // ── office ─────────────────────────────────────────────────────────────────

  List<Json> pendingRenewals() =>
      list('renewRequests').where((r) => r['status'] == 'Pending').toList();

  List<Json> pendingCash() =>
      list('cashPending').where((e) => e['status'] == 'Pending').toList();

  Json? tripById(Object? id) =>
      list('trips').where((t) => t['id'] == id).firstOrNull;

  void approveRenewal(String id, Json office) {
    final r = list('renewRequests').where((x) => x['id'] == id).firstOrNull;
    if (r == null ||
        r['status'] != 'Pending' ||
        !approvers.contains(office['role'])) {
      return;
    }
    final row = <String, dynamic>{
      'id': 'M-${newId()}',
      'owner': r['owner'],
      'item': r['item'],
      'ref': r['ref'] ?? '',
      'starts': r['starts'],
      'expires': r['expires'],
      'dueKm': null,
      'notes': '',
      'fileName': r['fileName'],
      'fileData': r['fileData'],
      'enteredBy': office['name'],
      'enteredOn': todayIso(),
    };
    if (r['mandId'] != null) {
      final old = list('mandatories')
          .where((x) => x['id'] == r['mandId'])
          .firstOrNull;
      if (old != null) {
        old['retiredOn'] = todayIso();
        old['retireReason'] = 'Renewed';
        old['renewedBy'] = row['id'];
      }
    }
    list('mandatories').add(row);
    r
      ..['status'] = 'Approved'
      ..['decidedBy'] = office['name']
      ..['decidedOn'] = todayIso();
  }

  void rejectRenewal(String id, Json office, String reason) {
    final r = list('renewRequests').where((x) => x['id'] == id).firstOrNull;
    if (r == null ||
        r['status'] != 'Pending' ||
        !approvers.contains(office['role'])) {
      return;
    }
    r
      ..['status'] = 'Rejected'
      ..['reason'] = reason
      ..['decidedBy'] = office['name']
      ..['decidedOn'] = todayIso();
  }

  void confirmCash(String id, Json office) {
    final e = list('cashPending').where((x) => x['id'] == id).firstOrNull;
    if (e == null ||
        e['status'] != 'Pending' ||
        !confirmers.contains(office['role'])) {
      return;
    }
    list('cashLog').add({
      'id': e['id'],
      'date': e['submittedOn'],
      'at': e['submittedAt'],
      'by': e['submittedBy'],
      'tripId': e['tripId'],
      'cash': e['cash'],
      'direct': e['direct'],
      'mode': e['mode'],
      'expected': e['expected'],
      'confirmedBy': office['name'],
      'confirmedRole': office['role'],
      'confirmedOn': todayIso(),
    });
    e
      ..['status'] = 'Confirmed'
      ..['decidedBy'] = office['name']
      ..['decidedRole'] = office['role']
      ..['decidedOn'] = todayIso();
  }

  void rejectCash(String id, Json office, String reason) {
    final e = list('cashPending').where((x) => x['id'] == id).firstOrNull;
    if (e == null ||
        e['status'] != 'Pending' ||
        !confirmers.contains(office['role'])) {
      return;
    }
    e
      ..['status'] = 'Rejected'
      ..['reason'] = reason.trim().isEmpty ? 'No reason given' : reason.trim()
      ..['decidedBy'] = office['name']
      ..['decidedRole'] = office['role']
      ..['decidedOn'] = todayIso();
  }

  List<Json> checksOn(String date) =>
      list('checks').where((c) => c['date'] == date).toList();

  List<Json> openProblems() =>
      list('problems').where((p) => p['status'] == 'Open').toList();
}
