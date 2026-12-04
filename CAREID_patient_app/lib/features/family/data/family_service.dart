import '../../../core/network/api_client.dart';

class FamilyService {
  static final FamilyService _instance = FamilyService._internal();
  factory FamilyService() => _instance;
  static FamilyService get instance => _instance;

  FamilyService._internal();

  final ApiClient _client = ApiClient.instance;

  /// Fetches family members from GET /family/members
  Future<ApiResponse<List<Map<String, dynamic>>>> getMembers() async {
    final response = await _client.get('/family/members');
    return _parseListResponse(response);
  }

  /// Fetches a single family member from GET /family/members/:id
  Future<ApiResponse<Map<String, dynamic>>> getMemberById(String memberId) async {
    final trimmed = memberId.trim();
    if (trimmed.isEmpty) {
      return ApiResponse.error(400, 'Family member ID is required.');
    }
    final response = await _client.get('/family/members/${Uri.encodeComponent(trimmed)}');
    if (response.isSuccess) {
      dynamic raw = response.data;
      if (raw is Map && raw['data'] is Map) {
        raw = raw['data'];
      }
      if (raw is Map) {
        return ApiResponse.success(
          response.statusCode,
          Map<String, dynamic>.from(raw),
        );
      }
      return ApiResponse.error(response.statusCode, 'Unexpected family member response');
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load family member details',
      null,
      response.errorData ?? response.data,
    );
  }

  /// Fetches family invitations from GET /family/invitations
  Future<ApiResponse<List<Map<String, dynamic>>>> getInvitations() async {
    final response = await _client.get('/family/invitations');
    return _parseListResponse(response);
  }

  /// Fetches family consents from GET /family/consents
  Future<ApiResponse<List<Map<String, dynamic>>>> getConsents() async {
    final response = await _client.get('/family/consents');
    return _parseListResponse(response);
  }

  /// Fetches family dependents from GET /family/dependents
  Future<ApiResponse<List<Map<String, dynamic>>>> getDependents() async {
    final response = await _client.get('/family/dependents');
    return _parseListResponse(response);
  }

  /// Sends a family invitation via POST /family/invitations
  Future<ApiResponse<dynamic>> createInvitation({
    required String phone,
    required String relationship,
    String? inviteeName,
    String? relationshipType,
  }) async {
    final body = {
      'inviteePhone': phone,
      'relationship': relationship,
      if (inviteeName != null) 'inviteeName': inviteeName,
      if (relationshipType != null) 'relationshipType': relationshipType,
    };
    return await _client.post('/family/invitations', body: body);
  }

  /// Resends a family invitation via POST /family/invitations/:id/resend
  Future<ApiResponse<dynamic>> resendInvitation(String invitationId) async {
    return await _client.post('/family/invitations/$invitationId/resend');
  }

  /// Adds a family member directly via POST /family/members
  Future<ApiResponse<dynamic>> createFamilyMember({
    required String fullName,
    required String phone,
    required String relationship,
    String? relationshipType,
    bool? isPrimary,
    bool? isGuardian,
    bool? isDependent,
    bool? isCaregiver,
    String? notes,
  }) async {
    final body = {
      'fullName': fullName,
      'phone': phone,
      'relationship': relationship,
      if (relationshipType != null) 'relationshipType': relationshipType,
      if (isPrimary != null) 'isPrimary': isPrimary,
      if (isGuardian != null) 'isGuardian': isGuardian,
      if (isDependent != null) 'isDependent': isDependent,
      if (isCaregiver != null) 'isCaregiver': isCaregiver,
      if (notes != null) 'notes': notes,
    };
    return await _client.post('/family/members', body: body);
  }

  /// Grants a consent category to a family member via POST /family/consents
  Future<ApiResponse<dynamic>> grantConsent({
    required String familyMemberId,
    required String category,
    String? expiresAt,
    String? notes,
  }) async {
    final body = {
      'familyMemberId': familyMemberId,
      'category': category,
      if (expiresAt != null) 'expiresAt': expiresAt,
      if (notes != null) 'notes': notes,
    };
    return await _client.post('/family/consents', body: body);
  }

  /// Revokes an active consent via DELETE /family/consents/:id
  Future<ApiResponse<dynamic>> revokeConsent(String consentId) async {
    return await _client.delete('/family/consents/$consentId');
  }

  /// Updates a family member via PATCH /family/members/:id
  Future<ApiResponse<dynamic>> updateFamilyMember(String memberId, Map<String, dynamic> data) async {
    return await _client.patch('/family/members/$memberId', body: data);
  }

  /// Removes an active family member via DELETE /family/members/:id
  Future<ApiResponse<dynamic>> removeFamilyMember(String memberId) async {
    return await _client.delete('/family/members/$memberId');
  }

  /// Accepts a family invitation via POST /family/invitations/:id/accept
  Future<ApiResponse<dynamic>> acceptInvitation(String invitationId) async {
    return await _client.post('/family/invitations/$invitationId/accept');
  }

  /// Rejects a family invitation via POST /family/invitations/:id/reject
  Future<ApiResponse<dynamic>> rejectInvitation(String invitationId) async {
    return await _client.post('/family/invitations/$invitationId/reject');
  }

  /// Cancels or revokes a family invitation via DELETE /family/invitations/:id
  Future<ApiResponse<dynamic>> cancelInvitation(String invitationId) async {
    return await _client.delete('/family/invitations/$invitationId');
  }

  ApiResponse<List<Map<String, dynamic>>> _parseListResponse(ApiResponse<dynamic> response) {
    if (response.isSuccess) {
      dynamic list = response.data;
      if (list is Map) {
        if (list['data'] is Map && (list['data'] as Map)['data'] is List) {
          list = (list['data'] as Map)['data'];
        } else if (list['data'] is List) {
          list = list['data'];
        } else if (list['items'] is List) {
          list = list['items'];
        }
      }
      if (list is List) {
        final parsed = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        return ApiResponse.success(response.statusCode, parsed);
      }
      return ApiResponse.success(response.statusCode, []);
    }
    return ApiResponse.error(response.statusCode, response.errorMessage ?? 'Request failed', []);
  }
}

