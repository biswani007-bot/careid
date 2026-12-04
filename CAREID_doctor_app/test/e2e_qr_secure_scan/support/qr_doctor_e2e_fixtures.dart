import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Granular R4 error categories for Doctor QR verification.
enum QrDoctorErrorKind {
  qrExpired,
  qrRevoked,
  qrInvalidOrUnsupported,
  doctorSessionExpired,
  doctorUnauthorized,
  clinicalAccessDenied,
  backendUnavailable,
  networkTimeout,
  unexpectedServerError,
}

/// Synthetic opaque-box fixtures, allowlists, rejected inputs, and forbidden
/// prototype values for Doctor App QR Secure Scan E2E tests.
class QrDoctorE2eFixtures {
  // =========================================================================
  // Canonical Tokens & Payloads
  // =========================================================================

  static const String patientAToken =
      'PatA_OpaqueToken_AbCdEfGhIjKlMnOpQrStUvWxYz012345';
  static const String patientBToken =
      'PatB_OpaqueToken_ZyXwVuTsRqPoNmLkJiHgFeDcBa987654';
  static const String patientARotatedToken =
      'PatA_RotatedToken_New0123456789AbCdEfGhIjKlMnOp';

  static const String patientACanonicalQr = 'CAREID-QR-V1:$patientAToken';
  static const String patientBCanonicalQr = 'CAREID-QR-V1:$patientBToken';
  static const String patientARotatedCanonicalQr =
      'CAREID-QR-V1:$patientARotatedToken';

  // Boundary valid tokens (16-char min, 43-char base64url, 128-char max)
  static const String minLengthValidToken = 'AbCdEfGhIjKlMnOp'; // 16 chars
  static const String base64Url43Token =
      'dGhpcy1pc19hLTQzLWNoYXItYmFzZTY0dXJsX3Rva2U'; // 43 chars
  static final String maxLengthValidToken = List.filled(128, 'A').join();

  static const String minLengthCanonicalQr =
      'CAREID-QR-V1:$minLengthValidToken';
  static const String base64Url43CanonicalQr =
      'CAREID-QR-V1:$base64Url43Token';
  static final String maxLengthCanonicalQr =
      'CAREID-QR-V1:$maxLengthValidToken';

  // =========================================================================
  // Allowlisted Legacy Migration Origins (6 CareID origins)
  // =========================================================================

  static const List<String> allowlistedLegacyOrigins = [
    'https://qr.vnvision.in',
    'https://360api.vnvision.in',
    'http://localhost:3001',
    'http://127.0.0.1:3001',
    'http://10.0.2.2:3001',
    'http://192.168.10.110:3001',
  ];

  static String legacyPathUrl(String origin, String token) => '$origin/q/$token';

  static String legacyQueryUrl(String origin, String token) =>
      '$origin/q?token=$token';

  // =========================================================================
  // Explicitly Rejected Payloads
  // =========================================================================

  static const List<String> rejectedArbitraryUrls = [
    'https://evil.example/q/abc',
    'https://phishing.careid.fake/q/$patientAToken',
    'http://localhost:3002/q/$patientAToken', // Wrong port
    'http://192.168.10.111:3001/q/$patientAToken', // Non-allowlisted IP
    'ftp://qr.vnvision.in/q/$patientAToken', // Disallowed scheme
    'https://qr.vnvision.in/public/$patientAToken', // Disallowed path
    'https://qr.vnvision.in/q/', // Missing token
  ];

  static const List<String> rejectedCardNumbers = [
    'HC-8821-9901',
    'HV360-123456',
    'CID-991022',
    'PT-CAREID-00042',
  ];

  static const List<String> rejectedRawIdentifiers = [
    '550e8400-e29b-41d4-a716-446655440000',
    'pat-e2e-a-001',
  ];

