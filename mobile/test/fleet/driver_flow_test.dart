import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qalifleet/app/app.dart';
import 'package:qalifleet/core/auth/auth_controller.dart';
import 'package:qalifleet/core/auth/session_store.dart';
import 'package:qalifleet/fleet/driver_screens.dart';
import 'package:qalifleet/fleet/fleet_data.dart';
import 'package:qalifleet/fleet/fleet_store.dart';

/// Walks the app the way a driver and an approver would, on the sample data.
void main() {
  late MemoryFleetFile file;
  final sample =
      jsonDecode(File('assets/sample_data.json').readAsStringSync()) as Json;

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    file = MemoryFleetFile();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore()),
          fleetFileProvider.overrideWithValue(file),
          sampleDataProvider.overrideWithValue(
            () async => jsonDecode(jsonEncode(sample)) as Json,
          ),
          fleetClockProvider.overrideWithValue(
            () => DateTime(2026, 12, 22, 7, 30),
          ),
        ],
        child: const QaliFleetApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> reveal(WidgetTester tester, Finder f) async {
    // Let a "Saved" toast go away first, as a person would.
    if (find.byType(SnackBar).evaluate().isNotEmpty) {
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    }
    if (f.evaluate().isEmpty) {
      try {
        await tester.scrollUntilVisible(
          f,
          300,
          scrollable: find.byType(Scrollable).first,
          maxScrolls: 20,
        );
      } on StateError {
        await tester.scrollUntilVisible(
          f,
          -300,
          scrollable: find.byType(Scrollable).first,
          maxScrolls: 20,
        );
      }
    }
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await reveal(tester, f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> report(WidgetTester tester, int items, String plan) async {
    for (var i = 0; i < items; i++) {
      await tap(
        tester,
        find.descendant(
          of: find.byKey(ValueKey('check-$i')),
          matching: find.text('OK'),
        ),
      );
    }
    await tap(
      tester,
      find.descendant(
        of: find.byKey(const ValueKey('docs')),
        matching: find.text('Yes'),
      ),
    );
    await tap(
      tester,
      find.descendant(
        of: find.byKey(const ValueKey('safe')),
        matching: find.text('Yes'),
      ),
    );
    await reveal(tester, find.byKey(const ValueKey('plan')));
    await tester.enterText(find.byKey(const ValueKey('plan')), plan);
    await tap(tester, find.text('Send report'));
  }

  Future<void> pin(WidgetTester tester, String digits) async {
    for (final x in digits.split('')) {
      await tester.tap(find.byKey(ValueKey('pin-key-$x')));
      await tester.pump();
    }
    await tap(tester, find.text('Sign in'));
  }

  testWidgets(
    'a driver signs in, sends the report, records a trip and sees it',
    (tester) async {
      await start(tester);
      expect(find.text('Who is signing in?'), findsOneWidget);

      await tap(tester, find.text('Driver'));
      await tap(tester, find.text('John Banda'));
      await pin(tester, '9999');
      expect(find.text('That PIN is not right. Try again.'), findsOneWidget);
      await pin(tester, '1234');

      // The report comes first.
      expect(find.text('Start-of-day report'), findsOneWidget);
      await tap(tester, find.text('Send report'));
      expect(
        find.text('Please tick OK or Defect for every item in the check.'),
        findsOneWidget,
      );
      await report(tester, truckCheckItems.length, 'Quarry to Site A');

      expect(find.text('Hello John'), findsOneWidget);
      expect(
        find.textContaining('Start-of-day report sent at'),
        findsOneWidget,
      );
      expect(find.text('Trip done'), findsOneWidget);

      await tap(tester, find.text('Trip done'));
      await tap(tester, find.text('Save'));
      expect(find.textContaining('Please fill in:'), findsOneWidget);
      Future<void> type(String key, String text) async {
        await reveal(tester, find.byKey(ValueKey('f-$key')));
        await tester.enterText(find.byKey(ValueKey('f-$key')), text);
        await tester.pumpAndSettle();
      }

      await type('from', 'Quarry');
      await type('to', 'Site A');
      await type('reading', '88058');
      expect(find.text('Distance: 42 km'), findsOneWidget);
      await type('amount', '15000');
      await tap(tester, find.text('Save'));

      expect(find.byType(DriverHomeScreen), findsOneWidget);
      expect(find.byType(EntryFormScreen), findsNothing);
      await tap(tester, find.text('My entries'));
      expect(find.textContaining('Trip ·'), findsOneWidget);
      expect(find.textContaining('Daily report ·'), findsOneWidget);
      expect(find.text('Quarry to Site A · 42 km'), findsOneWidget);

      // Kept on the phone.
      expect(file.data!['trips'], isNotEmpty);

      await tap(tester, find.text('Sign out'));
      expect(find.text('Who is signing in?'), findsOneWidget);
    },
  );

  testWidgets('every driver form opens without errors', (tester) async {
    await start(tester);
    await tap(tester, find.text('Driver'));
    await tap(tester, find.text('Peter Mwale'));
    await pin(tester, '1234');
    await report(tester, truckCheckItems.length, 'Yard');
    expect(find.text('Renew soon'), findsOneWidget);

    for (final label in [
      'Fuel',
      'Expense',
      'Project day',
      'Problem',
      'End-of-day cash',
    ]) {
      await tap(tester, find.text(label));
      expect(find.byType(DriverHomeScreen), findsNothing, reason: label);
      await tap(
        tester,
        find.text(label == 'End-of-day cash' ? 'Back' : 'Cancel'),
      );
      expect(find.byType(DriverHomeScreen), findsOneWidget, reason: label);
    }
    await reveal(tester, find.text('Problem'));
    await tap(tester, find.text('Renew a document').last);
    expect(find.text('Renew this'), findsWidgets);
    await tap(tester, find.text('Renew this').first);
    await tap(tester, find.text('Send renewal'));
    expect(find.text('Please enter the start and end dates.'), findsOneWidget);
  });

  testWidgets('an operator sees the machine home page', (tester) async {
    await start(tester);
    await tap(tester, find.text('Driver'));
    await tap(tester, find.text('Dummy operator'));
    await pin(tester, '1234');
    expect(find.text('Pre-start check'), findsOneWidget);
    await report(tester, equipmentCheckItems.length, 'Dig trench');
    expect(find.text('Trip done'), findsNothing);
    expect(find.text('Start driving'), findsOneWidget);
    await tap(tester, find.text('Start driving'));
    expect(find.text('Stop driving or take a break'), findsOneWidget);
  });

  testWidgets('the fleet manager signs in to the office screen', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, find.text('Office'));
    await tester.enterText(find.byType(TextField).at(0), 'fleet');
    await tester.enterText(find.byType(TextField).at(1), 'wrong');
    await tap(tester, find.text('Sign in'));
    expect(find.textContaining('not right'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(1), 'fleet123');
    await tap(tester, find.text('Sign in'));
    expect(
      find.textContaining('Renewals waiting for approval'),
      findsOneWidget,
    );
    expect(find.textContaining('Documents to renew'), findsOneWidget);
  });
}
