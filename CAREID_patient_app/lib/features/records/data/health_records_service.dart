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

  List<RecordDetailData>? getCachedRecords(String cacheKey) {
    if (cacheKey.isEmpty) return null;
    final list = _recordsCacheByKey[cacheKey];
    return list == null ? null : List<RecordDetailData>.unmodifiable(list);
  }

  void setCachedRecords(String cacheKey, List<RecordDetailData> records) {
    if (cacheKey.isEmpty) return;
    _recordsCacheByKey[cacheKey] = List<RecordDetailData>.from(records);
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
  }

  /// Fetches clinical records from GET /records
  Future<ApiResponse<List<RecordDetailData>>> getRecords({
    String? category,
    String? patientName,
    String? familyMemberId,
  }) async {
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
    return await _client.delete('/records/$recordId');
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
