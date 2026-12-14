import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../features/records/data/record_background_manager.dart';
import '../network/api_client.dart';
import '../services/fcm_service.dart';
import 'session_cleanup.dart';

class SessionManager extends ChangeNotifier {
  static final SessionManager _instance = SessionManager._internal();
  factory SessionManager() => _instance;
  static SessionManager get instance => _instance;

  SessionManager._internal();

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(
      resetOnError: true,
    ),
  );

  static const String _kAccessToken = 'careid_access_token';
  static const String _kRefreshToken = 'careid_refresh_token';
  static const String _kPhone = 'careid_phone';
  static const String _kPatientId = 'careid_patient_id';
  static const String _kUserId = 'careid_user_id';
  static const String _kChallengeId = 'careid_challenge_id';

  String? _accessToken;
  String? _refreshToken;
  String? _lastChallengeId;
  String _phone = '';
  String _patientId = '';
  String _userId = '';
  bool _isAuthenticated = false;
  Future<void>? _clearingSession;

  String? get accessToken => _accessToken;
  String? get refreshToken => _refreshToken;
  String? get lastChallengeId => _lastChallengeId;
  String get phone => _phone;
  String get patientId => _patientId;
  String get userId => _userId;
  bool get isAuthenticated => _isAuthenticated && _accessToken != null && _accessToken!.isNotEmpty;

  /// Inspects JWT exp claim to detect expiration without requiring third-party library
  static bool isJwtExpired(String? token, {int bufferSeconds = 60}) {
    if (token == null || token.isEmpty) return true;
    try {
      final parts = token.split('.');
      if (parts.length != 3) return false;
      final normalized = base64Url.normalize(parts[1]);
      final payloadString = utf8.decode(base64Url.decode(normalized));
      final payload = jsonDecode(payloadString) as Map<String, dynamic>;
      if (payload['exp'] == null) return false;
      final exp = payload['exp'] as int;
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      return now >= (exp - bufferSeconds);
    } catch (_) {
      return false;
    }
  }

  bool isAccessTokenExpired({int bufferSeconds = 60}) =>
      isJwtExpired(_accessToken, bufferSeconds: bufferSeconds);

  bool isRefreshTokenExpired({int bufferSeconds = 60}) =>
      isJwtExpired(_refreshToken, bufferSeconds: bufferSeconds);

  void _cleanupLegacyPlaintextFile() {
    try {
      if (Platform.isAndroid) {
        const paths = [
          '/data/user/0/com.example.care_id_doctor_app/files/careid_session.json',
          '/data/data/com.example.care_id_doctor_app/files/careid_session.json',
        ];
        for (final p in paths) {
          final f = File(p);
          if (f.existsSync()) {
            f.deleteSync();
          }
        }
      }
    } catch (_) {}
  }

  Future<void> init() async {
    try {
      // 1. Primary & Exclusive: Hardware-backed Keystore FlutterSecureStorage
      String? token;
      String? refresh;
      String? phone;
      String? patientId;
      String? userId;

      try {
        token = await _storage.read(key: _kAccessToken);
        refresh = await _storage.read(key: _kRefreshToken);
        phone = await _storage.read(key: _kPhone);
        patientId = await _storage.read(key: _kPatientId);
        userId = await _storage.read(key: _kUserId);
      } catch (_) {
        // Secure storage platform channel might fail in unit test environment
      }

      // Security hardening: purge any legacy unencrypted session file from disk
      _cleanupLegacyPlaintextFile();

      if (token != null && token.isNotEmpty && refresh != null && refresh.isNotEmpty) {
        _accessToken = token;
        _refreshToken = refresh;
        _phone = (phone != null && phone.isNotEmpty) ? phone : '';
        _patientId = (patientId != null && patientId.isNotEmpty) ? patientId : '';
        _userId = (userId != null && userId.isNotEmpty) ? userId : '';
        _isAuthenticated = true;
        notifyListeners();
      } else {
        _accessToken = null;
        _refreshToken = null;
        _phone = '';
        _patientId = '';
        _userId = '';
        _isAuthenticated = false;
      }
    } catch (_) {}
  }

  void setChallengeId(String challengeId) {
    _lastChallengeId = challengeId;
    _storage.write(key: _kChallengeId, value: challengeId).catchError((_) {});
  }

  void setPhone(String phone) {
    _phone = phone;
    _storage.write(key: _kPhone, value: phone).catchError((_) {});
  }

  Future<void> setSession({
    required String accessToken,
    required String refreshToken,
    String? phone,
    String? patientId,
    String? userId,
  }) async {
    await _clearingSession;
    final incomingPhone = phone?.trim() ?? '';
    final incomingPatientId = patientId?.trim() ?? '';
    final incomingUserId = userId?.trim() ?? '';

    final bool identityChanged =
        (_userId.isNotEmpty && _userId != incomingUserId) ||
        (_patientId.isNotEmpty && _patientId != incomingPatientId) ||
        (_phone.isNotEmpty && _phone != incomingPhone) ||
        (_isAuthenticated &&
            (_accessToken != accessToken ||
                incomingUserId.isNotEmpty ||
                incomingPatientId.isNotEmpty ||
                incomingPhone.isNotEmpty));

    if (identityChanged) {
      await SessionCleanup.clearAllUserCachesAsync();
    }

    _accessToken = accessToken;
    _refreshToken = refreshToken;
    _phone = incomingPhone;
    _patientId = incomingPatientId;
    _userId = incomingUserId;
    _isAuthenticated = true;

    await _persistAll();
    notifyListeners();
  }

  Future<void> updateTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    _accessToken = accessToken;
    _refreshToken = refreshToken;

    try {
      await _storage.write(key: _kAccessToken, value: accessToken);
      await _storage.write(key: _kRefreshToken, value: refreshToken);
    } catch (_) {}

    notifyListeners();
  }

  Future<void> updatePatientId(String patientId) async {
    final oldId = _patientId;
    _patientId = patientId;
    try {
      await _storage.write(key: _kPatientId, value: patientId);
    } catch (_) {}
    if (oldId != patientId && patientId.isNotEmpty) {
      RecordBackgroundManager.instance.onAccountSwitched(patientId);
    }
    notifyListeners();
    unawaited(FcmService.instance.initialize());
  }

  Future<void> _persistAll() async {
    try {
      if (_accessToken != null) await _storage.write(key: _kAccessToken, value: _accessToken!);
      if (_refreshToken != null) await _storage.write(key: _kRefreshToken, value: _refreshToken!);
      await _storage.write(key: _kPhone, value: _phone);
      await _storage.write(key: _kPatientId, value: _patientId);
      await _storage.write(key: _kUserId, value: _userId);
    } catch (_) {}
  }

  Future<void> clearSession({bool revokeDeviceToken = true}) {
    return _clearingSession ??= _clearSession(revokeDeviceToken)
        .whenComplete(() => _clearingSession = null);
  }

  Future<void> _clearSession(bool revokeDeviceToken) async {
    if (revokeDeviceToken) {
      try {
        await FcmService.instance.revokeDeviceToken()
            .timeout(const Duration(seconds: 2));
      } catch (_) {
        // Device cleanup is best effort; local logout must still finish.
      }
      final refreshToken = _refreshToken;
      if (refreshToken != null && refreshToken.isNotEmpty) {
        try {
          await ApiClient.instance.post(
            '/auth/logout',
            body: {'refreshToken': refreshToken},
            retryOn401: false,
          ).timeout(const Duration(seconds: 2));
        } catch (_) {
          // Remote revocation failure cannot prevent local logout.
        }
      }
    }
    _accessToken = null;
    _refreshToken = null;
    _lastChallengeId = null;
    _isAuthenticated = false;
    _phone = '';
    _patientId = '';
    _userId = '';

    try {
      await Future.wait([
        for (final key in [
          _kAccessToken, _kRefreshToken, _kPhone, _kPatientId, _kUserId, _kChallengeId,
        ])
          _storage.delete(key: key),
      ]);
    } catch (_) {}

    _cleanupLegacyPlaintextFile();
    try {
      await SessionCleanup.clearAllUserCachesAsync();
    } catch (_) {
      // A cache cleanup failure must not leave an invalid session visible.
    } finally {
      notifyListeners();
    }
  }
}
