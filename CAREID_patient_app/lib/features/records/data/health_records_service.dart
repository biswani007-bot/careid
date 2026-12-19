import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/network/api_client.dart';
import '../presentation/models/record_detail_data.dart';

class HealthRecordsService {
  static final HealthRecordsService _instance =
      HealthRecordsService._internal();
  factory HealthRecordsService() => _instance;
  static HealthRecordsService get instance => _instance;

  HealthRecordsService._internal();

  final ApiClient _client = ApiClient.instance;
  static bool isTestMode = false;
  bool get isTestModeInstance => isTestMode;

  final Map<String, List<RecordDetailData>> _recordsCacheByKey = {};
  final Set<String> _sessionDeletedRecordIds = {};
  final Set<String> _sessionDeletedOcrJobIds = {};
  bool _legacyTombstonesCleared = false;
  static const String _legacyPrefsDeletedIdsKey = 'careid_deleted_record_ids';

  Future<void> _clearLegacyTombstonesOnce() async {
    if (_legacyTombstonesCleared || isTestMode) return;
    _legacyTombstonesCleared = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.containsKey(_legacyPrefsDeletedIdsKey)) {
        await prefs.remove(_legacyPrefsDeletedIdsKey);
      }
    } catch (_) {}
  }

  bool isRecordDeleted(String? id) {
    if (id == null || id.isEmpty) return false;
    return _sessionDeletedRecordIds.contains(id);
  }

  bool isOcrJobDeleted(String? ocrJobId) {
    if (ocrJobId == null || ocrJobId.isEmpty) return false;
    return _sessionDeletedOcrJobIds.contains(ocrJobId);
  }

  Future<void> markRecordDeletedLocally(String recordId) async {
    if (recordId.isEmpty) return;
    _sessionDeletedRecordIds.add(recordId);
    for (final key in _recordsCacheByKey.keys.toList()) {
      _recordsCacheByKey[key] = _recordsCacheByKey[key]!
          .where((r) => r.id != recordId)
          .toList();
    }
  }

  Future<void> markOcrJobDeletedLocally(String ocrJobId) async {
    if (ocrJobId.isEmpty) return;
    _sessionDeletedOcrJobIds.add(ocrJobId);
    for (final key in _recordsCacheByKey.keys.toList()) {
      _recordsCacheByKey[key] = _recordsCacheByKey[key]!
          .where((r) => r.ocrJobId != ocrJobId)
          .toList();
    }
  }

  List<RecordDetailData>? getCachedRecords(String cacheKey) {
    if (cacheKey.isEmpty) return null;
    final list = _recordsCacheByKey[cacheKey];
    if (list == null) return null;
    return List<RecordDetailData>.unmodifiable(
      list.where(
        (r) => !isRecordDeleted(r.id) && !isOcrJobDeleted(r.ocrJobId),
      ),
    );
  }

  void setCachedRecords(String cacheKey, List<RecordDetailData> records) {
    if (cacheKey.isEmpty) return;
    _recordsCacheByKey[cacheKey] = records
        .where((r) => !isRecordDeleted(r.id) && !isOcrJobDeleted(r.ocrJobId))
        .toList();
  }

  List<RecordDetailData>? getCachedMedicalRecords(String subjectKey) {
    if (subjectKey.isEmpty) return null;
    return getCachedRecords('medical:$subjectKey');
  }

  void setCachedMedicalRecords(
    String subjectKey,
    List<RecordDetailData> records,
  ) {
    if (subjectKey.isEmpty) return;
    setCachedRecords('medical:$subjectKey', records);
  }

  void clearCache() {
    _recordsCacheByKey.clear();
    _sessionDeletedRecordIds.clear();
    _sessionDeletedOcrJobIds.clear();
  }

  void clearSessionDeletedIdsForTest() {
    _sessionDeletedRecordIds.clear();
    _sessionDeletedOcrJobIds.clear();
    _legacyTombstonesCleared = false;
  }

  /// Fetches clinical records from GET /records
  Future<ApiResponse<List<RecordDetailData>>> getRecords({
    String? category,
    String? patientName,
    String? familyMemberId,
  }) async {
    await _clearLegacyTombstonesOnce();
    if (isTestMode) {
      return ApiResponse.success(200, [
        RecordDetailData.fullBloodCount(),
        RecordDetailData.chronicAllergy(),
      ]);
    }
    final queryParams = <String>[
      if (category != null && category.isNotEmpty) 'category=$category',
      if (familyMemberId != null && familyMemberId.isNotEmpty)
        'familyMemberId=${Uri.encodeComponent(familyMemberId)}',
      'recipientType=${(familyMemberId != null && familyMemberId.isNotEmpty) ? 'FAMILY_MEMBER' : 'SELF'}',
    ];
    final endpoint = '/records?${queryParams.join('&')}';
    final response = await _client.get(endpoint);
    if (response.isSuccess) {
      final List<RecordDetailData> records = [];
      dynamic listData;
      if (response.data is List) {
        listData = response.data;
      } else if (response.data is Map && response.data['data'] is List) {
        listData = response.data['data'];
      }

      if (listData is List) {
        for (final item in listData) {
          if (item is Map) {
            records.add(
              RecordDetailData.fromBackendJson(
                Map<String, dynamic>.from(item),
                patientName: patientName,
              ),
            );
          }
        }
      }

      return ApiResponse.success(response.statusCode, records);
    }

    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load records from backend',
      [],
    );
  }

  /// Downloads binary bytes for an attachment by filename, relative path, or attachmentId
  Future<ApiResponse<List<int>>> downloadAttachmentBytes(
    String filenameOrPath, {
    String? attachmentId,
  }) async {
    final trimmed = filenameOrPath.trim();
    if (trimmed.isNotEmpty) {
      final cleanPath = trimmed.startsWith('/api/v1/')
          ? trimmed.substring(7)
          : (trimmed.startsWith('http://') || trimmed.startsWith('https://'))
          ? (() {
              final uri = Uri.tryParse(trimmed);
              if (uri == null) return trimmed;
              return uri.path.startsWith('/api/v1/')
                  ? uri.path.substring(7)
                  : uri.path;
            })()
          : (trimmed.startsWith('/') ? trimmed : '/attachments/file/$trimmed');
      if (!cleanPath.contains('..') &&
          (RegExp(r'^/attachments/file/[a-zA-Z0-9_.-]+$').hasMatch(cleanPath) ||
              RegExp(r'^/prescriptions/[a-zA-Z0-9-]+/(export\?format=PDF|pdf)$')
                  .hasMatch(cleanPath))) {
        final directRes = await _client.downloadBytes(cleanPath);
        if (directRes.isSuccess &&
            directRes.data != null &&
            directRes.data!.isNotEmpty) {
          return directRes;
        }
        if (attachmentId == null || attachmentId.trim().isEmpty) {
          return directRes;
        }
      }
    }

    if (attachmentId != null && attachmentId.trim().isNotEmpty) {
      final urlRes = await getAttachmentPresignedUrl(attachmentId.trim());
      if (urlRes.isSuccess && urlRes.data != null && urlRes.data!.isNotEmpty) {
        final dlUrl = urlRes.data!;
        final cleanDl = dlUrl.startsWith('/api/v1/')
            ? dlUrl.substring(7)
            : dlUrl;
        return await _client.downloadBytes(cleanDl);
      }
      return ApiResponse.error(
        urlRes.statusCode,
        urlRes.errorMessage ?? 'Attachment download unavailable.',
      );
    }

    return ApiResponse.error(
      400,
      'Original attachment reference is unavailable or invalid.',
    );
  }

  /// Fetches the current patient's OCR uploads and their backend processing/review status
  Future<ApiResponse<List<Map<String, dynamic>>>> getMyOcrUploads({
    int limit = 30,
    String? familyMemberId,
  }) async {
    if (isTestMode) {
      return ApiResponse.success(200, const []);
    }
    final isFamily = familyMemberId != null && familyMemberId.isNotEmpty;
    final qp = <String>[
      'limit=$limit',
      'recipientType=${isFamily ? 'FAMILY_MEMBER' : 'SELF'}',
      if (isFamily) 'familyMemberId=${Uri.encodeQueryComponent(familyMemberId)}',
    ];
    final response = await _client.get('/ocr/jobs?${qp.join('&')}');
    if (response.isSuccess) {
      final raw = response.data;
      final List<dynamic> list = raw is List
          ? raw
          : (raw is Map && raw['data'] is List
                ? raw['data'] as List
                : const []);
      final items = list
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((job) {
            final rType = (job['recipientType'] ?? '').toString().toUpperCase();
            final fmId = job['familyMemberId']?.toString();
            final petId = job['petId']?.toString();
            if (isFamily) {
              return (rType.isEmpty || rType == 'FAMILY_MEMBER') &&
                  fmId == familyMemberId &&
                  (petId == null || petId.isEmpty);
            }
            return rType != 'FAMILY_MEMBER' &&
                rType != 'PET' &&
                (fmId == null || fmId.isEmpty) &&
                (petId == null || petId.isEmpty);
          })
          .toList();
      return ApiResponse.success(response.statusCode, items);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load uploads',
      const [],
    );
  }

  /// Fetches single record by ID
  Future<ApiResponse<RecordDetailData>> getRecordById(
    String id, {
    String? patientName,
  }) async {
    final response = await _client.get('/records/$id');
    if (response.isSuccess && response.data is Map) {
      final record = RecordDetailData.fromBackendJson(
        Map<String, dynamic>.from(response.data as Map),
        patientName: patientName,
      );
      return ApiResponse.success(response.statusCode, record);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Record not found',
    );
  }

  /// Fetches a pre-signed download URL for an attachment
  Future<ApiResponse<String>> getAttachmentPresignedUrl(
    String attachmentId,
  ) async {
    final response = await _client.get(
      '/attachments/$attachmentId/download-url',
    );
    if (response.isSuccess && response.data is Map) {
      final url = response.data['downloadUrl'] ?? response.data['url'];
      if (url != null)
        return ApiResponse.success(response.statusCode, url.toString());
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Download URL not available',
    );
  }

  /// Fetches dental category records
  Future<ApiResponse<List<RecordDetailData>>> getDentalRecords({
    String? patientName,
    String? familyMemberId,
  }) async {
    if (isTestMode) {
      return ApiResponse.success(200, []);
    }
    final queryParams = <String>[
      if (familyMemberId != null && familyMemberId.isNotEmpty)
        'familyMemberId=${Uri.encodeComponent(familyMemberId)}',
      'recipientType=${(familyMemberId != null && familyMemberId.isNotEmpty) ? 'FAMILY_MEMBER' : 'SELF'}',
    ];
    final response = await _client.get(
      '/records/dental?${queryParams.join('&')}',
    );
    if (response.isSuccess) {
      return _parseRecordsList(
        response,
        patientName: patientName,
        fallbackCategory: 'Dental',
      );
    }
    // Fallback to filtering all records
    final allRes = await getRecords(
      category: 'DENTAL',
      patientName: patientName,
      familyMemberId: familyMemberId,
    );
    if (allRes.isSuccess && allRes.data != null) {
      final filtered = allRes.data!
          .where((r) => r.category.toLowerCase().contains('dent'))
          .toList();
      return ApiResponse.success(allRes.statusCode, filtered);
    }
    return response.mapEmptyList();
  }

  /// Fetches vision category records
  Future<ApiResponse<List<RecordDetailData>>> getVisionRecords({
    String? patientName,
    String? familyMemberId,
  }) async {
    if (isTestMode) {
      return ApiResponse.success(200, []);
    }
    final queryParams = <String>[
      if (familyMemberId != null && familyMemberId.isNotEmpty)
        'familyMemberId=${Uri.encodeComponent(familyMemberId)}',
      'recipientType=${(familyMemberId != null && familyMemberId.isNotEmpty) ? 'FAMILY_MEMBER' : 'SELF'}',
    ];
    final response = await _client.get(
      '/records/vision?${queryParams.join('&')}',
    );
    if (response.isSuccess) {
      return _parseRecordsList(
        response,
        patientName: patientName,
        fallbackCategory: 'Vision',
      );
    }
    // Fallback to filtering all records
    final allRes = await getRecords(
      category: 'VISION',
      patientName: patientName,
      familyMemberId: familyMemberId,
    );
    if (allRes.isSuccess && allRes.data != null) {
      final filtered = allRes.data!
          .where(
            (r) =>
                r.category.toLowerCase().contains('opt') ||
                r.category.toLowerCase().contains('vis') ||
                r.category.toLowerCase().contains('eye'),
          )
          .toList();
      return ApiResponse.success(allRes.statusCode, filtered);
    }
    return response.mapEmptyList();
  }

  /// Read-only fetch of patient prescriptions via GET /patients/:patientId/prescriptions
  Future<ApiResponse<List<RecordDetailData>>> getPatientPrescriptions(
    String patientProfileId, {
    String? patientName,
    String? familyMemberId,
  }) async {
    final baseEndpoint =
        (patientProfileId.isNotEmpty && patientProfileId != 'me')
        ? '/patients/$patientProfileId/prescriptions'
        : '/patients/me/prescriptions';
    final memberId = familyMemberId != null && familyMemberId.isNotEmpty
        ? familyMemberId
        : null;
    final endpoint = memberId != null
        ? '$baseEndpoint?recipientType=FAMILY_MEMBER&familyMemberId=${Uri.encodeComponent(memberId)}'
        : '$baseEndpoint?recipientType=SELF';
    final response = await _client.get(endpoint);
    if (response.isSuccess) {
      dynamic listData = response.data;
      if (listData is Map && listData['data'] is List) {
        listData = listData['data'];
      }
      final list = <RecordDetailData>[];
      if (listData is List) {
        for (final item in listData) {
          if (item is Map) {
            final status = item['status']?.toString().toUpperCase();
            if (status == 'DRAFT') continue;
            final prescription = RecordDetailData.fromPrescriptionJson(
              Map<String, dynamic>.from(item),
              patientName: patientName,
            );
            if (prescription.matchesPrescriptionSubject(memberId)) {
              list.add(prescription);
            }
          }
        }
      }
      return ApiResponse.success(response.statusCode, list);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load prescriptions',
      [],
    );
  }

  /// Read-only fetch of clinical referrals via GET /referrals
  Future<ApiResponse<List<RecordDetailData>>> getReferrals({
    String? patientName,
    String? familyMemberId,
  }) async {
    if (isTestMode) {
      return ApiResponse.success(200, []);
    }
    final isFamily = familyMemberId != null && familyMemberId.isNotEmpty;
    final qp = <String>[
      'recipientType=${isFamily ? 'FAMILY_MEMBER' : 'SELF'}',
      if (isFamily) 'familyMemberId=${Uri.encodeQueryComponent(familyMemberId)}',
    ];
    final response = await _client.get('/referrals?${qp.join('&')}');
    if (response.isSuccess) {
      dynamic listData = response.data;
      if (listData is Map && listData['data'] is List) {
        listData = listData['data'];
      }
      final list = <RecordDetailData>[];
      if (listData is List) {
        for (final item in listData) {
          if (item is Map) {
            final parsed = RecordDetailData.fromReferralJson(
              Map<String, dynamic>.from(item),
              patientName: patientName,
            );
            if (isFamily) {
              if (parsed.familyMemberId == familyMemberId) {
                list.add(parsed);
              }
            } else if (!parsed.effectiveIsFamilySupportingDocument &&
                (parsed.recipientType ?? '').toUpperCase() != 'PET') {
              list.add(parsed);
            }
          }
        }
      }
      return ApiResponse.success(response.statusCode, list);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load referrals',
      [],
    );
  }

  /// Fetches favorite records
  Future<ApiResponse<List<RecordDetailData>>> getFavoriteRecords({
    String? patientName,
    String? familyMemberId,
  }) async {
    final isFamily = familyMemberId != null && familyMemberId.isNotEmpty;
    final qp = <String>[
      'recipientType=${isFamily ? 'FAMILY_MEMBER' : 'SELF'}',
      if (isFamily) 'familyMemberId=${Uri.encodeQueryComponent(familyMemberId)}',
    ];
    final response = await _client.get('/records/favorites?${qp.join('&')}');
    if (response.isSuccess) {
      return _parseRecordsList(response, patientName: patientName);
    }
    return response.mapEmptyList();
  }

  /// Canonical deduplication & merge helper shared across My Health Records
  /// and Medical/Dental/Vision category screens so displayed lists and counts
  /// always match 1:1 without merging distinct records that share a title/date.
  static List<RecordDetailData> mergeAndDeduplicateRecords({
    required List<RecordDetailData> baseRecords,
    List<Map<String, dynamic>>? ocrJobs,
    String? patientName,
    bool baseRecordsLoaded = true,
    Set<String> includeOcrCategoriesUpper = const {},
    Set<String> excludeOcrCategoriesUpper = const {},
  }) {
    final svc = HealthRecordsService.instance;
    final combined = <RecordDetailData>[];
    final seenRecordIds = <String>{};
    final seenOcrJobIds = <String>{};
    final seenAttachmentIds = <String>{};

    for (final r in baseRecords) {
      final rOcrJobId = r.ocrJobId ?? '';
      if (svc.isRecordDeleted(r.id) || svc.isOcrJobDeleted(rOcrJobId)) {
        continue;
      }
      if (r.id.isNotEmpty && !seenRecordIds.add(r.id)) {
        continue;
      }
      if (rOcrJobId.isNotEmpty && !seenOcrJobIds.add(rOcrJobId)) {
        continue;
      }
      for (final att in r.attachments) {
        if (att.id != null && att.id!.isNotEmpty) {
          seenAttachmentIds.add(att.id!);
        }
      }
      combined.add(r);
    }

    if (ocrJobs != null) {
      for (final job in ocrJobs) {
        final jobId = job['id']?.toString() ?? '';
        final pubId = job['publishedMedicalRecordId']?.toString() ?? '';
        final attId = job['medicalAttachmentId']?.toString() ?? '';
        if (jobId.isNotEmpty &&
            (svc.isOcrJobDeleted(jobId) || !seenOcrJobIds.add(jobId))) {
          continue;
        }
        if (pubId.isNotEmpty &&
            (seenRecordIds.contains(pubId) ||
                svc.isRecordDeleted(pubId) ||
                baseRecordsLoaded)) {
          continue;
        }
        if (attId.isNotEmpty && seenAttachmentIds.contains(attId)) {
          continue;
        }
        final mapped = RecordDetailData.fromOcrJobJson(
          job,
          patientName: patientName,
        );
        if (mapped == null) continue;
        final catUpper = mapped.category.toUpperCase();
        if (includeOcrCategoriesUpper.isNotEmpty &&
            !includeOcrCategoriesUpper.contains(catUpper)) {
          continue;
        }
        if (excludeOcrCategoriesUpper.contains(catUpper)) {
          continue;
        }
        if (attId.isNotEmpty) seenAttachmentIds.add(attId);
        combined.add(mapped);
      }
    }

    return combined;
  }

  /// Fetches authoritative, deduplicated SELF record counts for Medical, Dental,
  /// and Vision using the exact same endpoints and merge logic as each category screen.
  Future<({int medical, int dental, int vision})?> fetchConsistentSelfRecordCounts({
    String patientProfileId = 'me',
    String? patientName,
  }) async {
    if (isTestMode) return null;
    try {
      final results = await Future.wait([
        getRecords(category: 'GENERAL_MEDICAL', patientName: patientName),
        getPatientPrescriptions(patientProfileId, patientName: patientName),
        getReferrals(patientName: patientName),
        getDentalRecords(patientName: patientName),
        getVisionRecords(patientName: patientName),
        getMyOcrUploads(),
      ]);

      final medRecRes = results[0] as ApiResponse<List<RecordDetailData>>;
      final rxRes = results[1] as ApiResponse<List<RecordDetailData>>;
      final refRes = results[2] as ApiResponse<List<RecordDetailData>>;
      final dentRes = results[3] as ApiResponse<List<RecordDetailData>>;
      final visRes = results[4] as ApiResponse<List<RecordDetailData>>;
      final uploadsRes = results[5] as ApiResponse<List<Map<String, dynamic>>>;
      final ocrJobs = uploadsRes.isSuccess ? uploadsRes.data : null;

      final medBase = <RecordDetailData>[
        if (medRecRes.isSuccess && medRecRes.data != null) ...medRecRes.data!,
        if (rxRes.isSuccess && rxRes.data != null) ...rxRes.data!,
        if (refRes.isSuccess && refRes.data != null) ...refRes.data!,
      ];
      final medCombined = mergeAndDeduplicateRecords(
        baseRecords: medBase,
        ocrJobs: ocrJobs,
        patientName: patientName,
        baseRecordsLoaded: medRecRes.isSuccess,
        excludeOcrCategoriesUpper: const {'DENTAL', 'VISION', 'PET'},
      );
      final dentCombined = mergeAndDeduplicateRecords(
        baseRecords: dentRes.isSuccess && dentRes.data != null
            ? dentRes.data!
            : const [],
        ocrJobs: ocrJobs,
        patientName: patientName,
        baseRecordsLoaded: dentRes.isSuccess,
        includeOcrCategoriesUpper: const {'DENTAL'},
      );
      final visCombined = mergeAndDeduplicateRecords(
        baseRecords: visRes.isSuccess && visRes.data != null
            ? visRes.data!
            : const [],
        ocrJobs: ocrJobs,
        patientName: patientName,
        baseRecordsLoaded: visRes.isSuccess,
        includeOcrCategoriesUpper: const {'VISION'},
      );

      return (
        medical: medCombined.length,
        dental: dentCombined.length,
        vision: visCombined.length,
      );
    } catch (_) {
      return null;
    }
  }

  /// Toggles favorite status on a record
  Future<ApiResponse<dynamic>> toggleFavorite(
    String recordId,
    bool isFavorite,
  ) async {
    if (isFavorite) {
      return await _client.post('/records/$recordId/favorite');
    } else {
      return await _client.delete('/records/$recordId/favorite');
    }
  }

  /// Initiates sharing a record
  Future<ApiResponse<dynamic>> shareRecord(
    String recordId, {
    Map<String, dynamic>? options,
  }) async {
    return await _client.post('/records/$recordId/share', body: options ?? {});
  }

  /// Exports clinical records as PDF
  Future<ApiResponse<List<int>>> exportRecordsPdf({String? recordId}) async {
    return await _client.downloadBytes(
      '/records/export',
      queryParams: {
        'format': 'PDF',
        if (recordId != null && recordId.isNotEmpty) 'recordId': recordId,
      },
    );
  }

  /// Exports a single clinical prescription as PDF
  Future<ApiResponse<List<int>>> exportPrescriptionPdf(
    String prescriptionId,
  ) async {
    return await _client.downloadBytes(
      '/prescriptions/$prescriptionId/export',
      queryParams: {'format': 'PDF'},
    );
  }

  /// Creates a new medical record via POST /records
  Future<ApiResponse<Map<String, dynamic>>> createRecord({
    required String title,
    String? category,
    String? recordType,
    String? chiefComplaint,
    String? clinicalNotes,
    String? treatmentPlan,
    String? attendingDoctor,
    String? facilityName,
    String? date,
    String? familyMemberId,
    String? petId,
  }) async {
    final hasPet = petId != null && petId.isNotEmpty;
    final hasFamily =
        !hasPet && familyMemberId != null && familyMemberId.isNotEmpty;
    final body = <String, dynamic>{
      'title': title,
      if (category != null) 'category': category,
      if (recordType != null) 'subCategory': recordType,
      if (chiefComplaint != null) 'chiefComplaint': chiefComplaint,
      if (clinicalNotes != null) 'clinicalNotes': clinicalNotes,
      if (treatmentPlan != null) 'treatmentPlan': treatmentPlan,
      if (hasFamily) 'familyMemberId': familyMemberId,
      if (hasPet) 'petId': petId,
      'recipientType': hasPet ? 'PET' : (hasFamily ? 'FAMILY_MEMBER' : 'SELF'),
      if (attendingDoctor != null || facilityName != null || date != null)
        'encounter': {
          if (attendingDoctor != null) 'providerName': attendingDoctor,
          if (facilityName != null) 'facilityName': facilityName,
          if (date != null) 'encounterDate': date,
        },
    };

    final response = await _client.post('/records', body: body);
    if (response.isSuccess && response.data is Map) {
      return ApiResponse.success(
        response.statusCode,
        Map<String, dynamic>.from(response.data as Map),
      );
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to create record',
    );
  }

  /// Updates an existing medical record via PUT /records/:id
  Future<ApiResponse<Map<String, dynamic>>> updateRecord(
    String recordId,
    Map<String, dynamic> data,
  ) async {
    final response = await _client.put('/records/$recordId', body: data);
    if (response.isSuccess && response.data is Map) {
      return ApiResponse.success(
        response.statusCode,
        Map<String, dynamic>.from(response.data as Map),
      );
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to update record',
    );
  }

  /// Soft deletes a medical record via DELETE /records/:id
  Future<ApiResponse<dynamic>> deleteRecord(String recordId) async {
    await _clearLegacyTombstonesOnce();
    final res = await _client.delete('/records/$recordId');
    if (res.isSuccess) {
      await markRecordDeletedLocally(recordId);
    }
    return res;
  }

  /// Soft deletes an OCR job / upload via DELETE /ocr/jobs/:id
  Future<ApiResponse<dynamic>> deleteOcrJob(String ocrJobId) async {
    await _clearLegacyTombstonesOnce();
    final res = await _client.delete('/ocr/jobs/$ocrJobId');
    if (res.isSuccess) {
      await markOcrJobDeletedLocally(ocrJobId);
    }
    return res;
  }

  /// Resolves the authoritative backend target (MedicalRecord vs OCRJob) and soft-deletes it.
  Future<ApiResponse<dynamic>> deleteRecordOrOcrJob(RecordDetailData rec) async {
    final catLower = rec.category.toLowerCase();
    final ocrJobId = rec.ocrJobId ?? '';
    if (rec.id.isNotEmpty) {
      if ((catLower == 'prescription' || catLower == 'referral') &&
          ocrJobId.isEmpty) {
        return ApiResponse.error(
          403,
          'Doctor-authored prescriptions and referrals cannot be deleted.',
        );
      }
      final res = await deleteRecord(rec.id);
      if (res.isSuccess && ocrJobId.isNotEmpty) {
        await markOcrJobDeletedLocally(ocrJobId);
      }
      return res;
    }
    if (ocrJobId.isNotEmpty) {
      return deleteOcrJob(ocrJobId);
    }
    return ApiResponse.error(
      400,
      'Unable to resolve record identifier for deletion.',
    );
  }

  /// Uploads attachment to an existing record via POST /records/:id/attachments
  Future<ApiResponse<Map<String, dynamic>>> uploadRecordAttachment({
    required String recordId,
    required List<int> fileBytes,
    required String fileName,
    String category = 'LAB_RESULT',
    String? mimeType,
    String? familyMemberId,
  }) async {
    final response = await _client.uploadMultipart(
      '/records/$recordId/attachments',
      fields: {
        'category': category,
        if (familyMemberId != null && familyMemberId.isNotEmpty)
          'familyMemberId': familyMemberId,
        'recipientType': (familyMemberId != null && familyMemberId.isNotEmpty)
            ? 'FAMILY_MEMBER'
            : 'SELF',
      },
      fileBytes: fileBytes,
      fileField: 'file',
      filename: fileName,
      mimeType:
          mimeType ??
          (fileName.endsWith('.pdf') ? 'application/pdf' : 'image/jpeg'),
    );

    if (response.isSuccess && response.data is Map) {
      return ApiResponse.success(
        response.statusCode,
        Map<String, dynamic>.from(response.data as Map),
      );
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to upload attachment',
    );
  }

  /// Atomically creates record and uploads attachment via POST /records/upload
  /// Extracts health report metadata via Gemini AI OCR (POST /ocr/health-record/extract)
  Future<ApiResponse<Map<String, dynamic>>> extractHealthRecordOcr({
    required List<int> fileBytes,
    required String fileName,
    String? mimeType,
    String? recipientType,
    String? petId,
    String? familyMemberId,
    String? targetPatientName,
  }) async {
    final cleanMime =
        mimeType ??
        (fileName.toLowerCase().endsWith('.pdf')
            ? 'application/pdf'
            : (fileName.toLowerCase().endsWith('.png')
                  ? 'image/png'
                  : (fileName.toLowerCase().endsWith('.webp')
                        ? 'image/webp'
                        : 'image/jpeg')));

    final extraFields = <String, String>{
      if (recipientType != null && recipientType.trim().isNotEmpty)
        'recipientType': recipientType.trim(),
      if (petId != null && petId.trim().isNotEmpty) 'petId': petId.trim(),
      if (familyMemberId != null && familyMemberId.trim().isNotEmpty)
        'familyMemberId': familyMemberId.trim(),
      if (targetPatientName != null && targetPatientName.trim().isNotEmpty)
        'targetPatientName': targetPatientName.trim(),
    };

    final response = await _client.uploadMultipart(
      '/ocr/health-record/extract',
      receiveTimeout: const Duration(seconds: 80),
      fileBytes: fileBytes,
      fileField: 'file',
      filename: fileName,
      mimeType: cleanMime,
      fields: extraFields.isNotEmpty ? extraFields : null,
    );

    if (response.isSuccess && response.data is Map) {
      return ApiResponse.success(
        response.statusCode,
        Map<String, dynamic>.from(response.data as Map),
      );
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to extract health record via Gemini AI',
    );
  }

  /// Extracts dental report metadata via Gemini AI OCR (POST /ocr/dental-record/extract)
  Future<ApiResponse<Map<String, dynamic>>> extractDentalRecordOcr({
    required List<int> fileBytes,
    required String fileName,
    String? mimeType,
    String? recipientType,
    String? petId,
    String? familyMemberId,
    String? targetPatientName,
  }) async {
    final cleanMime =
        mimeType ??
        (fileName.toLowerCase().endsWith('.pdf')
            ? 'application/pdf'
            : (fileName.toLowerCase().endsWith('.png')
                  ? 'image/png'
                  : (fileName.toLowerCase().endsWith('.webp')
                        ? 'image/webp'
                        : 'image/jpeg')));

    final extraFields = <String, String>{
      if (recipientType != null && recipientType.trim().isNotEmpty)
        'recipientType': recipientType.trim(),
      if (petId != null && petId.trim().isNotEmpty) 'petId': petId.trim(),
      if (familyMemberId != null && familyMemberId.trim().isNotEmpty)
        'familyMemberId': familyMemberId.trim(),
      if (targetPatientName != null && targetPatientName.trim().isNotEmpty)
        'targetPatientName': targetPatientName.trim(),
    };

    final response = await _client.uploadMultipart(
      '/ocr/dental-record/extract',
      receiveTimeout: const Duration(seconds: 80),
      fileBytes: fileBytes,
      fileField: 'file',
      filename: fileName,
      mimeType: cleanMime,
      fields: extraFields.isNotEmpty ? extraFields : null,
    );

    if (response.isSuccess && response.data is Map) {
      return ApiResponse.success(
        response.statusCode,
        Map<String, dynamic>.from(response.data as Map),
      );
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to extract dental record via Gemini AI',
    );
  }

  /// Extracts vision / optometry report metadata via Gemini AI OCR (POST /ocr/vision-record/extract)
  Future<ApiResponse<Map<String, dynamic>>> extractVisionRecordOcr({
    required List<int> fileBytes,
    required String fileName,
    String? mimeType,
    String? recipientType,
    String? petId,
    String? familyMemberId,
    String? targetPatientName,
  }) async {
    final cleanMime =
        mimeType ??
        (fileName.toLowerCase().endsWith('.pdf')
            ? 'application/pdf'
            : (fileName.toLowerCase().endsWith('.png')
                  ? 'image/png'
                  : (fileName.toLowerCase().endsWith('.webp')
                        ? 'image/webp'
                        : 'image/jpeg')));

    final extraFields = <String, String>{
      if (recipientType != null && recipientType.trim().isNotEmpty)
        'recipientType': recipientType.trim(),
      if (petId != null && petId.trim().isNotEmpty) 'petId': petId.trim(),
      if (familyMemberId != null && familyMemberId.trim().isNotEmpty)
        'familyMemberId': familyMemberId.trim(),
      if (targetPatientName != null && targetPatientName.trim().isNotEmpty)
        'targetPatientName': targetPatientName.trim(),
    };

    final response = await _client.uploadMultipart(
      '/ocr/vision-record/extract',
      receiveTimeout: const Duration(seconds: 80),
      fileBytes: fileBytes,
      fileField: 'file',
      filename: fileName,
      mimeType: cleanMime,
      fields: extraFields.isNotEmpty ? extraFields : null,
    );

    if (response.isSuccess && response.data is Map) {
      return ApiResponse.success(
        response.statusCode,
        Map<String, dynamic>.from(response.data as Map),
      );
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to extract vision record via Gemini AI',
    );
  }

  Future<ApiResponse<Map<String, dynamic>>> uploadRecordDirect({
    required String title,
    required List<int> fileBytes,
    required String fileName,
    String? category,
    String? recordType,
    String? doctorName,
    String? facilityName,
    String? notes,
    String? chiefComplaint,
    String? serviceDate,
    String? mimeType,
    String? familyMemberId,
    String? petId,
  }) async {
    final cleanMime =
        mimeType ??
        (fileName.toLowerCase().endsWith('.pdf')
            ? 'application/pdf'
            : (fileName.toLowerCase().endsWith('.png')
                  ? 'image/png'
                  : (fileName.toLowerCase().endsWith('.webp')
                        ? 'image/webp'
                        : 'image/jpeg')));

    final hasPet = petId != null && petId.isNotEmpty;
    final hasFamily =
        !hasPet && familyMemberId != null && familyMemberId.isNotEmpty;

    final response = await _client.uploadMultipart(
      '/records/upload',
      fields: {
        'title': title,
        if (category != null) 'category': category,
        if (recordType != null) 'recordType': recordType,
        if (doctorName != null) 'doctorName': doctorName,
        if (facilityName != null) 'facilityName': facilityName,
        if (notes != null) 'notes': notes,
        if (chiefComplaint != null && chiefComplaint.trim().isNotEmpty)
          'chiefComplaint': chiefComplaint,
        if (serviceDate != null && DateTime.tryParse(serviceDate) != null)
          'serviceDate': serviceDate,
        if (hasFamily) 'familyMemberId': familyMemberId,
        if (hasPet) 'petId': petId,
        'recipientType': hasPet
            ? 'PET'
            : (hasFamily ? 'FAMILY_MEMBER' : 'SELF'),
      },
      fileBytes: fileBytes,
      fileField: 'file',
      filename: fileName,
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
      response.errorMessage ?? 'Failed to upload record with file',
    );
  }

  Future<ApiResponse<Map<String, dynamic>>> uploadDirectReport({
    required String idempotencyKey,
    required String reportType,
    required String recordDestination,
    required String recipientType,
    String? familyMemberId,
    required List<int> fileBytes,
    required String fileName,
    String? mimeType,
    String? title,
    String? notes,
  }) async {
    final lowerName = fileName.toLowerCase();
    final cleanMime =
        mimeType ??
        (lowerName.endsWith('.dcm')
            ? 'application/dicom'
            : lowerName.endsWith('.pdf')
            ? 'application/pdf'
            : lowerName.endsWith('.png')
            ? 'image/png'
            : lowerName.endsWith('.webp')
            ? 'image/webp'
            : 'image/jpeg');

    final response = await _client.uploadMultipart(
      '/records/direct-reports',
      fields: {
        'idempotencyKey': idempotencyKey,
        'reportType': reportType,
        'recordDestination': recordDestination,
        'recipientType': recipientType,
        if (familyMemberId != null && familyMemberId.isNotEmpty)
          'familyMemberId': familyMemberId,
        if (title != null && title.isNotEmpty) 'title': title,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
      },
      fileBytes: fileBytes,
      fileField: 'file',
      filename: fileName,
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
      response.errorMessage ?? 'Failed to upload direct report',
    );
  }

  ApiResponse<List<RecordDetailData>> _parseRecordsList(
    ApiResponse<dynamic> response, {
    String? patientName,
    String? fallbackCategory,
  }) {
    final List<RecordDetailData> records = [];
    dynamic listData = response.data;
    if (listData is Map && listData['data'] is List) {
      listData = listData['data'];
    }

    if (listData is List) {
      for (final item in listData) {
        if (item is Map) {
          records.add(
            RecordDetailData.fromBackendJson(
              Map<String, dynamic>.from(item),
              patientName: patientName,
            ),
          );
        }
      }
    }
    return ApiResponse.success(response.statusCode, records);
  }
}

extension ApiResponseListExt on ApiResponse<dynamic> {
  ApiResponse<List<RecordDetailData>> mapEmptyList() {
    return ApiResponse<List<RecordDetailData>>(
      statusCode: statusCode,
      data: const [],
      isSuccess: isSuccess,
      errorMessage: errorMessage,
    );
  }
}
