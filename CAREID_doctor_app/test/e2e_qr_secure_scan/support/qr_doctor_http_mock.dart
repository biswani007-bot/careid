import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:careid_doctor/core/constants/api_constants.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'qr_doctor_e2e_fixtures.dart';
import 'qr_doctor_env_guard.dart';

/// Recorded HTTP request metadata for Doctor QR E2E assertions.
class RecordedQrHttpRequest {
  final String method;
  final Uri url;
  final Map<String, String> headers;
  final String body;

  RecordedQrHttpRequest({
    required this.method,
    required this.url,
    required this.headers,
    required this.body,
  });
}

/// Deterministic `package:http/testing.dart` `MockClient` simulating the CareID
/// NestJS backend `{ success, statusCode, message, data }` contract for QR
/// verification, patient profile, and patient medical records.
class QrDoctorHttpMock {
  final List<RecordedQrHttpRequest> recordedRequests = [];

  int verifyCallCount = 0;
  int outboundLegacyUrlFetchCount = 0;
  int profileFetchCount = 0;
  int recordsFetchCount = 0;
  Map<String, dynamic>? lastVerifyRequestBody;

  String expectedDoctorBearerToken = 'e2e-doctor-jwt-token';
  bool doctorAccountAuthorized = true;

  /// Controls whether Patient A / B clinical records are accessible (200 vs 403).
  final Map<String, bool> recordAccessByPatientId = {
    QrDoctorE2eFixtures.patientAId: true,
    QrDoctorE2eFixtures.patientBId: true,
  };

  /// Controls whether verify itself returns CLINICAL_ACCESS_DENIED (403).
  bool injectClinicalAccessDeniedOnVerify = false;

  /// Transient/auth overrides for the next `POST /api/v1/qr/verify` call.
  int? injectVerifyHttpStatus;
  String? injectVerifyErrorCode;
  bool injectVerifySocketException = false;
  bool injectVerifyTimeoutException = false;
  Duration? verifyDelay;

  /// When true, `patientAToken` is rejected as ROTATED and `patientARotatedToken`
  /// resolves to Patient A.
  bool patientAQrRotated = false;

  /// Clears transient error injections on verify.
  void clearVerifyErrorInjections() {
    injectVerifyHttpStatus = null;
    injectVerifyErrorCode = null;
    injectVerifySocketException = false;
    injectVerifyTimeoutException = false;
    injectClinicalAccessDeniedOnVerify = false;
    verifyDelay = null;
  }

  /// Creates the `MockClient` instance for HTTP execution after verifying
  /// the configured API base URL is local and non-production.
  http.Client createClient() {
    QrDoctorEnvGuard.assertSafeApiBaseUrl(ApiConstants.baseUrl);
    return MockClient((http.Request request) async {
      recordedRequests.add(
        RecordedQrHttpRequest(
          method: request.method.toUpperCase(),
          url: request.url,
          headers: Map<String, String>.from(request.headers),
          body: request.body,
        ),
      );
      return _dispatch(request);
    });
  }

  bool _isAllowedBackendApiUri(Uri uri) {
    final path = uri.path;
    // Any outbound fetch to a legacy `/q/...` path or non-CareID-API host
    // violates R2/R4 no-outbound-fetch invariant.
    if (path.startsWith('/q') || path.contains('/public/')) {
      return false;
    }
    if (uri.host == 'qr.vnvision.in' ||
        uri.host == '360api.vnvision.in' ||
        uri.host.endsWith('.vnvision.in') ||
        uri.host.endsWith('.careid.in') ||
        uri.host.contains('evil.example')) {
      return false;
    }
    return path.contains('/api/v1/');
  }

