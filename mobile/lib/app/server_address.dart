import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'config.dart';

/// The QaliFleet server this phone talks to.
///
/// The build sets a default (`API_BASE_URL`); the person setting up the phone
/// can change it on the first screen, before the phone is registered. It is
/// kept with the phone's other secrets and read before the app starts
/// (`main.dart`), so every API client is built for the right server.

/// Where the chosen address is kept between launches.
abstract class ServerAddressStore {
  Future<String?> read();
  Future<void> write(String? address);
}

class SecureServerAddressStore implements ServerAddressStore {
  const SecureServerAddressStore([
    this._storage = const FlutterSecureStorage(),
  ]);
  static const _key = 'qf.server.v1';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() async {
    try {
      return normaliseServerAddress(await _storage.read(key: _key) ?? '');
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(String? address) => address == null
      ? _storage.delete(key: _key)
      : _storage.write(key: _key, value: address);
}

class MemoryServerAddressStore implements ServerAddressStore {
  MemoryServerAddressStore([this.value]);
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String? address) async => value = address;
}

final serverAddressStoreProvider = Provider<ServerAddressStore>(
  (ref) => const SecureServerAddressStore(),
);

/// What was stored at launch; `main.dart` overrides it.
final storedServerAddressProvider = Provider<String?>((ref) => null);

/// The address in use: the one chosen on this phone, or the build's default.
final serverAddressProvider = NotifierProvider<ServerAddress, String>(
  ServerAddress.new,
);

class ServerAddress extends Notifier<String> {
  @override
  String build() =>
      ref.watch(storedServerAddressProvider) ??
      AppConfig.fromEnvironment().apiBaseUrl;

  /// The build's default, which "Use the default" goes back to.
  String get buildDefault => AppConfig.fromEnvironment().apiBaseUrl;

  bool get isDefault => state == buildDefault;

  Future<void> set(String address) async {
    final clean = normaliseServerAddress(address);
    if (clean == null) throw const FormatException('Not a server address');
    await ref
        .read(serverAddressStoreProvider)
        .write(clean == buildDefault ? null : clean);
    state = clean;
  }
}

/// `fleet.example.com` → `https://fleet.example.com`; trims slashes and
/// spaces. Null if it is not an http(s) address with a host.
String? normaliseServerAddress(String input) {
  var s = input.trim();
  if (s.isEmpty || s.contains(RegExp(r'\s'))) return null;
  if (!s.contains('://')) {
    // A bare IP or `localhost` on a local network is usually plain http.
    final local = RegExp(
      r'^(localhost|10\.|172\.(1[6-9]|2\d|3[01])\.|192\.168\.|\d+\.\d+\.\d+\.\d+)',
    ).hasMatch(s);
    s = '${local ? 'http' : 'https'}://$s';
  }
  while (s.endsWith('/')) {
    s = s.substring(0, s.length - 1);
  }
  final uri = Uri.tryParse(s);
  if (uri == null ||
      !(uri.scheme == 'http' || uri.scheme == 'https') ||
      uri.host.isEmpty) {
    return null;
  }
  if (uri.hasQuery || uri.hasFragment || uri.userInfo.isNotEmpty) return null;
  return s;
}

/// What a server said when asked whether it is a QaliFleet server.
sealed class ServerCheck {
  const ServerCheck();
}

class ServerOk extends ServerCheck {
  const ServerOk(this.version);
  final String? version;
}

class ServerProblem extends ServerCheck {
  const ServerProblem(this.message);
  final String message;
}

/// Asks `address` for `/api/health`. A QaliFleet server answers
/// `{ ok: true, service: "qalifleet" }`.
typedef ServerChecker = Future<ServerCheck> Function(String address);

final serverCheckerProvider = Provider<ServerChecker>((ref) => checkServer);

Future<ServerCheck> checkServer(String address, {Dio? dio}) async {
  final client =
      dio ??
      Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 15),
          responseType: ResponseType.json,
          validateStatus: (_) => true,
        ),
      );
  try {
    final res = await client.get<Object?>('$address/api/health');
    final body = res.data;
    if (body is Map && body['service'] == 'qalifleet') {
      if (body['ok'] == true) return ServerOk(body['version']?.toString());
      return const ServerProblem(
        'The QaliFleet server is up but cannot reach its database. Tell the office.',
      );
    }
    return const ServerProblem(
      'That address answers, but it is not a QaliFleet server. Check it with the office.',
    );
  } on DioException catch (e) {
    final m =
        e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.receiveTimeout
        ? 'The server did not answer in time. Check the address and the phone\'s internet.'
        : 'Could not reach that address. Check it, and that the phone is online.';
    return ServerProblem(m);
  } finally {
    if (dio == null) client.close();
  }
}
