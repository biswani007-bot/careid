import 'package:flutter/foundation.dart';
import '../../../core/network/api_client.dart';

enum QrStatus {
  active,
  expired,
  revoked,
  rotated,
  archived,
  disabled,
  none;

  static QrStatus fromString(String? raw) {
    switch ((raw ?? '').trim().toUpperCase()) {
      case 'ACTIVE':
        return QrStatus.active;
      case 'EXPIRED':
        return QrStatus.expired;
      case 'REVOKED':
        return QrStatus.revoked;
      case 'ROTATED':
        return QrStatus.rotated;
      case 'ARCHIVED':
        return QrStatus.archived;
      case 'DISABLED':
        return QrStatus.disabled;
      case 'NONE':
      default:
        return QrStatus.none;
    }
  }

  String get apiValue {
    switch (this) {
      case QrStatus.active:
        return 'ACTIVE';
      case QrStatus.expired:
        return 'EXPIRED';
      case QrStatus.revoked:
        return 'REVOKED';
      case QrStatus.rotated:
        return 'ROTATED';
      case QrStatus.archived:
        return 'ARCHIVED';
      case QrStatus.disabled:
        return 'DISABLED';
      case QrStatus.none:
        return 'NONE';
    }
  }
}

class QrMeData {
  final String? id;
  final QrStatus status;
  final String environment;
  final String? qrType;
  final String? tokenFormat;
  final String? qrPayload;
  final String? qrUrl;
  final bool qrSharingEnabled;
  final DateTime? issuedAt;
  final DateTime? expiresAt;
  final DateTime? revokedAt;
  final String? tokenPreview;
  final String? clinicalSubjectType;
  final String? clinicalSubjectId;
  final String? familyMemberId;
  final String? bookingAccountId;
  final String patientName;
  final String? guardianName;
  final String? relationship;
  final String careIdNumber;
  final bool? regenerated;
  final bool? replaced;

  const QrMeData({
    this.id,
    required this.status,
    required this.environment,
    this.qrType,
    this.tokenFormat,
    this.qrPayload,
    this.qrUrl,
    required this.qrSharingEnabled,
    this.issuedAt,
    this.expiresAt,
    this.revokedAt,
    this.tokenPreview,
    this.clinicalSubjectType,
    this.clinicalSubjectId,
    this.familyMemberId,
    this.bookingAccountId,
    required this.patientName,
    this.guardianName,
    this.relationship,
    required this.careIdNumber,
    this.regenerated,
    this.replaced,
  });

  /// Canonical scannable payload (`CAREID-QR-V1:...` / `CAREID-DEP-QR-V1:...`),
  /// falling back to legacy `qrUrl` only when `qrPayload` is absent.
  String? get effectivePayload {
    final p = qrPayload?.trim();
    if (p != null && p.isNotEmpty) return p;
    final u = qrUrl?.trim();
    if (u != null && u.isNotEmpty) return u;
    return null;
  }

  /// Alias for callers expecting `effectiveQrData`.
  String? get effectiveQrData => effectivePayload;

  bool get isExpiredByClock =>
      expiresAt != null && !expiresAt!.isAfter(DateTime.now());

  bool get isActiveAndUsable =>
      status == QrStatus.active &&
      qrSharingEnabled &&
      effectivePayload != null &&
      !isExpiredByClock;

  factory QrMeData.fromJson(Map<String, dynamic> json) {
    DateTime? parseDate(dynamic v) {
      if (v == null) return null;
      return DateTime.tryParse(v.toString());
    }

    String? nonEmpty(dynamic v) {
      final s = v?.toString().trim();
      return (s != null && s.isNotEmpty) ? s : null;
    }

    return QrMeData(
      id: nonEmpty(json['id']),
      status: QrStatus.fromString(json['status']?.toString()),
      environment: (json['environment']?.toString().toUpperCase() ?? 'LOCAL'),
      qrType: nonEmpty(json['qrType']),
      tokenFormat: nonEmpty(json['tokenFormat']),
      qrPayload: nonEmpty(json['qrPayload']),
      qrUrl: nonEmpty(json['qrUrl']),
      qrSharingEnabled: json['qrSharingEnabled'] == true,
      issuedAt: parseDate(json['issuedAt']),
      expiresAt: parseDate(json['expiresAt']),
      revokedAt: parseDate(json['revokedAt']),
      tokenPreview: nonEmpty(json['tokenPreview']),
      clinicalSubjectType: nonEmpty(json['clinicalSubjectType']),
      clinicalSubjectId: nonEmpty(json['clinicalSubjectId']),
      familyMemberId: nonEmpty(json['familyMemberId']),
      bookingAccountId: nonEmpty(json['bookingAccountId']),
      patientName: (json['patientName']?.toString() ?? '').trim(),
      guardianName: nonEmpty(json['guardianName']),
      relationship: nonEmpty(json['relationship']),
      careIdNumber: (json['careIdNumber']?.toString() ?? '').trim(),
      regenerated: json['regenerated'] is bool ? json['regenerated'] as bool : null,
      replaced: json['replaced'] is bool ? json['replaced'] as bool : null,
    );
  }
}

