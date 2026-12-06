import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/features/qr_scan/qr_verification_success_screen.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';

void main() {
  const testPatient = Patient(
    id: 'p-aarav',
    name: 'Aarav Mehta',
    age: 34,
    gender: 'Male',
    bloodGroup: 'O Positive',
    careId: 'CARE-A101',
    allergies: [],
    chronicConditions: [],
  );

  const testDependent = Patient(
    id: 'fm-001',
    name: 'Riya Mehta',
    age: 8,
    gender: 'Female',
    bloodGroup: 'A Positive',
    careId: 'CARE-DEP-01',
    clinicalSubjectType: 'FAMILY_MEMBER',
    clinicalSubjectId: 'fm-001',
    familyMemberId: 'fm-001',
    bookingAccountId: 'p-aarav',
    guardianName: 'Aarav Mehta',
    relationship: 'Daughter',
  );

  Widget createTestWidget({dynamic patient}) {
    return MaterialApp(
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case AppRoutes.qrVerificationSuccess:
            return MaterialPageRoute(
              builder: (_) => QrVerificationSuccessScreen(patientArg: patient),
            );
          case AppRoutes.patientProfile:
            final arg = settings.arguments as Patient?;
            return MaterialPageRoute(
              builder: (_) => Scaffold(
                body: Text(
                  'Patient Profile: ${arg?.id} | fm=${arg?.familyMemberId}',
                ),
              ),
            );
          case AppRoutes.medicalRecords:
            final arg = settings.arguments;
            final p = arg is Map ? arg['patient'] as Patient? : arg as Patient?;
            final fm = arg is Map ? arg['familyMemberId'] : p?.familyMemberId;
            return MaterialPageRoute(
              builder: (context) => Scaffold(
                appBar: AppBar(
                  leading: BackButton(
                    onPressed: () => Navigator.of(context).pushReplacementNamed(
                      AppRoutes.qrVerificationSuccess,
                      arguments: p,
                    ),
                  ),
                ),
                body: Text('Medical Records: ${p?.id} | fm=$fm'),
              ),
            );
          case AppRoutes.cameraPermission:
            return MaterialPageRoute(
              builder: (_) => Scaffold(appBar: AppBar(), body: const Text('Camera Permission Screen')),
            );
          case AppRoutes.notificationCenter:
            return MaterialPageRoute(
              builder: (_) => Scaffold(appBar: AppBar(), body: const Text('Notification Center Screen')),
            );
          default:
            return MaterialPageRoute(
              builder: (_) => const Scaffold(body: Text('Fallback')),
            );
        }
      },
      home: QrVerificationSuccessScreen(patientArg: patient),
    );
  }

  testWidgets(
    'QrVerificationSuccessScreen renders verified patient details and dependent badge',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestWidget(patient: testDependent));
      await tester.pumpAndSettle();

      expect(find.text('Patient Verified'), findsOneWidget);
      expect(find.text('Riya Mehta'), findsOneWidget);
      expect(find.text('HV-ID: CARE-DEP-01'), findsOneWidget);
      expect(find.text('FAMILY_MEMBER'), findsOneWidget);
      expect(find.text('Daughter'), findsOneWidget);
      expect(find.text('Booked / Managed by Aarav Mehta'), findsOneWidget);
      expect(find.text('A Positive'), findsOneWidget);
      expect(find.text('8 Years'), findsOneWidget);
      expect(find.text('Open Patient Profile'), findsOneWidget);
      expect(find.text('Scan Another QR'), findsOneWidget);
    },
  );

  testWidgets(
    'QrVerificationSuccessScreen opens 3-action dialog and preserves familyMemberId for Profile & Records',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestWidget(patient: testDependent));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Open Patient Profile'));
      await tester.tap(find.text('Open Patient Profile'));
      await tester.pumpAndSettle();

      expect(find.text('Patient QR Scanned Successfully'), findsOneWidget);
      expect(find.text('View Patient Profile'), findsOneWidget);
      expect(find.text('View Patient Records'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);

      await tester.tap(find.text('View Patient Records'));
      await tester.pumpAndSettle();
      expect(find.text('Medical Records: fm-001 | fm=fm-001'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Open Patient Profile'));
      await tester.tap(find.text('Open Patient Profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View Patient Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Patient Profile: fm-001 | fm=fm-001'), findsOneWidget);
    },
  );

  testWidgets(
    'QrVerificationSuccessScreen with null arg renders explicit unavailable state without mock patient',
    (WidgetTester tester) async {
      await tester.pumpWidget(createTestWidget(patient: null));
      await tester.pumpAndSettle();

      expect(find.text('Verification Data Unavailable'), findsOneWidget);
      expect(find.text('Eleanor Vance'), findsNothing);
      expect(find.text('Marcus Doe'), findsNothing);
    },
  );

  testWidgets(
    'QrVerificationSuccessScreen navigates to cameraPermission and notificationCenter',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestWidget(patient: testPatient));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.notifications_none_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Notification Center Screen'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Scan Another QR'));
      await tester.tap(find.text('Scan Another QR'));
      await tester.pumpAndSettle();
      expect(find.text('Camera Permission Screen'), findsOneWidget);
    },
  );
}
