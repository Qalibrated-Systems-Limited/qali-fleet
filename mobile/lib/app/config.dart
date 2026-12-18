/// Build settings, passed at build time:
///
///     flutter run --dart-define-from-file=config/dev.json
///
/// `API_BASE_URL` is the qali-suite server. From the Android emulator the
/// computer running `npm run dev` is `http://10.0.2.2:3000`. A real phone on
/// the same Wi-Fi uses the computer's address, e.g. `http://192.168.1.20:3000`.
class AppConfig {
  const AppConfig({required this.flavor, required this.apiBaseUrl});

  factory AppConfig.fromEnvironment() => const AppConfig(
    flavor: String.fromEnvironment('FLAVOR', defaultValue: 'dev'),
    apiBaseUrl: String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'http://10.0.2.2:3000',
    ),
  );

  final String flavor;
  final String apiBaseUrl;

  bool get isProd => flavor == 'prod';

  /// Root of the mobile API, e.g. `http://10.0.2.2:3000/api/mobile/v1`.
  String get mobileApiRoot {
    final base = apiBaseUrl.endsWith('/')
        ? apiBaseUrl.substring(0, apiBaseUrl.length - 1)
        : apiBaseUrl;
    return '$base/api/mobile/v1';
  }
}
