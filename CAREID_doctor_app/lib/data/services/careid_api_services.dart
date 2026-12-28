import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:http/http.dart' as http;
import '../../core/constants/api_constants.dart';
import '../../core/network/api_client.dart';
import '../../core/services/fcm_service.dart';
import '../../core/services/session_service.dart';
import '../../features/treatment_offers/models/treatment_offer_models.dart';
import '../models/api_models.dart';

// ==========================================
// 1. AUTH SERVICE
// ==========================================

class AuthService {
  final ApiClient _client = ApiClient();
  final SessionService _session = SessionService();
  static bool activeDemoFlow = false;

  Future<Map<String, dynamic>> registerDemoDoctor({
    required String phone,
    String? fullName,
    String? specialty,
    String? licenseNumber,
  }) async {
    final response = await _client.post<Map<String, dynamic>>(
      '/auth/demo/register',
      body: {
        'phone': phone,
        'role': 'DOCTOR',
        if (fullName != null && fullName.trim().isNotEmpty) 'fullName': fullName.trim(),
        if (specialty != null && specialty.trim().isNotEmpty) 'specialty': specialty.trim(),
        if (licenseNumber != null && licenseNumber.trim().isNotEmpty) 'licenseNumber': licenseNumber.trim(),
      },
      requiresAuth: false,
      fromJsonT: (json) => Map<String, dynamic>.from(json as Map),
    );
    return response.data ?? <String, dynamic>{};
  }

