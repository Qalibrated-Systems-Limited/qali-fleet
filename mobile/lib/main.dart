import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/server_address.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The server this phone was pointed at, before any API client is built.
  final stored = await const SecureServerAddressStore().read();
  runApp(
    ProviderScope(
      overrides: [storedServerAddressProvider.overrideWithValue(stored)],
      child: const QaliFleetApp(),
    ),
  );
}
