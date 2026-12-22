import 'package:dio/dio.dart';

import '../core/api/envelope.dart';
import '../core/auth/auth_api.dart';
import 'fleet_data.dart';
import 'fleet_events.dart';

/// One answer from GET /fleet/sync.
class FleetSyncPage {
  const FleetSyncPage({
    required this.setupVersion,
    required this.setup,
    required this.events,
    required this.last,
    required this.more,
    required this.rights,
  });

  factory FleetSyncPage.fromJson(Json j) {
    final setup = j['setup'] as Map<String, dynamic>?;
    final me = (j['me'] as Map<String, dynamic>?) ?? const {};
    return FleetSyncPage(
      setupVersion: (setup?['version'] as num?)?.toInt() ?? 0,
      setup: setup?['data'] as Map<String, dynamic>?,
      events: [
        for (final e in (j['events'] as List<dynamic>? ?? const []))
          FleetEvent.fromServer(
            (e as Map<dynamic, dynamic>).cast<String, dynamic>(),
          ),
      ],
      last: (j['last'] as num?)?.toInt() ?? 0,
      more: j['more'] == true,
      rights: FleetRights(
        approveRenewals: me['approveRenewals'] == true,
        confirmCash: me['confirmCash'] == true,
      ),
    );
  }

  /// 0 when the company has no fleet setup yet.
  final int setupVersion;

  /// The setup, only when it is newer than the one the phone has.
  final Json? setup;
  final List<FleetEvent> events;
  final int last;
  final bool more;
  final FleetRights rights;
}

/// What the signed-in person may decide, from the server's role lists.
class FleetRights {
  const FleetRights({this.approveRenewals = false, this.confirmCash = false});

  factory FleetRights.fromJson(Json? j) => FleetRights(
    approveRenewals: j?['approveRenewals'] == true,
    confirmCash: j?['confirmCash'] == true,
  );

  final bool approveRenewals;
  final bool confirmCash;

  Json toJson() => {
    'approveRenewals': approveRenewals,
    'confirmCash': confirmCash,
  };

  @override
  bool operator ==(Object other) =>
      other is FleetRights &&
      other.approveRenewals == approveRenewals &&
      other.confirmCash == confirmCash;

  @override
  int get hashCode => Object.hash(approveRenewals, confirmCash);
}

class FleetPushResult {
  const FleetPushResult({required this.accepted, required this.refused});
  final List<String> accepted;

  /// id → the server's reason.
  final Map<String, String> refused;
}

abstract class FleetApi {
  Future<FleetSyncPage> pull(
    String accessToken, {
    required int after,
    required int setupVersion,
  });
  Future<FleetPushResult> push(String accessToken, List<FleetEvent> events);
}

class DioFleetApi implements FleetApi {
  DioFleetApi(this._dio);
  final Dio _dio;

  @override
  Future<FleetSyncPage> pull(
    String accessToken, {
    required int after,
    required int setupVersion,
  }) async => FleetSyncPage.fromJson(
    await _send(
      'GET',
      '/fleet/sync',
      accessToken,
      query: {'after': after, 'setup': setupVersion},
    ),
  );

  @override
  Future<FleetPushResult> push(
    String accessToken,
    List<FleetEvent> events,
  ) async {
    final j = await _send(
      'POST',
      '/fleet/events',
      accessToken,
      body: {
        'events': [for (final e in events) e.toServer()],
      },
    );
    return FleetPushResult(
      accepted: [
        for (final x in (j['accepted'] as List<dynamic>? ?? const [])) '$x',
      ],
      refused: {
        for (final r in (j['refused'] as List<dynamic>? ?? const []))
          '${(r as Map<dynamic, dynamic>)['id']}': '${r['reason']}',
      },
    );
  }

  Future<Json> _send(
    String method,
    String path,
    String accessToken, {
    Map<String, dynamic>? query,
    Json? body,
  }) async {
    try {
      final r = await _dio.request<Object?>(
        path,
        data: body,
        queryParameters: query,
        options: Options(
          method: method,
          headers: {'Authorization': 'Bearer $accessToken'},
        ),
      );
      return unwrapEnvelope(r.data, status: r.statusCode);
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }
}
