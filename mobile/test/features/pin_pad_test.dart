import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qalifleet/features/auth/pin_pad.dart';

void main() {
  testWidgets('taps add digits up to the limit, and delete removes one', (
    tester,
  ) async {
    var pin = '';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => PinPad(
              length: pin.length,
              maxLength: 4,
              onDigit: (d) => setState(() => pin += d),
              onDelete: () => setState(
                () => pin = pin.isEmpty ? '' : pin.substring(0, pin.length - 1),
              ),
            ),
          ),
        ),
      ),
    );

    for (final d in ['1', '2', '3', '4', '5']) {
      await tester.tap(find.byKey(ValueKey('pin-key-$d')));
      await tester.pump();
    }
    expect(pin, '1234');

    await tester.tap(find.byKey(const ValueKey('pin-key-<')));
    await tester.pump();
    expect(pin, '123');
  });
}
