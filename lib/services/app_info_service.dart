import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AppInfoService {
  const AppInfoService();
  Future<Map<String, String>> read() async {
    try {
      final info = await const MethodChannel(
        'leon/app_info',
      ).invokeMapMethod<String, String>('read');
      if (info != null) return info;
    } on MissingPluginException {
      // Desktop/widget tests do not have the native mobile channel.
    } on PlatformException {
      // Support remains usable when platform metadata cannot be read.
    }
    return {
      'App': 'AEON',
      'Platform': defaultTargetPlatform.name,
      'Version': 'Unavailable',
      'Build': 'Unavailable',
    };
  }
}

final appInfoServiceProvider = Provider((ref) => const AppInfoService());
final appInfoProvider = FutureProvider(
  (ref) => ref.read(appInfoServiceProvider).read(),
);
