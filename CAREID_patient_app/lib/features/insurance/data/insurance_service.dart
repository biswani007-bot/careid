import '../../../core/network/api_client.dart';
import '../../../core/session/session_manager.dart';

class InsuranceService {
  static final InsuranceService _instance = InsuranceService._internal();
  factory InsuranceService() => _instance;
  static InsuranceService get instance => _instance;

  InsuranceService._internal();

  final ApiClient _client = ApiClient.instance;

  String _resolvePatientId(String? patientId) {
    final explicit = patientId?.trim() ?? '';
    if (explicit.isNotEmpty) return explicit;
    final sessionPid = SessionManager.instance.patientId.trim();
    if (sessionPid.isNotEmpty) return sessionPid;
    return 'me';
  }

  Map<String, dynamic>? _unwrapMap(dynamic raw) {
    if (raw is Map) {
      if (raw['data'] is Map) {
        return Map<String, dynamic>.from(raw['data'] as Map);
      }
      return Map<String, dynamic>.from(raw);
    }
    return null;
  }

  String _normalizeAttachmentPath(String urlOrFilename) {
    var trimmed = urlOrFilename.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final parsed = Uri.tryParse(trimmed);
      if (parsed != null && parsed.path.isNotEmpty) {
        trimmed = parsed.path;
      }
    }
    if (trimmed.startsWith('/api/v1/')) {
      return trimmed.substring('/api/v1'.length);
    }
    if (trimmed.startsWith('api/v1/')) {
      return '/${trimmed.substring('api/v1/'.length)}';
    }
    if (trimmed.startsWith('/')) {
      return trimmed;
    }
    return '/attachments/file/$trimmed';
  }

  /// Fetches insurance cards for patient via GET /patients/:patientId/insurance-cards
  Future<ApiResponse<List<Map<String, dynamic>>>> getInsuranceCards({
    String? patientId,
  }) async {
    final pid = _resolvePatientId(patientId);
    final response = await _client.get('/patients/$pid/insurance-cards');
    if (response.isSuccess) {
      dynamic list = response.data;
      if (list is Map && list['data'] is List) {
        list = list['data'];
      }
      if (list is List) {
        final parsed =
            list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        return ApiResponse.success(response.statusCode, parsed);
      }
      return ApiResponse.success(response.statusCode, []);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load insurance cards',
      [],
    );
  }

  /// Fetches a single insurance card via GET /insurance-cards/:id
  Future<ApiResponse<Map<String, dynamic>>> getInsuranceCardById(String cardId) async {
    final response = await _client.get('/insurance-cards/$cardId');
    if (response.isSuccess) {
      final map = _unwrapMap(response.data);
      if (map != null) {
        return ApiResponse.success(response.statusCode, map);
      }
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load insurance card',
      {},
    );
  }

  /// Fetches insurance policies via GET /insurance/policies
  Future<ApiResponse<List<Map<String, dynamic>>>> getPolicies() async {
    final response = await _client.get('/insurance/policies');
    if (response.isSuccess) {
      dynamic list = response.data;
      if (list is Map && list['data'] is List) {
        list = list['data'];
      }
      if (list is List) {
        final parsed =
            list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        return ApiResponse.success(response.statusCode, parsed);
      }
      return ApiResponse.success(response.statusCode, []);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load policies',
      [],
    );
  }

  /// Fetches a single insurance policy via GET /insurance/policies/:id
  Future<ApiResponse<Map<String, dynamic>>> getPolicyById(String policyId) async {
    final response = await _client.get('/insurance/policies/$policyId');
    if (response.isSuccess) {
      final map = _unwrapMap(response.data);
      if (map != null) {
        return ApiResponse.success(response.statusCode, map);
      }
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load insurance policy',
      {},
    );
  }

  /// Adds a new insurance policy card via POST /patients/:patientId/insurance-cards
  Future<ApiResponse<dynamic>> createInsuranceCard(
    Map<String, dynamic> policyData, {
    String? patientId,
  }) async {
    final pid = _resolvePatientId(patientId);
    return await _client.post('/patients/$pid/insurance-cards', body: policyData);
  }

  /// Updates an existing insurance card via PUT /insurance-cards/:id
  Future<ApiResponse<dynamic>> updateInsuranceCard(
    String cardId,
    Map<String, dynamic> policyData,
  ) async {
    return await _client.put('/insurance-cards/$cardId', body: policyData);
  }

  /// Creates policy directly via POST /insurance/policies
  Future<ApiResponse<dynamic>> createPolicy(Map<String, dynamic> policyData) async {
    return await _client.post('/insurance/policies', body: policyData);
  }

  /// Updates an existing insurance policy via PUT /insurance/policies/:id
  Future<ApiResponse<dynamic>> updatePolicy(
    String policyId,
    Map<String, dynamic> policyData,
  ) async {
    return await _client.put('/insurance/policies/$policyId', body: policyData);
  }

  /// Uploads document attachment via POST /attachments
  Future<ApiResponse<dynamic>> uploadAttachment({
    required List<int> fileBytes,
    required String filename,
    String mimeType = 'image/jpeg',
    String category = 'INSURANCE_DOCUMENT',
  }) async {
    return await _client.uploadMultipart(
      '/attachments',
      fileField: 'file',
      fileBytes: fileBytes,
      filename: filename,
      mimeType: mimeType,
      fields: {'category': category},
    );
  }

  /// Downloads attachment bytes via authenticated GET /attachments/file/:filename
  Future<ApiResponse<List<int>>> downloadAttachmentBytes(
    String urlOrFilename,
  ) async {
    final trimmed = urlOrFilename.trim();
    if (trimmed.isEmpty) {
      return ApiResponse.error(400, 'Attachment path is empty');
    }
    final cleanPath = _normalizeAttachmentPath(trimmed);
    return await _client.downloadBytes(cleanPath);
  }

  /// Scans insurance card image directly via POST /insurance/ocr (multipart form-data).
  /// Preserves HTTP 503 when OCR worker is unavailable so callers can route to manual entry.
  /// Scans insurance card with Gemini AI OCR via POST /ocr/insurance/extract
  Future<ApiResponse<Map<String, dynamic>>> scanInsuranceCard({
    required List<int> fileBytes,
    required String filename,
    String mimeType = 'image/png',
  }) async {
    // 1. Try Gemini OCR endpoint
    var response = await _client.uploadMultipart(
      '/ocr/insurance/extract',
      receiveTimeout: const Duration(seconds: 80),
      fileField: 'file',
      fileBytes: fileBytes,
      filename: filename,
      mimeType: mimeType,
    );

    // 2. Fall back to /insurance/ocr if /ocr/insurance/extract returns 404
    if (!response.isSuccess && response.statusCode == 404) {
      response = await _client.uploadMultipart(
        '/insurance/ocr',
        fileField: 'file',
        fileBytes: fileBytes,
        filename: filename,
        mimeType: mimeType,
      );
    }

    if (response.isSuccess) {
      final map = _unwrapMap(response.data);
      if (map != null) {
        return ApiResponse.success(response.statusCode, map);
      }
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ??
          (response.statusCode == 503
              ? 'Insurance OCR service is currently unavailable. Please enter details manually.'
              : 'Failed to process insurance card OCR'),
      {},
    );
  }


  /// Submits an attachment for OCR processing via POST /ocr/jobs
  Future<ApiResponse<dynamic>> submitOcrJob({
    required String attachmentId,
    String documentType = 'INSURANCE_CARD',
  }) async {
    final body = {
      'medicalAttachmentId': attachmentId,
      'documentType': documentType,
    };
    return await _client.post('/ocr/jobs', body: body);
  }

  /// Gets OCR job status and details via GET /ocr/jobs/:id
  Future<ApiResponse<dynamic>> getOcrJob(String jobId) async {
    return await _client.get('/ocr/jobs/$jobId');
  }

  /// Gets OCR extracted fields via GET /ocr/jobs/:id/fields
  Future<ApiResponse<dynamic>> getOcrJobFields(String jobId) async {
    return await _client.get('/ocr/jobs/$jobId/fields');
  }

  /// Gets OCR structured JSON output via GET /ocr/jobs/:id/json
  Future<ApiResponse<dynamic>> getOcrJobJson(String jobId) async {
    return await _client.get('/ocr/jobs/$jobId/json');
  }

  /// Gets OCR raw extracted text via GET /ocr/jobs/:id/text
  Future<ApiResponse<dynamic>> getOcrJobText(String jobId) async {
    return await _client.get('/ocr/jobs/$jobId/text');
  }

  /// Confirms extracted OCR insurance data and saves/updates policy via POST /insurance/ocr/confirm
  Future<ApiResponse<dynamic>> confirmOcrScan({
    required String ocrId,
    required String providerName,
    required String policyNumber,
    String? memberName,
    String? coverageDetails,
  }) async {
    final confirmedData = <String, dynamic>{
      'providerName': providerName,
      'policyNumber': policyNumber,
    };
    if (memberName != null && memberName.trim().isNotEmpty) {
      confirmedData['memberName'] = memberName.trim();
    }
    if (coverageDetails != null && coverageDetails.trim().isNotEmpty) {
      confirmedData['coverageDetails'] = coverageDetails.trim();
    }
    final body = {
      'ocrId': ocrId,
      'confirmedData': confirmedData,
    };
    return await _client.post('/insurance/ocr/confirm', body: body);
  }

  /// Fetches insurance OCR record by ID via GET /insurance/ocr/:id
  Future<ApiResponse<dynamic>> getOcrRecord(String ocrId) async {
    return await _client.get('/insurance/ocr/$ocrId');
  }

  /// Deletes an insurance policy via DELETE /insurance/policies/:id
  Future<ApiResponse<dynamic>> deletePolicy(String policyId) async {
    return await _client.delete('/insurance/policies/$policyId');
  }

  /// Deletes an insurance card via DELETE /insurance-cards/:id
  Future<ApiResponse<dynamic>> deleteInsuranceCard(String cardId) async {
    return await _client.delete('/insurance-cards/$cardId');
  }

  List<Map<String, dynamic>> _extractMapList(dynamic raw) {
    dynamic cur = raw;
    while (cur is Map && cur['data'] != null && cur['data'] != cur) {
      cur = cur['data'];
    }
    if (cur is List) {
      return cur.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return [];
  }

  /// Read-only fetch of treatment offers via GET /patients/treatment-offers (PA-09)
  Future<ApiResponse<List<Map<String, dynamic>>>> getTreatmentOffers() async {
    final response = await _client.get('/patients/treatment-offers');
    if (response.isSuccess) {
      return ApiResponse.success(response.statusCode, _extractMapList(response.data));
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load treatment offers',
      [],
    );
  }

  /// Read-only fetch of financing options via GET /financing/options (PA-10)
  Future<ApiResponse<List<Map<String, dynamic>>>> getFinancingOptions() async {
    final response = await _client.get('/financing/options');
    if (response.isSuccess) {
      return ApiResponse.success(response.statusCode, _extractMapList(response.data));
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load financing options',
      [],
    );
  }

  /// Read-only fetch of financing offers via GET /financing/offers (PA-10)
  Future<ApiResponse<List<Map<String, dynamic>>>> getFinancingOffers() async {
    final response = await _client.get('/financing/offers');
    if (response.isSuccess) {
      return ApiResponse.success(response.statusCode, _extractMapList(response.data));
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load financing offers',
      [],
    );
  }

  /// Read-only fetch of patient financing applications via GET /financing/applications (PA-10)
  Future<ApiResponse<List<Map<String, dynamic>>>> getFinancingApplications() async {
    final response = await _client.get('/financing/applications');
    if (response.isSuccess) {
      return ApiResponse.success(response.statusCode, _extractMapList(response.data));
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load financing applications',
      [],
    );
  }

  /// Submits a patient financing application via POST /financing/apply
  Future<ApiResponse<Map<String, dynamic>>> applyForFinancing(
    Map<String, dynamic> payload,
  ) async {
    final response = await _client.post('/financing/apply', body: payload);
    if (response.isSuccess) {
      final map = _unwrapMap(response.data);
      if (map != null) {
        return ApiResponse.success(response.statusCode, map);
      }
      return ApiResponse.success(response.statusCode, {});
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to submit financing application',
      {},
      response.errorData,
    );
  }

  /// Read-only fetch of patient security consents via GET /security/consents/active (PA-11)
  Future<ApiResponse<List<Map<String, dynamic>>>> getSecurityConsents() async {
    var response = await _client.get('/security/consents/active');
    if (!response.isSuccess) {
      response = await _client.get('/security/consents');
    }
    if (response.isSuccess) {
      return ApiResponse.success(response.statusCode, _extractMapList(response.data));
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load consents',
      [],
    );
  }
}
