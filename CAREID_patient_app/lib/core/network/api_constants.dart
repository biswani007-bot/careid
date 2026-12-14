import 'package:flutter/foundation.dart';

class ApiConstants {
  ApiConstants._();

  static const String localBackendUrl = 'http://127.0.0.1:3001/api/v1';
  static const String lanBackendUrl = String.fromEnvironment(
    'LAN_BACKEND_URL',
    defaultValue: '',
  );
  static const String emulatorBackendUrl = 'http://10.0.2.2:3001/api/v1';
  static const String hostedBackendUrl = 'https://careapi.vnvision.in/api/v1';

  /// Compile-time flags to explicitly control target environment:
  /// e.g. flutter run --dart-define=USE_LOCAL_BACKEND=true
  /// or flutter run --dart-define=API_BASE_URL=http://127.0.0.1:3001/api/v1
  static const bool _explicitLocal = bool.fromEnvironment(
    'USE_LOCAL_BACKEND',
    defaultValue: false,
  );
  static const bool _explicitHosted = bool.fromEnvironment(
    'USE_HOSTED_BACKEND',
    defaultValue: false,
  );

  static String _activeLocalUrl = localBackendUrl;

  static bool _isLocalHostUri(Uri? uri) {
    final host = uri?.host.toLowerCase() ?? '';
    return host == 'localhost' || host == '127.0.0.1' || host == '10.0.2.2';
  }

  static bool get isUsingLocalBackend {
    if (kReleaseMode && !_explicitLocal) return false;
    const String custom = String.fromEnvironment('API_BASE_URL');
    if (custom.isNotEmpty) {
      return _isLocalHostUri(Uri.tryParse(custom));
    }
    if (_explicitHosted) return false;
    return _explicitLocal || kDebugMode;
  }

  static String get baseUrl {
    const String custom = String.fromEnvironment('API_BASE_URL');
    if (custom.isNotEmpty) {
      final parsed = Uri.tryParse(custom);
      if (kReleaseMode && !_explicitLocal) {
        if (parsed == null ||
            parsed.scheme.toLowerCase() != 'https' ||
            _isLocalHostUri(parsed)) {
          return hostedBackendUrl;
        }
        return custom;
      }
      if (isUsingLocalBackend && _activeLocalUrl != localBackendUrl) {
        return _activeLocalUrl;
      }
      return custom;
    }
    if (kReleaseMode || _explicitHosted) return hostedBackendUrl;
    if (_explicitLocal || kDebugMode) return _activeLocalUrl;
    return hostedBackendUrl;
  }

  /// Rotates between USB adb-reverse localhost and Wi-Fi LAN IP when a local
  /// transport fails with SocketException (compare-and-swap avoids parallel
  /// requests double-rotating past the working fallback).
  static bool switchToNextLocalFallback([String? failedBaseUrl]) {
    if (!isUsingLocalBackend) return false;
    const String custom = String.fromEnvironment('API_BASE_URL');
    if (custom.isNotEmpty) return false;
    if (failedBaseUrl != null && _activeLocalUrl != failedBaseUrl) {
      // Another parallel request already switched away from failedBaseUrl.
      return true;
    }
    final candidates = <String>[
      localBackendUrl,
      if (lanBackendUrl.isNotEmpty) lanBackendUrl,
      emulatorBackendUrl,
    ];
    if (candidates.length < 2) return false;
    final idx = candidates.indexOf(_activeLocalUrl);
    final nextIdx = (idx + 1) % candidates.length;
    _activeLocalUrl = candidates[nextIdx];
    debugPrint('[ApiConstants] Switched local backend URL to $_activeLocalUrl');
    return true;
  }

  /// Resets local backend routing back to the primary USB adb-reverse URL.
  static void resetToPrimaryLocal() {
    if (_activeLocalUrl != localBackendUrl) {
      _activeLocalUrl = localBackendUrl;
      debugPrint('[ApiConstants] Reset local backend URL to $_activeLocalUrl');
    }
  }

  // API Call Timeouts (Strict compliance with guidelines)
  static const Duration connectTimeout = Duration(seconds: 6);
  static const Duration receiveTimeout = Duration(seconds: 12);
  static const Duration fileDownloadTimeout = Duration(seconds: 15);

  // Staging Test Defaults
  static const String defaultPhone = '+16505550004';
  static const String defaultOtp = '123456';
  static const String defaultPatientId = '787e5187-7859-4320-bb1a-465a57dd086a';
  static const String defaultUserId = '04be3d93-a0c5-49e9-93a3-d14cbd80c115';
}
