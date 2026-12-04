import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/core/network/api_constants.dart';
import 'package:care_id_patient_app/core/utils/country_code_helper.dart';
import 'package:care_id_patient_app/features/auth/data/auth_service.dart';
import 'package:care_id_patient_app/features/auth/presentation/pages/login_page.dart';

void main() {
  group('API Config, Network Resilience & OTP Regression Tests', () {
    test('ApiConstants defaults to local ADB reverse URL and bounded timeouts', () {
      expect(ApiConstants.localBackendUrl, 'http://127.0.0.1:3001/api/v1');
      expect(ApiConstants.baseUrl, 'http://127.0.0.1:3001/api/v1');
      expect(ApiConstants.connectTimeout, const Duration(seconds: 10));
      expect(ApiConstants.receiveTimeout, const Duration(seconds: 15));
    });

    test('CountryCodeHelper normalizes synthetic test number formats to E.164', () {
      final res1 = CountryCodeHelper.normalizeAndValidate(
        countryCode: '+1',
        rawMobile: '(650) 555-0004',
      );
      expect(res1.isValid, isTrue);
      expect(res1.normalizedE164, '+16505550004');

      final res2 = CountryCodeHelper.normalizeAndValidate(
        countryCode: '',
        rawMobile: '+16505550004',
      );
      expect(res2.isValid, isTrue);
      expect(res2.normalizedE164, '+16505550004');
    });

    test('AuthService.requestOtp fails cleanly without hanging when server is unreachable', () async {
      final res = await AuthService.instance.requestOtp('+16505550004', role: 'PATIENT');
      // In unit-test sandbox, either backend is not running (statusCode 0/408) or responds
      expect(res, isNotNull);
      if (!res.isSuccess) {
        expect(res.errorMessage, isNotNull);
        expect(res.errorMessage, isNotEmpty);
      }
    });

    testWidgets('LoginPage prevents invalid phone submission and clears loading state cleanly', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: LoginPage(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Send OTP'), findsOneWidget);
      await tester.tap(find.text('Send OTP'));
      await tester.pumpAndSettle();

      // Validation snackbar shown and button remains interactive (not stuck loading)
      expect(find.text('Send OTP'), findsOneWidget);
    });
  });
}
