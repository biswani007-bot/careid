import '../../../core/network/api_client.dart';

class SecurityConsentService {
  static final SecurityConsentService _instance = SecurityConsentService._internal();
  factory SecurityConsentService() => _instance;
  static SecurityConsentService get instance => _instance;

  SecurityConsentService._internal();

  final ApiClient _client = ApiClient.instance;

  /// Fetches active consents for the authenticated patient via GET /security/consents/active
  Future<ApiResponse<List<Map<String, dynamic>>>> getActiveConsents() async {
    final response = await _client.get('/security/consents/active');
    if (response.isSuccess && response.data != null) {
      dynamic listRaw = response.data;
      if (listRaw is Map && listRaw['data'] is List) {
        listRaw = listRaw['data'];
      }
      if (listRaw is List) {
        final list = listRaw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        return ApiResponse.success(response.statusCode, list);
      }
      return ApiResponse.success(response.statusCode, []);
    }
    return ApiResponse.error(response.statusCode, response.errorMessage ?? 'Failed to load active consents');
  }

  /// Lists all consents with optional status filter via GET /security/consents
  Future<ApiResponse<List<Map<String, dynamic>>>> getConsents({String? status}) async {
    final path = status != null ? '/security/consents?status=$status' : '/security/consents';
    final response = await _client.get(path);
    if (response.isSuccess && response.data != null) {
      dynamic listRaw = response.data;
      if (listRaw is Map && listRaw['data'] is List) {
        listRaw = listRaw['data'];
      }
      if (listRaw is List) {
        final list = listRaw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        return ApiResponse.success(response.statusCode, list);
      }
      return ApiResponse.success(response.statusCode, []);
    }
    return ApiResponse.error(response.statusCode, response.errorMessage ?? 'Failed to load consents');
  }

  /// Confirms / grants a pending consent via POST /security/consents/:id/confirm
  Future<ApiResponse<dynamic>> confirmConsent(String consentId) async {
    return await _client.post('/security/consents/$consentId/confirm', body: {});
  }

  /// Withdraws / revokes an active consent via POST /security/consents/:id/withdraw
  Future<ApiResponse<dynamic>> withdrawConsent(String consentId) async {
    return await _client.post('/security/consents/$consentId/withdraw', body: {});
  }

  /// Searches verified doctors via GET /doctors/search?q=...
  Future<ApiResponse<List<Map<String, dynamic>>>> searchVerifiedDoctors(String query) async {
    final encoded = Uri.encodeQueryComponent(query.trim());
    final response = await _client.get('/doctors/search?q=$encoded');
    if (response.isSuccess && response.data != null) {
      dynamic listRaw = response.data;
      if (listRaw is Map && listRaw['data'] is List) {
        listRaw = listRaw['data'];
      }
      if (listRaw is List) {
        final list = listRaw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        return ApiResponse.success(response.statusCode, list);
      }
      return ApiResponse.success(response.statusCode, []);
    }
    return ApiResponse.error(response.statusCode, response.errorMessage ?? 'Failed to search verified doctors');
  }

  /// Grants clinical access to a verified doctor via POST /security/consents/grant
  Future<ApiResponse<Map<String, dynamic>>> grantDoctorAccess({
    required String doctorId,
    String accessScope = 'ALL',
    DateTime? expiresAt,
    String purpose = 'Clinical Care & Medical Records',
  }) async {
    final body = <String, dynamic>{
      'consentType': 'DATA_SHARING',
      'purpose': purpose,
      'authorizedDoctorId': doctorId,
      'accessScope': accessScope,
      if (expiresAt != null) 'expiresAt': expiresAt.toUtc().toIso8601String(),
    };
    final response = await _client.post('/security/consents/grant', body: body);
    if (response.isSuccess && response.data != null) {
      final raw = response.data is Map && response.data['data'] is Map
          ? Map<String, dynamic>.from(response.data['data'] as Map)
          : (response.data is Map ? Map<String, dynamic>.from(response.data as Map) : <String, dynamic>{});
      return ApiResponse.success(response.statusCode, raw);
    }
    return ApiResponse.error(response.statusCode, response.errorMessage ?? 'Failed to grant doctor access');
  }
}
