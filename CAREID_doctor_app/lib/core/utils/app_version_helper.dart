import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AppVersionInfo {
  final String version;
  final String buildNumber;

  const AppVersionInfo({
    required this.version,
    required this.buildNumber,
  });

  String get displayVersion =>
      buildNumber.isNotEmpty ? '$version (Build $buildNumber)' : version;
}

/// Reads installed application version metadata from the native platform
/// without hardcoding version numbers.
class AppVersionHelper {
  static const MethodChannel _channel =
      MethodChannel('com.careid.doctor/app_info');

  static AppVersionInfo? _cached;

  @visibleForTesting
  static AppVersionInfo? testOverride;

  static void resetCache() {
    _cached = null;
  }

  static Future<AppVersionInfo?> getAppVersion() async {
    if (testOverride != null) return testOverride;
    if (_cached != null) return _cached;
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'getAppVersion',
      );
      final version = result?['version']?.toString().trim() ?? '';
      final buildNumber = result?['buildNumber']?.toString().trim() ?? '';
      if (version.isEmpty) return null;
      _cached = AppVersionInfo(version: version, buildNumber: buildNumber);
      return _cached;
    } catch (_) {
      return null;
    }
  }
}
