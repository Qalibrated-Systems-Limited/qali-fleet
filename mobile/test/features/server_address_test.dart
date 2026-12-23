import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qalifleet/app/server_address.dart';
import 'package:qalifleet/core/auth/auth_controller.dart';
import 'package:qalifleet/features/auth/server_address_card.dart';

/// Answers every request with [body] and [status].
class _Fixed implements HttpClientAdapter {
  _Fixed(this.status, this.body);
  final int status;
  final Object body;
  final seen = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? _,
    Future<void>? _,
  ) async {
    seen.add(o.uri.toString());
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Dio _dio(int status, Object body) =>
    Dio(BaseOptions(validateStatus: (_) => true))
      ..httpClientAdapter = _Fixed(status, body);

void main() {
  group('normaliseServerAddress', () {
    test('adds https to a name and http to a local address', () {
      expect(
        normaliseServerAddress(' fleet.example.com/ '),
        'https://fleet.example.com',
      );
      expect(
        normaliseServerAddress('192.168.1.20:3100'),
        'http://192.168.1.20:3100',
      );
      expect(
        normaliseServerAddress('172.16.0.146:3100'),
        'http://172.16.0.146:3100',
      );
      expect(normaliseServerAddress('localhost:3100'), 'http://localhost:3100');
      expect(
        normaliseServerAddress('http://fleet.example.com'),
        'http://fleet.example.com',
      );
    });

    test('refuses what is not a server address', () {
      for (final bad in [
        '',
        '   ',
        'ftp://x.com',
        'https://',
        'https://x.com/?a=1',
        'mailto:me@x.com',
      ]) {
        expect(normaliseServerAddress(bad), isNull, reason: bad);
      }
    });
  });

  group('checkServer', () {
    test('accepts a QaliFleet server', () async {
      final r = await checkServer(
        'https://f.test',
        dio: _dio(200, {
          'ok': true,
          'service': 'qalifleet',
          'version': '0.3.0',
        }),
      );
      expect(r, isA<ServerOk>());
      expect((r as ServerOk).version, '0.3.0');
    });

    test('refuses another website', () async {
      final r = await checkServer(
        'https://f.test',
        dio: _dio(404, {'message': 'not found'}),
      );
      expect((r as ServerProblem).message, contains('not a QaliFleet server'));
    });

    test('says so when the server cannot reach its database', () async {
      final r = await checkServer(
        'https://f.test',
        dio: _dio(503, {'ok': false, 'service': 'qalifleet'}),
      );
      expect((r as ServerProblem).message, contains('database'));
    });
  });

  group('the chosen server', () {
    test('is kept, and the API clients follow it', () async {
      final store = MemoryServerAddressStore();
      final c = ProviderContainer(
        overrides: [serverAddressStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c.dispose);
      expect(
        c.read(appConfigProvider).mobileApiRoot,
        'http://10.0.2.2:3100/api/mobile/v1',
      );

      await c.read(serverAddressProvider.notifier).set('fleet.example.com');
      expect(store.value, 'https://fleet.example.com');
      expect(
        c.read(appConfigProvider).mobileApiRoot,
        'https://fleet.example.com/api/mobile/v1',
      );

      // Going back to the build's default stores nothing.
      await c.read(serverAddressProvider.notifier).set('http://10.0.2.2:3100');
      expect(store.value, isNull);
    });

    test('a stored one is used from launch', () {
      final c = ProviderContainer(
        overrides: [
          storedServerAddressProvider.overrideWithValue(
            'https://saved.example.com',
          ),
        ],
      );
      addTearDown(c.dispose);
      expect(
        c.read(appConfigProvider).mobileApiRoot,
        'https://saved.example.com/api/mobile/v1',
      );
    });
  });

  group('the dialog', () {
    Future<(ProviderContainer, MemoryServerAddressStore, List<String>)> open(
      WidgetTester tester,
      ServerCheck answer,
    ) async {
      final store = MemoryServerAddressStore();
      final asked = <String>[];
      final c = ProviderContainer(
        overrides: [
          serverAddressStoreProvider.overrideWithValue(store),
          serverCheckerProvider.overrideWithValue((a) async {
            asked.add(a);
            return answer;
          }),
        ],
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: const MaterialApp(home: Scaffold(body: ServerAddressCard())),
        ),
      );
      await tester.tap(find.text('Change'));
      await tester.pumpAndSettle();
      return (c, store, asked);
    }

    testWidgets('checks the address before saving it', (tester) async {
      final (c, store, asked) = await open(tester, const ServerOk('0.3.0'));
      await tester.enterText(
        find.byKey(const Key('server-address-field')),
        'fleet.example.com',
      );
      await tester.tap(find.text('Check and save'));
      await tester.pumpAndSettle();
      expect(asked, ['https://fleet.example.com']);
      expect(store.value, 'https://fleet.example.com');
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('fleet.example.com'), findsOneWidget);
      expect(c.read(serverAddressProvider), 'https://fleet.example.com');
    });

    testWidgets('keeps the old address when the check fails', (tester) async {
      final (c, store, _) = await open(
        tester,
        const ServerProblem('Could not reach that address.'),
      );
      await tester.enterText(
        find.byKey(const Key('server-address-field')),
        'wrong.example.com',
      );
      await tester.tap(find.text('Check and save'));
      await tester.pumpAndSettle();
      expect(find.text('Could not reach that address.'), findsOneWidget);
      expect(store.value, isNull);
      expect(c.read(serverAddressProvider), 'http://10.0.2.2:3100');
    });

    testWidgets('refuses something that is not an address without asking', (
      tester,
    ) async {
      final (_, _, asked) = await open(tester, const ServerOk(null));
      await tester.enterText(
        find.byKey(const Key('server-address-field')),
        'not an address',
      );
      await tester.tap(find.text('Check and save'));
      await tester.pumpAndSettle();
      expect(asked, isEmpty);
      expect(find.textContaining('Write the address'), findsOneWidget);
    });
  });
}
