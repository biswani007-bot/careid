import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/core/network/api_constants.dart';
import 'package:care_id_patient_app/core/utils/country_code_helper.dart';
import 'package:care_id_patient_app/features/auth/presentation/pages/login_page.dart';
import 'package:care_id_patient_app/features/auth/presentation/pages/create_account_page.dart';

void main() {
  group('PA-01 Issue 1: Port Configuration Verification', () {
    test('ApiConstants defaults to port 3001, never port 3000', () {
      expect(ApiConstants.baseUrl, isNot(contains(':3000')));
      expect(ApiConstants.baseUrl, contains(':3001'));
      expect(ApiConstants.baseUrl, equals('http://127.0.0.1:3001/api/v1'));
    });
  });

  group('PA-01 Issue 2: Country Code Customization & Selector', () {
    test('CountryCodeHelper has multiple supported countries including US, IN, UK', () {
      final countries = CountryCodeHelper.supportedCountries;
      expect(countries.any((c) => c.code == '+1' && c.name == 'United States'), isTrue);
      expect(countries.any((c) => c.code == '+91' && c.name == 'India'), isTrue);
      expect(countries.any((c) => c.code == '+44' && c.name == 'United Kingdom'), isTrue);
    });

    testWidgets('LoginPage renders country code prefix and allows tapping', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: LoginPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('+1'), findsOneWidget);
      expect(find.byType(GestureDetector), findsWidgets);
    });
  });

  group('PA-01 Issue 3: Create Account Form Validation & Functionality', () {
    testWidgets('CreateAccountPage validates empty inputs and shows error messages',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: CreateAccountPage()),
        ),
      );
      await tester.pumpAndSettle();

      // Find "Create Account" CTA button
      final createAccountBtn = find.text('Create Account');
      expect(createAccountBtn, findsOneWidget);

      await tester.ensureVisible(createAccountBtn);
      await tester.tap(createAccountBtn);
      await tester.pumpAndSettle();

      // Verify inline validation errors appear
      expect(find.text('Full name is required'), findsOneWidget);
      expect(find.text('Mobile number is required'), findsOneWidget);
      expect(find.text('Email address is required'), findsOneWidget);
      expect(find.text('Password is required'), findsOneWidget);
      expect(find.text('Please confirm your password'), findsOneWidget);
    });

    testWidgets('CreateAccountPage validates password mismatch and invalid email',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: CreateAccountPage()),
        ),
      );
      await tester.pumpAndSettle();

      final textFields = find.byType(TextField);
      expect(textFields, findsNWidgets(5));

      // 0: full name, 1: mobile, 2: email, 3: password, 4: confirm password
      await tester.enterText(textFields.at(0), 'Jane Doe');
      await tester.enterText(textFields.at(1), '6505550004');
      await tester.enterText(textFields.at(2), 'not-an-email');
      await tester.enterText(textFields.at(3), 'Password123!');
      await tester.enterText(textFields.at(4), 'MismatchedPassword');

      final createAccountBtn = find.text('Create Account');
      await tester.ensureVisible(createAccountBtn);
      await tester.tap(createAccountBtn);
      await tester.pumpAndSettle();

      expect(find.text('Enter a valid email address'), findsOneWidget);
      expect(find.text('Passwords do not match'), findsOneWidget);
      expect(find.text('Full name is required'), findsNothing);
    });
  });

  group('PA-01 Issue 4: International Phone Normalization and Masking', () {
    test('CountryCodeHelper correctly normalizes numbers across international formats', () {
      // US (+1)
      final us = CountryCodeHelper.normalizeAndValidate(countryCode: '+1', rawMobile: '6505550001');
      expect(us.isValid, isTrue);
      expect(us.normalizedE164, equals('+16505550001'));

      // UK (+44) with trunk zero 07700900888 -> +447700900888
      final ukZero = CountryCodeHelper.normalizeAndValidate(countryCode: '+44', rawMobile: '07700900888');
      expect(ukZero.isValid, isTrue);
      expect(ukZero.normalizedE164, equals('+447700900888'));

      // UK (+44) without trunk zero
      final ukClean = CountryCodeHelper.normalizeAndValidate(countryCode: '+44', rawMobile: '7700900888');
      expect(ukClean.isValid, isTrue);
      expect(ukClean.normalizedE164, equals('+447700900888'));

      // Australia (+61) with trunk zero 0491570123 -> +61491570123
      final au = CountryCodeHelper.normalizeAndValidate(countryCode: '+61', rawMobile: '0491570123');
      expect(au.isValid, isTrue);
      expect(au.normalizedE164, equals('+61491570123'));

      // India (+91)
      final inPhone = CountryCodeHelper.normalizeAndValidate(countryCode: '+91', rawMobile: '9876543210');
      expect(inPhone.isValid, isTrue);
      expect(inPhone.normalizedE164, equals('+919876543210'));

      // Singapore (+65)
      final sg = CountryCodeHelper.normalizeAndValidate(countryCode: '+65', rawMobile: '85551234');
      expect(sg.isValid, isTrue);
      expect(sg.normalizedE164, equals('+6585551234'));

      // Masking verification
      expect(CountryCodeHelper.formatMaskedPhone('+447700900888'), equals('+44 ••••• ••888'));
      expect(CountryCodeHelper.formatMaskedPhone('+16505550001'), equals('+1 ••••• ••001'));
      expect(CountryCodeHelper.formatMaskedPhone('+61491570123'), equals('+61 ••••• ••123'));
    });
  });
}
