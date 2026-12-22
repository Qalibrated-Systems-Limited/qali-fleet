import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qalifleet/fleet/fleet_data.dart';

/// The rules ported from the prototype, run on its sample data.
void main() {
  late DateTime now;
  late FleetData d;

  setUp(() {
    now = DateTime(2026, 12, 22, 7, 30);
    final s =
        jsonDecode(File('assets/sample_data.json').readAsStringSync()) as Json;
    d = FleetData(s, clock: () => now);
  });

  Json mand(String owner, String item) => d
      .list('mandatories')
      .firstWhere((m) => m['owner'] == owner && m['item'] == item);

  void sendReport(String driver) {
    final v = d.myVehicle(driver)!;
    d.driverSave('check', driver, v, {
      'reading': v.meter,
      'items': <String, dynamic>{},
      'defectGroups': <String>[],
      'defects': '',
      'safe': 'Yes',
      'plan': 'Quarry to Site A',
      'at': '07:30',
      'docsOnBoard': 'Yes',
      'blocks': <String>[],
    });
  }

  test('drivers and operators sign in with their PIN; office users with a password', () {
    expect(d.signInNames(), containsAll(['John Banda', 'Dummy operator']));
    expect(d.checkPin('John Banda', '1234'), isTrue);
    expect(d.checkPin('John Banda', '0000'), isFalse);
    expect(d.officeUser('FLEET', 'fleet123')?['role'], 'Fleet manager');
    expect(d.officeUser('fleet', 'wrong'), isNull);
  });

  test('a driver gets their truck, an operator their machine', () {
    final t = d.myVehicle('John Banda')!;
    expect(t.id, 'T-01');
    expect(t.isTruck, isTrue);
    expect(t.meter, 88016);
    expect(d.myVehicle('Dummy operator')!.isTruck, isFalse);
  });

  test('the start-of-day report comes first, once a day', () {
    expect(d.needReport('John Banda'), isTrue);
    sendReport('John Banda');
    expect(d.needReport('John Banda'), isFalse);
    now = now.add(const Duration(days: 1));
    expect(d.needReport('John Banda'), isTrue);
  });

  test('a truck with its certificates in force may be driven', () {
    expect(d.blockedFor('T-01'), isEmpty);
  });

  test('a missing or expired blocking certificate stops the truck', () {
    d.list('mandatories').remove(mand('T-01', insuranceItem));
    expect(d.blockedFor('T-01').single.reason, 'missing');

    mand('T-01', speedItem)['expires'] = '2026-12-01';
    final blocks = d.blockedFor('T-01');
    expect(blocks.map((b) => b.key), containsAll(['INSURANCE', 'SPEED']));
    expect(blocks.firstWhere((b) => b.key == 'SPEED').reason, 'expired');
    expect(d.mandStatus(mand('T-01', speedItem)).t, 'EXPIRED: BLOCKS DRIVING');
  });

  test('machines are never blocked', () {
    d.list('mandatories').removeWhere((m) => m['owner'] == 'EX-01');
    expect(d.blockedFor('EX-01'), isEmpty);
  });

  test(
    'a renewal waiting for approval, with its scan, lets the truck be driven',
    () {
      mand('T-01', insuranceItem)['expires'] = '2026-12-01';
      expect(d.blockedFor('T-01'), isNotEmpty);
      d.driverSave('renewal', 'John Banda', d.myVehicle('John Banda'), {
        'mandId': mand('T-01', insuranceItem)['id'],
        'item': insuranceItem,
        'starts': '2026-12-20',
        'ends': '2027-12-19',
        'ref': 'P-1',
        'fileName': 'scan.jpg',
        'fileData': '/x/scan.jpg',
      });
      expect(d.blockedFor('T-01'), isEmpty);
      expect(d.pendingRenewalsFor('T-01'), hasLength(1));
    },
  );

  test('an approved renewal replaces the old period, and only approvers may approve', () {
    final old = mand('T-01', insuranceItem);
    d.driverSave('renewal', 'John Banda', d.myVehicle('John Banda'), {
      'mandId': old['id'],
      'item': insuranceItem,
      'starts': '2027-06-30',
      'ends': '2028-06-29',
      'fileName': 'a.jpg',
      'fileData': '/x/a.jpg',
    });
    final id = '${d.pendingRenewals().single['id']}';
    d.approveRenewal(id, const {'name': 'Accountant', 'role': 'Accountant'});
    expect(d.pendingRenewals(), hasLength(1));

    d.approveRenewal(id, const {
      'name': 'Fleet manager',
      'role': 'Fleet manager',
    });
    expect(d.pendingRenewals(), isEmpty);
    expect(old['retiredOn'], '2026-12-22');
    expect(
      d
          .allMandatories()
          .where((m) => m['owner'] == 'T-01' && m['item'] == insuranceItem)
          .single['expires'],
      '2028-06-29',
    );
  });

  test('a booked inspection with proof relaxes the inspection block until its date', () {
    mand('T-01', inspectionItem)['expires'] = '2026-12-01';
    expect(d.blockedFor('T-01').single.key, 'INSPECTION');
    d.driverSave('booking', 'John Banda', d.myVehicle('John Banda'), {
      'bookedFor': '2026-12-28',
      'venue': 'Likoni Road',
      'fileName': 'b.jpg',
      'fileData': '/x/b.jpg',
    });
    expect(d.blockedFor('T-01'), isEmpty);
    now = DateTime(2026, 12, 29, 8);
    expect(d.blockedFor('T-01').single.key, 'INSPECTION');
  });

  test('documents ending soon or expired are reminded', () {
    final r = d.docReminders();
    expect(
      r.any(
        (x) =>
            x.m['owner'] == 'T-02' &&
            x.m['item'] == 'Road licence' &&
            x.d == -2,
      ),
      isTrue,
    );
    expect(d.myDocReminders('Peter Mwale'), isNotEmpty);
  });

  test('driving hours: start, stop, and the 24-hour limit', () {
    sendReport('John Banda');
    d.startDriving('John Banda');
    expect(d.driveInfo('John Banda').open, isNotNull);
    now = now.add(const Duration(hours: 5));
    expect(d.driveInfo('John Banda').openHours, closeTo(5, 0.01));
    d.stopDriving('John Banda');
    d.startDriving('John Banda');
    now = now.add(const Duration(hours: 3, minutes: 30));
    d.stopDriving('John Banda');
    final info = d.driveInfo('John Banda');
    expect(info.open, isNull);
    expect(info.totalHours, closeTo(8.5, 0.01));
    expect(info.totalHours >= d.maxDriveHours, isTrue);
  });

  test('driving cannot start before the report or while blocked', () {
    d.startDriving('John Banda');
    expect(d.driveInfo('John Banda').open, isNull);
    sendReport('John Banda');
    d.list('mandatories').remove(mand('T-01', insuranceItem));
    d.startDriving('John Banda');
    expect(d.driveInfo('John Banda').open, isNull);
  });

  test(
    'a trip starts a load; a cash trip is declared, confirmed and balanced',
    () {
      sendReport('John Banda');
      final v = d.myVehicle('John Banda')!;
      d.driverSave('trip', 'John Banda', v, {
        'loadId': null,
        'from': 'Quarry',
        'to': 'Site A',
        'customer': '',
        'odoStart': v.meter,
        'odoNow': v.meter + 42,
        'km': 42,
        'note': '',
        'backEmpty': false,
        'homeReading': null,
        'amount': 15000,
        'pay': 'Cash',
      });
      expect(d.openLoadFor(d.myVehicle('John Banda')!)?['from'], 'Quarry');
      expect(d.myVehicle('John Banda')!.meter, v.meter + 42);

      final trip = d.cashDue('John Banda').single;
      expect(d.baseOwed(trip), 15000);

      d.driverSave('cash', 'John Banda', v, {
        'items': [
          {
            'tripId': trip['id'],
            'cash': 10000,
            'direct': 0,
            'mode': '',
            'expected': '2026-12-30',
          },
        ],
      });
      expect(d.cashDue('John Banda'), isEmpty); // waiting for the office
      expect(d.cashWaiting('John Banda'), 1);

      d.confirmCash('${d.pendingCash().single['id']}', const {
        'name': 'Accountant',
        'role': 'Accountant',
      });
      expect(d.cashWaiting('John Banda'), 0);
      expect(d.balanceOf(trip), 5000);
      expect(d.expectedOf(trip), '2026-12-30');
      expect(
        d.cashDue('John Banda').single['id'],
        trip['id'],
      ); // still owed: declare again
    },
  );

  test('a rejected payment is shown to the driver until declared again', () {
    sendReport('John Banda');
    final v = d.myVehicle('John Banda')!;
    d.driverSave('trip', 'John Banda', v, {
      'from': 'Quarry',
      'to': 'Site B',
      'odoStart': v.meter,
      'odoNow': v.meter + 10,
      'km': 10,
      'backEmpty': true,
      'homeReading': v.meter + 20,
      'amount': 500,
      'pay': 'Invoice',
    });
    expect(d.list('emptyLegs').single['km'], 10);
    final trip = d.cashDue('John Banda').single;
    d.driverSave('cash', 'John Banda', v, {
      'items': [
        {
          'tripId': trip['id'],
          'cash': 0,
          'direct': 500,
          'mode': 'M-Pesa',
          'expected': null,
        },
      ],
    });
    d.rejectCash('${d.pendingCash().single['id']}', const {
      'name': 'Fleet manager',
      'role': 'Fleet manager',
    }, '');
    expect(d.cashRejected('John Banda').single['reason'], 'No reason given');
    expect(d.cashDue('John Banda'), hasLength(1));
  });

  test(
    'the start-of-day report records defects and missing papers as problems',
    () {
      final v = d.myVehicle('John Banda')!;
      d.driverSave('check', 'John Banda', v, {
        'reading': v.meter,
        'items': {'Fluids': 'Defect'},
        'defectGroups': ['Fluids'],
        'defects': 'Oil low',
        'safe': 'Yes',
        'plan': 'Yard',
        'at': '07:31',
        'docsOnBoard': 'No',
        'blocks': <String>[],
      });
      final kinds = d.openProblems().map((p) => p['kind']);
      expect(kinds, containsAll(['Daily check defect', 'Papers not on board']));
      expect(d.entriesOf('John Banda').single['type'], 'check');
      expect(
        d.summary(d.entriesOf('John Banda').single),
        'Yard · 1 defect(s) · safe: Yes',
      );
    },
  );
}
