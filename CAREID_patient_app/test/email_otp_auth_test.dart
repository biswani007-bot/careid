import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/auth/data/auth_service.dart';
import 'package:care_id_patient_app/features/auth/presentation/pages/login_page.dart';
import 'package:care_id_patient_app/features/auth/presentation/pages/otp_verification_page.dart';

void main() {
  test('AuthService.maskEmail masks email addresses cleanly', () {
    expect(AuthService.maskEmail('biswa@example.com'), 'b***a@example.com');
    expect(AuthService.maskEmail('ab@test.io'), 'a***@test.io');
  });

  testWidgets('LoginPage shows Email Address field for email OTP login', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    await tester.pumpAndSettle();

    expect(find.text('Email Address'), findsOneWidget);
    expect(find.byKey(const Key('login_email_field')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('OtpVerificationPage shows masked email and 5-minute expiry indication', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: (settings) => MaterialPageRoute(
          settings: const RouteSettings(
            arguments: {
              'email': 'patient.test@example.com',
              'purpose': 'LOGIN',
              'challengeId': 'ch-test-1',
            },
          ),
          builder: (_) => const OtpVerificationPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Verify Email'), findsOneWidget);
    expect(find.textContaining('p***t@example.com'), findsOneWidget);
    expect(find.textContaining('5 minutes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