  static final List<String> rejectedJsonPatientIdPayloads = [
    jsonEncode({
      'patientId': 'pat-e2e-b-002',
      'name': 'Spoofed Patient',
    }),
    jsonEncode({
      'v': '1.0',
      'patientId': 'pat-e2e-b-002',
      'token': '',
    }),
    jsonEncode({
      'v': '1.0',
      'type': 'CAREID_HEALTH_CARD',
      'cardNumber': 'HC-8821-9901',
      'patientId': 'pat-e2e-a-001',
    }),
  ];

  static final List<String> rejectedMalformedPayloads = [
    '',
    '   \t\n  ',
    'CAREID-QR-V1:',
    'CAREID-QR-V1:short_15_chars_', // 15 chars (< 16 min)
    'CAREID-QR-V1:${List.filled(129, 'A').join()}', // 129 chars (> 128 max)
    'CAREID-QR-V1:invalid!char\$token123',
    'CAREID-QR-V2:$patientAToken',
    hardcodedPrototypeTrigger,
  ];

  static const String hardcodedPrototypeTrigger = 'HVQR-9596203EE8FF1D57';

  // =========================================================================
  // Error Tokens & Error Payloads (9 Distinct Error States)
  // =========================================================================

  static const String expiredToken = 'Expired_Token_0123456789AbCdEfGh';
  static const String revokedToken = 'Revoked_Token_0123456789AbCdEfGh';
  static const String rotatedToken = 'Rotated_Token_0123456789AbCdEfGh';
  static const String sharingDisabledToken =
      'Disabled_Token_0123456789AbCdEfG';
  static const String invalidBackendToken =
      'Invalid_Backend_Token_0123456789';
  static const String malformedBackendToken =
      'Malformed_Backend_Token_01234567';
  static const String unsupportedBackendToken =
      'Unsupported_Backend_Token_012345';

  static const String expiredCanonicalQr = 'CAREID-QR-V1:$expiredToken';
  static const String revokedCanonicalQr = 'CAREID-QR-V1:$revokedToken';
  static const String rotatedCanonicalQr = 'CAREID-QR-V1:$rotatedToken';
  static const String sharingDisabledCanonicalQr =
      'CAREID-QR-V1:$sharingDisabledToken';
  static const String invalidBackendCanonicalQr =
      'CAREID-QR-V1:$invalidBackendToken';

  static Map<String, dynamic> errorEnvelopeForKind(
    QrDoctorErrorKind kind, {
    String path = '/api/v1/qr/verify',
  }) {
    switch (kind) {
      case QrDoctorErrorKind.qrExpired:
        return {
          'success': true,
          'statusCode': 200,
          'message': 'QR verification failed',
          'data': {
            'isValid': false,
            'status': 'EXPIRED',
            'errorCode': 'QR_EXPIRED',
            'failureReason': 'This patient QR code has expired.',
            'entityType': 'PATIENT_IDENTITY',
            'entityId': '',
          },
        };
      case QrDoctorErrorKind.qrRevoked:
        return {
          'success': true,
          'statusCode': 200,
          'message': 'QR verification failed',
          'data': {
            'isValid': false,
            'status': 'REVOKED',
            'errorCode': 'QR_REVOKED',
            'failureReason': 'This patient QR code was revoked by the patient.',
            'entityType': 'PATIENT_IDENTITY',
            'entityId': '',
          },
        };
      case QrDoctorErrorKind.qrInvalidOrUnsupported:
        return {
          'success': true,
          'statusCode': 200,
          'message': 'QR verification failed',
          'data': {
            'isValid': false,
            'status': 'INVALID',
            'errorCode': 'QR_INVALID',
            'failureReason': 'QR payload is invalid or unsupported.',
            'entityType': 'UNKNOWN',
            'entityId': '',
          },
        };
      case QrDoctorErrorKind.doctorSessionExpired:
        return {
          'success': false,
          'statusCode': 401,
          'error': 'Unauthorized',
          'errorCode': 'DOCTOR_SESSION_EXPIRED',
          'message': 'Doctor authentication token has expired.',
          'meta': {'path': path},
        };
      case QrDoctorErrorKind.doctorUnauthorized:
        return {
          'success': false,
          'statusCode': 403,
          'error': 'Forbidden',
          'errorCode': 'DOCTOR_UNAUTHORIZED',
          'message': 'Doctor account is not verified or authorized to scan.',
          'meta': {'path': path},
        };
      case QrDoctorErrorKind.clinicalAccessDenied:
        return {
          'success': false,
          'statusCode': 403,
          'error': 'Forbidden',
          'errorCode': 'CLINICAL_ACCESS_DENIED',
          'message': 'Patient consent is required to access clinical records.',
          'meta': {'path': path},
        };
      case QrDoctorErrorKind.backendUnavailable:
        return {
          'success': false,
          'statusCode': 503,
          'error': 'Service Unavailable',
          'errorCode': 'BACKEND_UNAVAILABLE',
          'message': 'CareID verification service is temporarily unavailable.',
          'meta': {'path': path},
        };
      case QrDoctorErrorKind.networkTimeout:
        return {
          'success': false,
          'statusCode': 408,
          'error': 'Request Timeout',
          'errorCode': 'NETWORK_TIMEOUT',
          'message': 'Verification request timed out. Please retry.',
          'meta': {'path': path},
        };
      case QrDoctorErrorKind.unexpectedServerError:
        return {
          'success': false,
          'statusCode': 500,
          'error': 'Internal Server Error',
          'errorCode': 'INTERNAL_SERVER_ERROR',
          'message': 'An unexpected server error occurred during verification.',
          'meta': {'path': path},
        };
    }
  }

