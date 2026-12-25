import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import '../../../core/network/api_client.dart';

class FamilyService {
  static final FamilyService _instance = FamilyService._internal();
  factory FamilyService() => _instance;
  static FamilyService get instance => _instance;

  FamilyService._internal();

  final ApiClient _client = ApiClient.instance;

  static const int maxPhotoBytes = 5 * 1024 * 1024; // 5 MiB
  static const Set<String> allowedPhotoMimes = {
    'image/jpeg',
    'image/png',
    'image/webp',
  };

  /// Notifies family avatar widgets when any member photo changes or is cleared.
  final ValueNotifier<int> photoVersion = ValueNotifier<int>(0);
  final Map<String, Uint8List> _photoBytesCache = {};

  @visibleForTesting
  Future<ApiResponse<dynamic>> Function({
    required String fullName,
    required String phone,
    required String relationship,
    String? relationshipType,
    bool? isPrimary,
    bool? isGuardian,
    bool? isDependent,
    bool? isCaregiver,
    String? notes,
    String? dateOfBirth,
  })? createFamilyMemberOverride;

  @visibleForTesting
  Future<ApiResponse<Map<String, dynamic>>> Function(
    String memberId, {
    required List<int> fileBytes,
    required String filename,
    required String mimeType,
  })? uploadMemberPhotoOverride;

  @visibleForTesting
  Future<ApiResponse<Map<String, dynamic>>> Function(String memberId)?
      deleteMemberPhotoOverride;

  @visibleForTesting
  Future<ApiResponse<Uint8List>> Function(String photoUrl, {bool forceRefresh})?
      getMemberPhotoBytesOverride;

  @visibleForTesting
  Future<ApiResponse<dynamic>> Function(String memberId, Map<String, dynamic> data)?
      updateFamilyMemberOverride;

  @visibleForTesting
  Future<ApiResponse<Map<String, dynamic>>> Function(String memberId)?
      getMemberByIdOverride;

  @visibleForTesting
  Future<ApiResponse<List<Map<String, dynamic>>>> Function()? getMembersOverride;

  @visibleForTesting
  Future<ApiResponse<dynamic>> Function({
    required String familyMemberId,
    required String category,
    String? expiresAt,
    String? notes,
  })? grantConsentOverride;

  void clearPhotoCache([String? memberIdOrUrl]) {
    if (memberIdOrUrl == null || memberIdOrUrl.trim().isEmpty) {
      _photoBytesCache.clear();
    } else {
      final key = memberIdOrUrl.trim();
      _photoBytesCache.removeWhere((k, _) => k == key || k.contains('/$key/photo'));
    }
    photoVersion.value++;
  }

  /// Fetches family members from GET /family/members
  Future<ApiResponse<List<Map<String, dynamic>>>> getMembers() async {
    if (getMembersOverride != null) return getMembersOverride!();
    final response = await _client.get('/family/members');
    return _parseListResponse(response);
  }