  http.Response _envelope(
    int statusCode,
    dynamic data, {
    String message = 'OK',
  }) {
    return http.Response(
      jsonEncode({
        'success': statusCode >= 200 && statusCode < 300,
        'statusCode': statusCode,
        'message': message,
        'data': data,
        'meta': {'timestamp': '2026-12-03T21:00:00.000Z'},
      }),
      statusCode,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }

  http.Response _errorEnvelope(
    int statusCode, {
    required String errorCode,
    required String message,
    required String path,
    String errorLabel = 'Error',
  }) {
    return http.Response(
      jsonEncode({
        'success': false,
        'statusCode': statusCode,
        'error': errorLabel,
        'errorCode': errorCode,
        'message': message,
        'meta': {
          'timestamp': '2026-12-03T21:00:00.000Z',
          'path': path,
        },
      }),
      statusCode,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }

  Future<http.Response> _dispatch(http.Request req) async {
    final path = req.url.path;
    final method = req.method.toUpperCase();

    if (!_isAllowedBackendApiUri(req.url)) {
      outboundLegacyUrlFetchCount++;
      return _errorEnvelope(
        403,
        errorCode: 'FORBIDDEN_OUTBOUND_FETCH',
        message: 'Outbound fetch to scanned URL is forbidden.',
        path: path,
      );
    }

    // Auth check on all protected endpoints.
    final authHeader =
        req.headers['Authorization'] ?? req.headers['authorization'] ?? '';
    if (authHeader != 'Bearer $expectedDoctorBearerToken') {
      return _errorEnvelope(
        401,
        errorCode: 'DOCTOR_SESSION_EXPIRED',
        message: 'Doctor authentication token is missing or expired.',
        path: path,
        errorLabel: 'Unauthorized',
      );
    }

    if (!doctorAccountAuthorized) {
      return _errorEnvelope(
        403,
        errorCode: 'DOCTOR_UNAUTHORIZED',
        message: 'Doctor account is not authorized for clinical QR verification.',
        path: path,
        errorLabel: 'Forbidden',
      );
    }

    // -----------------------------------------------------------------------
    // POST /api/v1/qr/verify
    // -----------------------------------------------------------------------
    if (method == 'POST' && path.endsWith('/qr/verify')) {
      verifyCallCount++;

      if (verifyDelay != null) {
        await Future<void>.delayed(verifyDelay!);
      }
      if (injectVerifySocketException) {
        throw const SocketException('Connection refused by backend');
      }
      if (injectVerifyTimeoutException) {
        throw TimeoutException('Verification request timed out');
      }
      if (injectClinicalAccessDeniedOnVerify) {
        return _errorEnvelope(
          403,
          errorCode: 'CLINICAL_ACCESS_DENIED',
          message: 'Clinical consent denied for this patient.',
          path: path,
          errorLabel: 'Forbidden',
        );
      }
      if (injectVerifyHttpStatus != null) {
        final code = injectVerifyHttpStatus!;
        return _errorEnvelope(
          code,
          errorCode: injectVerifyErrorCode ??
              (code == 408
                  ? 'NETWORK_TIMEOUT'
                  : code == 503
                      ? 'BACKEND_UNAVAILABLE'
                      : code == 401
                          ? 'DOCTOR_SESSION_EXPIRED'
                          : code == 403
                              ? 'DOCTOR_UNAUTHORIZED'
                              : 'INTERNAL_SERVER_ERROR'),
          message: code == 408
              ? 'Verification request timed out.'
              : code == 503
                  ? 'Backend verification service unavailable.'
                  : 'Unexpected server error during verification.',
          path: path,
        );
      }

      final bodyMap = req.body.isNotEmpty
          ? jsonDecode(req.body) as Map<String, dynamic>
          : <String, dynamic>{};
      lastVerifyRequestBody = bodyMap;
      final token = (bodyMap['token'] ?? '').toString().trim();

      if (token == QrDoctorE2eFixtures.expiredToken) {
        return http.Response(
          jsonEncode(
            QrDoctorE2eFixtures.errorEnvelopeForKind(
              QrDoctorErrorKind.qrExpired,
            ),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (token == QrDoctorE2eFixtures.revokedToken) {
        return http.Response(
          jsonEncode(
            QrDoctorE2eFixtures.errorEnvelopeForKind(
              QrDoctorErrorKind.qrRevoked,
            ),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (token == QrDoctorE2eFixtures.rotatedToken ||
          (patientAQrRotated && token == QrDoctorE2eFixtures.patientAToken)) {
        return _envelope(200, {
          'isValid': false,
          'status': 'ROTATED',
          'errorCode': 'QR_ROTATED',
          'failureReason': 'This QR code was replaced by a newer QR code.',
          'entityType': 'PATIENT_IDENTITY',
          'entityId': '',
        });
      }
      if (token == QrDoctorE2eFixtures.sharingDisabledToken) {
        return _envelope(200, {
          'isValid': false,
          'status': 'DISABLED',
          'errorCode': 'QR_SHARING_DISABLED',
          'failureReason': 'Patient has disabled QR sharing.',
          'entityType': 'PATIENT_IDENTITY',
          'entityId': '',
        });
      }
      if (token == QrDoctorE2eFixtures.malformedBackendToken) {
        return _envelope(200, {
          'isValid': false,
          'status': 'MALFORMED',
          'errorCode': 'QR_MALFORMED',
          'failureReason': 'Malformed QR token payload.',
          'entityType': 'UNKNOWN',
          'entityId': '',
        });
      }
      if (token == QrDoctorE2eFixtures.unsupportedBackendToken) {
        return _envelope(200, {
          'isValid': false,
          'status': 'UNSUPPORTED_FORMAT',
          'errorCode': 'QR_UNSUPPORTED_FORMAT',
          'failureReason': 'Unsupported QR payload format.',
          'entityType': 'UNKNOWN',
          'entityId': '',
        });
      }
      if (token == QrDoctorE2eFixtures.invalidBackendToken) {
        return http.Response(
          jsonEncode(
            QrDoctorE2eFixtures.errorEnvelopeForKind(
              QrDoctorErrorKind.qrInvalidOrUnsupported,
            ),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }

      // Valid Patient A tokens (including rotated replacement token and boundary tokens)
      if (token == QrDoctorE2eFixtures.patientAToken ||
          token == QrDoctorE2eFixtures.patientARotatedToken ||
          token == QrDoctorE2eFixtures.minLengthValidToken ||
          token == QrDoctorE2eFixtures.base64Url43Token ||
          token == QrDoctorE2eFixtures.maxLengthValidToken) {
        final hasRec =
            recordAccessByPatientId[QrDoctorE2eFixtures.patientAId] ?? true;
        return _envelope(
          200,
          QrDoctorE2eFixtures.patientAVerifyData(
            hasRecordAccess: hasRec,
            consentStatus: hasRec ? 'GRANTED' : 'RESTRICTED',
          ),
        );
      }

      // Valid Patient B token
      if (token == QrDoctorE2eFixtures.patientBToken) {
        final hasRec =
            recordAccessByPatientId[QrDoctorE2eFixtures.patientBId] ?? true;
        return _envelope(
          200,
          QrDoctorE2eFixtures.patientBVerifyData(
            hasRecordAccess: hasRec,
            consentStatus: hasRec ? 'GRANTED' : 'RESTRICTED',
          ),
        );
      }

      return http.Response(
        jsonEncode(
          QrDoctorE2eFixtures.errorEnvelopeForKind(
            QrDoctorErrorKind.qrInvalidOrUnsupported,
          ),
        ),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }

    // -----------------------------------------------------------------------
    // GET /api/v1/doctors/patients/:id/medical-records
    // -----------------------------------------------------------------------
    final recMatch = RegExp(
      r'/doctors/patients/([^/]+)/medical-records$',
    ).firstMatch(path);
    if (method == 'GET' && recMatch != null) {
      recordsFetchCount++;
      final pid = recMatch.group(1)!;
      final allowed = recordAccessByPatientId[pid] ?? false;
      if (!allowed) {
        return _errorEnvelope(
          403,
          errorCode: 'CLINICAL_ACCESS_DENIED',
          message:
              'Explicit patient consent is required to view clinical records.',
          path: path,
          errorLabel: 'Forbidden',
        );
      }
      if (pid == QrDoctorE2eFixtures.patientAId) {
        return _envelope(200, QrDoctorE2eFixtures.patientARecords());
      }
      if (pid == QrDoctorE2eFixtures.patientBId) {
        return _envelope(200, QrDoctorE2eFixtures.patientBRecords());
      }
      return _errorEnvelope(
        404,
        errorCode: 'PATIENT_NOT_FOUND',
        message: 'Patient not found',
        path: path,
      );
    }

    // -----------------------------------------------------------------------
    // GET /api/v1/doctors/patients/:id
    // -----------------------------------------------------------------------
    final patMatch = RegExp(r'/doctors/patients/([^/]+)$').firstMatch(path);
    if (method == 'GET' && patMatch != null) {
      profileFetchCount++;
      final pid = patMatch.group(1)!;
      if (pid == QrDoctorE2eFixtures.patientAId) {
        return _envelope(200, QrDoctorE2eFixtures.patientAProfileMap());
      }
      if (pid == QrDoctorE2eFixtures.patientBId) {
        return _envelope(200, QrDoctorE2eFixtures.patientBProfileMap());
      }
      return _errorEnvelope(
        404,
        errorCode: 'PATIENT_NOT_FOUND',
        message: 'Patient not found',
        path: path,
      );
    }

    // Support profile ancillary sub-endpoints gracefully for real PatientProfileScreen
    if (method == 'GET' &&
        (path.contains('/vitals') ||
            path.contains('/prescriptions') ||
            path.contains('/timeline') ||
            path.contains('/insurance-cards'))) {
      return _envelope(200, []);
    }

    return _errorEnvelope(
      404,
      errorCode: 'NOT_FOUND',
      message: 'Unhandled mock route: $method $path',
      path: path,
    );
  }
}
