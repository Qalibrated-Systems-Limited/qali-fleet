import 'package:dio/dio.dart';

import '../api/api_exception.dart';
import '../api/envelope.dart';
import '../device/device_details.dart';
import 'models.dart';

/// The sign-in endpoints under `/api/mobile/v1/auth`, and `/me`.
abstract class AuthApi {
  Future<EnrolResult> enrol(String code, DeviceDetails device);
  Future<DriverList> drivers(String deviceSecret);
  Future<TokenGrant> signInWithPin({
    required String deviceSecret,
    required String userId,
    required String pin,
    required String appVersion,
  });
  Future<TokenGrant> signInWithPassword({
    required String email,
    required String password,
    String? deviceSecret,
    required DeviceDetails device,
  });
  Future<TokenGrant> refresh(String refreshToken);
  Future<MeResult> me(String accessToken);
  Future<void> signOut(String accessToken);
}

class DioAuthApi implements AuthApi {
  DioAuthApi(this._dio);

  final Dio _dio;

  @override
  Future<EnrolResult> enrol(String code, DeviceDetails device) async =>
      EnrolResult.fromJson(
        await _send(
          'POST',
          '/auth/enrol',
          body: {'code': code, ...device.toJson()},
        ),
      );

  @override
  Future<DriverList> drivers(String deviceSecret) async => DriverList.fromJson(
    await _send(
      'GET',
      '/auth/drivers',
      headers: {'X-Device-Secret': deviceSecret},
    ),
  );

  @override
  Future<TokenGrant> signInWithPin({
    required String deviceSecret,
    required String userId,
    required String pin,
    required String appVersion,
  }) async => TokenGrant.fromJson(
    await _send(
      'POST',
      '/auth/pin',
      headers: {'X-Device-Secret': deviceSecret},
      body: {'userId': userId, 'pin': pin, 'appVersion': appVersion},
    ),
  );

  @override
  Future<TokenGrant> signInWithPassword({
    required String email,
    required String password,
    String? deviceSecret,
    required DeviceDetails device,
  }) async => TokenGrant.fromJson(
    await _send(
      'POST',
      '/auth/password',
      body: {
        'email': email,
        'password': password,
        'deviceSecret': ?deviceSecret,
        ...device.toJson(),
      },
    ),
  );

  @override
  Future<TokenGrant> refresh(String refreshToken) async => TokenGrant.fromJson(
    await _send('POST', '/auth/refresh', body: {'refreshToken': refreshToken}),
  );

  @override
  Future<MeResult> me(String accessToken) async => MeResult.fromJson(
    await _send(
      'GET',
      '/me',
      headers: {'Authorization': 'Bearer $accessToken'},
    ),
  );

  @override
  Future<void> signOut(String accessToken) => _send(
    'POST',
    '/auth/sign-out',
    headers: {'Authorization': 'Bearer $accessToken'},
  );

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, String>? headers,
    Map<String, dynamic>? body,
  }) async {
    try {
      final response = await _dio.request<Object?>(
        path,
        data: body,
        options: Options(method: method, headers: headers),
      );
      return unwrapEnvelope(response.data, status: response.statusCode);
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }
}

/// Turns a Dio failure into an [ApiException]: the server's own error when it
/// answered with the envelope, otherwise [ApiException.network].
ApiException apiExceptionFromDio(DioException e) {
  final response = e.response;
  if (response == null) {
    return ApiException(ApiException.network, e.message ?? 'No connection.');
  }
  try {
    unwrapEnvelope(response.data, status: response.statusCode);
  } on ApiException catch (inner) {
    return inner;
  }
  return ApiException(
    ApiException.badResponse,
    'The server answered ${response.statusCode}.',
    status: response.statusCode,
  );
}

/// A Dio set up for the mobile API. Every status is handed back as a response
/// so the envelope can be read; timeouts suit slow rural networks.
Dio createMobileDio(String mobileApiRoot) => Dio(
  BaseOptions(
    baseUrl: mobileApiRoot,
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 30),
    sendTimeout: const Duration(seconds: 30),
    contentType: Headers.jsonContentType,
    responseType: ResponseType.json,
    validateStatus: (status) => status != null && status < 400,
  ),
);