  /// Fetches a single family member from GET /family/members/:id
  Future<ApiResponse<Map<String, dynamic>>> getMemberById(String memberId) async {
    if (getMemberByIdOverride != null) return getMemberByIdOverride!(memberId);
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
    Map<String, dynamic>? permissions,
  }) async {
    final body = <String, dynamic>{
      'inviteePhone': phone,
      'relationship': relationship,
      if (inviteeName != null) 'inviteeName': inviteeName,
      if (relationshipType != null) 'relationshipType': relationshipType,
      if (permissions != null) 'permissions': permissions,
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
    String? dateOfBirth,
  }) async {
    if (createFamilyMemberOverride != null) {
      return createFamilyMemberOverride!(
        fullName: fullName,
        phone: phone,
        relationship: relationship,
        relationshipType: relationshipType,
        isPrimary: isPrimary,
        isGuardian: isGuardian,
        isDependent: isDependent,
        isCaregiver: isCaregiver,
        notes: notes,
        dateOfBirth: dateOfBirth,
      );
    }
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
      if (dateOfBirth != null && dateOfBirth.trim().isNotEmpty)
        'dateOfBirth': dateOfBirth.trim(),
    };
    return await _client.post('/family/members', body: body);
  }

  /// Uploads a supporting PDF/image document for a family member, triggering
  /// OCR extraction and multi-factor identity matching.
  Future<ApiResponse<Map<String, dynamic>>> uploadSupportingDocument(
    String memberId, {
    required List<int> fileBytes,
    required String filename,
    String? mimeType,
  }) async {
    final lower = filename.toLowerCase();
    final cleanMime = mimeType ??
        (lower.endsWith('.pdf')
            ? 'application/pdf'
            : (lower.endsWith('.png')
                ? 'image/png'
                : (lower.endsWith('.webp') ? 'image/webp' : 'image/jpeg')));
    final response = await _client.uploadMultipart(
      '/ocr/family-members/${Uri.encodeComponent(memberId)}/supporting-document',
      fileBytes: fileBytes,
      fileField: 'file',
      filename: filename,
      mimeType: cleanMime,
    );
    if (response.isSuccess && response.data is Map) {
      return ApiResponse.success(
        response.statusCode,
        Map<String, dynamic>.from(response.data as Map),
      );
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Supporting document upload failed',
    );
  }

  /// Grants a consent category to a family member via POST /family/consents
  Future<ApiResponse<dynamic>> grantConsent({
    required String familyMemberId,
    required String category,
    String? expiresAt,
    String? notes,
  }) async {
    if (grantConsentOverride != null) {
      return grantConsentOverride!(
        familyMemberId: familyMemberId,
        category: category,
        expiresAt: expiresAt,
        notes: notes,
      );
    }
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
    if (updateFamilyMemberOverride != null) {
      return updateFamilyMemberOverride!(memberId, data);
    }
    return await _client.patch('/family/members/$memberId', body: data);
  }

  static String? normalizePhotoMime(String? mimeType, String filename) {
    final lowerMime = mimeType?.trim().toLowerCase();
    if (lowerMime == 'image/jpg') return 'image/jpeg';
    if (lowerMime != null && allowedPhotoMimes.contains(lowerMime)) return lowerMime;
    final lowerName = filename.trim().toLowerCase();
    if (lowerName.endsWith('.jpg') || lowerName.endsWith('.jpeg')) return 'image/jpeg';
    if (lowerName.endsWith('.png')) return 'image/png';
    if (lowerName.endsWith('.webp')) return 'image/webp';
    return null;
  }

  static String _normalizePhotoEndpoint(String photoUrlOrPath) {
    final trimmed = photoUrlOrPath.trim();
    if (trimmed.startsWith('/api/v1/')) {
      return trimmed.substring('/api/v1'.length);
    }
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final idx = trimmed.indexOf('/api/v1/');
      if (idx >= 0) return trimmed.substring(idx + '/api/v1'.length);
    }
    return trimmed;
  }

  /// Uploads or replaces a family member's profile photo via PUT /family/members/:id/photo
  Future<ApiResponse<Map<String, dynamic>>> uploadMemberPhoto(
    String memberId, {
    required List<int> fileBytes,
    required String filename,
    String? mimeType,
  }) async {
    final trimmedId = memberId.trim();
    if (trimmedId.isEmpty) {
      return ApiResponse.error(400, 'Family member ID is required.');
    }
    if (fileBytes.isEmpty) {
      return ApiResponse.error(400, 'Selected image is empty.');
    }
    if (fileBytes.length > maxPhotoBytes) {
      return ApiResponse.error(413, 'Profile photo must be 5 MiB or smaller.');
    }
    final resolvedMime = normalizePhotoMime(mimeType, filename);
    if (resolvedMime == null) {
      return ApiResponse.error(400, 'Unsupported image format. Please choose a JPG, PNG, or WebP file.');
    }

    if (uploadMemberPhotoOverride != null) {
      final res = await uploadMemberPhotoOverride!(
        trimmedId,
        fileBytes: fileBytes,
        filename: filename,
        mimeType: resolvedMime,
      );
      if (res.isSuccess) clearPhotoCache(trimmedId);
      return res;
    }

    final response = await _client.uploadMultipart(
      '/family/members/${Uri.encodeComponent(trimmedId)}/photo',
      method: 'PUT',
      fileField: 'file',
      fileBytes: fileBytes,
      filename: filename,
      mimeType: resolvedMime,
    );

    if (response.isSuccess) {
      dynamic raw = response.data;
      if (raw is Map && raw['data'] is Map) {
        raw = raw['data'];
      }
      clearPhotoCache(trimmedId);
      if (raw is Map) {
        return ApiResponse.success(response.statusCode, Map<String, dynamic>.from(raw));
      }
      return ApiResponse.success(response.statusCode, {
        'id': trimmedId,
        'photoUrl': '/api/v1/family/members/$trimmedId/photo',
      });
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to upload family member photo',
      null,
      response.errorData ?? response.data,
    );
  }

  /// Removes a family member's profile photo via DELETE /family/members/:id/photo
  Future<ApiResponse<Map<String, dynamic>>> deleteMemberPhoto(String memberId) async {
    final trimmedId = memberId.trim();
    if (trimmedId.isEmpty) {
      return ApiResponse.error(400, 'Family member ID is required.');
    }
    if (deleteMemberPhotoOverride != null) {
      final res = await deleteMemberPhotoOverride!(trimmedId);
      if (res.isSuccess) clearPhotoCache(trimmedId);
      return res;
    }
    final response = await _client.delete('/family/members/${Uri.encodeComponent(trimmedId)}/photo');
    if (response.isSuccess) {
      clearPhotoCache(trimmedId);
      dynamic raw = response.data;
      if (raw is Map && raw['data'] is Map) {
        raw = raw['data'];
      }
      if (raw is Map) {
        return ApiResponse.success(response.statusCode, Map<String, dynamic>.from(raw));
      }
      return ApiResponse.success(response.statusCode, {'id': trimmedId, 'photoUrl': null});
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to remove family member photo',
      null,
      response.errorData ?? response.data,
    );
  }

  /// Retrieves a family member's protected photo via authenticated GET (JWT header).
  Future<ApiResponse<Uint8List>> getMemberPhotoBytes(
    String photoUrl, {
    bool forceRefresh = false,
  }) async {
    final endpoint = _normalizePhotoEndpoint(photoUrl);
    if (endpoint.isEmpty) {
      return ApiResponse.error(404, 'Photo unavailable.');
    }
    if (!forceRefresh && _photoBytesCache.containsKey(endpoint)) {
      return ApiResponse.success(200, _photoBytesCache[endpoint]!);
    }
    if (getMemberPhotoBytesOverride != null) {
      final res = await getMemberPhotoBytesOverride!(photoUrl, forceRefresh: forceRefresh);
      if (res.isSuccess && res.data != null && res.data!.isNotEmpty) {
        _photoBytesCache[endpoint] = res.data!;
      }
      return res;
    }
    final res = await _client.downloadBytes(
      endpoint,
      headers: const {'Cache-Control': 'no-cache'},
    );
    if (res.isSuccess && res.data != null && res.data!.isNotEmpty) {
      final bytes = Uint8List.fromList(res.data!);
      _photoBytesCache[endpoint] = bytes;
      return ApiResponse.success(res.statusCode, bytes);
    }
    return ApiResponse.error(
      res.statusCode,
      res.errorMessage ?? 'Photo unavailable.',
    );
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

