import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'synthetic_data.dart';

class _DirectHttpOverrides extends HttpOverrides {}

/// Response wrapper returned by [E2eApiClient].
class E2eApiResponse {
  final int statusCode;
  final String rawBody;
  final List<int> bodyBytes;
  final dynamic json;
  final Map<String, List<String>> headers;

  const E2eApiResponse({
    required this.statusCode,
    required this.rawBody,
    required this.bodyBytes,
    required this.json,
    required this.headers,
  });

  bool get is2xx => statusCode >= 200 && statusCode < 300;

  Map<String, dynamic>? get jsonMap =>
      json is Map ? Map<String, dynamic>.from(json as Map) : null;

  dynamic get data {
    final map = jsonMap;
    if (map != null && map.containsKey('data')) {
      return map['data'];
    }
    return json;
  }

  Map<String, dynamic>? get dataMap =>
      data is Map ? Map<String, dynamic>.from(data as Map) : null;

  List<Map<String, dynamic>>? get dataList {
    final raw = data;
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    return null;
  }

  String get message {
    final map = jsonMap;
    if (map == null) return rawBody;
    final msg = map['message'];
    if (msg is List) return msg.join('; ');
    return msg?.toString() ?? rawBody;
  }
}

/// Authenticated patient session obtained from live OTP verification.
class E2eAuthenticatedSession {
  final String phone;
  final String accessToken;
  final String refreshToken;
  final String userId;
  final String patientProfileId;

  const E2eAuthenticatedSession({
    required this.phone,
    required this.accessToken,
    required this.refreshToken,
    required this.userId,
    required this.patientProfileId,
  });
}

/// Pure `dart:io` opaque-box HTTP client for CareID local integration backend.
///
/// Strictly enforces positive allowlist for `http://localhost:3001/api/v1` and
/// `http://127.0.0.1:3001/api/v1`.
class E2eApiClient {
  static const String defaultBaseUrl = 'http://localhost:3001/api/v1';

  final String baseUrl;
  final HttpClient _httpClient;
  final List<String> _trackedPolicyIds = <String>[];

  E2eApiClient({
    String? baseUrl,
    bool bypassGlobalHttpOverrides = true,
  })  : baseUrl = validateAllowedBaseUrl(baseUrl ?? resolveBaseUrl()),
        _httpClient = bypassGlobalHttpOverrides
            ? HttpOverrides.runZoned<HttpClient>(
                () => HttpClient()..connectionTimeout = const Duration(seconds: 10),
                createHttpClient: (SecurityContext? context) =>
                    _DirectHttpOverrides().createHttpClient(context),
              )
            : (HttpClient()..connectionTimeout = const Duration(seconds: 10));

  static String resolveBaseUrl() {
    const fromDefine = String.fromEnvironment('API_BASE_URL');
    final fromEnv = Platform.environment['API_BASE_URL'] ?? '';
    final candidate = fromDefine.trim().isNotEmpty
        ? fromDefine.trim()
        : (fromEnv.trim().isNotEmpty ? fromEnv.trim() : defaultBaseUrl);
    return validateAllowedBaseUrl(candidate);
  }

  static String validateAllowedBaseUrl(String rawUrl) {
    final normalized = rawUrl.trim().endsWith('/')
        ? rawUrl.trim().substring(0, rawUrl.trim().length - 1)
        : rawUrl.trim();
    final uri = Uri.tryParse(normalized);
    if (uri == null) {
      throw ArgumentError('Invalid base URL: $rawUrl');
    }
    final validScheme = uri.scheme == 'http';
    final validHost = uri.host == 'localhost' || uri.host == '127.0.0.1';
    final validPort = uri.port == 3001;
    final validPath = uri.path == '/api/v1';
    final hasExtra = uri.hasQuery || uri.hasFragment || uri.userInfo.isNotEmpty;
    if (!validScheme || !validHost || !validPort || !validPath || hasExtra) {
      throw StateError(
        'Base URL failed positive allowlist (expected http://localhost:3001/api/v1 or http://127.0.0.1:3001/api/v1): $rawUrl',
      );
    }
    return normalized;
  }

