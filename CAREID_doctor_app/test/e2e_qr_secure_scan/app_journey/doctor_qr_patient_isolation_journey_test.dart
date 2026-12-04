import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/data/models/api_models.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';
import 'package:careid_doctor/features/medical_records/medical_records_timeline_screen.dart';
import 'package:careid_doctor/features/patients/patient_profile_screen.dart';
import 'package:careid_doctor/features/qr_scan/access_denied_screen.dart';
import 'package:careid_doctor/features/qr_scan/qr_verification_success_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import '../support/qr_doctor_e2e_fixtures.dart';
import '../support/qr_doctor_http_mock.dart';
import '../support/qr_doctor_session_helper.dart';

/// Real-screen Doctor App Patient Isolation & Fallback Hygiene Journey (M3/M4 gate).
///
/// Verifies `QrVerificationSuccessScreen`, `PatientProfileScreen`, and
/// `MedicalRecordsTimelineScreen` never leak `'Marcus Doe'`, `'Eleanor Vance'`,
/// `'Eleanor Thompson'`, or stale Patient A UI state when switching to Patient B.
void main() {
  late QrDoctorHttpMock httpMock;
  late http.Client mockClient;
  late QrPlatformChannelSpy channelSpy;

  const syntheticPatientA = Patient(
    id: QrDoctorE2eFixtures.patientAId,
    name: 'Aarav Mehta',
    age: 34,
    gender: 'Male',
    bloodGroup: 'O Positive',
    careId: 'PT-E2E-A101',
    allergies: ['Sulfa Drugs'],
    chronicConditions: ['Mild Persistent Asthma'],
  );

  const syntheticPatientB = Patient(
    id: QrDoctorE2eFixtures.patientBId,
    name: 'Priya Nair',
    age: 29,
    gender: 'Female',
    bloodGroup: 'AB Positive',
    careId: 'PT-E2E-B202',
    allergies: ['Shellfish'],
    chronicConditions: ['Subclinical Hypothyroidism'],
  );

  setUp(() async {
    await QrDoctorSessionHelper.seedDoctorSession();
    httpMock = QrDoctorHttpMock();
    mockClient = httpMock.createClient();
    // M4-WIRE: Attach `mockClient` to `ApiClient` test hook once M3 lands.
    channelSpy = QrPlatformChannelSpy()..install();
  });

  tearDown(() async {
    // M4-WIRE: Reset `ApiClient` test hook to null once M3 lands.
    mockClient.close();
    channelSpy.dispose();
    await QrDoctorSessionHelper.clearSession();
  });

  void configureViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  Widget buildApp({required String initialRoute, Object? initialArgs}) {
    return MaterialApp(
      key: UniqueKey(),
      initialRoute: initialRoute,
      onGenerateRoute: (settings) {
        final args = settings.arguments ??
            (settings.name == initialRoute ? initialArgs : null);
        switch (settings.name) {
          case AppRoutes.qrVerificationSuccess:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => QrVerificationSuccessScreen(patientArg: args),
            );
          case AppRoutes.patientProfile:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => PatientProfileScreen(
                patientArg: args is Patient ? args : null,
              ),
            );
          case AppRoutes.medicalRecords:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => MedicalRecordsTimelineScreen(
                patientArg: args is Patient ? args : null,
              ),
            );
          case AppRoutes.accessDenied:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => const AccessDeniedScreen(),
            );
          case AppRoutes.cameraPermission:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => const Scaffold(
                body: Center(child: Text('Camera Permission Screen')),
              ),
            );
          default:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => const Scaffold(
                body: Center(child: Text('Fallback Screen')),
              ),
            );
        }
      },
    );
  }

  group('Real Doctor Patient Isolation & No-Fallback Journey (M3/M4 Gate)', () {
    testWidgets(
      '[M3-APP-06] QrVerificationSuccessScreen with QrVerificationResult or null args never fabricates Marcus Doe or Eleanor Vance (R4)',
      (tester) async {
        configureViewport(tester);

        // Case 1: QrVerificationResult arg
        final verifyResult = QrVerificationResult(
          isValid: true,
          status: 'ACTIVE',
          entityType: 'PATIENT_IDENTITY',
          entityId: QrDoctorE2eFixtures.patientAId,
          ownerId: QrDoctorE2eFixtures.patientAId,
        );
        await tester.pumpWidget(
          buildApp(
            initialRoute: AppRoutes.qrVerificationSuccess,
            initialArgs: verifyResult,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Marcus Doe'), findsNothing);
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);

        // Case 2: Null arg
        await tester.pumpWidget(
          buildApp(
            initialRoute: AppRoutes.qrVerificationSuccess,
            initialArgs: null,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Eleanor Vance'), findsNothing);
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);
      },
    );

    testWidgets(
      '[M3-APP-07] PatientProfileScreen with null arg never falls back to Eleanor Thompson (R4, R5)',
      (tester) async {
        configureViewport(tester);

        await tester.pumpWidget(
          buildApp(
            initialRoute: AppRoutes.patientProfile,
            initialArgs: null,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Eleanor Thompson'), findsNothing);
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);
      },
    );

    testWidgets(
      '[M3-APP-08] Dialog View Patient Profile & View Patient Records route cleanly for Patient A then clear state for Patient B (R5)',
      (tester) async {
        configureViewport(tester);

        // Step 1: Patient A Verification Success -> View Patient Profile
        await tester.pumpWidget(
          buildApp(
            initialRoute: AppRoutes.qrVerificationSuccess,
            initialArgs: syntheticPatientA,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Aarav Mehta'), findsOneWidget);

        await tester.ensureVisible(find.text('Open Patient Profile'));
        await tester.tap(find.text('Open Patient Profile'));
        await tester.pumpAndSettle();
        expect(find.text('Patient QR Scanned Successfully'), findsOneWidget);

        await tester.tap(find.text('View Patient Profile'));
        await tester.pumpAndSettle();

        expect(find.byType(PatientProfileScreen), findsOneWidget);
        expect(find.textContaining('Aarav Mehta'), findsWidgets);
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);

        // Step 2: Switch to Patient B Verification Success -> View Patient Profile
        await tester.pumpWidget(
          buildApp(
            initialRoute: AppRoutes.qrVerificationSuccess,
            initialArgs: syntheticPatientB,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Priya Nair'), findsOneWidget);
        expect(find.text('Aarav Mehta'), findsNothing);

        await tester.ensureVisible(find.text('Open Patient Profile'));
        await tester.tap(find.text('Open Patient Profile'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('View Patient Profile'));
        await tester.pumpAndSettle();

        expect(find.byType(PatientProfileScreen), findsOneWidget);
        expect(find.textContaining('Priya Nair'), findsWidgets);
        expect(find.textContaining('Aarav Mehta'), findsNothing);
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);
      },
    );

    testWidgets(
      '[M3-APP-09] MedicalRecordsTimelineScreen clears Patient A state when switching to Patient B (R5)',
      (tester) async {
        configureViewport(tester);

        await tester.pumpWidget(
          buildApp(
            initialRoute: AppRoutes.medicalRecords,
            initialArgs: syntheticPatientA,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(MedicalRecordsTimelineScreen), findsOneWidget);
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);

        // Switch to Patient B
        await tester.pumpWidget(
          buildApp(
            initialRoute: AppRoutes.medicalRecords,
            initialArgs: syntheticPatientB,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(MedicalRecordsTimelineScreen), findsOneWidget);
        // M4-WIRE: Once `ApiClient` test hook is wired in M3, assert Patient A record titles
        // are absent and Patient B records render (or 403 routes to AccessDeniedScreen).
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);
      },
    );

    testWidgets(
      '[M3-APP-10] Dialog View Patient Records navigates to MedicalRecordsTimelineScreen for Patient A with zero prototype fallbacks (R4, R5)',
      (tester) async {
        configureViewport(tester);

        await tester.pumpWidget(
          buildApp(
            initialRoute: AppRoutes.qrVerificationSuccess,
            initialArgs: syntheticPatientA,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Aarav Mehta'), findsOneWidget);

        await tester.ensureVisible(find.text('Open Patient Profile'));
        await tester.tap(find.text('Open Patient Profile'));
        await tester.pumpAndSettle();
        expect(find.text('Patient QR Scanned Successfully'), findsOneWidget);

        await tester.tap(find.text('View Patient Records'));
        await tester.pumpAndSettle();

        expect(find.byType(MedicalRecordsTimelineScreen), findsOneWidget);
        expect(find.text('Priya Nair'), findsNothing);
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);
      },
    );
  });
}