  // =========================================================================
  // Synthetic Patient A, Patient B & Doctor Fixtures (+16505559xxx isolated)
  // =========================================================================

  static const String doctorPhone = '+16505559201';
  static const String patientAPhone = '+16505559101';
  static const String patientBPhone = '+16505559102';

  static const String patientAId = 'pat-e2e-a-001';
  static const String patientBId = 'pat-e2e-b-002';

  static Map<String, dynamic> patientAVerifyData({
    bool hasRecordAccess = true,
    bool hasProfileAccess = true,
    String consentStatus = 'GRANTED',
  }) {
    return {
      'isValid': true,
      'status': 'ACTIVE',
      'errorCode': null,
      'failureReason': null,
      'entityType': 'PATIENT_IDENTITY',
      'entityId': patientAId,
      'ownerId': patientAId,
      'scannedAt': '2026-12-03T21:00:00.000Z',
      'patient': patientAProfileMap(),
      'clinicalAccess': {
        'hasRecordAccess': hasRecordAccess,
        'hasProfileAccess': hasProfileAccess,
        'accessSource': hasRecordAccess ? 'PATIENT_CONSENT' : 'QR_SCAN_ONLY',
        'consentStatus': consentStatus,
        'reason': hasRecordAccess
            ? null
            : 'Explicit clinical consent required for medical records.',
      },
    };
  }

  static Map<String, dynamic> patientBVerifyData({
    bool hasRecordAccess = true,
    bool hasProfileAccess = true,
    String consentStatus = 'GRANTED',
  }) {
    return {
      'isValid': true,
      'status': 'ACTIVE',
      'errorCode': null,
      'failureReason': null,
      'entityType': 'PATIENT_IDENTITY',
      'entityId': patientBId,
      'ownerId': patientBId,
      'scannedAt': '2026-12-03T21:05:00.000Z',
      'patient': patientBProfileMap(),
      'clinicalAccess': {
        'hasRecordAccess': hasRecordAccess,
        'hasProfileAccess': hasProfileAccess,
        'accessSource': hasRecordAccess ? 'PATIENT_CONSENT' : 'QR_SCAN_ONLY',
        'consentStatus': consentStatus,
        'reason': hasRecordAccess
            ? null
            : 'Explicit clinical consent required for medical records.',
      },
    };
  }

