import 'package:flutter_test/flutter_test.dart';
import 'package:qalifleet/core/auth/enrolment_code.dart';

void main() {
  test('accepts the code however it is typed', () {
    for (final typed in [
      '7K3QD-M9X2P',
      '7k3qd m9x2p',
      ' 7K3QDM9X2P ',
      '7K3QD_M9X2P',
    ]) {
      expect(normaliseEnrolmentCode(typed), '7K3QDM9X2P', reason: typed);
    }
  });

  test('maps look-alike letters like the server does', () {
    expect(normaliseEnrolmentCode('O0IL1-ABCDE'), '00111ABCDE');
  });

  test('refuses wrong lengths and letters outside the alphabet', () {
    expect(normaliseEnrolmentCode('7K3QD-M9X2'), isNull);
    expect(normaliseEnrolmentCode('7K3QD-M9X2PP'), isNull);
    expect(normaliseEnrolmentCode('7K3QD-M9XUP'), isNull); // U is not Crockford
  });

  test('formats with the dash', () {
    expect(formatEnrolmentCode('7K3QDM9X2P'), '7K3QD-M9X2P');
  });
}
