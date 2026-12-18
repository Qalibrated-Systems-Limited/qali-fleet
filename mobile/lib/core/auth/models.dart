/// Shapes from `openapi/mobile-v1.json` (qali-suite `lib/mobile/contract.ts`).
///
/// Written by hand while the API is small. When it grows, generate these and
/// the client from the OpenAPI file instead (see STACK.md).
library;

enum DeviceKind {
  shared,
  personal;

  static DeviceKind parse(String? value) =>
      value == 'shared' ? DeviceKind.shared : DeviceKind.personal;
}

class Company {
  const Company({required this.id, required this.name});

  factory Company.fromJson(Map<String, dynamic> json) =>
      Company(id: json['id'] as String, name: (json['name'] as String?) ?? '');

  final String id;
  final String name;

  Map<String, dynamic> toJson() => {'id': id, 'name': name};
}

class AppUser {
  const AppUser({required this.id, required this.name, required this.role});

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
    id: json['id'] as String,
    name: (json['name'] as String?) ?? '',
    role: (json['role'] as String?) ?? '',
  );

  final String id;
  final String name;
  final String role;

  String get firstName => name.trim().split(RegExp(r'\s+')).first;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'role': role};
}

class Driver {
  const Driver({required this.id, required this.name});

  factory Driver.fromJson(Map<String, dynamic> json) =>
      Driver(id: json['id'] as String, name: (json['name'] as String?) ?? '');

  final String id;
  final String name;
}

/// This phone's registration, kept in secure storage across sign-ins.
class DeviceRegistration {
  const DeviceRegistration({
    required this.kind,
    required this.deviceId,
    required this.secret,
    required this.label,
    required this.company,
  });

  factory DeviceRegistration.fromJson(Map<String, dynamic> json) =>
      DeviceRegistration(
        kind: DeviceKind.parse(json['kind'] as String?),
        deviceId: json['deviceId'] as String,
        secret: json['secret'] as String,
        label: (json['label'] as String?) ?? '',
        company: Company.fromJson(json['company'] as Map<String, dynamic>),
      );

  final DeviceKind kind;
  final String deviceId;
  final String secret;
  final String label;
  final Company company;

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'deviceId': deviceId,
    'secret': secret,
    'label': label,
    'company': company.toJson(),
  };
}

class EnrolResult {
  const EnrolResult({
    required this.deviceId,
    required this.label,
    required this.secret,
    required this.company,
  });

  factory EnrolResult.fromJson(Map<String, dynamic> json) {
    final device = json['device'] as Map<String, dynamic>;
    return EnrolResult(
      deviceId: device['id'] as String,
      label: (device['label'] as String?) ?? '',
      secret: json['deviceSecret'] as String,
      company: Company.fromJson(json['company'] as Map<String, dynamic>),
    );
  }

  final String deviceId;
  final String label;
  final String secret;
  final Company company;
}

class DriverList {
  const DriverList({
    required this.label,
    required this.company,
    required this.drivers,
  });

  factory DriverList.fromJson(Map<String, dynamic> json) => DriverList(
    label: ((json['device'] as Map<String, dynamic>)['label'] as String?) ?? '',
    company: Company.fromJson(json['company'] as Map<String, dynamic>),
    drivers: (json['drivers'] as List<dynamic>)
        .map((d) => Driver.fromJson(d as Map<String, dynamic>))
        .toList(),
  );

  final String label;
  final Company company;
  final List<Driver> drivers;
}

/// The answer to every sign-in and refresh.
class TokenGrant {
  const TokenGrant({
    required this.accessToken,
    required this.accessTokenExpiresAt,
    required this.refreshToken,
    required this.refreshTokenExpiresAt,
    required this.user,
    required this.company,
    required this.deviceId,
    this.deviceSecret,
  });

  factory TokenGrant.fromJson(Map<String, dynamic> json) => TokenGrant(
    accessToken: json['accessToken'] as String,
    accessTokenExpiresAt: DateTime.parse(
      json['accessTokenExpiresAt'] as String,
    ),
    refreshToken: json['refreshToken'] as String,
    refreshTokenExpiresAt: DateTime.parse(
      json['refreshTokenExpiresAt'] as String,
    ),
    user: AppUser.fromJson(json['user'] as Map<String, dynamic>),
    company: Company.fromJson(json['company'] as Map<String, dynamic>),
    deviceId: (json['device'] as Map<String, dynamic>)['id'] as String,
    deviceSecret: json['deviceSecret'] as String?,
  );

  final String accessToken;
  final DateTime accessTokenExpiresAt;
  final String refreshToken;
  final DateTime refreshTokenExpiresAt;
  final AppUser user;
  final Company company;
  final String deviceId;

  /// Only after a password sign-in that registered this phone.
  final String? deviceSecret;
}

/// The signed-in session, kept in secure storage so the app opens signed in.
class StoredSession {
  const StoredSession({
    required this.refreshToken,
    required this.expiresAt,
    required this.user,
    required this.company,
  });

  factory StoredSession.fromJson(Map<String, dynamic> json) => StoredSession(
    refreshToken: json['refreshToken'] as String,
    expiresAt: DateTime.parse(json['expiresAt'] as String),
    user: AppUser.fromJson(json['user'] as Map<String, dynamic>),
    company: Company.fromJson(json['company'] as Map<String, dynamic>),
  );

  factory StoredSession.fromGrant(TokenGrant grant) => StoredSession(
    refreshToken: grant.refreshToken,
    expiresAt: grant.refreshTokenExpiresAt,
    user: grant.user,
    company: grant.company,
  );

  final String refreshToken;
  final DateTime expiresAt;
  final AppUser user;
  final Company company;

  Map<String, dynamic> toJson() => {
    'refreshToken': refreshToken,
    'expiresAt': expiresAt.toUtc().toIso8601String(),
    'user': user.toJson(),
    'company': company.toJson(),
  };
}

class MeResult {
  const MeResult({
    required this.user,
    required this.company,
    required this.method,
    required this.expiresAt,
  });

  factory MeResult.fromJson(Map<String, dynamic> json) {
    final session = json['session'] as Map<String, dynamic>;
    return MeResult(
      user: AppUser.fromJson(json['user'] as Map<String, dynamic>),
      company: Company.fromJson(json['company'] as Map<String, dynamic>),
      method: session['method'] as String,
      expiresAt: DateTime.parse(session['expiresAt'] as String),
    );
  }

  final AppUser user;
  final Company company;
  final String method;
  final DateTime expiresAt;
}
