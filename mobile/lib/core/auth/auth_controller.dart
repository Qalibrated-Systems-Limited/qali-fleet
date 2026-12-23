import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/config.dart';
import '../../app/server_address.dart';
import '../api/api_exception.dart';
import '../device/device_details.dart';
import 'auth_api.dart';
import 'auth_state.dart';
import 'enrolment_code.dart';
import 'models.dart';
import 'session_store.dart';

/// The build's settings, with the server this phone was pointed at.
final appConfigProvider = Provider<AppConfig>(
  (ref) =>
      AppConfig.fromEnvironment().withBaseUrl(ref.watch(serverAddressProvider)),
);

final authApiProvider = Provider<AuthApi>(
  (ref) =>
      DioAuthApi(createMobileDio(ref.watch(appConfigProvider).mobileApiRoot)),
);

final sessionStoreProvider = Provider<SessionStore>(
  (ref) => SecureSessionStore(),
);

final deviceDetailsProvider = Provider<Future<DeviceDetails> Function()>(
  (ref) => DeviceDetails.read,
);

final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

/// Signs people in and out, and keeps a working access token.
///
/// The access token lives only in memory. The refresh token is in secure
/// storage and works once: every refresh stores the new one before anything
/// else happens, and only one refresh runs at a time.
class AuthController extends Notifier<AuthState> {
  String? _accessToken;
  DateTime? _accessExpiresAt;
  Future<String>? _refreshing;
  final Completer<void> _ready = Completer<void>();

  AuthApi get _api => ref.read(authApiProvider);
  SessionStore get _store => ref.read(sessionStoreProvider);
  DateTime _now() => ref.read(clockProvider)();

  /// Completes once the stored session has been checked at launch.
  Future<void> get ready => _ready.future;

  @override
  AuthState build() {
    Future.microtask(_restore);
    return const AuthStarting();
  }

  Future<void> _restore() async {
    try {
      final device = await _store.readDevice();
      final session = await _store.readSession();
      if (session == null || !session.expiresAt.isAfter(_now())) {
        if (session != null) await _store.clearSession();
        state = SignedOut(device: device);
        return;
      }
      try {
        await _refresh(session.refreshToken);
      } on ApiException catch (e) {
        if (e.isNetwork ||
            e.code == ApiException.badResponse ||
            e.code == 'INTERNAL_ERROR' ||
            e.code == 'RATE_LIMITED') {
          // Open offline with what we know; the server re-checks on the next call.
          state = SignedIn(
            user: session.user,
            company: session.company,
            device: device,
            sessionExpiresAt: session.expiresAt,
            offline: true,
          );
          return;
        }
        // _refresh has already signed out.
      }
    } finally {
      if (!_ready.isCompleted) _ready.complete();
    }
  }

  // ── shared phones ──────────────────────────────────────────────────────────

  /// Registers this phone with the code from the web. Afterwards drivers sign
  /// in with their PIN.
  Future<void> enrol(String typedCode) async {
    final code = normaliseEnrolmentCode(typedCode);
    if (code == null) {
      throw const ApiException('INVALID_CODE', 'That is not a valid code.');
    }
    final details = await ref.read(deviceDetailsProvider)();
    final result = await _api.enrol(formatEnrolmentCode(code), details);
    final device = DeviceRegistration(
      kind: DeviceKind.shared,
      deviceId: result.deviceId,
      secret: result.secret,
      label: result.label,
      company: result.company,
    );
    await _store.writeDevice(device);
    await _store.clearSession();
    state = SignedOut(device: device);
  }

  Future<DriverList> loadDrivers() async {
    final device = await _sharedDevice();
    try {
      return await _api.drivers(device.secret);
    } on ApiException catch (e) {
      if (e.code == 'INVALID_DEVICE') {
        await forgetDevice(notice: 'This phone was removed by the office.');
      }
      rethrow;
    }
  }

  Future<void> signInWithPin(Driver driver, String pin) async {
    final device = await _sharedDevice();
    final details = await ref.read(deviceDetailsProvider)();
    try {
      final grant = await _api.signInWithPin(
        deviceSecret: device.secret,
        userId: driver.id,
        pin: pin,
        appVersion: details.appVersion,
      );
      await _accept(grant, device);
    } on ApiException catch (e) {
      if (e.code == 'INVALID_DEVICE') {
        await forgetDevice(notice: 'This phone was removed by the office.');
      }
      rethrow;
    }
  }

  // ── personal phones ────────────────────────────────────────────────────────

  Future<void> signInWithPassword(String email, String password) async {
    final existing = await _store.readDevice();
    if (existing?.kind == DeviceKind.shared) {
      throw const ApiException(
        'PIN_NOT_ALLOWED',
        'This is a company phone. Sign in with your PIN.',
      );
    }
    final details = await ref.read(deviceDetailsProvider)();
    final grant = await _api.signInWithPassword(
      email: email.trim(),
      password: password,
      deviceSecret: existing?.secret,
      device: details,
    );
    var device = existing;
    if (grant.deviceSecret != null) {
      device = DeviceRegistration(
        kind: DeviceKind.personal,
        deviceId: grant.deviceId,
        secret: grant.deviceSecret!,
        label: details.model,
        company: grant.company,
      );
      await _store.writeDevice(device);
    }
    await _accept(grant, device);
  }