  static Map<String, dynamic> patientAProfileMap() {
    return {
      'id': patientAId,
      'patientNumber': 'PT-E2E-A101',
      'firstName': 'Aarav',
      'lastName': 'Mehta',
      'fullName': 'Aarav Mehta',
      'dateOfBirth': '1992-04-12',
      'age': 34,
      'gender': 'Male',
      'bloodGroup': 'O Positive',
      'allergies': ['Sulfa Drugs'],
      'chronicConditions': ['Mild Persistent Asthma'],
      'photoUrl': null,
    };
  }

  static Map<String, dynamic> patientBProfileMap() {
    return {
      'id': patientBId,
      'patientNumber': 'PT-E2E-B202',
      'firstName': 'Priya',
      'lastName': 'Nair',
      'fullName': 'Priya Nair',
      'dateOfBirth': '1997-08-24',
      'age': 29,
      'gender': 'Female',
      'bloodGroup': 'AB Positive',
      'allergies': ['Shellfish'],
      'chronicConditions': ['Subclinical Hypothyroidism'],
      'photoUrl': null,
    };
  }

  static List<Map<String, dynamic>> patientARecords() {
    return [
      {
        'id': 'rec-a-001',
        'patientProfileId': patientAId,
        'title': 'Pulmonary Spirometry Panel - Aarav',
        'category': 'Lab Reports',
        'recordType': 'LAB',
        'createdAt': '2026-11-10T09:30:00.000Z',
        'chiefComplaint': 'Seasonal wheezing follow-up',
        'status': 'FINAL',
      },
      {
        'id': 'rec-a-002',
        'patientProfileId': patientAId,
        'title': 'Asthma Action Plan - Aarav',
        'category': 'Medical',
        'recordType': 'CLINICAL',
        'createdAt': '2026-11-18T14:15:00.000Z',
        'chiefComplaint': 'Inhaler step-down review',
        'status': 'FINAL',
      },
    ];
  }

  static List<Map<String, dynamic>> patientBRecords() {
    return [
      {
        'id': 'rec-b-001',
        'patientProfileId': patientBId,
        'title': 'Thyroid TSH & Free T4 Assay - Priya',
        'category': 'Lab Reports',
        'recordType': 'LAB',
        'createdAt': '2026-11-20T11:00:00.000Z',
        'chiefComplaint': 'Annual endocrine panel',
        'status': 'FINAL',
      },
      {
        'id': 'rec-b-002',
        'patientProfileId': patientBId,
        'title': 'Endocrinology Consult Note - Priya',
        'category': 'Clinical Notes',
        'recordType': 'CLINICAL',
        'createdAt': '2026-11-25T16:45:00.000Z',
        'chiefComplaint': 'Levothyroxine titration',
        'status': 'FINAL',
      },
    ];
  }

  // =========================================================================
  // Forbidden Prototype Strings & Assets
  // =========================================================================

  static const List<String> forbiddenPrototypeNames = [
    'Marcus Doe',
    'Eleanor Vance',
    'Eleanor Thompson',
  ];

  static const List<String> forbiddenPrototypeStrings = [
    ...forbiddenPrototypeNames,
    hardcodedPrototypeTrigger,
    '8821-990-212',
    'CR-8829-4410-X',
  ];

  static void expectZeroForbiddenPrototypeValues(WidgetTester tester) {
    final textWidgets = tester.widgetList<Text>(find.byType(Text));
    final editableWidgets =
        tester.widgetList<EditableText>(find.byType(EditableText));
    final richTexts = tester.widgetList<RichText>(find.byType(RichText));

    final collected = <String>[
      for (final t in textWidgets) t.data ?? '',
      for (final e in editableWidgets) e.controller.text,
      for (final r in richTexts) r.text.toPlainText(),
    ];
    final joined = collected.join('\n');

    for (final forbidden in forbiddenPrototypeStrings) {
      expect(
        joined.contains(forbidden),
        isFalse,
        reason:
            'Found forbidden prototype value "$forbidden" in Doctor App widget tree.',
      );
    }
  }
}
