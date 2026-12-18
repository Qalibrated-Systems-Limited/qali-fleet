import 'dart:io' show Platform;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// What the server records about the phone at registration.
class DeviceDetails {
  const DeviceDetails({
    required this.platform,
    required this.model,
    required this.appVersion,
  });

  final String platform; // android | ios
  final String model;
  final String appVersion;

  Map<String, dynamic> toJson() => {
    'platform': platform,
    'model': model,
    'appVersion': appVersion,
  };

  static Future<DeviceDetails> read() async {
    var appVersion = '';
    var model = '';
    try {
      final info = await PackageInfo.fromPlatform();
      appVersion = '${info.version}+${info.buildNumber}';
    } on Object {
      // Not fatal: the version is for the office's device list only.
    }
    try {
      final plugin = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final a = await plugin.androidInfo;
        model = '${a.manufacturer} ${a.model}';
      } else if (Platform.isIOS) {
        final i = await plugin.iosInfo;
        model = i.utsname.machine;
      }
    } on Object {
      // As above.
    }
    return DeviceDetails(
      platform: Platform.isIOS ? 'ios' : 'android',
      model: _clip(model, 120),
      appVersion: _clip(appVersion, 40),
    );
  }

  static String _clip(String s, int max) =>
      s.length <= max ? s : s.substring(0, max);
}
