import 'api_exception.dart';

/// Reads the QaliFleet server response envelope:
///
///     { "success": true,  "data": {...}, "meta": {...} }
///     { "success": false, "error": { "code": "...", "message": "..." }, "meta": {...} }
///
/// Returns `data`, or throws [ApiException].
Map<String, dynamic> unwrapEnvelope(Object? body, {int? status}) {
  if (body is! Map<String, dynamic>) {
    throw ApiException(
      ApiException.badResponse,
      'The server sent an unexpected answer.',
      status: status,
    );
  }
  if (body['success'] == true) {
    final data = body['data'];
    if (data is Map<String, dynamic>) return data;
    throw ApiException(
      ApiException.badResponse,
      'The server sent an unexpected answer.',
      status: status,
    );
  }
  final error = body['error'];
  if (error is Map<String, dynamic>) {
    final details = Map<String, dynamic>.of(error)
      ..remove('code')
      ..remove('message');
    throw ApiException(
      (error['code'] as String?) ?? 'UNKNOWN',
      (error['message'] as String?) ?? 'Something went wrong.',
      status: status,
      details: details,
    );
  }
  throw ApiException(
    ApiException.badResponse,
    'The server sent an unexpected answer.',
    status: status,
  );
}
