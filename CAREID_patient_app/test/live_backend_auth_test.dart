import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:care_id_patient_app/core/network/api_constants.dart';

class _RealHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context);
  }
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _RealHttpOverrides();
  });

  group('Live Integration Backend Authentication on Port 3001', () {
    test('ApiConstants defaults to port 3001', () {
      expect(ApiConstants.baseUrl, equals('http://127.0.0.1:3001/api/v1'));
      expect(ApiConstants.baseUrl, isNot(contains(':3000')));
    });

    test('Live Health and Patient OTP challenge lifecycle on port 3001', () async {
      // 1. Health check
      final healthUri = Uri.parse('http://127.0.0.1:3001/api/v1/health');
      final healthRes = await http.get(healthUri);
      expect(healthRes.statusCode, equals(200),
          reason: 'Integration backend on port 3001 must be healthy');

      // 2. Request OTP for synthetic patient
      final otpReqUri = Uri.parse('http://127.0.0.1:3001/api/v1/auth/otp/request');
      final otpRes = await http.post(
        otpReqUri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'phone': '+16505550004',
          'role': 'PATIENT',
        }),
      );
      expect(otpRes.statusCode, isIn([200, 201]),
          reason: 'Patient OTP request to port 3001 must succeed');

      final otpData = jsonDecode(otpRes.body) as Map<String, dynamic>;
      final challengePayload = otpData['data'] is Map<String, dynamic>
          ? otpData['data'] as Map<String, dynamic>
          : otpData;
      expect(challengePayload['challengeId'], isNotNull);
      final challengeId = challengePayload['challengeId'] as String;

      // 3. Retrieve OTP from integration test inbox
      final inboxUri = Uri.parse(
          'http://127.0.0.1:3001/api/v1/test-support/sms-inbox/latest?phone=%2B16505550004');
      final inboxRes = await http.get(inboxUri);
      expect(inboxRes.statusCode, equals(200));
      final inboxData = jsonDecode(inboxRes.body) as Map<String, dynamic>;
      final inboxPayload = inboxData['data'] is Map<String, dynamic>
          ? inboxData['data'] as Map<String, dynamic>
          : inboxData;
      final otpCode = inboxPayload['otpCode'] as String;
      expect(otpCode.length, equals(6));

      // 4. Verify OTP and obtain patient session
      final verifyUri = Uri.parse('http://127.0.0.1:3001/api/v1/auth/otp/verify');
      final verifyRes = await http.post(
        verifyUri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'phone': '+16505550004',
          'challengeId': challengeId,
          'otpCode': otpCode,
          'role': 'PATIENT',
        }),
      );
      expect(verifyRes.statusCode, isIn([200, 201]));
      final authData = jsonDecode(verifyRes.body) as Map<String, dynamic>;
      final authPayload = authData['data'] is Map<String, dynamic>
          ? authData['data'] as Map<String, dynamic>
          : authData;
      expect(authPayload['accessToken'], isNotNull);
      expect(
        authPayload['roles'] != null
            ? (authPayload['roles'] as List).contains('PATIENT')
            : (authPayload['user'] != null && authPayload['user']['role'] == 'PATIENT'),
        isTrue,
        reason: 'User must have PATIENT role',
      );
    });
  });
}