  // ── session ────────────────────────────────────────────────────────────────

  /// Runs [call] with a valid access token. Refreshes first when the token is
  /// about to expire, and once more if the server says it expired. If the
  /// session has ended the app signs out and the error is rethrown.
  Future<T> authorised<T>(Future<T> Function(String accessToken) call) async {
    var token = await _validAccessToken();
    try {
      final result = await call(token);
      _markOnline();
      return result;
    } on ApiException catch (e) {
      if (e.code == 'TOKEN_EXPIRED') {
        token = await _validAccessToken(force: true);
        final result = await call(token);
        _markOnline();
        return result;
      }
      if (e.endsSession) await endSession(e);
      rethrow;
    }
  }

  Future<MeResult> me() => authorised(_api.me);

  /// Ends this session on the server (best effort) and on the phone. The
  /// phone stays registered.
  Future<void> signOut() async {
    final token = _accessToken;
    if (token != null) {
      try {
        await _api.signOut(token);
      } on Object {
        // Offline or already ended: the refresh token is dropped here anyway,
        // and the server ends the session when it expires.
      }
    }
    await _clearSession();
    state = SignedOut(device: await _store.readDevice());
  }

  /// The server said the session is over.
  Future<void> endSession(ApiException cause) async {
    await _clearSession();
    if (cause.code == 'INVALID_DEVICE' || cause.reason == 'device_revoked') {
      await forgetDevice(notice: 'This phone was removed by the office.');
      return;
    }
    state = SignedOut(
      device: await _store.readDevice(),
      notice: _endedNotice(cause),
    );
  }

  /// Unregisters this phone locally, e.g. to hand it to another company.
  Future<void> forgetDevice({String? notice}) async {
    await _clearSession();
    await _store.clearDevice();
    state = SignedOut(notice: notice);
  }

  // ── internals ──────────────────────────────────────────────────────────────

  Future<DeviceRegistration> _sharedDevice() async {
    final device = await _store.readDevice();
    if (device == null || device.kind != DeviceKind.shared) {
      throw const ApiException(
        'INVALID_DEVICE',
        'This phone is not registered.',
      );
    }
    return device;
  }

  Future<String> _validAccessToken({bool force = false}) async {
    final token = _accessToken;
    final expires = _accessExpiresAt;
    if (!force &&
        token != null &&
        expires != null &&
        expires.isAfter(_now().add(const Duration(seconds: 30)))) {
      return token;
    }
    final session = await _store.readSession();
    if (session == null) {
      const e = ApiException('UNAUTHENTICATED', 'Not signed in.');
      await endSession(e);
      throw e;
    }
    return _refresh(session.refreshToken);
  }

  /// One refresh at a time: a second caller waits for the first, because the
  /// refresh token works only once.
  Future<String> _refresh(String refreshToken) {
    return _refreshing ??= () async {
      try {
        final grant = await _api.refresh(refreshToken);
        await _accept(grant, await _store.readDevice());
        return grant.accessToken;
      } on ApiException catch (e) {
        final transient =
            e.isNetwork ||
            e.code == ApiException.badResponse ||
            e.code == 'INTERNAL_ERROR' ||
            e.code == 'RATE_LIMITED';
        // Keep the refresh token after a network failure: the server accepts
        // a retry within a minute if its answer never arrived.
        if (!transient) await endSession(e);
        rethrow;
      } finally {
        _refreshing = null;
      }
    }();
  }

  Future<void> _accept(TokenGrant grant, DeviceRegistration? device) async {
    // Store the new refresh token first: the old one no longer works.
    await _store.writeSession(StoredSession.fromGrant(grant));
    _accessToken = grant.accessToken;
    _accessExpiresAt = grant.accessTokenExpiresAt;
    state = SignedIn(
      user: grant.user,
      company: grant.company,
      device: device,
      sessionExpiresAt: grant.refreshTokenExpiresAt,
    );
  }

  void _markOnline() {
    final s = state;
    if (s is SignedIn && s.offline) state = s.copyWith(offline: false);
  }

  Future<void> _clearSession() async {
    _accessToken = null;
    _accessExpiresAt = null;
    await _store.clearSession();
  }

  String _endedNotice(ApiException e) {
    switch (e.reason) {
      case 'expired':
        return 'Your shift session ended. Sign in again.';
      case 'revoked':
        return 'You were signed out by the office.';
      case 'credentials_changed':
        return 'Your PIN or password was changed. Sign in again.';
      case 'user_inactive':
      case 'no_access':
        return 'Your access was stopped. Ask the office.';
      case 'reused':
        return 'For safety you were signed out. Sign in again.';
      default:
        return 'You were signed out. Sign in again.';
    }
  }
}
