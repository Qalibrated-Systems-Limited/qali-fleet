import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'models.dart';

/// Where the phone keeps its registration and session between launches:
/// Android Keystore / iOS Keychain. The access token is never stored; it lives
/// in memory and is refreshed at start-up.
abstract class SessionStore {
  Future<DeviceRegistration?> readDevice();
  Future<void> writeDevice(DeviceRegistration device);
  Future<void> clearDevice();

  Future<StoredSession?> readSession();
  Future<void> writeSession(StoredSession session);
  Future<void> clearSession();
}

class SecureSessionStore implements SessionStore {
  SecureSessionStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _deviceKey = 'qf.device.v1';
  static const _sessionKey = 'qf.session.v1';

  final FlutterSecureStorage _storage;

  @override
  Future<DeviceRegistration?> readDevice() async =>
      _read(_deviceKey, DeviceRegistration.fromJson);

  @override
  Future<void> writeDevice(DeviceRegistration device) =>
      _storage.write(key: _deviceKey, value: jsonEncode(device.toJson()));

  @override
  Future<void> clearDevice() => _storage.delete(key: _deviceKey);

  @override
  Future<StoredSession?> readSession() async =>
      _read(_sessionKey, StoredSession.fromJson);

  @override
  Future<void> writeSession(StoredSession session) =>
      _storage.write(key: _sessionKey, value: jsonEncode(session.toJson()));

  @override
  Future<void> clearSession() => _storage.delete(key: _sessionKey);

  Future<T?> _read<T>(
    String key,
    T Function(Map<String, dynamic>) parse,
  ) async {
    try {
      final raw = await _storage.read(key: key);
      if (raw == null) return null;
      return parse(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      // Unreadable (corrupt, or from an older format): treat as absent.
      await _storage.delete(key: key);
      return null;
    }
  }
}

/// For tests.
class MemorySessionStore implements SessionStore {
  DeviceRegistration? device;
  StoredSession? session;

  @override
  Future<DeviceRegistration?> readDevice() async => device;
  @override
  Future<void> writeDevice(DeviceRegistration value) async => device = value;
  @override
  Future<void> clearDevice() async => device = null;
  @override
  Future<StoredSession?> readSession() async => session;
  @override
  Future<void> writeSession(StoredSession value) async => session = value;
  @override
  Future<void> clearSession() async => session = null;
}
