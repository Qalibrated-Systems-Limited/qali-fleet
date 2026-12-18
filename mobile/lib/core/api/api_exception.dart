/// A failed call to the mobile API.
///
/// [code] is one of the server's `MOBILE_ERROR_CODES` (`PIN_LOCKED`,
/// `SESSION_ENDED`, ...) or one of the app's own: [network] when the server
/// could not be reached, [badResponse] when it answered with something that is
/// not the API envelope. Branch on [code], never on [message].
class ApiException implements Exception {
  const ApiException(
    this.code,
    this.message, {
    this.status,
    this.details = const {},
  });

  static const network = 'NETWORK';
  static const badResponse = 'BAD_RESPONSE';

  final String code;
  final String message;
  final int? status;

  /// Extra fields from `error`, e.g. `lockedUntil` or `reason`.
  final Map<String, dynamic> details;

  bool get isNetwork => code == network;

  /// The session cannot be used any more: sign in again.
  bool get endsSession =>
      code == 'SESSION_ENDED' ||
      code == 'UNAUTHENTICATED' ||
      code == 'INVALID_DEVICE' ||
      code == 'NO_COMPANY' ||
      code == 'COMPANY_INACTIVE';

  DateTime? get lockedUntil {
    final value = details['lockedUntil'];
    return value is String ? DateTime.tryParse(value)?.toLocal() : null;
  }

  String? get reason => details['reason'] as String?;

  @override
  String toString() =>
      'ApiException($code${status == null ? '' : ', $status'}): $message';
}
