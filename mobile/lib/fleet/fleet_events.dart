import 'dart:convert';
import 'dart:math';

import 'fleet_data.dart';

/// One thing done on a phone: a driver's entry, starting or stopping driving,
/// or an office decision. The fleet records are what you get by applying the
/// company's events, in the server's order, to its setup. Every phone does
/// the same, so every phone shows the same records.
class FleetEvent {
  const FleetEvent({
    required this.id,
    required this.kind,
    required this.occurredAt,
    required this.payload,
    required this.userName,
    this.actorRole = '',
    this.seq,
  });

  factory FleetEvent.fromJson(Json j) => FleetEvent(
    id: '${j['id']}',
    kind: '${j['kind']}',
    occurredAt: DateTime.parse('${j['occurredAt']}').toUtc(),
    payload: (j['payload'] as Map<dynamic, dynamic>? ?? const {})
        .cast<String, dynamic>(),
    userName: '${j['userName'] ?? ''}',
    actorRole: '${j['actorRole'] ?? ''}',
    seq: (j['seq'] as num?)?.toInt(),
  );

  /// From the server's log. The server checked the person may make office
  /// decisions, so a decision there is applied as the prototype's approver.
  factory FleetEvent.fromServer(Json j) =>
      FleetEvent.fromJson({...j, 'actorRole': officeRoleForDecisions});

  final String id;
  final String kind;
  final DateTime occurredAt;
  final Json payload;

  /// Who did it: the driver for entries, the office person for decisions.
  final String userName;

  /// For an office decision, the prototype role it is applied as.
  final String actorRole;

  /// The server's order. Null until the server has it.
  final int? seq;

  Json toJson() => {
    'id': id,
    'kind': kind,
    'occurredAt': occurredAt.toUtc().toIso8601String(),
    'payload': payload,
    'userName': userName,
    'actorRole': actorRole,
    if (seq != null) 'seq': seq,
  };

  /// What the server takes: it fills in who from the session.
  Json toServer() => {
    'id': id,
    'kind': kind,
    'occurredAt': occurredAt.toUtc().toIso8601String(),
    'payload': payload,
  };
}

/// A role the prototype's rules let approve renewals and confirm cash.
const officeRoleForDecisions = 'Fleet manager';

/// Applies [e] to the records [s] in place, as of the moment it happened and
/// with ids made from the event's id. An event the rules no longer allow
/// (say the renewal was decided on another phone first) changes nothing.
void applyFleetEvent(Json s, FleetEvent e) {
  var n = 0;
  final at = e.occurredAt.toLocal();
  final d = FleetData(s, clock: () => at, ids: () => '${e.id}-${n++}');
  final office = {'name': e.userName, 'role': e.actorRole};
  final p = e.payload;
  try {
    switch (e.kind) {
      case 'entry':
        final data = (p['data'] as Map<dynamic, dynamic>? ?? const {})
            .cast<String, dynamic>();
        d.driverSave(
          '${p['type']}',
          e.userName,
          d.vehicleById(p['vehicle'] as String?),
          jsonDecode(jsonEncode(data)) as Json,
        );
      case 'drive_start':
        d.startDriving(e.userName);
      case 'drive_stop':
        d.stopDriving(e.userName);
      case 'renewal_approve':
        d.approveRenewal('${p['id']}', office);
      case 'renewal_reject':
        d.rejectRenewal('${p['id']}', office, '${p['reason'] ?? ''}');
      case 'cash_confirm':
        d.confirmCash('${p['id']}', office);
      case 'cash_reject':
        d.rejectCash('${p['id']}', office, '${p['reason'] ?? ''}');
    }
  } on Object {
    // A malformed event must not stop the rest of the log from applying.
  }
}

/// [setup] with [events] applied in order, as a new record set.
Json replayFleet(Json setup, Iterable<FleetEvent> events) {
  final s = jsonDecode(jsonEncode(setup)) as Json;
  for (final e in events) {
    applyFleetEvent(s, e);
  }
  return s;
}

final _random = Random.secure();

/// A random (version 4) UUID, for event ids.
String newEventId() {
  final b = List<int>.generate(16, (_) => _random.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}
