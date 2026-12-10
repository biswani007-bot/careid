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
  bool _activeDemoFlow = false;

  bool get isDemoFlow => _activeDemoFlow;
  void setDemoFlow(bool value) => _activeDemoFlow = value;

  /// Explicitly registers an isolated demo testing account (demo:<phone>)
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

  /// Ensures an active authenticated session for the app in debug mode only.
  Future<bool> ensureAuthenticatedSession() async {
    if (!kDebugMode) {
      return false;
    }
    if (SessionManager.instance.isAuthenticated) {
      return true;
    }

    try {
      final reqRes = await requestOtp(ApiConstants.defaultPhone, role: 'PATIENT');
      if (!reqRes.isSuccess || reqRes.data == null) {
        return false;
      }

      final verRes = await verifyOtp(
        challengeId: reqRes.data!,
        otpCode: ApiConstants.defaultOtp,
        phone: ApiConstants.defaultPhone,
        role: 'PATIENT',
      );

      return verRes.isSuccess;
    } catch (_) {
      return false;
    }
  }

  /// Lists active user sessions from GET /auth/sessions
  Future<ApiResponse<List<Map<String, dynamic>>>> getActiveSessions() async {
    final response = await _client.get('/auth/sessions');
    if (response.isSuccess && response.data is List) {
      final list = (response.data as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      return ApiResponse.success(response.statusCode, list);
    }
    return ApiResponse.error(response.statusCode, response.errorMessage ?? 'Failed to load sessions');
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