  List<String> get trackedPolicyIds => List<String>.unmodifiable(_trackedPolicyIds);

  void trackCreatedId(String id) {
    if (id.isNotEmpty && !_trackedPolicyIds.contains(id)) {
      _trackedPolicyIds.add(id);
    }
  }

  Uri buildUri(String path, {Map<String, String>? queryParameters}) {
    var cleanPath = path.startsWith('/') ? path : '/$path';
    if (cleanPath.startsWith('/api/v1/')) {
      cleanPath = cleanPath.substring('/api/v1'.length);
    } else if (cleanPath == '/api/v1') {
      cleanPath = '/';
    }
    final uri = Uri.parse('$baseUrl$cleanPath');
    if (queryParameters == null || queryParameters.isEmpty) {
      return uri;
    }
    return uri.replace(
      queryParameters: <String, String>{
        ...uri.queryParameters,
        ...queryParameters,
      },
    );
  }

  Future<E2eApiResponse> request(
    String method,
    String path, {
    String? accessToken,
    Object? body,
    Map<String, String>? queryParameters,
    Map<String, String>? extraHeaders,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final uri = buildUri(path, queryParameters: queryParameters);
    final req = await _httpClient.openUrl(method.toUpperCase(), uri).timeout(timeout);
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    if (accessToken != null && accessToken.isNotEmpty) {
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
    }
    extraHeaders?.forEach(req.headers.set);

    if (body != null) {
      req.headers.contentType = ContentType.json;
      final encoded = body is String ? body : jsonEncode(body);
      final encodedBytes = utf8.encode(encoded);
      req.contentLength = encodedBytes.length;
      req.add(encodedBytes);
    } else {
      req.contentLength = 0;
    }

    final resp = await req.close().timeout(timeout);
    final bytes = await resp.fold<List<int>>(<int>[], (acc, chunk) => acc..addAll(chunk));
    final respHeaders = <String, List<String>>{};
    resp.headers.forEach((name, values) {
      respHeaders[name] = List<String>.from(values);
    });

    final contentType = resp.headers.contentType?.mimeType ?? '';
    String rawBody = '';
    dynamic parsed;
    if (contentType.contains('json') ||
        contentType.startsWith('text/') ||
        contentType.isEmpty) {
      try {
        rawBody = utf8.decode(bytes);
        if (rawBody.trim().isNotEmpty) {
          parsed = jsonDecode(rawBody);
        }
      } catch (_) {
        parsed = null;
      }
    }

    return E2eApiResponse(
      statusCode: resp.statusCode,
      rawBody: rawBody,
      bodyBytes: bytes,
      json: parsed,
      headers: respHeaders,
    );
  }

  Future<E2eApiResponse> uploadMultipart(
    String path, {
    required String accessToken,
    required String fileField,
    required List<int> fileBytes,
    required String filename,
    String mimeType = 'application/octet-stream',
    Map<String, String>? fields,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final uri = buildUri(path);
    final boundary = '----CareIdE2eBoundary${DateTime.now().microsecondsSinceEpoch}';
    final req = await _httpClient.postUrl(uri).timeout(timeout);
    req.headers.set(
      HttpHeaders.contentTypeHeader,
      'multipart/form-data; boundary=$boundary',
    );
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    if (accessToken.isNotEmpty) {
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
    }

    final payload = <int>[];
    if (fields != null) {
      for (final entry in fields.entries) {
        payload.addAll(utf8.encode('--$boundary\r\n'));
        payload.addAll(
          utf8.encode('Content-Disposition: form-data; name="${entry.key}"\r\n\r\n'),
        );
        payload.addAll(utf8.encode('${entry.value}\r\n'));
      }
    }
    payload.addAll(utf8.encode('--$boundary\r\n'));
    payload.addAll(
      utf8.encode(
        'Content-Disposition: form-data; name="$fileField"; filename="$filename"\r\n',
      ),
    );
    payload.addAll(utf8.encode('Content-Type: $mimeType\r\n\r\n'));
    payload.addAll(fileBytes);
    payload.addAll(utf8.encode('\r\n--$boundary--\r\n'));

    req.contentLength = payload.length;
    req.add(payload);

    final resp = await req.close().timeout(timeout);
    final bytes = await resp.fold<List<int>>(<int>[], (acc, chunk) => acc..addAll(chunk));
    final respHeaders = <String, List<String>>{};
    resp.headers.forEach((name, values) {
      respHeaders[name] = List<String>.from(values);
    });

    final rawBody = utf8.decode(bytes, allowMalformed: true);
    dynamic parsed;
    if (rawBody.trim().isNotEmpty) {
      try {
        parsed = jsonDecode(rawBody);
      } catch (_) {
        parsed = null;
      }
    }

    return E2eApiResponse(
      statusCode: resp.statusCode,
      rawBody: rawBody,
      bodyBytes: bytes,
      json: parsed,
      headers: respHeaders,
    );
  }

  // --- Health & Readiness ---

  Future<E2eApiResponse> health({Duration timeout = const Duration(seconds: 5)}) =>
      request('GET', '/health', timeout: timeout);

  Future<E2eApiResponse> ready({Duration timeout = const Duration(seconds: 5)}) =>
      request('GET', '/ready', timeout: timeout);

  Future<bool> isBackendReachable({Duration timeout = const Duration(seconds: 2)}) async {
    try {
      final res = await health(timeout: timeout);
      return res.is2xx;
    } catch (_) {
      return false;
    }
  }

  // --- Auth & Test-Support SMS Inbox ---

  Future<E2eApiResponse> requestOtp(String phone, {String role = 'PATIENT'}) =>
      request(
        'POST',
        '/auth/otp/request',
        body: <String, dynamic>{'phone': phone, 'role': role},
      );

  Future<E2eApiResponse> fetchLatestSmsOtp(String phone) => request(
        'GET',
        '/test-support/sms-inbox/latest',
        queryParameters: <String, String>{'phone': phone},
      );

  Future<E2eApiResponse> verifyOtp({
    required String challengeId,
    required String otpCode,
    String? phone,
    String role = 'PATIENT',
  }) =>
      request(
        'POST',
        '/auth/otp/verify',
        body: <String, dynamic>{
          'challengeId': challengeId,
          'otpCode': otpCode,
          'phone': ?phone,
          'role': role,
        },
      );

  Future<E2eApiResponse> refreshToken(String refreshToken) => request(
        'POST',
        '/auth/token/refresh',
        body: <String, dynamic>{'refreshToken': refreshToken},
      );

  Future<E2eApiResponse> logout(String accessToken, {String? refreshToken}) =>
      request(
        'POST',
        '/auth/logout',
        accessToken: accessToken,
        body: refreshToken != null ? <String, dynamic>{'refreshToken': refreshToken} : null,
      );

  // --- Patient Registration & Profile ---

  Future<E2eApiResponse> getMyFullProfile(String accessToken) =>
      request('GET', '/patients/me/full', accessToken: accessToken);

  Future<E2eApiResponse> registerPatient(String accessToken) =>
      request('POST', '/patients/register', accessToken: accessToken, body: <String, dynamic>{});

  Future<E2eApiResponse> onboardDemographics(
    String accessToken,
    Map<String, dynamic> demographics,
  ) =>
      request(
        'POST',
        '/patients/onboarding/demographics',
        accessToken: accessToken,
        body: demographics,
      );

  /// Authenticates a synthetic patient via OTP + test-support SMS inbox and ensures
  /// a PatientProfile exists so insurance endpoints succeed.
  Future<E2eAuthenticatedSession> authenticateSyntheticPatient(
    SyntheticPatient patient, {
    bool ensureProfile = true,
  }) async {
    if (!SyntheticData.isValidSyntheticPhone(patient.phone)) {
      throw ArgumentError(
        'Synthetic phone must match /^\\+1\\d{3}555\\d{4}\$/: ${patient.phone}',
      );
    }

    final reqRes = await requestOtp(patient.phone);
    if (!reqRes.is2xx) {
      throw StateError(
        'OTP request failed (${reqRes.statusCode}): ${reqRes.message}',
      );
    }
    final challengeId = reqRes.dataMap?['challengeId']?.toString() ?? '';
    if (challengeId.isEmpty) {
      throw StateError('Missing challengeId in OTP response: ${reqRes.rawBody}');
    }

    final smsRes = await fetchLatestSmsOtp(patient.phone);
    if (!smsRes.is2xx) {
      throw StateError(
        'SMS inbox fetch failed (${smsRes.statusCode}): ${smsRes.message}',
      );
    }
    final otpCode = smsRes.dataMap?['otpCode']?.toString() ?? '';
    if (otpCode.isEmpty) {
      throw StateError('Missing otpCode in SMS inbox response: ${smsRes.rawBody}');
    }

    final verifyRes = await verifyOtp(
      challengeId: challengeId,
      otpCode: otpCode,
      phone: patient.phone,
    );
    if (!verifyRes.is2xx) {
      throw StateError(
        'OTP verify failed (${verifyRes.statusCode}): ${verifyRes.message}',
      );
    }

    final data = verifyRes.dataMap ?? <String, dynamic>{};
    final accessToken = data['accessToken']?.toString() ?? '';
    final refreshToken = data['refreshToken']?.toString() ?? '';
    final user = data['user'] is Map
        ? Map<String, dynamic>.from(data['user'] as Map)
        : <String, dynamic>{};
    final userId = user['id']?.toString() ?? '';
    var patientProfileId = '';
    if (data['patientProfile'] is Map) {
      patientProfileId =
          (data['patientProfile'] as Map)['id']?.toString() ?? '';
    }

    if (ensureProfile) {
      var profileRes = await getMyFullProfile(accessToken);
      if (!profileRes.is2xx || profileRes.dataMap == null) {
        final regRes = await registerPatient(accessToken);
        if (regRes.statusCode != 400) {
          await onboardDemographics(accessToken, patient.toDemographicsPayload());
        }
        profileRes = await getMyFullProfile(accessToken);
      }
      if (profileRes.is2xx && profileRes.dataMap != null) {
        patientProfileId =
            profileRes.dataMap!['id']?.toString() ?? patientProfileId;
      }
    }

    return E2eAuthenticatedSession(
      phone: patient.phone,
      accessToken: accessToken,
      refreshToken: refreshToken,
      userId: userId,
      patientProfileId: patientProfileId,
    );
  }

  // --- Insurance Policies & Cards ---

  Future<E2eApiResponse> listPolicies(String accessToken) =>
      request('GET', '/insurance/policies', accessToken: accessToken);

  Future<E2eApiResponse> createPolicy(
    String accessToken,
    Map<String, dynamic> body,
  ) async {
    final res = await request(
      'POST',
      '/insurance/policies',
      accessToken: accessToken,
      body: body,
    );
    final createdId = res.dataMap?['id']?.toString() ?? '';
    if (res.is2xx && createdId.isNotEmpty) {
      trackCreatedId(createdId);
    }
    return res;
  }

  Future<E2eApiResponse> getPolicy(String accessToken, String id) =>
      request('GET', '/insurance/policies/$id', accessToken: accessToken);

  Future<E2eApiResponse> updatePolicy(
    String accessToken,
    String id,
    Map<String, dynamic> body,
  ) =>
      request(
        'PUT',
        '/insurance/policies/$id',
        accessToken: accessToken,
        body: body,
      );

  Future<E2eApiResponse> deletePolicy(String accessToken, String id) =>
      request('DELETE', '/insurance/policies/$id', accessToken: accessToken);

  Future<E2eApiResponse> listPatientInsuranceCards(
    String accessToken,
    String patientId,
  ) =>
      request(
        'GET',
        '/patients/$patientId/insurance-cards',
        accessToken: accessToken,
      );

  Future<E2eApiResponse> createPatientInsuranceCard(
    String accessToken,
    String patientId,
    Map<String, dynamic> body,
  ) async {
    final res = await request(
      'POST',
      '/patients/$patientId/insurance-cards',
      accessToken: accessToken,
      body: body,
    );
    final createdId = res.dataMap?['id']?.toString() ?? '';
    if (res.is2xx && createdId.isNotEmpty) {
      trackCreatedId(createdId);
    }
    return res;
  }

  Future<E2eApiResponse> getInsuranceCard(String accessToken, String id) =>
      request('GET', '/insurance-cards/$id', accessToken: accessToken);

  Future<E2eApiResponse> updateInsuranceCard(
    String accessToken,
    String id,
    Map<String, dynamic> body,
  ) =>
      request(
        'PUT',
        '/insurance-cards/$id',
        accessToken: accessToken,
        body: body,
      );

  Future<E2eApiResponse> deleteInsuranceCard(String accessToken, String id) =>
      request('DELETE', '/insurance-cards/$id', accessToken: accessToken);

  /// Deletes a policy/card by trying `DELETE /insurance/policies/:id` first and
  /// falling back to `DELETE /insurance-cards/:id` when 404/405 is returned.
  Future<E2eApiResponse> deletePolicyOrCard(String accessToken, String id) async {
    final primary = await deletePolicy(accessToken, id);
    if (primary.is2xx) {
      _trackedPolicyIds.remove(id);
      return primary;
    }
    if (primary.statusCode == 404 || primary.statusCode == 405) {
      final fallback = await deleteInsuranceCard(accessToken, id);
      if (fallback.is2xx) {
        _trackedPolicyIds.remove(id);
      }
      return fallback;
    }
    return primary;
  }

  Future<void> cleanupTracked(String accessToken) async {
    final ids = List<String>.from(_trackedPolicyIds);
    for (final id in ids) {
      try {
        await deletePolicyOrCard(accessToken, id);
      } catch (_) {}
    }
  }

  // --- Attachments & OCR ---

  Future<E2eApiResponse> uploadAttachment(
    String accessToken, {
    required List<int> bytes,
    required String filename,
    required String mimeType,
    String category = 'INSURANCE_DOCUMENT',
  }) =>
      uploadMultipart(
        '/attachments',
        accessToken: accessToken,
        fileField: 'file',
        fileBytes: bytes,
        filename: filename,
        mimeType: mimeType,
        fields: <String, String>{'category': category},
      );

  Future<E2eApiResponse> downloadAttachmentFile(
    String accessToken,
    String filenameOrStorageUrl,
  ) {
    final clean = filenameOrStorageUrl.trim();
    final filename = clean.contains('/') ? clean.split('/').last : clean;
    return request(
      'GET',
      '/attachments/file/$filename',
      accessToken: accessToken,
    );
  }

  Future<E2eApiResponse> scanInsuranceOcr(
    String accessToken, {
    required List<int> bytes,
    required String filename,
    String mimeType = 'image/png',
  }) =>
      uploadMultipart(
        '/insurance/ocr',
        accessToken: accessToken,
        fileField: 'file',
        fileBytes: bytes,
        filename: filename,
        mimeType: mimeType,
      );

  // --- QR Identity ---

  Future<E2eApiResponse> getMyQr(String accessToken) =>
      request('GET', '/qr/me', accessToken: accessToken);

  void close() {
    _httpClient.close(force: true);
  }
}
