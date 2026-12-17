import 'dart:async';
import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_constants.dart';
import '../../../core/services/fcm_service.dart';
import '../../../core/session/session_cleanup.dart';
import '../../../core/session/session_manager.dart';

class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  static AuthService get instance => _instance;

  AuthService._internal();

  final ApiClient _client = ApiClient.instance;
  Map<String, String>? get _localOtpHeaders {
    const key = String.fromEnvironment('CAREID_LOCAL_PATIENT_OTP_KEY');
    const configuredApi = String.fromEnvironment('API_BASE_URL');
    final api = Uri.tryParse(configuredApi);
    if (!kDebugMode || key.isEmpty || api?.host != '127.0.0.1' ||
        api?.scheme != 'http' || configuredApi != ApiConstants.baseUrl) {
      return null;
    }
    return {'x-careid-local-otp-key': key};
  }

  bool _activeDemoFlow = false;

  bool get isDemoFlow => _activeDemoFlow;
  void setDemoFlow(bool value) => _activeDemoFlow = value;

  static String maskEmail(String email) {
    final trimmed = email.trim();
    final atIndex = trimmed.indexOf('@');
    if (atIndex <= 1) return trimmed;
    final local = trimmed.substring(0, atIndex);
    final domain = trimmed.substring(atIndex);
    return '${local[0]}***${local.length > 2 ? local[local.length - 1] : ''}$domain';
  }

  /// Requests a 6-digit email OTP via Brevo for SIGNUP or LOGIN
  Future<ApiResponse<String>> requestEmailOtp({
    required String email,
    required String purpose,
    String? phone,
    String role = 'PATIENT',
  }) async {
    _activeDemoFlow = false;
    final cleanEmail = email.trim().toLowerCase();
    final body = <String, dynamic>{
      'email': cleanEmail,
      'purpose': purpose,
      'role': role,
      if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
    };

    final response = await _client.post(
      '/auth/email-otp/request',
      body: body,
      retryOn401: false,
    );

    if (response.isSuccess && response.data is Map) {
      final map = response.data as Map<String, dynamic>;
      final inner = map['data'] is Map ? map['data'] as Map<String, dynamic> : map;
      final challengeId = inner['challengeId']?.toString() ?? map['challengeId']?.toString();
      if (challengeId != null && challengeId.isNotEmpty) {
        return ApiResponse.success(response.statusCode, challengeId);
      }
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to send verification email',
    );
  }

  /// Resends a 6-digit email OTP via Brevo
  Future<ApiResponse<String>> resendEmailOtp({
    required String challengeId,
    required String purpose,
    String? email,
  }) async {
    final body = <String, dynamic>{
      'challengeId': challengeId,
      'purpose': purpose,
      if (email != null && email.trim().isNotEmpty) 'email': email.trim().toLowerCase(),
    };
    final response = await _client.post(
      '/auth/email-otp/resend',
      body: body,
      retryOn401: false,
    );
    if (response.isSuccess && response.data is Map) {
      final map = response.data as Map<String, dynamic>;
      final inner = map['data'] is Map ? map['data'] as Map<String, dynamic> : map;
      final nextId = inner['challengeId']?.toString() ?? map['challengeId']?.toString() ?? challengeId;
      return ApiResponse.success(response.statusCode, nextId);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to resend verification email',
    );
  }

  /// Verifies a 6-digit email OTP and persists the authenticated session
  Future<ApiResponse<Map<String, dynamic>>> verifyEmailOtp({
    required String challengeId,
    required String otpCode,
    required String email,
    required String purpose,
    String role = 'PATIENT',
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final body = <String, dynamic>{
      'challengeId': challengeId,
      'otpCode': otpCode.trim(),
      'email': cleanEmail,
      'purpose': purpose,
      'role': role,
    };

    final response = await _client.post(
      '/auth/email-otp/verify',
      body: body,
      retryOn401: false,
    );

    if (response.isSuccess && response.data is Map) {
      final map = response.data as Map<String, dynamic>;
      final inner = map['data'] is Map ? map['data'] as Map<String, dynamic> : map;
      final accessToken = inner['accessToken']?.toString() ?? map['accessToken']?.toString();
      final refreshToken = inner['refreshToken']?.toString() ?? map['refreshToken']?.toString();

      if (accessToken != null && refreshToken != null) {
        final userObj = inner['user'] is Map ? inner['user'] as Map<String, dynamic> : null;
        final userId = userObj?['id']?.toString() ?? inner['userId']?.toString();
        final phone = userObj?['phone']?.toString() ?? '';
        final patientObj = inner['patientProfile'] is Map
            ? inner['patientProfile'] as Map<String, dynamic>
            : (userObj?['patientProfile'] is Map ? userObj!['patientProfile'] as Map<String, dynamic> : null);
        final patientId = inner['patientId']?.toString() ?? patientObj?['id']?.toString();

        SessionCleanup.clearAllUserCaches();
        await SessionManager.instance.setSession(
          accessToken: accessToken,
          refreshToken: refreshToken,
          phone: phone,
          userId: userId,
          patientId: patientId,
        );
        unawaited(FcmService.instance.registerDeviceToken());
        return ApiResponse.success(response.statusCode, inner);
      }
    }

    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to verify OTP code',
    );
  }

  /// Explicitly registers an isolated demo testing account (`demo:<phone>`).
  Future<ApiResponse<Map<String, dynamic>>> registerDemoAccount({
    required String phone,
    String role = 'PATIENT',
    String? fullName,
  }) async {
    final cleanPhone = phone.trim().replaceAll(' ', '');
    final body = <String, dynamic>{
      'phone': cleanPhone,
      'role': role,
    };
    if (fullName != null && fullName.trim().isNotEmpty) {
      body['fullName'] = fullName.trim();
    }
    final response = await _client.post(
      '/auth/demo/register',
      body: body,
      retryOn401: false,
    );
    if (response.isSuccess && response.data is Map) {
      final map = Map<String, dynamic>.from(response.data as Map);
      final inner = map['data'] is Map ? Map<String, dynamic>.from(map['data'] as Map) : map;
      return ApiResponse.success(response.statusCode, inner);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to register demo account',
    );
  }

  /// Requests a 6-digit OTP for the given phone number (E.164 format: +16505550004)
  Future<ApiResponse<String>> requestOtp(String phone, {String? role, bool isDemo = false}) async {
    _activeDemoFlow = isDemo;
    final cleanPhone = phone.trim().replaceAll(' ', '');
    final body = <String, dynamic>{'phone': cleanPhone};
    if (role != null && role.isNotEmpty) body['role'] = role;
    if (isDemo) body['isDemo'] = true;

    final response = await _client.post(
      '/auth/otp/request',
      body: body,
      headers: _localOtpHeaders,
      retryOn401: false,
    );

    if (response.isSuccess && response.data is Map) {
      final map = response.data as Map<String, dynamic>;
      final inner = map['data'] is Map ? map['data'] as Map<String, dynamic> : map;
      final challengeId = inner['challengeId']?.toString() ?? map['challengeId']?.toString();
      if (challengeId != null && challengeId.isNotEmpty) {
        return ApiResponse.success(response.statusCode, challengeId);
      }
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to request OTP challenge',
    );
  }

  /// Verifies OTP code with challengeId
  Future<ApiResponse<Map<String, dynamic>>> verifyOtp({
    required String challengeId,
    required String otpCode,
    required String phone,
    String? role,
    bool? isDemo,
  }) async {
    final cleanPhone = phone.trim().replaceAll(' ', '');
    final body = <String, dynamic>{
      'challengeId': challengeId,
      'otpCode': otpCode.trim(),
      'phone': cleanPhone,
    };
    if (role != null && role.isNotEmpty) body['role'] = role;
    if (isDemo ?? _activeDemoFlow) body['isDemo'] = true;

    final response = await _client.post(
      '/auth/otp/verify',
      body: body,
      headers: _localOtpHeaders,
      retryOn401: false,
    );

    if (response.isSuccess && response.data is Map) {
      final map = response.data as Map<String, dynamic>;
      final inner = map['data'] is Map ? map['data'] as Map<String, dynamic> : map;
      final accessToken = inner['accessToken']?.toString() ?? map['accessToken']?.toString();
      final refreshToken = inner['refreshToken']?.toString() ?? map['refreshToken']?.toString();

      if (accessToken != null && refreshToken != null) {
        final userObj = inner['user'] is Map ? inner['user'] as Map<String, dynamic> : null;
        final userId = userObj?['id']?.toString() ?? inner['userId']?.toString();
        final patientObj = inner['patientProfile'] is Map
            ? inner['patientProfile'] as Map<String, dynamic>
            : (userObj?['patientProfile'] is Map ? userObj!['patientProfile'] as Map<String, dynamic> : null);
        final patientId = inner['patientId']?.toString() ?? patientObj?['id']?.toString();

        SessionCleanup.clearAllUserCaches();
        await SessionManager.instance.setSession(
          accessToken: accessToken,
          refreshToken: refreshToken,
          phone: cleanPhone,
          userId: userId,
          patientId: patientId,
        );
        unawaited(FcmService.instance.registerDeviceToken());
        return ApiResponse.success(response.statusCode, inner);
      }
    }

    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to verify OTP code',
    );
  }

  /// Lists active user sessions from GET /auth/sessions
  Future<ApiResponse<List<Map<String, dynamic>>>> getActiveSessions() async {
    final response = await _client.get('/auth/sessions');
    if (response.isSuccess) {
      dynamic raw = response.data;
      if (raw is Map && raw['data'] != null) {
        raw = raw['data'];
      }
      if (raw is List) {
        final list = raw
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        return ApiResponse.success(response.statusCode, list);
      }
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load sessions',
    );
  }

  /// Revokes a specific session via DELETE /auth/sessions/:sessionId
  Future<ApiResponse<dynamic>> revokeSession(String sessionId) async {
    return await _client.delete('/auth/sessions/$sessionId');
  }

  /// Revokes all other sessions via DELETE /auth/sessions
  Future<ApiResponse<dynamic>> revokeOtherSessions() async {
    return await _client.delete('/auth/sessions');
  }
}