class QrSharedFields {
  final bool fullName;
  final bool careIdNumber;
  final bool dateOfBirth;
  final bool bloodGroup;
  final bool gender;
  final bool profilePhoto;
  final bool mobileNumber;
  final bool emailAddress;
  final bool residentialAddress;

  const QrSharedFields({
    this.fullName = true,
    this.careIdNumber = true,
    this.dateOfBirth = false,
    this.bloodGroup = false,
    this.gender = false,
    this.profilePhoto = false,
    this.mobileNumber = false,
    this.emailAddress = false,
    this.residentialAddress = false,
  });

  factory QrSharedFields.defaults() => const QrSharedFields();

  factory QrSharedFields.fromJson(Map<String, dynamic> json) {
    return QrSharedFields(
      fullName: json['fullName'] is bool ? json['fullName'] as bool : true,
      careIdNumber: json['careIdNumber'] is bool ? json['careIdNumber'] as bool : true,
      dateOfBirth: json['dateOfBirth'] is bool ? json['dateOfBirth'] as bool : false,
      bloodGroup: json['bloodGroup'] is bool ? json['bloodGroup'] as bool : false,
      gender: json['gender'] is bool ? json['gender'] as bool : false,
      profilePhoto: json['profilePhoto'] is bool ? json['profilePhoto'] as bool : false,
      mobileNumber: json['mobileNumber'] is bool ? json['mobileNumber'] as bool : false,
      emailAddress: json['emailAddress'] is bool ? json['emailAddress'] as bool : false,
      residentialAddress:
          json['residentialAddress'] is bool ? json['residentialAddress'] as bool : false,
    );
  }

  Map<String, bool> toJson() {
    return {
      'fullName': fullName,
      'careIdNumber': careIdNumber,
      'dateOfBirth': dateOfBirth,
      'bloodGroup': bloodGroup,
      'gender': gender,
      'profilePhoto': profilePhoto,
      'mobileNumber': mobileNumber,
      'emailAddress': emailAddress,
      'residentialAddress': residentialAddress,
    };
  }

  QrSharedFields copyWith({
    bool? fullName,
    bool? careIdNumber,
    bool? dateOfBirth,
    bool? bloodGroup,
    bool? gender,
    bool? profilePhoto,
    bool? mobileNumber,
    bool? emailAddress,
    bool? residentialAddress,
  }) {
    return QrSharedFields(
      fullName: fullName ?? this.fullName,
      careIdNumber: careIdNumber ?? this.careIdNumber,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      bloodGroup: bloodGroup ?? this.bloodGroup,
      gender: gender ?? this.gender,
      profilePhoto: profilePhoto ?? this.profilePhoto,
      mobileNumber: mobileNumber ?? this.mobileNumber,
      emailAddress: emailAddress ?? this.emailAddress,
      residentialAddress: residentialAddress ?? this.residentialAddress,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is QrSharedFields &&
        other.fullName == fullName &&
        other.careIdNumber == careIdNumber &&
        other.dateOfBirth == dateOfBirth &&
        other.bloodGroup == bloodGroup &&
        other.gender == gender &&
        other.profilePhoto == profilePhoto &&
        other.mobileNumber == mobileNumber &&
        other.emailAddress == emailAddress &&
        other.residentialAddress == residentialAddress;
  }

  @override
  int get hashCode => Object.hash(
        fullName,
        careIdNumber,
        dateOfBirth,
        bloodGroup,
        gender,
        profilePhoto,
        mobileNumber,
        emailAddress,
        residentialAddress,
      );
}

class QrPreferencesData {
  final bool qrSharingEnabled;
  final QrSharedFields fields;
  final DateTime? updatedAt;

  const QrPreferencesData({
    this.qrSharingEnabled = false,
    this.fields = const QrSharedFields(),
    this.updatedAt,
  });

  factory QrPreferencesData.defaults() => const QrPreferencesData();

