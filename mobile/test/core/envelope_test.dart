import 'package:flutter_test/flutter_test.dart';
import 'package:qalifleet/core/api/api_exception.dart';
import 'package:qalifleet/core/api/envelope.dart';

void main() {
  test('returns data from a success envelope', () {
    expect(
      unwrapEnvelope({
        'success': true,
        'data': {'a': 1},
        'meta': {},
      }),
      {'a': 1},
    );
  });

  test('throws the server code and keeps extra fields', () {
    expect(
      () => unwrapEnvelope({
        'success': false,
        'error': {
          'code': 'PIN_LOCKED',
          'message': 'Locked',
          'lockedUntil': '2026-12-18T10:15:00.000Z',
        },
      }, status: 423),
      throwsA(
        isA<ApiException>()
            .having((e) => e.code, 'code', 'PIN_LOCKED')
            .having((e) => e.status, 'status', 423)
            .having(
              (e) => e.lockedUntil?.toUtc(),
              'lockedUntil',
              DateTime.utc(2026, 12, 18, 10, 15),
            ),
      ),
    );
  });

  test('anything that is not the envelope is a bad response', () {
    for (final body in <Object?>[
      '<html>',
      null,
      {'success': true, 'data': 'x'},
      {'success': false},
    ]) {
      expect(
        () => unwrapEnvelope(body),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            ApiException.badResponse,
          ),
        ),
      );
    }
  });

  test('session-ending codes', () {
    for (final code in ['SESSION_ENDED', 'UNAUTHENTICATED', 'INVALID_DEVICE']) {
      expect(ApiException(code, '').endsSession, isTrue);
    }
    for (final code in [
      'TOKEN_EXPIRED',
      'NETWORK',
      'INTERNAL_ERROR',
      'INVALID_CREDENTIALS',
    ]) {
      expect(ApiException(code, '').endsSession, isFalse);
    }
  });
}