  Future<OtpRequestResult> requestOtp(String phone, {bool isDemo = false}) async {
    activeDemoFlow = isDemo;
    final response = await _client.post<OtpRequestResult>(
      ApiConstants.otpRequest,
      body: {
        'phone': phone,
        'role': 'DOCTOR',
        if (isDemo) 'isDemo': true,
      },
      requiresAuth: false,
      fromJsonT: (json) => OtpRequestResult.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  Future<OtpVerifyResult> verifyOtp(String challengeId, String otpCode, {bool? isDemo}) async {
    final useDemo = isDemo ?? activeDemoFlow;
    final response = await _client.post<OtpVerifyResult>(
      ApiConstants.otpVerify,
      body: {
        'challengeId': challengeId,
        'otpCode': otpCode,
        'role': 'DOCTOR',
        if (useDemo) 'isDemo': true,
      },
      requiresAuth: false,
      fromJsonT: (json) => OtpVerifyResult.fromJson(json as Map<String, dynamic>),
    );
    final result = response.data!;
    await _session.saveAuthTokens(
      accessToken: result.accessToken,
      refreshToken: result.refreshToken,
    );
    if (result.user != null) {
      await _session.saveUserProfile(
        userId: result.user!['id']?.toString() ?? '',
        phone: result.user!['phone']?.toString() ?? '',
        roles: (result.user!['roles'] as List?)?.map((e) => e.toString()).toList(),
        permissions: (result.user!['permissions'] as List?)?.map((e) => e.toString()).toList(),
      );
    }
    if (result.doctorProfile != null) {
      await _session.saveDoctorProfile(
        doctorId: result.doctorProfile!['id']?.toString() ?? '',
        fullName: result.doctorProfile!['fullName']?.toString() ?? '',
        specialization: result.doctorProfile!['primarySpecialization']?.toString() ?? '',
        licenseNumber: result.doctorProfile!['licenseNumber']?.toString() ?? result.doctorProfile!['registrationNumber']?.toString() ?? '',
        practiceType: result.doctorProfile!['clinicalPracticeType']?.toString(),
      );
    }
    unawaited(FcmService.instance.initialize());
    return result;
  }

  Future<OtpRequestResult> resendOtp(String challengeId) async {
    final response = await _client.post<OtpRequestResult>(
      ApiConstants.otpResend,
      body: {'challengeId': challengeId},
      requiresAuth: false,
      fromJsonT: (json) => OtpRequestResult.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  Future<OtpRequestResult> requestDoctorEmailOtp(String email) async {
    final response = await _client.post<OtpRequestResult>(
      ApiConstants.doctorEmailOtpRequest,
      body: {
        'email': email.trim().toLowerCase(),
        'purpose': 'DOCTOR_LOGIN',
        'role': 'DOCTOR',
      },
      requiresAuth: false,
      fromJsonT: (json) => OtpRequestResult.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  Future<OtpVerifyResult> verifyDoctorEmailOtp(
    String challengeId,
    String email,
    String otpCode,
  ) async {
    final response = await _client.post<OtpVerifyResult>(
      ApiConstants.doctorEmailOtpVerify,
      body: {
        'challengeId': challengeId,
        'email': email.trim().toLowerCase(),
        'otpCode': otpCode.trim(),
        'purpose': 'DOCTOR_LOGIN',
        'role': 'DOCTOR',
      },
      requiresAuth: false,
      fromJsonT: (json) => OtpVerifyResult.fromJson(json as Map<String, dynamic>),
    );
    final result = response.data!;
    await _session.saveAuthTokens(
      accessToken: result.accessToken,
      refreshToken: result.refreshToken,
    );
    if (result.user != null) {
      await _session.saveUserProfile(
        userId: result.user!['id']?.toString() ?? '',
        phone: result.user!['phone']?.toString() ?? '',
        roles: (result.user!['roles'] as List?)?.map((e) => e.toString()).toList(),
        permissions: (result.user!['permissions'] as List?)?.map((e) => e.toString()).toList(),
      );
    }
    if (result.doctorProfile != null) {
      await _session.saveDoctorProfile(
        doctorId: result.doctorProfile!['id']?.toString() ?? '',
        fullName: result.doctorProfile!['fullName']?.toString() ?? '',
        specialization: result.doctorProfile!['primarySpecialization']?.toString() ?? '',
        licenseNumber: result.doctorProfile!['licenseNumber']?.toString() ??
            result.doctorProfile!['registrationNumber']?.toString() ??
            '',
        practiceType: result.doctorProfile!['clinicalPracticeType']?.toString(),
      );
    }
    unawaited(FcmService.instance.initialize());
    return result;
  }

  Future<OtpRequestResult> resendDoctorEmailOtp(
    String challengeId, {
    String? email,
  }) async {
    final response = await _client.post<OtpRequestResult>(
      ApiConstants.doctorEmailOtpResend,
      body: {
        'challengeId': challengeId,
        'purpose': 'DOCTOR_LOGIN',
        if (email != null && email.trim().isNotEmpty)
          'email': email.trim().toLowerCase(),
      },
      requiresAuth: false,
      fromJsonT: (json) => OtpRequestResult.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  Future<UserMe> getMe() async {
    final response = await _client.get<UserMe>(
      ApiConstants.authMe,
      fromJsonT: (json) => UserMe.fromJson(json as Map<String, dynamic>),
    );
    final user = response.data!;
    await _session.saveUserProfile(
      userId: user.id,
      phone: user.phone,
      roles: user.roles,
      permissions: user.permissions,
    );
    return user;
  }

  Future<List<ActiveSession>> getActiveSessions() async {
    final response = await _client.get<List<ActiveSession>>(
      ApiConstants.authSessions,
      fromJsonT: (json) {
        if (json is List) {
          return json.map((e) => ActiveSession.fromJson(e as Map<String, dynamic>)).toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  Future<bool> revokeSession(String sessionId) async {
    final response = await _client.delete(
      '${ApiConstants.authSessions}/$sessionId',
    );
    return response.success;
  }

  Future<bool> revokeAllOtherSessions() async {
    final response = await _client.delete(
      ApiConstants.authSessions,
    );
    return response.success;
  }

  Future<void> logout() async {
    try {
      await FcmService.instance.revokeDeviceToken();
    } catch (_) {}
    final refreshToken = await _session.getRefreshToken();
    if (refreshToken != null) {
      try {
        await _client.post(
          ApiConstants.logout,
          body: {'refreshToken': refreshToken},
        );
      } catch (_) {}
    }
    await _session.clearSession();
  }
}

// ==========================================
// 2. DOCTOR SERVICE
// ==========================================

class DoctorService {
  final ApiClient _client = ApiClient();
  final SessionService _session = SessionService();

  Future<DoctorProfile> getMyProfile() async {
    final response = await _client.get<DoctorProfile>(
      ApiConstants.doctorsMe,
      fromJsonT: (json) => DoctorProfile.fromJson(json as Map<String, dynamic>),
    );
    final profile = response.data!;
    await _session.saveDoctorProfile(
      doctorId: profile.id,
      fullName: profile.fullName,
      specialization: profile.primarySpecialization,
      facility: profile.primaryFacilityName ?? '',
      licenseNumber: profile.registrationNumber,
      practiceType: profile.clinicalPracticeType,
    );
    return profile;
  }

  /// Updates the authenticated doctor's own 6 USA Professional Credentials.
  /// Passing empty string `""` clears an optional field.
  /// Omitted keys are preserved unchanged on the backend.
  Future<DoctorProfile> updateMyProfessionalCredentials({
    String? deaLicense,
    String? educationCredit,
    String? certificationsText,
    String? npdbLetters,
    String? personalNpi,
    String? groupNpi,
    String? einNumber,
  }) async {
    final body = <String, dynamic>{
      if (deaLicense != null) 'deaLicense': deaLicense.trim(),
      if (educationCredit != null) 'educationCredit': educationCredit.trim(),
      if (certificationsText != null) 'certificationsText': certificationsText.trim(),
      if (npdbLetters != null) 'npdbLetters': npdbLetters.trim(),
      if (personalNpi != null) 'personalNpi': personalNpi.trim(),
      if (groupNpi != null) 'groupNpi': groupNpi.trim(),
      if (einNumber != null) 'einNumber': einNumber.trim(),
    };
    final response = await _client.patch<DoctorProfile>(
      ApiConstants.doctorsMeProfessionalCredentials,
      body: body,
      fromJsonT: (json) => DoctorProfile.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  Future<DoctorProfile> getDoctorById(String id) async {
    final response = await _client.get<DoctorProfile>(
      ApiConstants.doctorById(id),
      fromJsonT: (json) => DoctorProfile.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  Future<DoctorProfile> updateDoctorProfile(
    String doctorId, {
    String? primarySpecialization,
    int? yearsOfExperience,
    List<String>? languagesSpoken,
    String? professionalSummary,
    String? biography,
  }) async {
    final payload = <String, dynamic>{};
    if (primarySpecialization != null) {
      payload['primarySpecialization'] = primarySpecialization.trim();
    }
    if (yearsOfExperience != null) {
      payload['yearsOfExperience'] = yearsOfExperience;
    }
    if (languagesSpoken != null) {
      payload['languagesSpoken'] = languagesSpoken;
    }
    if (professionalSummary != null) {
      payload['professionalSummary'] = professionalSummary.trim();
    }
    if (biography != null) {
      payload['biography'] = biography.trim();
    }

    final response = await _client.put<DoctorProfile>(
      ApiConstants.doctorById(doctorId),
      body: payload,
      fromJsonT: (json) => DoctorProfile.fromJson(json as Map<String, dynamic>),
    );
    final profile = response.data!;
    await _session.saveDoctorProfile(
      doctorId: profile.id,
      fullName: profile.fullName,
      specialization: profile.primarySpecialization,
      facility: profile.primaryFacilityName ?? '',
      licenseNumber: profile.registrationNumber,
      practiceType: profile.clinicalPracticeType,
    );
    return profile;
  }

  Future<Map<String, dynamic>?> getDoctorRatingsSummary(String doctorId) async {
    try {
      final response = await _client.get<Map<String, dynamic>>(
        '/doctors/$doctorId/ratings',
        fromJsonT: (json) => Map<String, dynamic>.from(json as Map),
      );
      return response.data;
    } catch (_) {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> getMyConsultationServices() async {
    try {
      final response = await _client.get<List<dynamic>>(
        ApiConstants.doctorsMeConsultationServices,
      );
      return (response.data ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, dynamic>?> upsertStandardConsultationFee({
    required String? existingServiceId,
    required double fee,
    required String currency,
  }) async {
    if (existingServiceId != null && existingServiceId.isNotEmpty) {
      final response = await _client.patch<Map<String, dynamic>>(
        '/doctors/me/consultation-services/$existingServiceId',
        body: {'price': fee, 'currency': currency},
        fromJsonT: (json) => json is Map ? Map<String, dynamic>.from(json) : <String, dynamic>{},
      );
      return response.data;
    }
    final response = await _client.post<Map<String, dynamic>>(
      ApiConstants.doctorsMeConsultationServices,
      body: {
        'serviceName': 'Standard Consultation',
        'consultationMode': 'IN_PERSON',
        'durationMinutes': 30,
        'price': fee,
        'currency': currency,
        'isActive': true,
      },
      fromJsonT: (json) => json is Map ? Map<String, dynamic>.from(json) : <String, dynamic>{},
    );
    return response.data;
  }

  Future<List<DoctorProfile>> searchDoctors(String query) async {
    final response = await _client.get<List<DoctorProfile>>(
      ApiConstants.doctorsSearch,
      queryParameters: {'q': query},
      fromJsonT: (json) {
        if (json is List) {
          return json.map((e) => DoctorProfile.fromJson(e as Map<String, dynamic>)).toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  Future<DoctorStats> getStatistics() async {
    final response = await _client.get<DoctorStats>(
      ApiConstants.doctorsStatistics,
      fromJsonT: (json) => DoctorStats.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  Future<List<DoctorDocumentItem>> getDocuments(String doctorId) async {
    final response = await _client.get<List<DoctorDocumentItem>>(
      ApiConstants.doctorDocuments(doctorId),
      fromJsonT: (json) {
        if (json is List) {
          return json.map((e) => DoctorDocumentItem.fromJson(e as Map<String, dynamic>)).toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  Future<DoctorDocumentItem> uploadCredentialDocument({
    required String doctorId,
    required String documentType,
    required String fileName,
    required Uint8List bytes,
  }) async {
    final token = await _session.getAccessToken();
    final uri = Uri.parse('${ApiConstants.baseUrl}${ApiConstants.doctorDocumentUpload(doctorId)}');
    final request = http.MultipartRequest('POST', uri);
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    request.fields['documentType'] = documentType;
    request.files.add(
      http.MultipartFile.fromBytes(
        'file',
        bytes,
        filename: fileName,
      ),
    );
    final streamed = await request.send();
    final respBody = await streamed.stream.bytesToString();
    if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
      String errMsg = 'Upload failed (HTTP ${streamed.statusCode})';
      try {
        final decoded = jsonDecode(respBody);
        if (decoded is Map<String, dynamic> && decoded['message'] != null) {
          errMsg = decoded['message'].toString();
        }
      } catch (_) {}
      throw Exception(errMsg);
    }
    final decoded = jsonDecode(respBody);
    final data = (decoded is Map<String, dynamic> && decoded['data'] is Map<String, dynamic>)
        ? decoded['data'] as Map<String, dynamic>
        : (decoded is Map<String, dynamic> ? decoded : <String, dynamic>{});
    return DoctorDocumentItem.fromJson(data);
  }

  /// Validates image magic bytes for JPG, JPEG, and PNG uploads.
  static ({String mimeType, String ext}) detectAllowedImageFormat(
    Uint8List bytes,
    String fileName,
  ) {
    final lower = fileName.trim().toLowerCase();
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return (
        mimeType: 'image/jpeg',
        ext: lower.endsWith('.jpeg') ? 'jpeg' : 'jpg',
      );
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return (mimeType: 'image/png', ext: 'png');
    }
    throw Exception('Only JPG, JPEG and PNG image files are supported.');
  }

  /// Upload a verification document during pending doctor self-registration.
  /// POST /api/v1/doctors/self-register/:id/documents/upload
  Future<DoctorDocumentItem> uploadRegistrationDocument({
    required String doctorId,
    required String registrationUploadToken,
    required String documentType,
    required String fileName,
    required Uint8List bytes,
  }) async {
    final uri = Uri.parse(
      '${ApiConstants.baseUrl}/doctors/self-register/$doctorId/documents/upload',
    );
    final request = http.MultipartRequest('POST', uri)
      ..headers['x-registration-token'] = registrationUploadToken
      ..fields['documentType'] = documentType
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: fileName,
        ),
      );
    final streamed = await request.send();
    final respBody = await streamed.stream.bytesToString();
    if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
      String errMsg = 'Upload failed (HTTP ${streamed.statusCode})';
      try {
        final decoded = jsonDecode(respBody);
        if (decoded is Map<String, dynamic> && decoded['message'] != null) {
          errMsg = decoded['message'].toString();
        }
      } catch (_) {}
      throw Exception(errMsg);
    }
    final decoded = jsonDecode(respBody);
    final data = (decoded is Map<String, dynamic> && decoded['data'] is Map<String, dynamic>)
        ? decoded['data'] as Map<String, dynamic>
        : (decoded is Map<String, dynamic> ? decoded : <String, dynamic>{});
    return DoctorDocumentItem.fromJson(data);
  }

  /// Delete a verification document during pending doctor self-registration.
  /// DELETE /api/v1/doctors/self-register/:id/documents/:docId
  Future<void> deleteRegistrationDocument({
    required String doctorId,
    required String registrationUploadToken,
    required String docId,
  }) async {
    final uri = Uri.parse(
      '${ApiConstants.baseUrl}/doctors/self-register/$doctorId/documents/$docId',
    );
    final response = await http.delete(
      uri,
      headers: {
        'x-registration-token': registrationUploadToken,
      },
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      String errMsg = 'Delete failed (HTTP ${response.statusCode})';
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic> && decoded['message'] != null) {
          errMsg = decoded['message'].toString();
        }
      } catch (_) {}
      throw Exception(errMsg);
    }
  }

  /// Delete an authenticated doctor credential document.
  /// DELETE /api/v1/doctors/:id/documents/:docId
  Future<void> deleteDocument({
    required String doctorId,
    required String docId,
    String? reason,
  }) async {
    final token = await _session.getAccessToken();
    final query = (reason != null && reason.trim().isNotEmpty)
        ? '?reason=${Uri.encodeQueryComponent(reason.trim())}'
        : '';
    final uri = Uri.parse(
      '${ApiConstants.baseUrl}/doctors/$doctorId/documents/$docId$query',
    );
    final response = await http.delete(
      uri,
      headers: {
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      },
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      String errMsg = 'Delete failed (HTTP ${response.statusCode})';
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic> && decoded['message'] != null) {
          errMsg = decoded['message'].toString();
        }
      } catch (_) {}
      throw Exception(errMsg);
    }
  }

  /// Upload profile photo during pending doctor self-registration.
  /// POST /api/v1/doctors/self-register/:id/photo
  Future<DoctorProfile> uploadRegistrationPhoto({
    required String doctorId,
    required String registrationUploadToken,
    required String fileName,
    required Uint8List bytes,
  }) async {
    final fmt = detectAllowedImageFormat(bytes, fileName);
    final safeName = fileName.trim().isNotEmpty ? fileName.trim() : 'photo.${fmt.ext}';
    final uri = Uri.parse(
      '${ApiConstants.baseUrl}/doctors/self-register/$doctorId/photo',
    );
    final request = http.MultipartRequest('POST', uri)
      ..headers['x-registration-token'] = registrationUploadToken
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: safeName,
        ),
      );
    final streamed = await request.send();
    final respBody = await streamed.stream.bytesToString();
    if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
      String errMsg = 'Photo upload failed (HTTP ${streamed.statusCode})';
      try {
        final decoded = jsonDecode(respBody);
        if (decoded is Map<String, dynamic> && decoded['message'] != null) {
          errMsg = decoded['message'].toString();
        }
      } catch (_) {}
      throw Exception(errMsg);
    }
    final decoded = jsonDecode(respBody);
    final data = (decoded is Map<String, dynamic> && decoded['data'] is Map<String, dynamic>)
        ? decoded['data'] as Map<String, dynamic>
        : (decoded is Map<String, dynamic> ? decoded : <String, dynamic>{});
    return DoctorProfile.fromJson(data);
  }

  /// Upload authenticated doctor profile photo (JPG, JPEG, PNG).
  /// POST /api/v1/doctors/:id/photo
  Future<DoctorProfile> uploadDoctorPhoto({
    required String doctorId,
    required String fileName,
    required Uint8List bytes,
  }) async {
    final fmt = detectAllowedImageFormat(bytes, fileName);
    final safeName = fileName.trim().isNotEmpty ? fileName.trim() : 'photo.${fmt.ext}';
    final token = await _session.getAccessToken();
    final uri = Uri.parse('${ApiConstants.baseUrl}/doctors/$doctorId/photo');
    final request = http.MultipartRequest('POST', uri);
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    request.files.add(
      http.MultipartFile.fromBytes(
        'file',
        bytes,
        filename: safeName,
      ),
    );
    final streamed = await request.send();
    final respBody = await streamed.stream.bytesToString();
    if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
      String errMsg = 'Photo upload failed (HTTP ${streamed.statusCode})';
      try {
        final decoded = jsonDecode(respBody);
        if (decoded is Map<String, dynamic> && decoded['message'] != null) {
          errMsg = decoded['message'].toString();
        }
      } catch (_) {}
      throw Exception(errMsg);
    }
    final decoded = jsonDecode(respBody);
    final data = (decoded is Map<String, dynamic> && decoded['data'] is Map<String, dynamic>)
        ? decoded['data'] as Map<String, dynamic>
        : (decoded is Map<String, dynamic> ? decoded : <String, dynamic>{});
    return DoctorProfile.fromJson(data);
  }

  /// Fetch authenticated doctor credential document bytes for preview or download.
  /// GET /api/v1/doctors/:id/documents/:docId/file
  /// Uses [_client.getRawUrl] so the access token is attached and automatically
  /// refreshed once on HTTP 401 without weakening backend authorization.
  Future<({Uint8List bytes, String mimeType})> fetchDocumentFileBytes({
    required String doctorId,
    required String docId,
    bool download = false,
  }) async {
    final query = download ? '?download=1' : '';
    final path = ApiConstants.doctorDocumentFile(doctorId, docId, download: download);
    final url = path.contains('?') || query.isEmpty
        ? '${ApiConstants.baseUrl}$path'
        : '${ApiConstants.baseUrl}$path$query';
    final response = await _client.getRawUrl(url, requiresAuth: true);
    if (response.statusCode == 401) {
      throw Exception('Session expired. Please sign in again to view this document (HTTP 401).');
    }
    if (response.statusCode == 403) {
      throw Exception('You do not have permission to view this document (HTTP 403).');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Failed to load credential document (HTTP ${response.statusCode})');
    }
    final contentType = response.headers['content-type']?.split(';').first.trim();
    return (
      bytes: response.bodyBytes,
      mimeType: (contentType != null && contentType.isNotEmpty)
          ? contentType
          : 'application/octet-stream',
    );
  }

  Future<List<Map<String, dynamic>>> getMyPatients({
    int page = 1,
    int limit = 20,
    String? search,
  }) async {
    final params = <String, dynamic>{'page': page, 'limit': limit};
    if (search != null && search.isNotEmpty) params['search'] = search;
    final response = await _client.get<List<Map<String, dynamic>>>(
      ApiConstants.doctorPatients,
      queryParameters: params,
      fromJsonT: (json) {
        if (json is List) {
          return json.whereType<Map<String, dynamic>>().toList();
        }
        if (json is Map<String, dynamic> && json['data'] is List) {
          return (json['data'] as List).whereType<Map<String, dynamic>>().toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  Future<Map<String, dynamic>> getPatientById(String patientProfileId) async {
    final response = await _client.get<Map<String, dynamic>>(
      ApiConstants.doctorPatientById(patientProfileId),
      fromJsonT: (json) => json is Map<String, dynamic> ? json : {},
    );
    return response.data ?? {};
  }

  /// Get dependent clinical subject profile
  /// GET /api/v1/doctors/clinical-subjects/family/:familyMemberId/profile
  Future<Map<String, dynamic>> getFamilyClinicalSubjectProfile(
    String familyMemberId,
  ) async {
    final response = await _client.get<Map<String, dynamic>>(
      ApiConstants.doctorFamilyClinicalSubjectProfile(familyMemberId),
      fromJsonT: (json) => json is Map<String, dynamic> ? json : {},
    );
    return response.data ?? {};
  }

  /// Get dependent clinical subject medical records
  /// GET /api/v1/doctors/clinical-subjects/family/:familyMemberId/medical-records
  Future<List<Map<String, dynamic>>> getFamilyClinicalSubjectMedicalRecords(
    String familyMemberId, {
    int page = 1,
    int limit = 20,
  }) async {
    final response = await _client.get<List<Map<String, dynamic>>>(
      ApiConstants.doctorFamilyClinicalSubjectMedicalRecords(familyMemberId),
      queryParameters: {'page': page, 'limit': limit},
      fromJsonT: (json) {
        if (json is List) {
          return json.whereType<Map<String, dynamic>>().toList();
        }
        if (json is Map<String, dynamic> && json['data'] is List) {
          return (json['data'] as List).whereType<Map<String, dynamic>>().toList();
        }
        if (json is Map<String, dynamic> && json['items'] is List) {
          return (json['items'] as List).whereType<Map<String, dynamic>>().toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  /// Fetch all pages of dependent clinical subject medical records (up to [maxPages]).
  Future<List<Map<String, dynamic>>> getAllFamilyClinicalSubjectMedicalRecords(
    String familyMemberId, {
    int pageSize = 100,
    int maxPages = 10,
  }) async {
    return _fetchAllRecordPages(
      (page, limit) => _client.get<Map<String, dynamic>>(
        ApiConstants.doctorFamilyClinicalSubjectMedicalRecords(familyMemberId),
        queryParameters: {'page': page, 'limit': limit},
        fromJsonT: DoctorService.parsePaginatedRecordsResponse,
      ),
      pageSize: pageSize,
      maxPages: maxPages,
    );
  }

  /// Get dependent clinical subject vitals
  /// GET /api/v1/doctors/clinical-subjects/family/:familyMemberId/vitals
  Future<List<Map<String, dynamic>>> getFamilyClinicalSubjectVitals(
    String familyMemberId, {
    int page = 1,
    int limit = 20,
  }) async {
    final response = await _client.get<List<Map<String, dynamic>>>(
      ApiConstants.doctorFamilyClinicalSubjectVitals(familyMemberId),
      queryParameters: {'page': page, 'limit': limit},
      fromJsonT: (json) {
        if (json is List) {
          return json.whereType<Map<String, dynamic>>().toList();
        }
        if (json is Map<String, dynamic> && json['data'] is List) {
          return (json['data'] as List).whereType<Map<String, dynamic>>().toList();
        }
        if (json is Map<String, dynamic> && json['items'] is List) {
          return (json['items'] as List).whereType<Map<String, dynamic>>().toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  /// Get dependent clinical subject prescriptions
  /// GET /api/v1/doctors/clinical-subjects/family/:familyMemberId/prescriptions
  Future<List<Map<String, dynamic>>> getFamilyClinicalSubjectPrescriptions(
    String familyMemberId, {
    int page = 1,
    int limit = 50,
  }) async {
    final response = await _client.get<List<Map<String, dynamic>>>(
      ApiConstants.doctorFamilyClinicalSubjectPrescriptions(familyMemberId),
      queryParameters: {'page': page, 'limit': limit},
      fromJsonT: (json) {
        if (json is List) {
          return json.whereType<Map<String, dynamic>>().toList();
        }
        if (json is Map<String, dynamic> && json['data'] is List) {
          return (json['data'] as List).whereType<Map<String, dynamic>>().toList();
        }
        if (json is Map<String, dynamic> && json['items'] is List) {
          return (json['items'] as List).whereType<Map<String, dynamic>>().toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  /// Get patient vitals
  /// GET /api/v1/doctors/patients/:id/vitals
  Future<List<Map<String, dynamic>>> getPatientVitals(
    String patientProfileId, {
    String? familyMemberId,
    String? recipientType,
  }) async {
    if (familyMemberId != null && familyMemberId.isNotEmpty) {
      if (patientProfileId.isEmpty) {
        return getFamilyClinicalSubjectVitals(familyMemberId);
      }
      final response = await _client.get<List<Map<String, dynamic>>>(
        ApiConstants.doctorPatientVitals(patientProfileId),
        queryParameters: {
          'familyMemberId': familyMemberId,
          'recipientType': recipientType ?? 'FAMILY_MEMBER',
        },
        fromJsonT: (json) {
          if (json is List) {
            return json.whereType<Map<String, dynamic>>().toList();
          }
          if (json is Map<String, dynamic> && json['data'] is List) {
            return (json['data'] as List).whereType<Map<String, dynamic>>().toList();
          }
          return [];
        },
      );
      return response.data ?? [];
    }
    final response = await _client.get<List<Map<String, dynamic>>>(
      ApiConstants.doctorPatientVitals(patientProfileId),
      fromJsonT: (json) {
        if (json is List) {
          return json.whereType<Map<String, dynamic>>().toList();
        }
        if (json is Map<String, dynamic> && json['data'] is List) {
          return (json['data'] as List).whereType<Map<String, dynamic>>().toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  /// Add new vitals entry for patient
  /// POST /api/v1/doctors/patients/:id/vitals
  Future<Map<String, dynamic>> addPatientVitals(String patientProfileId, Map<String, dynamic> vitalsData) async {
    final response = await _client.post<Map<String, dynamic>>(
      ApiConstants.doctorPatientVitals(patientProfileId),
      body: vitalsData,
      fromJsonT: (json) => json is Map<String, dynamic> ? json : {},
    );
    return response.data ?? {};
  }

  /// Get patient prescriptions
  /// GET /api/v1/doctors/patients/:id/prescriptions
  Future<List<Map<String, dynamic>>> getPatientPrescriptions(
    String patientProfileId, {
    int page = 1,
    int limit = 50,
    String? familyMemberId,
    String? recipientType,
  }) async {
    if (familyMemberId != null && familyMemberId.isNotEmpty && patientProfileId.isEmpty) {
      return getFamilyClinicalSubjectPrescriptions(
        familyMemberId,
        page: page,
        limit: limit,
      );
    }
    final query = <String, dynamic>{
      'page': page,
      'limit': limit,
      if (familyMemberId != null && familyMemberId.isNotEmpty)
        'familyMemberId': familyMemberId,
      if (recipientType != null && recipientType.isNotEmpty)
        'recipientType': recipientType
      else if (familyMemberId != null && familyMemberId.isNotEmpty)
        'recipientType': 'FAMILY_MEMBER',
    };
    final response = await _client.get<List<Map<String, dynamic>>>(
      ApiConstants.doctorPatientPrescriptions(patientProfileId),
      queryParameters: query,
      fromJsonT: (json) {
        if (json is List) {
          return json.whereType<Map<String, dynamic>>().toList();
        }
        if (json is Map<String, dynamic> && json['data'] is List) {
          return (json['data'] as List).whereType<Map<String, dynamic>>().toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  /// Add patient prescription
  /// POST /api/v1/doctors/patients/:id/prescriptions
  Future<Map<String, dynamic>> addPatientPrescription(
    String patientProfileId,
    Map<String, dynamic> prescriptionData, {
    String? familyMemberId,
    String? recipientType,
  }) async {
    final payload = Map<String, dynamic>.from(prescriptionData);
    if (familyMemberId != null &&
        familyMemberId.isNotEmpty &&
        !payload.containsKey('familyMemberId')) {
      payload['familyMemberId'] = familyMemberId;
    }
    if (recipientType != null &&
        recipientType.isNotEmpty &&
        !payload.containsKey('recipientType')) {
      payload['recipientType'] = recipientType;
    }
    final response = await _client.post<Map<String, dynamic>>(
      ApiConstants.doctorPatientPrescriptions(patientProfileId),
      body: payload,
      fromJsonT: (json) => json is Map<String, dynamic> ? json : {},
    );
    return response.data ?? {};
  }

  Future<Map<String, dynamic>> documentConsultation(String bookingProfileId, Map<String, dynamic> data) async {
    final response = await _client.post<Map<String, dynamic>>(
      '/doctors/patients/$bookingProfileId/encounters',
      body: data,
      fromJsonT: (json) => Map<String, dynamic>.from(json as Map),
    );
    if (!response.success || response.data == null) throw StateError('Consultation documentation was not saved');
    return response.data!;
  }

  /// Get patient medical records
  /// GET /api/v1/doctors/patients/:id/medical-records
  Future<List<Map<String, dynamic>>> getPatientMedicalRecords(
    String patientProfileId, {
    int page = 1,
    int limit = 20,
    String? familyMemberId,
    String? recipientType,
  }) async {
    if (familyMemberId != null && familyMemberId.isNotEmpty && patientProfileId.isEmpty) {
      return getFamilyClinicalSubjectMedicalRecords(
        familyMemberId,
        page: page,
        limit: limit,
      );
    }
    final query = <String, dynamic>{
      'page': page,
      'limit': limit,
      if (familyMemberId != null && familyMemberId.isNotEmpty)
        'familyMemberId': familyMemberId,
      if (recipientType != null && recipientType.isNotEmpty)
        'recipientType': recipientType
      else if (familyMemberId != null && familyMemberId.isNotEmpty)
        'recipientType': 'FAMILY_MEMBER',
    };
    final response = await _client.get<List<Map<String, dynamic>>>(
      ApiConstants.doctorPatientMedicalRecords(patientProfileId),
      queryParameters: query,
      fromJsonT: (json) {
        if (json is List) {
          return json.whereType<Map<String, dynamic>>().toList();
        }
        if (json is Map<String, dynamic> && json['data'] is List) {
          return (json['data'] as List).whereType<Map<String, dynamic>>().toList();
        }
        return [];
      },
    );
    return (response.data ?? [])
        .where((r) => r['isDeleted'] != true)
        .toList();
  }

  /// Fetch all pages of patient medical records (up to [maxPages]) so
  /// Medical, Vision, and Dental categories on page 2+ are not truncated.
  Future<List<Map<String, dynamic>>> getAllPatientMedicalRecords(
    String patientProfileId, {
    String? familyMemberId,
    String? recipientType,
    int pageSize = 100,
    int maxPages = 10,
  }) async {
    if (familyMemberId != null && familyMemberId.isNotEmpty && patientProfileId.isEmpty) {
      return getAllFamilyClinicalSubjectMedicalRecords(
        familyMemberId,
        pageSize: pageSize,
        maxPages: maxPages,
      );
    }
    return _fetchAllRecordPages(
      (page, limit) {
        final query = <String, dynamic>{
          'page': page,
          'limit': limit,
          if (familyMemberId != null && familyMemberId.isNotEmpty)
            'familyMemberId': familyMemberId,
          if (recipientType != null && recipientType.isNotEmpty)
            'recipientType': recipientType
          else if (familyMemberId != null && familyMemberId.isNotEmpty)
            'recipientType': 'FAMILY_MEMBER',
        };
        return _client.get<Map<String, dynamic>>(
          ApiConstants.doctorPatientMedicalRecords(patientProfileId),
          queryParameters: query,
          fromJsonT: DoctorService.parsePaginatedRecordsResponse,
        );
      },
      pageSize: pageSize,
      maxPages: maxPages,
    );
  }

  /// Fetches full authorized medical record detail (including OCR text,
  /// structured extracted fields, and per-attachment OCR metadata).
  Future<ApiResponse<Map<String, dynamic>>> getMedicalRecordDetail(String recordId) async {
    return _client.get<Map<String, dynamic>>(
      ApiConstants.medicalRecordById(recordId),
      fromJsonT: (json) => json is Map<String, dynamic> ? json : <String, dynamic>{},
    );
  }

  static Map<String, dynamic> parsePaginatedRecordsResponse(dynamic json) {
    if (json is List) {
      return <String, dynamic>{
        'items': json.whereType<Map<String, dynamic>>().toList(),
        'hasNextPage': false,
      };
    }
    if (json is Map<String, dynamic>) {
      final rawList = (json['data'] is List)
          ? json['data'] as List
          : (json['items'] is List ? json['items'] as List : const []);
      final items = rawList.whereType<Map<String, dynamic>>().toList();
      final meta = json['meta'] is Map<String, dynamic>
          ? json['meta'] as Map<String, dynamic>
          : null;
      final bool? hasNext = meta?['hasNextPage'] as bool?;
      final int? page = (meta?['page'] as num?)?.toInt();
      final int? totalPages = (meta?['totalPages'] as num?)?.toInt();
      final computedHasNext = hasNext ??
          (page != null && totalPages != null ? page < totalPages : null);
      return <String, dynamic>{
        'items': items,
        'hasNextPage': computedHasNext,
      };
    }
    return <String, dynamic>{'items': <Map<String, dynamic>>[], 'hasNextPage': false};
  }

  Future<List<Map<String, dynamic>>> _fetchAllRecordPages(
    Future<ApiResponse<Map<String, dynamic>>> Function(int page, int limit) fetchPage, {
    int pageSize = 100,
    int maxPages = 10,
  }) async {
    final all = <Map<String, dynamic>>[];
    final seenIds = <String>{};
    for (var page = 1; page <= maxPages; page++) {
      final res = await fetchPage(page, pageSize);
      final payload = res.data;
      if (payload == null) break;
      final items = (payload['items'] as List?)?.whereType<Map<String, dynamic>>().toList() ??
          const <Map<String, dynamic>>[];
      if (items.isEmpty) break;
      var added = 0;
      for (final item in items) {
        final id = item['id']?.toString();
        if (id != null && id.isNotEmpty) {
          if (seenIds.add(id)) {
            all.add(item);
            added++;
          }
        } else {
          all.add(item);
          added++;
        }
      }
      final hasNext = payload['hasNextPage'] as bool?;
      if (hasNext == false || (hasNext == null && items.length < pageSize) || added == 0) {
        break;
      }
    }
    return all;
  }

  /// Get patient medical records timeline
  /// GET /api/v1/doctors/patients/:id/medical-records/timeline
  Future<List<Map<String, dynamic>>> getPatientTimeline(
    String patientProfileId, {
    int page = 1,
    int limit = 20,
    String? familyMemberId,
    String? recipientType,
  }) async {
    final query = <String, dynamic>{
      'page': page,
      'limit': limit,
      if (familyMemberId != null && familyMemberId.isNotEmpty)
        'familyMemberId': familyMemberId,
      if (recipientType != null && recipientType.isNotEmpty)
        'recipientType': recipientType
      else if (familyMemberId != null && familyMemberId.isNotEmpty)
        'recipientType': 'FAMILY_MEMBER',
    };
    final response = await _client.get<List<Map<String, dynamic>>>(
      ApiConstants.doctorPatientTimeline(patientProfileId),
      queryParameters: query,
      fromJsonT: (json) {
        if (json is List) {
          return json.whereType<Map<String, dynamic>>().toList();
        }
        if (json is Map<String, dynamic> && json['data'] is List) {
          return (json['data'] as List).whereType<Map<String, dynamic>>().toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  /// Get patient hospital admissions
  /// GET /api/v1/doctors/patients/:id/admissions
  Future<List<Map<String, dynamic>>> getPatientAdmissions(String patientProfileId) async {
    final response = await _client.get<List<Map<String, dynamic>>>(
      ApiConstants.doctorPatientAdmissions(patientProfileId),
      fromJsonT: (json) {
        if (json is List) {
          return json.whereType<Map<String, dynamic>>().toList();
        }
        if (json is Map<String, dynamic> && json['data'] is List) {
          return (json['data'] as List).whereType<Map<String, dynamic>>().toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  /// Get patient laboratory reports/results
  /// GET /api/v1/doctors/patients/:id/lab-results
  Future<List<Map<String, dynamic>>> getPatientLabResults(String patientProfileId) async {
    final response = await _client.get<List<Map<String, dynamic>>>(
      ApiConstants.doctorPatientLabResults(patientProfileId),
      fromJsonT: (json) {
        if (json is List) {
          return json.whereType<Map<String, dynamic>>().toList();
        }
        if (json is Map<String, dynamic> && json['data'] is List) {
          return (json['data'] as List).whereType<Map<String, dynamic>>().toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  Future<List<Map<String, dynamic>>> getPatientInsuranceCards(String patientProfileId) async {
    final response = await _client.get<List<Map<String, dynamic>>>(
      ApiConstants.patientInsuranceCards(patientProfileId),
      fromJsonT: (json) {
        if (json is List) {
          return json.whereType<Map<String, dynamic>>().toList();
        }
        if (json is Map<String, dynamic> && json['data'] is List) {
          return (json['data'] as List).whereType<Map<String, dynamic>>().toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }
}

// ==========================================
// 3. FACILITY SERVICE
// ==========================================

class FacilityService {
  final ApiClient _client = ApiClient();

  Future<List<FacilityItem>> getFacilities({int page = 1, int limit = 20}) async {
    final response = await _client.get<List<FacilityItem>>(
      ApiConstants.facilities,
      queryParameters: {'page': page, 'limit': limit},
      fromJsonT: (json) {
        if (json is List) {
          return json.map((e) => FacilityItem.fromJson(e as Map<String, dynamic>)).toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  Future<List<FacilityItem>> searchFacilities(String query) async {
    final response = await _client.get<List<FacilityItem>>(
      ApiConstants.facilitiesSearch,
      queryParameters: {'q': query},
      fromJsonT: (json) {
        if (json is List) {
          return json.map((e) => FacilityItem.fromJson(e as Map<String, dynamic>)).toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  Future<FacilityItem> getFacilityById(String id) async {
    final response = await _client.get<FacilityItem>(
      ApiConstants.facilityById(id),
      fromJsonT: (json) => FacilityItem.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  Future<List<FacilityDepartment>> getDepartments(String facilityId) async {
    final response = await _client.get<List<FacilityDepartment>>(
      ApiConstants.facilityDepartments(facilityId),
      fromJsonT: (json) {
        if (json is List) {
          return json.map((e) => FacilityDepartment.fromJson(e as Map<String, dynamic>)).toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }
}

// ==========================================
// 4. QR & PATIENT SEARCH SERVICE
// ==========================================

class QrService {
  final ApiClient _client = ApiClient();

  Future<QrVerificationResult> verifyQrToken(
    String token, {
    String? qrPayload,
    String deviceInfo = 'CAREiD Doctor Android',
    String location = '37.7749,-122.4194',
  }) async {
    final response = await _client.post<QrVerificationResult>(
      ApiConstants.qrVerify,
      body: {
        'qrPayload': qrPayload ?? token,
        'token': token,
        'deviceInfo': deviceInfo,
        'location': location,
      },
      fromJsonT: (json) => QrVerificationResult.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  Future<Map<String, dynamic>> verifyHealthCardQr(String qrPayload) async {
    final response = await _client.post<Map<String, dynamic>>(
      ApiConstants.healthCardsVerifyQr,
      body: {'qrPayload': qrPayload},
      fromJsonT: (json) => json is Map<String, dynamic> ? json : <String, dynamic>{},
    );
    return response.data ?? {};
  }

  Future<List<HealthCardItem>> searchHealthCards(String query) async {
    final response = await _client.get<List<HealthCardItem>>(
      ApiConstants.healthCardsSearch,
      queryParameters: {'q': query},
      fromJsonT: (json) {
        if (json is List) {
          return json.map((e) => HealthCardItem.fromJson(e as Map<String, dynamic>)).toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  Future<List<Map<String, dynamic>>> getDoctorScanHistory() async {
    final response = await _client.get<List<Map<String, dynamic>>>(
      '/qr/history/doctor',
      fromJsonT: (json) {
        if (json is List) {
          return json.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        }
        if (json is Map && json['data'] is List) {
          return (json['data'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        }
        return <Map<String, dynamic>>[];
      },
    );
    return response.data ?? [];
  }
}

// ==========================================
// 5. APPOINTMENT SERVICE
// ==========================================

class AppointmentService {
  final ApiClient _client = ApiClient();

  Future<List<AppointmentModel>> getMyAppointments({
    int page = 1,
    int limit = 20,
    String? fromDate,
    String? toDate,
    String? status,
  }) async {
    final query = <String, dynamic>{'page': page, 'limit': limit};
    if (fromDate != null) query['fromDate'] = fromDate;
    if (toDate != null) query['toDate'] = toDate;
    if (status != null) query['status'] = status;

    try {
      final response = await _client.get<List<AppointmentModel>>(
        ApiConstants.doctorMyAppointments,
        queryParameters: query,
        fromJsonT: (json) {
          if (json is List) {
            return json.map((e) => AppointmentModel.fromJson(e as Map<String, dynamic>)).toList();
          }
          return [];
        },
      );
      if (response.data != null && response.data!.isNotEmpty) {
        return response.data!;
      }
    } catch (_) {}
    return getAppointments(page: page, limit: limit, fromDate: fromDate, toDate: toDate, status: status);
  }

  Future<List<AppointmentModel>> getAppointments({
    int page = 1,
    int limit = 20,
    String? fromDate,
    String? toDate,
    String? status,
  }) async {
    final query = <String, dynamic>{'page': page, 'limit': limit};
    if (fromDate != null) query['fromDate'] = fromDate;
    if (toDate != null) query['toDate'] = toDate;
    if (status != null) query['status'] = status;

    final response = await _client.get<List<AppointmentModel>>(
      ApiConstants.appointments,
      queryParameters: query,
      fromJsonT: (json) {
        if (json is List) {
          return json.map((e) => AppointmentModel.fromJson(e as Map<String, dynamic>)).toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  Future<AppointmentModel> getAppointmentById(String id) async {
    final response = await _client.get<AppointmentModel>(
      ApiConstants.appointmentById(id),
      fromJsonT: (json) => AppointmentModel.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  Future<AppointmentModel> verifyAppointmentQr(
    String qrPayload, {
    String? token,
  }) async {
    final response = await _client.post<AppointmentModel>(
      ApiConstants.appointmentsQrVerify,
      body: {
        'qrPayload': qrPayload,
        'token': token ?? qrPayload,
      },
      fromJsonT: (json) => AppointmentModel.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  Future<StartVisitResult> startVisit(String appointmentId) async {
    final response = await _client.post<StartVisitResult>(
      ApiConstants.appointmentStartVisit(appointmentId),
      body: {},
      fromJsonT: (json) => StartVisitResult.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  Future<AppointmentModel> completeDocumentedConsultation(String appointmentId) async {
    final response = await _client.post<AppointmentModel>(
      '/appointments/$appointmentId/complete-consultation',
      body: {},
      fromJsonT: (json) => AppointmentModel.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  Future<Map<String, dynamic>> getMyScheduleSlots({
    String? fromDate,
    String? toDate,
  }) async {
    final query = <String, dynamic>{};
    if (fromDate != null && fromDate.isNotEmpty) query['fromDate'] = fromDate;
    if (toDate != null && toDate.isNotEmpty) query['toDate'] = toDate;

    final response = await _client.get<Map<String, dynamic>>(
      ApiConstants.schedulesMeSlots,
      queryParameters: query.isEmpty ? null : query,
      fromJsonT: (json) => json is Map<String, dynamic> ? json : <String, dynamic>{},
    );
    return response.data ?? <String, dynamic>{};
  }

  Future<AppointmentModel> rescheduleAppointment(
    String id, {
    required String appointmentDate,
    required String startTime,
    int durationMinutes = 30,
    required String reason,
  }) async {
    final response = await _client.put<AppointmentModel>(
      ApiConstants.rescheduleAppointment(id),
      body: {
        'appointmentDate': appointmentDate,
        'startTime': startTime,
        'durationMinutes': durationMinutes,
        'reason': reason,
      },
      fromJsonT: (json) => AppointmentModel.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  Future<bool> cancelAppointment(String id, {required String reason}) async {
    final response = await _client.put(
      ApiConstants.cancelAppointment(id),
      body: {'reason': reason},
    );
    return response.success;
  }

  /// POST /api/v1/appointments/doctor/cancel-day
  Future<Map<String, dynamic>> cancelDayAppointments({
    required String date,
    required String cancellationReason,
    String? remarks,
    String? facilityId,
    bool dryRun = false,
  }) async {
    final body = <String, dynamic>{
      'date': date,
      'cancellationReason': cancellationReason,
      if (remarks != null && remarks.trim().isNotEmpty)
        'remarks': remarks.trim(),
      if (facilityId != null && facilityId.trim().isNotEmpty)
        'facilityId': facilityId.trim(),
      'dryRun': dryRun,
    };
    final response = await _client.post<Map<String, dynamic>>(
      '/appointments/doctor/cancel-day',
      body: body,
      fromJsonT: (json) => json is Map<String, dynamic>
          ? json
          : (json is Map ? Map<String, dynamic>.from(json) : <String, dynamic>{}),
    );
    if (!response.success) {
      throw Exception(
        response.message.isNotEmpty
            ? response.message
            : 'Failed to cancel appointments for the selected day',
      );
    }
    return response.data ?? <String, dynamic>{};
  }

  /// GET /api/v1/schedules/doctor/:doctorProfileId/availability
  Future<DoctorAvailabilityResponse> getDoctorAvailability(
    String doctorProfileId, {
    required String fromDate,
    required String toDate,
    String? facilityId,
    String? serviceId,
  }) async {
    final query = <String, dynamic>{
      'fromDate': fromDate,
      'toDate': toDate,
      if (facilityId != null && facilityId.isNotEmpty) 'facilityId': facilityId,
      if (serviceId != null && serviceId.isNotEmpty) 'serviceId': serviceId,
    };
    final response = await _client.get<DoctorAvailabilityResponse>(
      ApiConstants.scheduleDoctorAvailability(doctorProfileId),
      queryParameters: query,
      fromJsonT: (json) => DoctorAvailabilityResponse.fromJson(
        json is Map<String, dynamic> ? json : <String, dynamic>{},
      ),
    );
    return response.data ??
        DoctorAvailabilityResponse(doctorProfileId: doctorProfileId);
  }

  /// POST /api/v1/appointments/holds
  Future<SlotHoldModel> createSlotHold({
    required String facilityId,
    required String slotId,
    String? procedureCategory,
    int holdDurationMinutes = 45,
  }) async {
    final response = await _client.post<SlotHoldModel>(
      ApiConstants.appointmentHolds,
      body: {
        'facilityId': facilityId,
        'slotId': slotId,
        if (procedureCategory != null && procedureCategory.isNotEmpty)
          'procedureCategory': procedureCategory,
        'holdDurationMinutes': holdDurationMinutes,
      },
      fromJsonT: (json) => SlotHoldModel.fromJson(
        json is Map<String, dynamic> ? json : <String, dynamic>{},
      ),
    );
    return response.data!;
  }

  /// POST /api/v1/appointments
  Future<OfferAppointmentItem> bookProcedureAppointment(
    Map<String, dynamic> payload,
  ) async {
    final response = await _client.post<OfferAppointmentItem>(
      ApiConstants.appointments,
      body: payload,
      fromJsonT: (json) => OfferAppointmentItem.fromJson(
        json is Map<String, dynamic> ? json : <String, dynamic>{},
      ),
    );
    return response.data!;
  }
}

// ==========================================
// 6. REFERRAL SERVICE
// ==========================================

class ReferralService {
  final ApiClient _client = ApiClient();

  Future<ReferralStats> getDashboardStats() async {
    final response = await _client.get<ReferralStats>(
      ApiConstants.referralsDashboardStats,
      fromJsonT: (json) => ReferralStats.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  Future<List<ReferralModel>> getIncomingReferrals({int page = 1, int limit = 20}) async {
    try {
      final response = await _client.get<List<ReferralModel>>(
        ApiConstants.myIncomingReferrals,
        queryParameters: {'page': page, 'limit': limit},
        fromJsonT: (json) {
          if (json is List) {
            return json.map((e) => ReferralModel.fromJson(e as Map<String, dynamic>)).toList();
          }
          return [];
        },
      );
      if (response.data != null) {
        return response.data!;
      }
    } catch (_) {}
    return [];
  }

  Future<List<ReferralModel>> getReferrals({int page = 1, int limit = 20}) async {
    final response = await _client.get<List<ReferralModel>>(
      ApiConstants.referrals,
      queryParameters: {'page': page, 'limit': limit},
      fromJsonT: (json) {
        if (json is List) {
          return json.map((e) => ReferralModel.fromJson(e as Map<String, dynamic>)).toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  Future<List<ReferralModel>> getOutgoingReferrals({int page = 1, int limit = 20}) async {
    final response = await _client.get<List<ReferralModel>>(
      ApiConstants.myOutgoingReferrals,
      queryParameters: {'page': page, 'limit': limit},
      fromJsonT: (json) {
        if (json is List) {
          return json.map((e) => ReferralModel.fromJson(e as Map<String, dynamic>)).toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  Future<ReferralModel> getReferralById(String id) async {
    final response = await _client.get<ReferralModel>(
      ApiConstants.referralById(id),
      fromJsonT: (json) => ReferralModel.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  Future<ReferralModel> createReferral({
    required String patientId,
    required String receivingFacilityId,
    String? receivingDoctorId,
    String priority = 'URGENT',
    String referralType = 'SPECIALIST_CONSULTATION',
    required String reasonForReferral,
    String? clinicalSummary,
    String? specialtyRequired,
    List<String>? attachmentIds,
  }) async {
    final response = await _client.post<ReferralModel>(
      ApiConstants.referrals,
      body: {
        'patientId': patientId,
        'receivingFacilityId': receivingFacilityId,
        'receivingDoctorId': ?receivingDoctorId,
        'priority': priority,
        'referralType': referralType,
        'reasonForReferral': reasonForReferral,
        'clinicalSummary': ?clinicalSummary,
        'specialtyRequired': ?specialtyRequired,
        if (attachmentIds != null && attachmentIds.isNotEmpty) 'attachmentIds': attachmentIds,
      },
      fromJsonT: (json) => ReferralModel.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  Future<Uint8List?> getReferralPdf(String id) async {
    return _client.getBytes('${ApiConstants.referrals}/$id/pdf');
  }

  Future<bool> triageReferral(
    String id, {
    required String priority,
    required String reasonForReferral,
    String? clinicalSummary,
    String? specialtyRequired,
  }) async {
    final response = await _client.put(
      ApiConstants.referralTriage(id),
      body: {
        'priority': priority,
        'reasonForReferral': reasonForReferral,
        'clinicalSummary': ?clinicalSummary,
        'specialtyRequired': ?specialtyRequired,
      },
    );
    return response.success;
  }

  Future<bool> updateStatus(String id, {required String status, String? reason}) async {
    final response = await _client.put(
      ApiConstants.referralStatus(id),
      body: {
        'status': status,
        'reason': ?reason,
      },
    );
    return response.success;
  }
}

// ==========================================
// 7. NOTIFICATION SERVICE
// ==========================================

class NotificationService {
  final ApiClient _client = ApiClient();

  static final ValueNotifier<int> unreadCountNotifier = ValueNotifier<int>(0);

  Future<List<NotificationItem>> getNotifications({int page = 1, int limit = 20}) async {
    final response = await _client.get<List<NotificationItem>>(
      ApiConstants.notifications,
      queryParameters: {'page': page, 'limit': limit},
      fromJsonT: (json) {
        if (json is List) {
          return json.map((e) => NotificationItem.fromJson(e as Map<String, dynamic>)).toList();
        }
        return [];
      },
    );
    final list = response.data ?? [];
    unreadCountNotifier.value = list.where((n) => n.status.toUpperCase() != 'READ').length;
    return list;
  }

  Future<int> getUnreadCount() async {
    try {
      final response = await _client.get<int>(
        ApiConstants.notificationsUnreadCount,
        fromJsonT: (json) {
          if (json is Map<String, dynamic>) {
            final count = json['unreadCount'] ?? json['count'] ?? 0;
            return count is int ? count : int.tryParse(count.toString()) ?? 0;
          }
          if (json is int) return json;
          return 0;
        },
      );
      final count = response.data ?? 0;
      unreadCountNotifier.value = count;
      return count;
    } catch (_) {
      return unreadCountNotifier.value;
    }
  }

  Future<bool> markAsRead(String id) async {
    if (id.isEmpty) return false;
    final response = await _client.put(
      ApiConstants.notificationMarkRead(id),
    );
    if (response.success && unreadCountNotifier.value > 0) {
      unreadCountNotifier.value = unreadCountNotifier.value - 1;
    }
    return response.success;
  }

  Future<bool> markAllAsRead() async {
    final response = await _client.put(
      ApiConstants.notificationsReadAll,
    );
    if (response.success) {
      unreadCountNotifier.value = 0;
    }
    return response.success;
  }

  Future<NotificationPreferencesModel> getPreferences() async {
    final response = await _client.get<NotificationPreferencesModel>(
      ApiConstants.notificationPreferences,
      fromJsonT: (json) => NotificationPreferencesModel.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  Future<bool> updatePreferences(NotificationPreferencesModel prefs) async {
    final response = await _client.put(
      ApiConstants.notificationPreferences,
      body: prefs.toJson(),
    );
    return response.success;
  }
}

// ==========================================
// 8. OCR SERVICE
// ==========================================

class OcrService {
  final ApiClient _client = ApiClient();

  Future<OcrDashboardStats?> getDashboard() async {
    try {
      final response = await _client.get<OcrDashboardStats>(
        ApiConstants.ocrDashboard,
        fromJsonT: (json) => OcrDashboardStats.fromJson(json as Map<String, dynamic>),
      );
      return response.data;
    } catch (_) {
      return null;
    }
  }

  Future<List<OcrJobItem>> getOcrJobs({int page = 1, int limit = 20, String? documentType}) async {
    final queryParams = <String, dynamic>{'page': page, 'limit': limit};
    if (documentType != null) queryParams['documentType'] = documentType;
    final response = await _client.get<List<OcrJobItem>>(
      ApiConstants.ocrJobs,
      queryParameters: queryParams,
      fromJsonT: (json) {
        if (json is List) {
          return json.map((e) => OcrJobItem.fromJson(e as Map<String, dynamic>)).toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  Future<OcrJobItem> getOcrJobById(String id) async {
    final response = await _client.get<OcrJobItem>(
      ApiConstants.ocrJobById(id),
      fromJsonT: (json) => OcrJobItem.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  Future<List<OcrExtractedField>> getOcrJobFields(String id) async {
    final response = await _client.get<List<OcrExtractedField>>(
      ApiConstants.ocrJobFields(id),
      fromJsonT: (json) {
        if (json is List) {
          return json.map((e) => OcrExtractedField.fromJson(e as Map<String, dynamic>)).toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  Future<Map<String, dynamic>> uploadAttachment({
    required String filePath,
    required String patientProfileId,
    String category = 'LAB_REPORT',
  }) async {
    final response = await _client.uploadMultipart<Map<String, dynamic>>(
      ApiConstants.attachments,
      filePath: filePath,
      fileFieldName: 'file',
      fields: {
        'category': category,
        'patientProfileId': patientProfileId,
      },
      fromJsonT: (json) => json as Map<String, dynamic>,
    );
    return response.data ?? {};
  }

  Future<OcrJobItem?> createOcrJob({
    required String medicalAttachmentId,
    String documentType = 'LAB_REPORT',
  }) async {
    final response = await _client.post<OcrJobItem>(
      ApiConstants.ocrJobs,
      body: {
        'medicalAttachmentId': medicalAttachmentId,
        'documentType': documentType,
      },
      fromJsonT: (json) => OcrJobItem.fromJson(json as Map<String, dynamic>),
    );
    return response.data;
  }

  Future<bool> submitReview(
    String jobId, {
    String reviewStatus = 'APPROVED',
    String reviewNotes = 'Verified by doctor',
    List<Map<String, dynamic>> corrections = const [],
  }) async {
    final response = await _client.post(
      ApiConstants.ocrJobReview(jobId),
      body: {
        'reviewStatus': reviewStatus,
        'reviewNotes': reviewNotes,
        'corrections': corrections,
      },
    );
    return response.success;
  }
}

// ==========================================
// 9. SUPPORT & HELP DESK SERVICE
// ==========================================

class SupportService {
  final ApiClient _client = ApiClient();

  Future<List<SupportTicketItem>> getTickets({int page = 1, int limit = 20}) async {
    final response = await _client.get<List<SupportTicketItem>>(
      ApiConstants.supportTickets,
      queryParameters: {'page': page, 'limit': limit},
      fromJsonT: (json) {
        if (json is List) {
          return json.map((e) => SupportTicketItem.fromJson(e as Map<String, dynamic>)).toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  Future<SupportTicketItem> createTicket({
    required String subject,
    required String description,
    String priority = 'MEDIUM',
  }) async {
    final response = await _client.post<SupportTicketItem>(
      ApiConstants.supportTickets,
      body: {
        'subject': subject,
        'description': description,
        'priority': priority,
      },
      fromJsonT: (json) => SupportTicketItem.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }
}

// ==========================================
// 10. PET HEALTH RECORDS SERVICE
// ==========================================

class PetService {
  final ApiClient _client = ApiClient();

  Future<List<PetItem>> getPets({int page = 1, int limit = 20}) async {
    final response = await _client.get<List<PetItem>>(
      ApiConstants.pets,
      queryParameters: {'page': page, 'limit': limit},
      fromJsonT: (json) {
        if (json is Map && json['data'] is List) {
          return (json['data'] as List).map((e) => PetItem.fromJson(e as Map<String, dynamic>)).toList();
        } else if (json is List) {
          return json.map((e) => PetItem.fromJson(e as Map<String, dynamic>)).toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  Future<List<PetItem>> getVeterinaryPetsDirectory({
    int page = 1,
    int limit = 50,
    String? search,
    String? species,
  }) async {
    final qp = <String, dynamic>{'page': page, 'limit': limit};
    if (search != null && search.trim().isNotEmpty) qp['search'] = search.trim();
    if (species != null && species.trim().isNotEmpty && species.toUpperCase() != 'ALL') {
      qp['species'] = species.trim().toUpperCase();
    }
    final response = await _client.get<List<PetItem>>(
      ApiConstants.doctorPetsDirectory,
      queryParameters: qp,
      fromJsonT: (json) {
        if (json is Map && json['data'] is List) {
          return (json['data'] as List).map((e) => PetItem.fromJson(e as Map<String, dynamic>)).toList();
        } else if (json is List) {
          return json.map((e) => PetItem.fromJson(e as Map<String, dynamic>)).toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  Future<List<VeterinaryAppointmentItem>> getAssignedPetAppointments({
    int page = 1,
    int limit = 50,
    String? date,
  }) async {
    final qp = <String, dynamic>{'page': page, 'limit': limit};
    if (date != null && date.trim().isNotEmpty) qp['date'] = date.trim();
    final response = await _client.get<List<VeterinaryAppointmentItem>>(
      ApiConstants.doctorPetAppointments,
      queryParameters: qp,
      fromJsonT: (json) {
        dynamic list;
        if (json is Map) {
          final inner = json['data'];
          if (inner is Map) {
            list = inner['items'] ?? inner['data'];
          } else {
            list = json['items'] ?? inner;
          }
        } else if (json is List) {
          list = json;
        }
        if (list is List) {
          return list
              .whereType<Map<String, dynamic>>()
              .map(VeterinaryAppointmentItem.fromJson)
              .toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  Future<PetItem?> getPetById(String petId) async {
    final response = await _client.get<PetItem>(
      ApiConstants.doctorPetById(petId),
      fromJsonT: (json) {
        if (json is Map<String, dynamic>) {
          final payload = (json['data'] is Map<String, dynamic>) ? json['data'] as Map<String, dynamic> : json;
          return PetItem.fromJson(payload);
        }
        throw StateError('Invalid pet payload');
      },
    );
    return response.data;
  }

  Future<List<PetClinicalRecordItem>> getPetClinicalRecords(String petId) async {
    final response = await _client.get<List<PetClinicalRecordItem>>(
      ApiConstants.doctorPetRecords(petId),
      fromJsonT: (json) {
        final list = json is List ? json : (json is Map ? json['data'] : null);
        if (list is List) {
          return list
              .whereType<Map<String, dynamic>>()
              .map(PetClinicalRecordItem.fromJson)
              .toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  Future<PetClinicalRecordItem?> addPetClinicalRecord({
    required String petId,
    required String diagnosis,
    String? treatmentPlan,
    String? notes,
    double? weightKg,
    double? temperatureC,
    String? appointmentId,
  }) async {
    final body = <String, dynamic>{
      'diagnosis': diagnosis.trim(),
      if (treatmentPlan != null && treatmentPlan.trim().isNotEmpty) 'treatmentPlan': treatmentPlan.trim(),
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      if (weightKg != null) 'weightKg': weightKg,
      if (temperatureC != null) 'temperatureC': temperatureC,
      if (appointmentId != null && appointmentId.trim().isNotEmpty) 'appointmentId': appointmentId.trim(),
    };
    final response = await _client.post<PetClinicalRecordItem>(
      ApiConstants.doctorPetRecords(petId),
      body: body,
      fromJsonT: (json) {
        if (json is Map<String, dynamic>) {
          final payload = (json['data'] is Map<String, dynamic>) ? json['data'] as Map<String, dynamic> : json;
          return PetClinicalRecordItem.fromJson(payload);
        }
        throw StateError('Invalid clinical record payload');
      },
    );
    return response.data;
  }

  Future<PetVaccinationItem?> addPetVaccination({
    required String petId,
    required String vaccineName,
    required String administeredDate,
    String? dueDate,
    String? dose,
    String? batchNumber,
    String? clinicName,
    String? notes,
    String? appointmentId,
    String? clinicalRecordId,
  }) async {
    final body = <String, dynamic>{
      'vaccineName': vaccineName.trim(),
      'administeredDate': administeredDate.trim(),
      if (dueDate != null && dueDate.trim().isNotEmpty) 'dueDate': dueDate.trim(),
      if (dose != null && dose.trim().isNotEmpty) 'dose': dose.trim(),
      if (batchNumber != null && batchNumber.trim().isNotEmpty) 'batchNumber': batchNumber.trim(),
      if (clinicName != null && clinicName.trim().isNotEmpty) 'clinicName': clinicName.trim(),
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      if (appointmentId != null && appointmentId.trim().isNotEmpty) 'appointmentId': appointmentId.trim(),
      if (clinicalRecordId != null && clinicalRecordId.trim().isNotEmpty) 'clinicalRecordId': clinicalRecordId.trim(),
    };
    final response = await _client.post<PetVaccinationItem>(
      ApiConstants.doctorPetVaccinations(petId),
      body: body,
      fromJsonT: (json) {
        if (json is Map<String, dynamic>) {
          final payload = (json['data'] is Map<String, dynamic>) ? json['data'] as Map<String, dynamic> : json;
          return PetVaccinationItem.fromJson(payload);
        }
        throw StateError('Invalid vaccination payload');
      },
    );
    return response.data;
  }

  Future<List<Map<String, dynamic>>> getPetDocuments(
    String petId, {
    String? category,
  }) async {
    final query = (category != null && category.trim().isNotEmpty)
        ? '?category=${Uri.encodeQueryComponent(category.trim().toUpperCase())}'
        : '';
    final response = await _client.get<List<Map<String, dynamic>>>(
      '${ApiConstants.doctorPetDocuments(petId)}$query',
      fromJsonT: (json) {
        final list = json is List ? json : (json is Map ? json['data'] : null);
        if (list is List) {
          return list
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  Future<List<PetVaccinationItem>> getPetVaccinations(String petId) async {
    final response = await _client.get<List<PetVaccinationItem>>(
      ApiConstants.doctorPetVaccinations(petId),
      fromJsonT: (json) {
        final list = json is List ? json : (json is Map ? json['data'] : null);
        if (list is List) {
          return list
              .whereType<Map<String, dynamic>>()
              .map(PetVaccinationItem.fromJson)
              .toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }
}

// ==========================================
// 11. DOCTOR TREATMENT OFFER SERVICE
// ==========================================

class DoctorTreatmentOfferService {
  final ApiClient _client = ApiClient();

  Map<String, dynamic> _unwrapMap(dynamic json) {
    if (json is Map<String, dynamic>) {
      if (json['data'] is Map<String, dynamic>) {
        return json['data'] as Map<String, dynamic>;
      }
      return json;
    }
    return {};
  }

  List<Map<String, dynamic>> _unwrapList(dynamic json) {
    if (json is List) {
      return json.whereType<Map<String, dynamic>>().toList();
    }
    if (json is Map<String, dynamic> && json['data'] is List) {
      return (json['data'] as List).whereType<Map<String, dynamic>>().toList();
    }
    return [];
  }

  /// List all treatment offers created by the doctor
  /// GET /api/v1/doctors/treatment-offers
  Future<List<TreatmentOfferModel>> getTreatmentOffers({
    String? status,
    String? patientId,
    String? search,
    int page = 1,
    int limit = 20,
  }) async {
    final params = <String, dynamic>{'page': page, 'limit': limit};
    if (status != null && status.isNotEmpty) params['status'] = status;
    if (patientId != null && patientId.isNotEmpty) params['patientId'] = patientId;
    if (search != null && search.isNotEmpty) params['search'] = search;
    final response = await _client.get<List<TreatmentOfferModel>>(
      ApiConstants.doctorTreatmentOffers,
      queryParameters: params,
      fromJsonT: (json) => _unwrapList(json).map(TreatmentOfferModel.fromJson).toList(),
    );
    return response.data ?? [];
  }

  /// Get details of a single treatment offer
  /// GET /api/v1/doctors/treatment-offers/:id
  Future<TreatmentOfferModel> getOfferById(String id) async {
    final response = await _client.get<TreatmentOfferModel>(
      ApiConstants.doctorTreatmentOfferById(id),
      fromJsonT: (json) => TreatmentOfferModel.fromJson(_unwrapMap(json)),
    );
    return response.data!;
  }

  /// Create a draft treatment offer
  /// POST /api/v1/doctors/treatment-offers
  Future<TreatmentOfferModel> createOffer(Map<String, dynamic> offerData) async {
    final response = await _client.post<TreatmentOfferModel>(
      ApiConstants.doctorTreatmentOffers,
      body: offerData,
      fromJsonT: (json) => TreatmentOfferModel.fromJson(_unwrapMap(json)),
    );
    return response.data!;
  }

  /// Backwards-compatible alias for createOffer
  Future<Map<String, dynamic>> createTreatmentOffer(Map<String, dynamic> offerData) async {
    final response = await _client.post<Map<String, dynamic>>(
      ApiConstants.doctorTreatmentOffers,
      body: offerData,
      fromJsonT: _unwrapMap,
    );
    return response.data ?? {};
  }

  /// Update an existing treatment offer
  /// PUT /api/v1/doctors/treatment-offers/:id
  Future<TreatmentOfferModel> updateOffer(String id, Map<String, dynamic> offerData) async {
    final response = await _client.put<TreatmentOfferModel>(
      ApiConstants.doctorTreatmentOfferById(id),
      body: offerData,
      fromJsonT: (json) => TreatmentOfferModel.fromJson(_unwrapMap(json)),
    );
    return response.data!;
  }

  /// Backwards-compatible alias for updateOffer
  Future<Map<String, dynamic>> updateTreatmentOffer(String id, Map<String, dynamic> offerData) async {
    final response = await _client.put<Map<String, dynamic>>(
      ApiConstants.doctorTreatmentOfferById(id),
      body: offerData,
      fromJsonT: _unwrapMap,
    );
    return response.data ?? {};
  }

  /// Get facility pricing & discount governance rules
  /// GET /api/v1/facilities/:id/pricing-rules
  Future<FacilityPricingRules> getPricingRules(String facilityId) async {
    final response = await _client.get<FacilityPricingRules>(
      ApiConstants.facilityPricingRules(facilityId),
      fromJsonT: (json) => FacilityPricingRules.fromJson(_unwrapMap(json)),
    );
    return response.data ?? FacilityPricingRules(facilityId: facilityId);
  }

  /// Get chargemaster procedure price for a specific facility
  /// GET /api/v1/facilities/:id/procedures/:code/price
  Future<ChargemasterPrice?> getChargemasterPrice(String facilityId, String procedureCode) async {
    try {
      final response = await _client.get<ChargemasterPrice>(
        ApiConstants.facilityProcedurePrice(facilityId, procedureCode),
        fromJsonT: (json) => ChargemasterPrice.fromJson(_unwrapMap(json)),
      );
      return response.data;
    } catch (_) {
      return null;
    }
  }

  /// List available healthcare financing options
  /// GET /api/v1/financing/options
  Future<List<FinancingOptionModel>> getFinancingOptions() async {
    final response = await _client.get<List<FinancingOptionModel>>(
      ApiConstants.financingOptions,
      fromJsonT: (json) => _unwrapList(json).map(FinancingOptionModel.fromJson).toList(),
    );
    return response.data ?? [];
  }

  /// List all financing partner packages
  /// GET /api/v1/financing/packages
  Future<List<FinancingOptionModel>> getFinancingPackages() async {
    final response = await _client.get<List<FinancingOptionModel>>(
      ApiConstants.financingPackages,
      fromJsonT: (json) => _unwrapList(json).map(FinancingOptionModel.fromJson).toList(),
    );
    return response.data ?? [];
  }

  /// Bind partner healthcare financing package to treatment proposal
  /// PUT /api/v1/doctors/treatment-offers/:offerId/financing
  Future<BoundFinancingModel> bindFinancing(String offerId, Map<String, dynamic> payload) async {
    final response = await _client.put<BoundFinancingModel>(
      ApiConstants.doctorTreatmentOfferFinancing(offerId),
      body: payload,
      fromJsonT: (json) => BoundFinancingModel.fromJson(_unwrapMap(json)),
    );
    return response.data!;
  }

  /// Retrieve bound partner financing offer for treatment proposal
  /// GET /api/v1/doctors/treatment-offers/:offerId/financing
  Future<BoundFinancingModel?> getBoundFinancing(String offerId) async {
    try {
      final response = await _client.get<BoundFinancingModel>(
        ApiConstants.doctorTreatmentOfferFinancing(offerId),
        fromJsonT: (json) => BoundFinancingModel.fromJson(_unwrapMap(json)),
      );
      return response.data;
    } catch (_) {
      return null;
    }
  }

  /// Physician attests to clinical necessity and appropriateness of proposed care
  /// POST /api/v1/doctors/treatment-offers/:offerId/attest
  Future<ClinicianAttestationModel> attestOffer(
    String offerId, {
    required String statement,
    String? licenseNumber,
    String termsVersion = '2026.1',
    String? digitalSignatureHash,
    bool confirmTruthfulness = true,
  }) async {
    final response = await _client.post<ClinicianAttestationModel>(
      ApiConstants.doctorTreatmentOfferAttest(offerId),
      body: {
        'statement': statement,
        'confirmTruthfulness': confirmTruthfulness,
        if (licenseNumber != null && licenseNumber.isNotEmpty) 'licenseNumber': licenseNumber,
        'termsVersion': termsVersion,
        if (digitalSignatureHash != null && digitalSignatureHash.isNotEmpty)
          'digitalSignatureHash': digitalSignatureHash,
      },
      fromJsonT: (json) => ClinicianAttestationModel.fromJson(_unwrapMap(json)),
    );
    return response.data!;
  }

  /// Get current clinical review decision and notes
  /// GET /api/v1/doctors/treatment-offers/:offerId/clinical-review
  Future<ClinicalReviewModel> getClinicalReview(String offerId) async {
    final response = await _client.get<ClinicalReviewModel>(
      ApiConstants.doctorTreatmentOfferClinicalReview(offerId),
      fromJsonT: (json) => ClinicalReviewModel.fromJson(_unwrapMap(json)),
    );
    return response.data!;
  }

  /// Submit multidisciplinary clinical review for treatment offer
  /// POST /api/v1/doctors/treatment-offers/:offerId/clinical-review
  Future<ClinicalReviewModel> submitClinicalReview(
    String offerId, {
    String action = 'APPROVED',
    required String comments,
    List<String>? reviewCriteria,
  }) async {
    final response = await _client.post<ClinicalReviewModel>(
      ApiConstants.doctorTreatmentOfferClinicalReview(offerId),
      body: {
        'action': action,
        'comments': comments,
        'reviewCriteria': ?reviewCriteria,
      },
      fromJsonT: (json) => ClinicalReviewModel.fromJson(_unwrapMap(json)),
    );
    return response.data!;
  }

  /// Lock draft and dispatch offer to patient
  /// POST /api/v1/doctors/treatment-offers/:id/dispatch
  Future<TreatmentOfferModel> dispatchOffer(
    String offerId, {
    int expectedVersion = 1,
    String? attestationStatement,
  }) async {
    final body = <String, dynamic>{
      'expectedVersion': expectedVersion,
      if (attestationStatement != null && attestationStatement.isNotEmpty)
        'attestationStatement': attestationStatement,
    };
    final response = await _client.post<TreatmentOfferModel>(
      ApiConstants.doctorTreatmentOfferDispatch(offerId),
      body: body,
      fromJsonT: (json) => TreatmentOfferModel.fromJson(_unwrapMap(json)),
    );
    return response.data!;
  }

  /// Backwards-compatible alias for dispatchOffer
  Future<Map<String, dynamic>> dispatchTreatmentOffer(String id) async {
    final response = await _client.post<Map<String, dynamic>>(
      ApiConstants.doctorTreatmentOfferDispatch(id),
      fromJsonT: _unwrapMap,
    );
    return response.data ?? {};
  }

  /// Check status of an offer
  /// GET /api/v1/doctors/treatment-offers/:id/status
  Future<Map<String, dynamic>> getOfferStatus(String id) async {
    final response = await _client.get<Map<String, dynamic>>(
      ApiConstants.doctorTreatmentOfferStatus(id),
      fromJsonT: _unwrapMap,
    );
    return response.data ?? {};
  }

  /// Cancel an offer
  /// POST /api/v1/doctors/treatment-offers/:id/cancel
  Future<TreatmentOfferModel> cancelOffer(
    String offerId, {
    required String cancellationReason,
    int expectedVersion = 1,
  }) async {
    final response = await _client.post<TreatmentOfferModel>(
      ApiConstants.doctorTreatmentOfferCancel(offerId),
      body: {
        'cancellationReason': cancellationReason,
        'expectedVersion': expectedVersion,
      },
      fromJsonT: (json) => TreatmentOfferModel.fromJson(_unwrapMap(json)),
    );
    return response.data!;
  }

  /// Backwards-compatible alias for cancelOffer
  Future<Map<String, dynamic>> cancelTreatmentOffer(String id, {String? reason}) async {
    final body = <String, dynamic>{};
    if (reason != null && reason.isNotEmpty) {
      body['cancellationReason'] = reason;
      body['reason'] = reason;
    }
    final response = await _client.post<Map<String, dynamic>>(
      ApiConstants.doctorTreatmentOfferCancel(id),
      body: body,
      fromJsonT: _unwrapMap,
    );
    return response.data ?? {};
  }

  /// GET /api/v1/doctors/treatment-offers/:offerId/handoff
  Future<ClinicalHandoffModel> getClinicalHandoff(String offerId) async {
    final response = await _client.get<ClinicalHandoffModel>(
      ApiConstants.doctorTreatmentOfferHandoff(offerId),
      fromJsonT: (json) => ClinicalHandoffModel.fromJson(_unwrapMap(json)),
    );
    return response.data!;
  }

  /// POST /api/v1/doctors/treatment-offers/:offerId/handoff
  Future<ClinicalHandoffModel> recordClinicalHandoff(
    String offerId,
    Map<String, dynamic> payload,
  ) async {
    final response = await _client.post<ClinicalHandoffModel>(
      ApiConstants.doctorTreatmentOfferHandoff(offerId),
      body: payload,
      fromJsonT: (json) => ClinicalHandoffModel.fromJson(_unwrapMap(json)),
    );
    return response.data!;
  }

  /// GET /api/v1/doctors/treatment-offers/:offerId/clearance
  Future<OfferClearanceModel> getOfferClearance(String offerId) async {
    final response = await _client.get<OfferClearanceModel>(
      ApiConstants.doctorTreatmentOfferClearance(offerId),
      fromJsonT: (json) => OfferClearanceModel.fromJson(_unwrapMap(json)),
    );
    return response.data!;
  }

  /// PUT /api/v1/doctors/treatment-offers/:offerId/clearance
  Future<OfferClearanceModel> updateOfferClearance(
    String offerId,
    Map<String, dynamic> payload,
  ) async {
    final response = await _client.put<OfferClearanceModel>(
      ApiConstants.doctorTreatmentOfferClearance(offerId),
      body: payload,
      fromJsonT: (json) => OfferClearanceModel.fromJson(_unwrapMap(json)),
    );
    return response.data!;
  }

  /// GET /api/v1/doctors/treatment-offers/:offerId/appointments
  Future<List<OfferAppointmentItem>> getOfferAppointments(String offerId) async {
    final response = await _client.get<List<OfferAppointmentItem>>(
      ApiConstants.doctorTreatmentOfferAppointments(offerId),
      fromJsonT: (json) => _unwrapList(json).map(OfferAppointmentItem.fromJson).toList(),
    );
    return response.data ?? [];
  }

  /// GET /api/v1/doctors/treatment-offers/:offerId/pdf
  Future<Uint8List> downloadOfferPdfBytes(String offerId) async {
    final bytes = await _client.getBytes(
      ApiConstants.doctorTreatmentOfferPdf(offerId),
    );
    if (bytes == null || bytes.isEmpty) {
      throw Exception('Unable to download treatment offer PDF.');
    }
    return bytes;
  }
}

// ==========================================
// 12. CPT & PROCEDURE CATALOGUE SERVICE
// ==========================================

class CptService {
  final ApiClient _client = ApiClient();

  /// List CPT procedures by category/pagination
  /// GET /api/v1/cpt
  Future<List<Map<String, dynamic>>> getCptCodes({
    String? category,
    int page = 1,
    int limit = 50,
  }) async {
    final params = <String, dynamic>{'page': page, 'limit': limit};
    if (category != null && category.isNotEmpty) params['category'] = category;
    final response = await _client.get<List<Map<String, dynamic>>>(
      ApiConstants.cpt,
      queryParameters: params,
      fromJsonT: (json) {
        if (json is List) {
          return json.whereType<Map<String, dynamic>>().toList();
        }
        if (json is Map<String, dynamic> && json['data'] is List) {
          return (json['data'] as List).whereType<Map<String, dynamic>>().toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  /// Search CPT codes
  /// GET /api/v1/cpt/search?q=...
  Future<List<Map<String, dynamic>>> searchCpt(String query) async {
    final response = await _client.get<List<Map<String, dynamic>>>(
      ApiConstants.cptSearch,
      queryParameters: {'q': query},
      fromJsonT: (json) {
        if (json is List) {
          return json.whereType<Map<String, dynamic>>().toList();
        }
        if (json is Map<String, dynamic> && json['data'] is List) {
          return (json['data'] as List).whereType<Map<String, dynamic>>().toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  /// Get CPT code details
  /// GET /api/v1/cpt/:code
  Future<Map<String, dynamic>> getCptByCode(String code) async {
    final response = await _client.get<Map<String, dynamic>>(
      ApiConstants.cptByCode(code),
      fromJsonT: (json) => json is Map<String, dynamic> ? json : {},
    );
    return response.data ?? {};
  }
}

// ==========================================
// 13. CATH LAB & INTERVENTIONAL CARDIOLOGY SERVICE
// ==========================================

class CathLabService {
  final ApiClient _client = ApiClient();

  /// Get Pre-Op Day -1 Readiness Checklist for an appointment
  /// GET /api/v1/appointments/:id/readiness
  Future<Map<String, dynamic>> getReadinessChecklist(String appointmentId) async {
    final response = await _client.get<Map<String, dynamic>>(
      ApiConstants.appointmentReadiness(appointmentId),
      fromJsonT: (json) => json is Map<String, dynamic> ? json : {},
    );
    return response.data ?? {};
  }

  /// Update Pre-Op Day -1 Readiness Checklist
  /// PATCH /api/v1/appointments/:id/readiness
  Future<Map<String, dynamic>> updateReadinessChecklist(
    String appointmentId,
    Map<String, dynamic> checklistData,
  ) async {
    final response = await _client.patch<Map<String, dynamic>>(
      ApiConstants.appointmentReadiness(appointmentId),
      body: checklistData,
      fromJsonT: (json) => json is Map<String, dynamic> ? json : {},
    );
    return response.data ?? {};
  }

  /// Get Cath Lab Safety Checklist (Day of Procedure)
  /// GET /api/v1/appointments/:id/cath-lab-checklist
  Future<Map<String, dynamic>> getCathLabChecklist(String appointmentId) async {
    final response = await _client.get<Map<String, dynamic>>(
      ApiConstants.appointmentCathLabChecklist(appointmentId),
      fromJsonT: (json) => json is Map<String, dynamic> ? json : {},
    );
    return response.data ?? {};
  }

  /// Submit/update Cath Lab Safety Checklist
  /// POST /api/v1/appointments/:id/cath-lab-checklist
  Future<Map<String, dynamic>> submitCathLabChecklist(
    String appointmentId,
    Map<String, dynamic> checklistData,
  ) async {
    final response = await _client.post<Map<String, dynamic>>(
      ApiConstants.appointmentCathLabChecklist(appointmentId),
      body: checklistData,
      fromJsonT: (json) => json is Map<String, dynamic> ? json : {},
    );
    return response.data ?? {};
  }
}

// ==========================================
// 14. MEDICAL RECORD SERVICE
// ==========================================

class MedicalRecordService {
  final ApiClient _client = ApiClient();

  /// List medical records with pagination & filters
  /// GET /api/v1/medical-records
  Future<List<MedicalRecordModel>> getMedicalRecords({
    int page = 1,
    int limit = 20,
    String? search,
    String? recordType,
  }) async {
    final params = <String, dynamic>{'page': page, 'limit': limit};
    if (search != null && search.isNotEmpty) params['search'] = search;
    if (recordType != null && recordType.isNotEmpty) params['recordType'] = recordType;

    final response = await _client.get<List<MedicalRecordModel>>(
      ApiConstants.medicalRecords,
      queryParameters: params,
      fromJsonT: (json) {
        if (json is List) {
          return json.map((e) => MedicalRecordModel.fromJson(e as Map<String, dynamic>)).toList();
        }
        if (json is Map<String, dynamic> && json['data'] is List) {
          return (json['data'] as List)
              .map((e) => MedicalRecordModel.fromJson(e as Map<String, dynamic>))
              .toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  /// Get medical records timeline
  /// GET /api/v1/medical-records/timeline
  Future<List<MedicalRecordModel>> getTimeline({
    int page = 1,
    int limit = 20,
    String? patientProfileId,
  }) async {
    final params = <String, dynamic>{'page': page, 'limit': limit};
    if (patientProfileId != null && patientProfileId.isNotEmpty) {
      params['patientProfileId'] = patientProfileId;
    }

    final response = await _client.get<List<MedicalRecordModel>>(
      ApiConstants.medicalRecordsTimeline,
      queryParameters: params,
      fromJsonT: (json) {
        if (json is List) {
          return json.map((e) => MedicalRecordModel.fromJson(e as Map<String, dynamic>)).toList();
        }
        if (json is Map<String, dynamic> && json['data'] is List) {
          return (json['data'] as List)
              .map((e) => MedicalRecordModel.fromJson(e as Map<String, dynamic>))
              .toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  /// Search medical records by query string
  /// GET /api/v1/medical-records/search?q=...
  Future<List<MedicalRecordModel>> searchMedicalRecords(String query) async {
    final response = await _client.get<List<MedicalRecordModel>>(
      ApiConstants.medicalRecordsSearch,
      queryParameters: {'q': query},
      fromJsonT: (json) {
        if (json is List) {
          return json.map((e) => MedicalRecordModel.fromJson(e as Map<String, dynamic>)).toList();
        }
        if (json is Map<String, dynamic> && json['data'] is List) {
          return (json['data'] as List)
              .map((e) => MedicalRecordModel.fromJson(e as Map<String, dynamic>))
              .toList();
        }
        return [];
      },
    );
    return response.data ?? [];
  }

  /// Get single record by ID
  /// GET /api/v1/medical-records/:id
  Future<MedicalRecordModel?> getMedicalRecordById(String id) async {
    final response = await _client.get<MedicalRecordModel>(
      ApiConstants.medicalRecordById(id),
      fromJsonT: (json) => MedicalRecordModel.fromJson(json as Map<String, dynamic>),
    );
    return response.data;
  }

  /// Create new medical record
  /// POST /api/v1/medical-records
  Future<MedicalRecordModel?> createMedicalRecord(Map<String, dynamic> data) async {
    final response = await _client.post<MedicalRecordModel>(
      ApiConstants.medicalRecords,
      body: data,
      fromJsonT: (json) => MedicalRecordModel.fromJson(json as Map<String, dynamic>),
    );
    return response.data;
  }

  /// Update existing medical record
  /// PUT /api/v1/medical-records/:id
  Future<MedicalRecordModel?> updateMedicalRecord(String id, Map<String, dynamic> data) async {
    final response = await _client.put<MedicalRecordModel>(
      ApiConstants.medicalRecordById(id),
      body: data,
      fromJsonT: (json) => MedicalRecordModel.fromJson(json as Map<String, dynamic>),
    );
    return response.data;
  }

  /// Delete/archive record
  /// DELETE /api/v1/medical-records/:id
  Future<bool> deleteMedicalRecord(String id) async {
    final response = await _client.delete(ApiConstants.medicalRecordById(id));
    return response.success;
  }

  /// Archive record
  /// POST /api/v1/medical-records/:id/archive
  Future<bool> archiveMedicalRecord(String id) async {
    final response = await _client.post(ApiConstants.medicalRecordArchive(id));
    return response.success;
  }

  /// Restore archived record
  /// POST /api/v1/medical-records/:id/restore
  Future<bool> restoreMedicalRecord(String id) async {
    final response = await _client.post(ApiConstants.medicalRecordRestore(id));
    return response.success;
  }

  /// Get attachments for a medical record
  /// GET /api/v1/medical-records/:id/attachments
  Future<List<AttachmentModel>> getRecordAttachments(String recordId) async {
    try {
      return await getRecordAttachmentsStrict(recordId);
    } catch (_) {
      return [];
    }
  }

  /// Strict attachment listing that preserves authorization/availability errors
  Future<List<AttachmentModel>> getRecordAttachmentsStrict(String recordId) async {
    final response = await _client.get<List<AttachmentModel>>(
      ApiConstants.medicalRecordAttachments(recordId),
      fromJsonT: (json) {
        if (json is List) {
          return json.map((e) => AttachmentModel.fromJson(e as Map<String, dynamic>)).toList();
        }
        if (json is Map<String, dynamic> && json['data'] is List) {
          return (json['data'] as List)
              .map((e) => AttachmentModel.fromJson(e as Map<String, dynamic>))
              .toList();
        }
        return [];
      },
    );
    if (!response.success) {
      throw ApiException(
        statusCode: response.statusCode,
        message: response.message.isNotEmpty
            ? response.message
            : 'Unable to load record attachments',
      );
    }
    return response.data ?? [];
  }
}

// ==========================================
// 15. ATTACHMENT SERVICE
// ==========================================

class AttachmentService {
  final ApiClient _client = ApiClient();

  /// Get attachment metadata by ID
  /// GET /api/v1/attachments/:id
  Future<AttachmentModel?> getAttachmentById(String id) async {
    final response = await _client.get<AttachmentModel>(
      ApiConstants.attachmentById(id),
      fromJsonT: (json) => AttachmentModel.fromJson(json as Map<String, dynamic>),
    );
    return response.data;
  }

  /// Get secure download/signed URL
  /// GET /api/v1/attachments/:id/download-url
  Future<String?> getDownloadUrl(String id) async {
    try {
      return await getDownloadUrlStrict(id);
    } catch (_) {
      return null;
    }
  }

  /// Strict secure download URL lookup that preserves 403/404 errors
  Future<String?> getDownloadUrlStrict(String id) async {
    final response = await _client.get<Map<String, dynamic>>(
      ApiConstants.attachmentDownloadUrl(id),
      fromJsonT: (json) => json is Map<String, dynamic> ? json : {},
    );
    if (!response.success) {
      throw ApiException(
        statusCode: response.statusCode,
        message: response.message.isNotEmpty
            ? response.message
            : 'Unable to access attachment',
      );
    }
    final data = response.data;
    if (data != null && data.containsKey('downloadUrl')) {
      return data['downloadUrl']?.toString();
    }
    if (data != null && data.containsKey('url')) {
      return data['url']?.toString();
    }
    return null;
  }

  /// Soft-delete attachment
  /// DELETE /api/v1/attachments/:id
  Future<bool> deleteAttachment(String id) async {
    final response = await _client.delete(ApiConstants.attachmentById(id));
    return response.success;
  }

  /// Restore deleted attachment
  /// POST /api/v1/attachments/:id/restore
  Future<bool> restoreAttachment(String id) async {
    final response = await _client.post(ApiConstants.attachmentRestore(id));
    return response.success;
  }
}

// ==========================================
// 16. PHASE 3 SPECIALIZED CLINICAL SERVICES
// ==========================================

class DentalService {
  final ApiClient _client = ApiClient();

  /// Fetch dental records for a patient
  /// Note: Falls back gracefully if backend endpoint is in deployment
  Future<List<DentalRecordModel>> getPatientDentalRecords(String patientId) async {
    try {
      final response = await _client.get<List<DentalRecordModel>>(
        ApiConstants.patientDentalRecords(patientId),
        fromJsonT: (json) {
          if (json is List) {
            return json.map((e) => DentalRecordModel.fromJson(e as Map<String, dynamic>)).toList();
          }
          return [];
        },
      );
      if (response.data != null && response.data!.isNotEmpty) {
        return response.data!;
      }
    } catch (_) {}
    return [];
  }

  /// Save dental examination record
  Future<DentalRecordModel?> createDentalRecord(DentalRecordModel record) async {
    try {
      final response = await _client.post<DentalRecordModel>(
        ApiConstants.dentalRecords,
        body: {
          'patientId': record.patientId,
          'toothNumber': record.toothNumber,
          'surface': record.surface,
          'procedureCode': record.procedureCode,
          'procedureName': record.procedureName,
          'diagnosis': record.diagnosis,
          'status': record.status,
          if (record.notes != null) 'notes': record.notes,
        },
        fromJsonT: (json) => DentalRecordModel.fromJson(json as Map<String, dynamic>),
      );
      return response.data;
    } catch (_) {
      return null;
    }
  }
}

class VisionService {
  final ApiClient _client = ApiClient();

  /// Fetch vision examination history
  Future<List<VisionRecordModel>> getPatientVisionRecords(String patientId) async {
    try {
      final response = await _client.get<List<VisionRecordModel>>(
        ApiConstants.patientVisionRecords(patientId),
        fromJsonT: (json) {
          if (json is List) {
            return json.map((e) => VisionRecordModel.fromJson(e as Map<String, dynamic>)).toList();
          }
          return [];
        },
      );
      if (response.data != null && response.data!.isNotEmpty) {
        return response.data!;
      }
    } catch (_) {}
    return [];
  }

  /// Create new optometric examination
  Future<VisionRecordModel?> createVisionRecord(VisionRecordModel record) async {
    try {
      final response = await _client.post<VisionRecordModel>(
        ApiConstants.visionRecords,
        body: {
          'patientId': record.patientId,
          'odSphere': record.odSphere,
          'odCylinder': record.odCylinder,
          'odAxis': record.odAxis,
          'odVcu': record.odVcu,
          'osSphere': record.osSphere,
          'osCylinder': record.osCylinder,
          'osAxis': record.osAxis,
          'osVcu': record.osVcu,
          if (record.intraocularPressure != null) 'intraocularPressure': record.intraocularPressure,
          if (record.notes != null) 'notes': record.notes,
        },
        fromJsonT: (json) => VisionRecordModel.fromJson(json as Map<String, dynamic>),
      );
      return response.data;
    } catch (_) {
      return null;
    }
  }
}

class LaboratoryService {
  final ApiClient _client = ApiClient();

  /// Fetch laboratory tests and pathology reports
  Future<List<LaboratoryReportModel>> getPatientLabReports(String patientId) async {
    try {
      final response = await _client.get<List<LaboratoryReportModel>>(
        ApiConstants.patientLaboratoryReports(patientId),
        fromJsonT: (json) {
          if (json is List) {
            return json.map((e) => LaboratoryReportModel.fromJson(e as Map<String, dynamic>)).toList();
          }
          return [];
        },
      );
      if (response.data != null && response.data!.isNotEmpty) {
        return response.data!;
      }
    } catch (_) {}
    return [];
  }
}

class AddendumService {
  final ApiClient _client = ApiClient();

  /// Append an addendum to an existing signed medical record
  Future<MedicalRecordAddendumModel?> addAddendum({
    required String medicalRecordId,
    required String note,
    required String reason,
  }) async {
    try {
      final response = await _client.post<MedicalRecordAddendumModel>(
        ApiConstants.medicalRecordAddenda(medicalRecordId),
        body: {
          'note': note,
          'reason': reason,
        },
        fromJsonT: (json) => MedicalRecordAddendumModel.fromJson(json as Map<String, dynamic>),
      );
      return response.data;
    } catch (_) {
      return null;
    }
  }
}

class PrescriptionService {
  final ApiClient _client = ApiClient();

  /// List prescriptions
  Future<List<Map<String, dynamic>>> getPrescriptions({String? status, int page = 1, int limit = 20}) async {
    try {
      final params = <String, dynamic>{'page': page, 'limit': limit};
      if (status != null && status.isNotEmpty) params['status'] = status;
      final response = await _client.get<List<Map<String, dynamic>>>(
        ApiConstants.prescriptions,
        queryParameters: params,
        fromJsonT: (json) {
          if (json is List) {
            return json.whereType<Map<String, dynamic>>().toList();
          }
          if (json is Map && json['data'] is List) {
            return (json['data'] as List).whereType<Map<String, dynamic>>().toList();
          }
          return [];
        },
      );
      return response.data ?? [];
    } catch (_) {
      return [];
    }
  }

  /// Submit digital prescription with medications, dosage, frequency
  Future<bool> submitPrescription(PrescriptionSubmissionModel submission) async {
    final created = await DoctorService().addPatientPrescription(
      submission.bookingAccountId ?? submission.patientProfileId,
      submission.toJson(),
    );
    return created.isNotEmpty;
  }

  /// Fetch full prescription details by UUID
  Future<Map<String, dynamic>> getPrescriptionById(String prescriptionId) async {
    final response = await _client.get<Map<String, dynamic>>(
      ApiConstants.prescriptionById(prescriptionId),
      fromJsonT: (json) => json is Map<String, dynamic> ? json : {},
    );
    return response.data ?? {};
  }

  /// Download authorized binary PDF stream for a prescription
  Future<Uint8List> downloadPrescriptionPdfBytes(String prescriptionId) async {
    if (_client.hasTestHttpClient) {
      final bytes = await _client.getBytes(ApiConstants.prescriptionExportPdf(prescriptionId));
      if (bytes == null) {
        throw Exception('Failed to export prescription PDF');
      }
      return bytes;
    }
    final token = await SessionService().getAccessToken();
    final uri = Uri.parse('${ApiConstants.baseUrl}${ApiConstants.prescriptionExportPdf(prescriptionId)}');
    final resp = await http
        .get(
          uri,
          headers: {
            'Accept': 'application/pdf',
            if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
          },
        )
        .timeout(const Duration(seconds: 30));
    if (resp.statusCode != 200) {
      throw Exception('Failed to export prescription PDF (HTTP ${resp.statusCode})');
    }
    return resp.bodyBytes;
  }

  /// Send prescription notification to the authorized patient (idempotent)
  Future<Map<String, dynamic>> sendPrescriptionToPatient(String prescriptionId) async {
    final response = await _client.post<Map<String, dynamic>>(
      ApiConstants.prescriptionSendToPatient(prescriptionId),
      body: {},
      fromJsonT: (json) => json is Map<String, dynamic> ? json : {},
    );
    return response.data ?? {};
  }

  /// Save prescription into patient medical records (idempotent)
  Future<Map<String, dynamic>> savePrescriptionToRecords(String prescriptionId) async {
    final response = await _client.post<Map<String, dynamic>>(
      ApiConstants.prescriptionSaveToRecords(prescriptionId),
      body: {},
      fromJsonT: (json) => json is Map<String, dynamic> ? json : {},
    );
    return response.data ?? {};
  }

  /// Finalize & verify a prescription
  Future<Map<String, dynamic>> finalizePrescription(String prescriptionId) async {
    final response = await _client.post<Map<String, dynamic>>(
      ApiConstants.prescriptionFinalize(prescriptionId),
      body: {},
      fromJsonT: (json) => json is Map<String, dynamic> ? json : {},
    );
    return response.data ?? {};
  }
}

class InteractionService {
  final ApiClient _client = ApiClient();

  /// Check clinical drug-drug interactions, allergies, and duplicate therapies
  Future<DrugInteractionCheckResponse> checkInteractions({
    String? patientProfileId,
    String? familyMemberId,
    String? recipientType,
    String? clinicalSubjectId,
    String? appointmentId,
    String? encounterId,
    String? allergyStatus,
    List<String>? assessedAllergies,
    String? medicationHistoryStatus,
    List<String>? assessedCurrentMedications,
    required List<Map<String, dynamic>> medications,
  }) async {
    final body = <String, dynamic>{
      'medications': medications,
      if (patientProfileId != null && patientProfileId.isNotEmpty)
        'patientProfileId': patientProfileId,
      if (familyMemberId != null && familyMemberId.isNotEmpty)
        'familyMemberId': familyMemberId,
      if (patientProfileId != null && patientProfileId.isNotEmpty) 'bookingAccountId': patientProfileId,
      if (recipientType != null && recipientType.isNotEmpty) 'recipientType': recipientType,
      if (recipientType != null && recipientType.isNotEmpty) 'clinicalSubjectType': recipientType,
      if (clinicalSubjectId != null && clinicalSubjectId.isNotEmpty) 'clinicalSubjectId': clinicalSubjectId,
      if (appointmentId != null && appointmentId.isNotEmpty) 'appointmentId': appointmentId,
      if (encounterId != null && encounterId.isNotEmpty) 'encounterId': encounterId,
      if (allergyStatus != null && allergyStatus.isNotEmpty) 'allergyStatus': allergyStatus,
      if (assessedAllergies != null && assessedAllergies.isNotEmpty) 'assessedAllergies': assessedAllergies,
      if (medicationHistoryStatus != null && medicationHistoryStatus.isNotEmpty) 'medicationHistoryStatus': medicationHistoryStatus,
      if (assessedCurrentMedications != null && assessedCurrentMedications.isNotEmpty) 'assessedCurrentMedications': assessedCurrentMedications,
    };
    final response = await _client.post<DrugInteractionCheckResponse>(
      ApiConstants.prescriptionCheckInteractions,
      body: body,
      fromJsonT: (json) => DrugInteractionCheckResponse.fromJson(
        json is Map<String, dynamic> ? json : <String, dynamic>{},
      ),
    );
    final result = response.data;
    if (!response.success || result == null) {
      throw ApiException(statusCode: response.statusCode, message: 'Safety screening unavailable. Please retry.');
    }
    if (patientProfileId == null || recipientType == null || !result.matchesSubject(patientProfileId, recipientType, familyMemberId)) {
      throw ApiException(statusCode: 409, message: 'Screening response does not match the selected clinical subject.');
    }
    return result;
  }
}

class MessagingService {
  final ApiClient _client = ApiClient();

  /// List patient-doctor conversations
  Future<List<PatientConversationModel>> getConversations() async {
    final response = await _client.get<List<PatientConversationModel>>(
      ApiConstants.messagingConversations,
      fromJsonT: (json) {
        if (json is List) {
          return json
              .map((e) =>
                  PatientConversationModel.fromJson(e as Map<String, dynamic>))
              .toList();
        }
        return [];
      },
    );
    if (!response.success) {
      throw Exception(response.message.isNotEmpty ? response.message : 'Failed to load conversations');
    }
    return response.data ?? [];
  }

  /// Create or reuse a conversation with a patient
  Future<PatientConversationModel?> createConversation({
    required String participantId,
    String? subject,
    String? initialMessage,
    String? clientMessageId,
  }) async {
    final response = await _client.post<PatientConversationModel>(
      ApiConstants.messagingConversations,
      body: {
        'participantId': participantId,
        if (subject != null && subject.isNotEmpty) 'subject': subject,
        if (initialMessage != null && initialMessage.isNotEmpty)
          'initialMessage': initialMessage,
        if (clientMessageId != null && clientMessageId.isNotEmpty)
          'clientMessageId': clientMessageId,
      },
      fromJsonT: (json) =>
          PatientConversationModel.fromJson(json as Map<String, dynamic>),
    );
    if (!response.success) {
      throw Exception(response.message.isNotEmpty ? response.message : 'Failed to start conversation');
    }
    return response.data;
  }

  /// Get messages in conversation
  Future<List<DirectMessageModel>> getMessages(String conversationId) async {
    final response = await _client.get<List<DirectMessageModel>>(
      ApiConstants.messagingConversationMessages(conversationId),
      fromJsonT: (json) {
        if (json is List) {
          return json
              .map((e) => DirectMessageModel.fromJson(e as Map<String, dynamic>))
              .toList();
        }
        return [];
      },
    );
    if (!response.success) {
      throw Exception(response.message.isNotEmpty ? response.message : 'Failed to load messages');
    }
    return response.data ?? [];
  }

  /// Send message with optional clientMessageId for idempotent retry
  Future<DirectMessageModel?> sendMessage(
    String conversationId,
    String text, {
    String? clientMessageId,
  }) async {
    final response = await _client.post<DirectMessageModel>(
      ApiConstants.messagingSendMessage(conversationId),
      body: {
        'content': text,
        if (clientMessageId != null && clientMessageId.isNotEmpty)
          'clientMessageId': clientMessageId,
      },
      fromJsonT: (json) =>
          DirectMessageModel.fromJson(json as Map<String, dynamic>),
    );
    if (!response.success) {
      throw Exception(response.message.isNotEmpty ? response.message : 'Failed to send message');
    }
    return response.data;
  }

  /// Mark conversation messages as read
  Future<bool> markAsRead(String conversationId) async {
    try {
      final response = await _client.put(
        ApiConstants.messagingConversationRead(conversationId),
        body: const {},
      );
      return response.success;
    } catch (_) {
      return false;
    }
  }

  /// Get total unread count for current user
  Future<int> getUnreadCount() async {
    try {
      final response = await _client.get<int>(
        ApiConstants.messagingUnreadCount,
        fromJsonT: (json) =>
            json is Map ? (json['unreadCount'] as num?)?.toInt() ?? 0 : 0,
      );
      return response.data ?? 0;
    } catch (_) {
      return 0;
    }
  }
}

class ShareRecordService {
  final ApiClient _client = ApiClient();

  /// Share a record with another doctor/facility
  Future<RecordShareGrantModel?> shareRecord({
    required String medicalRecordId,
    required String recipientDoctorId,
    required String permissions,
    required String expiresAt,
  }) async {
    try {
      final response = await _client.post<RecordShareGrantModel>(
        ApiConstants.recordShares,
        body: {
          'medicalRecordId': medicalRecordId,
          'recipientDoctorId': recipientDoctorId,
          'permissions': permissions,
          'expiresAt': expiresAt,
        },
        fromJsonT: (json) => RecordShareGrantModel.fromJson(json as Map<String, dynamic>),
      );
      return response.data;
    } catch (_) {
      return null;
    }
  }

  /// Revoke an active share grant
  Future<bool> revokeShare(String shareId) async {
    try {
      final response = await _client.post(
        ApiConstants.recordShareRevoke(shareId),
      );
      return response.success;
    } catch (_) {
      return false;
    }
  }
}