  factory QrPreferencesData.fromJson(Map<String, dynamic> json) {
    final fieldsMap = json['fields'] is Map
        ? Map<String, dynamic>.from(json['fields'] as Map)
        : <String, dynamic>{};
    return QrPreferencesData(
      qrSharingEnabled: json['qrSharingEnabled'] == true,
      fields: QrSharedFields.fromJson(fieldsMap),
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString())
          : null,
    );
  }

  Map<String, dynamic> toPatchBody() {
    return {
      'qrSharingEnabled': qrSharingEnabled,
      'fields': fields.toJson(),
    };
  }

  QrPreferencesData copyWith({
    bool? qrSharingEnabled,
    QrSharedFields? fields,
    DateTime? updatedAt,
  }) {
    return QrPreferencesData(
      qrSharingEnabled: qrSharingEnabled ?? this.qrSharingEnabled,
      fields: fields ?? this.fields,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class QrAccessHistoryItem {
  final String id;
  final DateTime? scannedAt;
  final String qrStatus;
  final String accessOutcome;
  final List<String> disclosedFields;
  final String viewerIdentity;
  final String? tokenPreview;

  const QrAccessHistoryItem({
    required this.id,
    this.scannedAt,
    required this.qrStatus,
    required this.accessOutcome,
    required this.disclosedFields,
    required this.viewerIdentity,
    this.tokenPreview,
  });

  factory QrAccessHistoryItem.fromJson(Map<String, dynamic> json) {
    final rawViewer = json['viewerIdentity']?.toString().trim() ?? '';
    final rawDisclosed = json['disclosedFields'];
    final List<String> disclosed = rawDisclosed is List
        ? rawDisclosed
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : const [];

    return QrAccessHistoryItem(
      id: json['id']?.toString() ?? '',
      scannedAt: json['scannedAt'] != null
          ? DateTime.tryParse(json['scannedAt'].toString())
          : null,
      qrStatus: (json['qrStatus']?.toString().trim().toUpperCase() ?? 'UNKNOWN'),
      accessOutcome:
          (json['accessOutcome']?.toString().trim().toUpperCase() ?? 'UNKNOWN'),
      disclosedFields: disclosed,
      viewerIdentity: rawViewer.isNotEmpty ? rawViewer : 'Anonymous viewer',
      tokenPreview: json['tokenPreview']?.toString(),
    );
  }
}

class QrAccessHistoryResult {
  final List<QrAccessHistoryItem> items;
  final int total;

  const QrAccessHistoryResult({
    required this.items,
    required this.total,
  });

  factory QrAccessHistoryResult.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final List<QrAccessHistoryItem> parsed = rawItems is List
        ? rawItems
            .whereType<Map>()
            .map((e) => QrAccessHistoryItem.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const [];
    final total = (json['total'] as num?)?.toInt() ?? parsed.length;
    return QrAccessHistoryResult(items: parsed, total: total);
  }
}

class QrService extends ChangeNotifier {
  static final QrService _instance = QrService._internal();
  factory QrService() => _instance;
  static QrService get instance => _instance;

  QrService._internal();

  final ApiClient _client = ApiClient.instance;

  QrMeData? _cachedQrMe;
  final Map<String, QrMeData> _cachedFamilyQrByMemberId = {};
  QrPreferencesData? _cachedPreferences;
  QrAccessHistoryResult? _cachedAccessHistory;
  String? _lastDownloadedPdfPath;
  String? _lastDownloadedPdfQrUrl;

  QrMeData? get cachedQrMe => _cachedQrMe;
  QrMeData? cachedFamilyQrFor(String familyMemberId) =>
      _cachedFamilyQrByMemberId[familyMemberId.trim()];
  QrPreferencesData? get cachedPreferences => _cachedPreferences;
  QrAccessHistoryResult? get cachedAccessHistory => _cachedAccessHistory;
  String? get lastDownloadedPdfPath => _lastDownloadedPdfPath;
  String? get lastDownloadedPdfQrUrl => _lastDownloadedPdfQrUrl;

  void recordDownloadedPdf({required String filePath, required String qrUrl}) {
    _lastDownloadedPdfPath = filePath;
    _lastDownloadedPdfQrUrl = qrUrl;
  }

  void clearDownloadedPdfCache() {
    _lastDownloadedPdfPath = null;
    _lastDownloadedPdfQrUrl = null;
  }

  /// Clears all user-scoped QR caches on logout or account switch.
  void reset() {
    _cachedQrMe = null;
    _cachedFamilyQrByMemberId.clear();
    _cachedPreferences = null;
    _cachedAccessHistory = null;
    _lastDownloadedPdfPath = null;
    _lastDownloadedPdfQrUrl = null;
    notifyListeners();
  }

  Map<String, dynamic>? _unwrapMap(dynamic raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    if (map['data'] is Map) {
      return Map<String, dynamic>.from(map['data'] as Map);
    }
    return map;
  }

  String? extractErrorCode(ApiResponse<dynamic> response) {
    final map = _unwrapMap(response.errorData ?? response.data);
    return map?['code']?.toString();
  }

  /// GET /api/v1/qr/me
  Future<ApiResponse<QrMeData>> getMyQr() async {
    final response = await _client.get('/qr/me');
    final map = _unwrapMap(response.data);
    if (response.isSuccess && map != null) {
      final parsed = QrMeData.fromJson(map);
      if (_cachedQrMe?.effectivePayload != parsed.effectivePayload) {
        clearDownloadedPdfCache();
      }
      _cachedQrMe = parsed;
      notifyListeners();
      return ApiResponse.success(response.statusCode, parsed);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load QR status',
      null,
      response.errorData ?? response.data,
    );
  }

  /// POST /api/v1/qr/me/ensure
  Future<ApiResponse<QrMeData>> ensureMyQr() async {
    final response = await _client.post('/qr/me/ensure');
    final map = _unwrapMap(response.data);
    if (response.isSuccess && map != null) {
      final parsed = QrMeData.fromJson(map);
      if (_cachedQrMe?.effectivePayload != parsed.effectivePayload) {
        clearDownloadedPdfCache();
      }
      _cachedQrMe = parsed;
      notifyListeners();
      return ApiResponse.success(response.statusCode, parsed);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to ensure QR code',
      null,
      response.errorData ?? response.data,
    );
  }

  /// POST /api/v1/qr/me/replace
  Future<ApiResponse<QrMeData>> replaceMyQr() async {
    final response = await _client.post('/qr/me/replace');
    final map = _unwrapMap(response.data);
    if (response.isSuccess && map != null) {
      final parsed = QrMeData.fromJson(map);
      clearDownloadedPdfCache();
      _cachedQrMe = parsed;
      notifyListeners();
      return ApiResponse.success(response.statusCode, parsed);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to replace QR code',
      null,
      response.errorData ?? response.data,
    );
  }

  /// POST /api/v1/qr/me/revoke
  Future<ApiResponse<QrMeData>> revokeMyQr() async {
    final response = await _client.post('/qr/me/revoke');
    final map = _unwrapMap(response.data);
    if (response.isSuccess && map != null) {
      final parsed = QrMeData.fromJson(map);
      clearDownloadedPdfCache();
      _cachedQrMe = parsed;
      notifyListeners();
      return ApiResponse.success(response.statusCode, parsed);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to revoke QR code',
      null,
      response.errorData ?? response.data,
    );
  }

  /// GET /api/v1/qr/pets/:petId
  Future<ApiResponse<QrMeData>> getPetQr(String petId) async {
    final trimmedId = petId.trim();
    if (trimmedId.isEmpty) {
      return ApiResponse.error(400, 'Pet ID is required.');
    }
    final response = await _client.get('/qr/pets/${Uri.encodeComponent(trimmedId)}');
    final map = _unwrapMap(response.data);
    if (response.isSuccess && map != null) {
      final parsed = QrMeData.fromJson(map);
      return ApiResponse.success(response.statusCode, parsed);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load pet QR code',
      null,
      response.errorData ?? response.data,
    );
  }

  /// GET /api/v1/qr/family/:familyMemberId
  Future<ApiResponse<QrMeData>> getFamilyQr(String familyMemberId) async {
    final memberId = familyMemberId.trim();
    if (memberId.isEmpty) {
      return ApiResponse.error(400, 'Family member ID is required.');
    }
    final response = await _client.get('/qr/family/${Uri.encodeComponent(memberId)}');
    final map = _unwrapMap(response.data);
    if (response.isSuccess && map != null) {
      final parsed = QrMeData.fromJson(map);
      _cachedFamilyQrByMemberId[memberId] = parsed;
      notifyListeners();
      return ApiResponse.success(response.statusCode, parsed);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load dependent QR status',
      null,
      response.errorData ?? response.data,
    );
  }

  /// POST /api/v1/qr/family/:familyMemberId/ensure
  Future<ApiResponse<QrMeData>> ensureFamilyQr(String familyMemberId) async {
    final memberId = familyMemberId.trim();
    if (memberId.isEmpty) {
      return ApiResponse.error(400, 'Family member ID is required.');
    }
    final response = await _client.post('/qr/family/${Uri.encodeComponent(memberId)}/ensure');
    final map = _unwrapMap(response.data);
    if (response.isSuccess && map != null) {
      final parsed = QrMeData.fromJson(map);
      _cachedFamilyQrByMemberId[memberId] = parsed;
      notifyListeners();
      return ApiResponse.success(response.statusCode, parsed);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to issue dependent QR code',
      null,
      response.errorData ?? response.data,
    );
  }

  /// POST /api/v1/qr/family/:familyMemberId/replace
  Future<ApiResponse<QrMeData>> replaceFamilyQr(String familyMemberId) async {
    final memberId = familyMemberId.trim();
    if (memberId.isEmpty) {
      return ApiResponse.error(400, 'Family member ID is required.');
    }
    final response = await _client.post('/qr/family/${Uri.encodeComponent(memberId)}/replace');
    final map = _unwrapMap(response.data);
    if (response.isSuccess && map != null) {
      final parsed = QrMeData.fromJson(map);
      _cachedFamilyQrByMemberId[memberId] = parsed;
      notifyListeners();
      return ApiResponse.success(response.statusCode, parsed);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to replace dependent QR code',
      null,
      response.errorData ?? response.data,
    );
  }

  /// POST /api/v1/qr/family/:familyMemberId/revoke
  Future<ApiResponse<QrMeData>> revokeFamilyQr(String familyMemberId) async {
    final memberId = familyMemberId.trim();
    if (memberId.isEmpty) {
      return ApiResponse.error(400, 'Family member ID is required.');
    }
    final response = await _client.post('/qr/family/${Uri.encodeComponent(memberId)}/revoke');
    final map = _unwrapMap(response.data);
    if (response.isSuccess && map != null) {
      final parsed = QrMeData.fromJson(map);
      _cachedFamilyQrByMemberId[memberId] = parsed;
      notifyListeners();
      return ApiResponse.success(response.statusCode, parsed);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to revoke dependent QR code',
      null,
      response.errorData ?? response.data,
    );
  }

  /// GET /api/v1/qr/preferences
  Future<ApiResponse<QrPreferencesData>> getPreferences() async {
    final response = await _client.get('/qr/preferences');
    final map = _unwrapMap(response.data);
    if (response.isSuccess && map != null) {
      final parsed = QrPreferencesData.fromJson(map);
      _cachedPreferences = parsed;
      notifyListeners();
      return ApiResponse.success(response.statusCode, parsed);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load QR sharing preferences',
      null,
      response.errorData ?? response.data,
    );
  }

  /// PATCH /api/v1/qr/preferences
  Future<ApiResponse<QrPreferencesData>> updatePreferences(
    QrPreferencesData preferences,
  ) async {
    final response = await _client.patch(
      '/qr/preferences',
      body: preferences.toPatchBody(),
    );
    final map = _unwrapMap(response.data);
    if (response.isSuccess && map != null) {
      final parsed = QrPreferencesData.fromJson(map);
      _cachedPreferences = parsed;
      notifyListeners();
      return ApiResponse.success(response.statusCode, parsed);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to save QR sharing preferences',
      null,
      response.errorData ?? response.data,
    );
  }

  /// GET /api/v1/qr/access-history
  Future<ApiResponse<QrAccessHistoryResult>> getAccessHistory() async {
    final response = await _client.get('/qr/access-history');
    final map = _unwrapMap(response.data);
    if (response.isSuccess && map != null) {
      final parsed = QrAccessHistoryResult.fromJson(map);
      _cachedAccessHistory = parsed;
      notifyListeners();
      return ApiResponse.success(response.statusCode, parsed);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load QR access history',
      null,
      response.errorData ?? response.data,
    );
  }

  /// Generates a signed QR token for any business entity (e.g. INSURANCE)
  Future<ApiResponse<Map<String, dynamic>>> generateEntityQr({
    required String entityId,
    required String entityType,
    int validityDays = 30,
  }) async {
    final response = await _client.post(
      '/qr/generate',
      body: {
        'entityId': entityId,
        'entityType': entityType,
        'validityDays': validityDays,
      },
    );
    final map = _unwrapMap(response.data);
    if (response.isSuccess && map != null) {
      return ApiResponse.success(response.statusCode, map);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to generate entity QR',
      null,
      response.errorData ?? response.data,
    );
  }
}
