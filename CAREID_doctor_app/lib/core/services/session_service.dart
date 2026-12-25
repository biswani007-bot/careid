import 'dart:async';
import 'package:flutter/painting.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SessionService {
  static final SessionService _instance = SessionService._internal();
  factory SessionService() => _instance;
  SessionService._internal();

  static const String _keyAccessToken = 'careid_doctor_access_token';
  static const String _keyRefreshToken = 'careid_doctor_refresh_token';
  static const String _keyUserId = 'careid_doctor_user_id';
  static const String _keyDoctorId = 'careid_doctor_profile_id';
  static const String _keyDoctorName = 'careid_doctor_name';
  static const String _keyDoctorSpecialization = 'careid_doctor_specialization';
  static const String _keyDoctorFacility = 'careid_doctor_facility';
  static const String _keyDoctorLicense = 'careid_doctor_license';
  static const String _keyPhone = 'careid_doctor_phone';
  static const String _keyRoles = 'careid_doctor_roles';
  static const String _keyPermissions = 'careid_doctor_permissions';
  static const String _keyPracticeType = 'careid_doctor_practice_type';
  static const String _keyRecentPatientIds = 'careid_recent_patient_ids';

  SharedPreferences? _prefs;
  Completer<void>? _initCompleter;
  String? _cachedAccessToken;
  static final List<void Function()> _sessionResetListeners = [];

  static void registerSessionResetListener(void Function() listener) {
    if (!_sessionResetListeners.contains(listener)) {
      _sessionResetListeners.add(listener);
    }
  }

  void _notifySessionReset() {
    for (final cb in _sessionResetListeners) {
      cb();
    }
    try {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    } catch (_) {}
  }

  String? get cachedAccessToken => _cachedAccessToken;

  Future<void> init() async {
    if (_prefs != null) return;
    if (_initCompleter != null) return _initCompleter!.future;
    _initCompleter = Completer<void>();
    try {
      _prefs = await SharedPreferences.getInstance();
      _cachedAccessToken = _prefs?.getString(_keyAccessToken);
      _initCompleter!.complete();
    } catch (e) {
      _initCompleter!.completeError(e);
      rethrow;
    } finally {
      _initCompleter = null;
    }
  }

  Future<void> saveAuthTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await init();
    final previousAccessToken = _cachedAccessToken ?? _prefs?.getString(_keyAccessToken);
    final tokenChanged = previousAccessToken != null && previousAccessToken != accessToken;
    _cachedAccessToken = accessToken;
    if (tokenChanged) {
      // Prevent leaking cached recent patient IDs / avatars across doctor accounts
      // when a new account signs in without an explicit logout.
      await _prefs?.remove(_keyRecentPatientIds);
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      _notifySessionReset();
    }
    await Future.wait([
      if (_prefs != null) _prefs!.setString(_keyAccessToken, accessToken),
      if (_prefs != null) _prefs!.setString(_keyRefreshToken, refreshToken),
    ]);
  }

  Future<String?> getAccessToken() async {
    if (_cachedAccessToken != null) return _cachedAccessToken;
    await init();
    _cachedAccessToken = _prefs?.getString(_keyAccessToken);
    return _cachedAccessToken;
  }

  Future<String?> getRefreshToken() async {
    await init();
    return _prefs?.getString(_keyRefreshToken);
  }

  Future<void> saveUserProfile({
    required String userId,
    required String phone,
    List<String>? roles,
    List<String>? permissions,
  }) async {
    await init();
    if (_prefs == null) return;
    await Future.wait([
      _prefs!.setString(_keyUserId, userId),
      _prefs!.setString(_keyPhone, phone),
      if (roles != null) _prefs!.setStringList(_keyRoles, roles),
      if (permissions != null) _prefs!.setStringList(_keyPermissions, permissions),
    ]);
  }

  Future<void> saveDoctorProfile({
    required String doctorId,
    required String fullName,
    String? specialization,
    String? facility,
    String? licenseNumber,
    String? practiceType,
  }) async {
    await init();
    if (_prefs == null) return;
    await Future.wait([
      _prefs!.setString(_keyDoctorId, doctorId),
      _prefs!.setString(_keyDoctorName, fullName),
      if (specialization != null)
        _prefs!.setString(_keyDoctorSpecialization, specialization),
      if (facility != null) _prefs!.setString(_keyDoctorFacility, facility),
      if (licenseNumber != null)
        _prefs!.setString(_keyDoctorLicense, licenseNumber),
      if (practiceType != null) _prefs!.setString(_keyPracticeType, practiceType),
    ]);
  }

  Future<String> getDoctorPracticeType() async {
    await init();
    return _prefs?.getString(_keyPracticeType) ?? '';
  }

  Future<bool> isVeterinarianSession() async {
    final roles = await getRoles();
    final upperRoles = roles.map((r) => r.trim().toUpperCase()).toList();
    final practiceType = (await getDoctorPracticeType()).trim().toUpperCase();
    if (practiceType == 'VETERINARY_MEDICINE' || practiceType.contains('VET')) {
      return true;
    }
    if (practiceType == 'HUMAN_HEALTHCARE') {
      return false;
    }
    return upperRoles.contains('VETERINARIAN') ||
        upperRoles.contains('VET') ||
        upperRoles.contains('DOCTOR_VET');
  }

  Future<void> recordViewedPatient(String patientId) async {
    if (patientId.isEmpty) return;
    await init();
    final list = _prefs?.getStringList(_keyRecentPatientIds) ?? [];
    list.remove(patientId);
    list.insert(0, patientId);
    if (list.length > 10) {
      list.removeRange(10, list.length);
    }
    await _prefs?.setStringList(_keyRecentPatientIds, list);
  }

  Future<List<String>> getRecentPatientIds() async {
    await init();
    return _prefs?.getStringList(_keyRecentPatientIds) ?? [];
  }

  Future<String?> getUserId() async {
    await init();
    return _prefs?.getString(_keyUserId);
  }

  Future<String?> getDoctorId() async {
    await init();
    return _prefs?.getString(_keyDoctorId);
  }

  Future<String> getDoctorName() async {
    await init();
    return _prefs?.getString(_keyDoctorName) ?? '';
  }

  Future<String> getDoctorSpecialization() async {
    await init();
    return _prefs?.getString(_keyDoctorSpecialization) ?? '';
  }

  Future<String> getDoctorFacility() async {
    await init();
    return _prefs?.getString(_keyDoctorFacility) ?? '';
  }

  Future<String> getDoctorLicense() async {
    await init();
    return _prefs?.getString(_keyDoctorLicense) ?? '';
  }

  Future<String?> getPhone() async {
    await init();
    return _prefs?.getString(_keyPhone);
  }

  Future<List<String>> getRoles() async {
    await init();
    return _prefs?.getStringList(_keyRoles) ?? [];
  }

  Future<List<String>> getPermissions() async {
    await init();
    return _prefs?.getStringList(_keyPermissions) ?? [];
  }

  Future<bool> isLoggedIn() async {
    final token = await getAccessToken();
    return token != null && token.isNotEmpty;
  }

  Future<void> clearSession() async {
    _cachedAccessToken = null;
    _notifySessionReset();
    await init();
    if (_prefs == null) return;
    await Future.wait([
      _prefs!.remove(_keyAccessToken),
      _prefs!.remove(_keyRefreshToken),
      _prefs!.remove(_keyUserId),
      _prefs!.remove(_keyDoctorId),
      _prefs!.remove(_keyDoctorName),
      _prefs!.remove(_keyDoctorSpecialization),
      _prefs!.remove(_keyDoctorFacility),
      _prefs!.remove(_keyDoctorLicense),
      _prefs!.remove(_keyPhone),
      _prefs!.remove(_keyRoles),
      _prefs!.remove(_keyPermissions),
      _prefs!.remove(_keyPracticeType),
      _prefs!.remove(_keyRecentPatientIds),
    ]);
  }
}
