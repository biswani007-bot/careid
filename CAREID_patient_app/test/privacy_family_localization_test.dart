import 'package:care_id_patient_app/core/localization/app_locale_manager.dart';
import 'package:care_id_patient_app/features/auth/presentation/pages/login_page.dart';
import 'package:care_id_patient_app/features/auth/presentation/pages/otp_verification_page.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/member_permissions_sharing_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/payment_options_page.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';
import 'package:care_id_patient_app/features/profile/presentation/pages/security_privacy_controls_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppLocaleManager.instance.setLanguage('EN');
  });

  testWidgets('Task 1: LoginPage and OtpVerificationPage translate all labels in ESP mode', (tester) async {
    await AppLocaleManager.instance.setLanguage('ESP');

    await tester.pumpWidget(
      AppLocaleScope(
        manager: AppLocaleManager.instance,
        child: const MaterialApp(home: LoginPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('¿Necesita ayuda?'), findsOneWidget);
    expect(find.text('Iniciar con biometría'), findsOneWidget);
    expect(find.text('Política de privacidad'), findsOneWidget);
    expect(find.text('Términos de servicio'), findsOneWidget);
    expect(find.text('Cumplimiento'), findsOneWidget);
    expect(find.text('Need help?'), findsNothing);
    expect(find.text('Login with Biometrics'), findsNothing);
    expect(find.text('Privacy Policy'), findsNothing);

    await tester.pumpWidget(
      AppLocaleScope(
        manager: AppLocaleManager.instance,
        child: const MaterialApp(
          home: OtpVerificationPage(phoneNumber: '+15550001234'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bóveda segura'), findsOneWidget);
    expect(find.text('Contacte a nuestro equipo de soporte clínico 24/7.'), findsOneWidget);
    expect(find.text('Secure Vault'), findsNothing);
    expect(find.text('Contact our 24/7 clinical support team.'), findsNothing);
  });

  testWidgets('Task 1, 2 & 8: PaymentOptionsPage removes hardcoded badges/avatar and translates in ESP', (tester) async {
    await AppLocaleManager.instance.setLanguage('ESP');

    await tester.pumpWidget(
      AppLocaleScope(
        manager: AppLocaleManager.instance,
        child: const MaterialApp(home: PaymentOptionsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2 offers ready'), findsNothing);
    expect(find.text('0% APR eligible'), findsNothing);
    expect(find.text('Up to 20% off'), findsNothing);
    expect(find.text('Opciones de pago'), findsAtLeastNWidgets(1));
    expect(find.text('Explorar ofertas de tratamiento'), findsOneWidget);
  });

  testWidgets('Task 3: SecurityPrivacyControlsPage removes Public visibility option', (tester) async {
    await tester.pumpWidget(
      AppLocaleScope(
        manager: AppLocaleManager.instance,
        child: const MaterialApp(home: SecurityPrivacyControlsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Profile Visibility'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Private'), findsOneWidget);
    expect(find.text('Public'), findsNothing);
  });

  testWidgets('Task 9: MemberPermissionsSharingPage prevents header truncation and sanitizes UUID names at 360dp', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      AppLocaleScope(
        manager: AppLocaleManager.instance,
        child: MaterialApp(
          onGenerateRoute: (_) => MaterialPageRoute(
            settings: const RouteSettings(
              arguments: {
                'id': 'fm-test-1',
                'fullName': '[SYNTHETIC RX09 6839812a-3e3c-44a9-8dd2-5929a8cd5374] Missing-data Family C',
                'relationship': 'Sibling',
              },
            ),
            builder: (_) => const MemberPermissionsSharingPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Manage Permissions'), findsOneWidget);
    expect(find.text('Missing-data Family C'), findsOneWidget);
    expect(find.textContaining('6839812a-3e3c-44a9'), findsNothing);
  });
}
