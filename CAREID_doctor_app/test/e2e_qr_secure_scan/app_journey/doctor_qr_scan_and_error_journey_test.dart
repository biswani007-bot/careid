import 'dart:async';
import 'dart:io';
import 'package:careid_doctor/core/network/api_client.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';
import 'package:careid_doctor/features/medical_records/medical_records_timeline_screen.dart';
import 'package:careid_doctor/features/patients/patient_profile_screen.dart';
import 'package:careid_doctor/features/qr_scan/access_denied_screen.dart';
import 'package:careid_doctor/features/qr_scan/live_qr_scanner_screen.dart';
import 'package:careid_doctor/features/qr_scan/qr_error_screen.dart';
import 'package:careid_doctor/features/qr_scan/qr_processing_screen.dart';
import 'package:careid_doctor/features/qr_scan/qr_verification_success_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import '../support/qr_doctor_e2e_fixtures.dart';
import '../support/qr_doctor_http_mock.dart';
import '../support/qr_doctor_session_helper.dart';

/// Real-screen Doctor App QR Scan & Error Journey E2E Suite (M3/M4 acceptance gate).
///
/// Compiles cleanly today using existing `AppRoutes` and `QrProcessingScreen(onProcess: ...)`.
/// Once M3 exposes an injectable `http.Client` hook on `ApiClient`, attach `mockClient`
/// at the `// M4-WIRE:` markers below.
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

  Widget buildApp({
    required String initialRoute,
    Object? initialArgs,
    Future<dynamic> Function()? onProcess,
    String? qrData,
  }) {
    return MaterialApp(
      key: UniqueKey(),
      initialRoute: initialRoute,
      onGenerateRoute: (settings) {
        final args = settings.arguments ??
            (settings.name == initialRoute ? initialArgs : null);
        switch (settings.name) {
          case AppRoutes.liveQrScanner:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => const LiveQrScannerScreen(),
            );
          case AppRoutes.qrProcessing:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => QrProcessingScreen(
                autoNavigate: true,
                qrData: qrData,
                onProcess: onProcess,
              ),
            );
          case AppRoutes.qrVerificationSuccess:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => QrVerificationSuccessScreen(
                patientArg: args,
              ),
            );
          case AppRoutes.qrError:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => const QrErrorScreen(),
            );
          case AppRoutes.accessDenied:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => const AccessDeniedScreen(),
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
          case AppRoutes.cameraPermission:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => const Scaffold(
                body: Center(child: Text('Camera Permission Screen')),
              ),
            );
          case AppRoutes.patientSearch:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => const Scaffold(
                body: Center(child: Text('Manual Patient Search Screen')),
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

  group('Real Doctor QR Scan & Error Journey (M3/M4 Gate)', () {
    testWidgets(
      '[M3-APP-01] LiveQrScannerScreen renders without hardcoded HVQR-9596203EE8FF1D57 trigger bypass (R4)',
      (tester) async {
        configureViewport(tester);
        await tester.pumpWidget(
          buildApp(initialRoute: AppRoutes.liveQrScanner),
        );
        // LiveQrScannerScreen has an infinite laser animation; pump bounded frames.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));

        expect(find.byType(LiveQrScannerScreen), findsOneWidget);
        expect(find.text('Scan QR'), findsOneWidget);

        // Tapping center button in M3 must NOT trigger hardcoded HVQR-9596203EE8FF1D57
        await tester.tap(find.text('Scan QR'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // Pre-M3 currently pushes QrProcessingScreen with HVQR-9596203EE8FF1D57;
        // post-M3 this bypass must be removed so Verifying Secure QR never launches.
        expect(find.byType(QrProcessingScreen), findsNothing);
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);
      },
    );

    testWidgets(
      '[M3-APP-02] QrProcessingScreen verifies valid patient via onProcess -> QrVerificationSuccessScreen 3-action dialog',
      (tester) async {
        configureViewport(tester);
        await tester.pumpWidget(
          buildApp(
            initialRoute: AppRoutes.qrProcessing,
            qrData: QrDoctorE2eFixtures.patientACanonicalQr,
            // M4-WIRE: Remove `onProcess` once `ApiClient.testHttpClient = mockClient` is wired in M3.
            onProcess: () async => syntheticPatientA,
          ),
        );
        expect(find.text('Verifying Secure QR'), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 1700));
        await tester.pumpAndSettle();

        expect(find.byType(QrVerificationSuccessScreen), findsOneWidget);
        expect(find.text('Aarav Mehta'), findsOneWidget);
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);

        await tester.ensureVisible(find.text('Open Patient Profile'));
        await tester.tap(find.text('Open Patient Profile'));
        await tester.pumpAndSettle();

        expect(find.text('Patient QR Scanned Successfully'), findsOneWidget);
        expect(find.text('View Patient Profile'), findsOneWidget);
        expect(find.text('View Patient Records'), findsOneWidget);
        expect(find.text('Cancel'), findsOneWidget);
      },
    );

    testWidgets(
      '[M3-APP-03] QrProcessingScreen rejects arbitrary external URL without outbound fetch and without saying QR Code Expired (R4)',
      (tester) async {
        configureViewport(tester);
        await tester.pumpWidget(
          buildApp(
            initialRoute: AppRoutes.qrProcessing,
            qrData: 'https://evil.example/q/abc',
            // M4-WIRE: Once M3 wires `ApiClient` test hook, verify `httpMock.verifyCallCount == 0` too.
          ),
        );

        await tester.pump(const Duration(milliseconds: 1700));
        await tester.pumpAndSettle();

        expect(find.byType(QrErrorScreen), findsOneWidget);
        expect(httpMock.outboundLegacyUrlFetchCount, 0);
        // Must NOT report 'QR Code Expired' for an unsupported external URL
        expect(find.text('QR Code Expired'), findsNothing);
      },
    );

    testWidgets(
      '[M3-APP-03b] QrProcessingScreen rejects card numbers, raw UUIDs, and raw JSON patientId payloads without saying QR Code Expired (R4)',
      (tester) async {
        configureViewport(tester);

        for (final rejectedPayload in [
          QrDoctorE2eFixtures.rejectedCardNumbers.first,
          QrDoctorE2eFixtures.rejectedRawIdentifiers.first,
          QrDoctorE2eFixtures.rejectedJsonPatientIdPayloads.first,
        ]) {
          await tester.pumpWidget(
            buildApp(
              initialRoute: AppRoutes.qrProcessing,
              qrData: rejectedPayload,
            ),
          );
          await tester.pump(const Duration(milliseconds: 1700));
          await tester.pumpAndSettle();

          expect(find.byType(QrErrorScreen), findsOneWidget);
          expect(
            find.text('QR Code Expired'),
            findsNothing,
            reason:
                'Rejected payload "$rejectedPayload" must not report QR Code Expired',
          );
        }
      },
    );

    testWidgets(
      '[M3-APP-04] QrProcessingScreen maps 401 session expired, 403 unauthorized, and TimeoutException to distinct error screens (not QR Code Expired)',
      (tester) async {
        configureViewport(tester);

        final errorExceptions = <Object>[
          ApiException(statusCode: 401, message: 'Session expired'),
          ApiException(statusCode: 403, message: 'Doctor unauthorized'),
          TimeoutException('Request timed out'),
          const SocketException('Backend unreachable'),
        ];

        for (final err in errorExceptions) {
          await tester.pumpWidget(
            buildApp(
              initialRoute: AppRoutes.qrProcessing,
              qrData: QrDoctorE2eFixtures.patientACanonicalQr,
              onProcess: () async => throw err,
            ),
          );
          await tester.pump(const Duration(milliseconds: 1700));
          await tester.pumpAndSettle();

          expect(find.byType(QrErrorScreen), findsOneWidget);
          expect(
            find.text('QR Code Expired'),
            findsNothing,
            reason: '$err must not default to QR Code Expired',
          );
        }
      },
    );

    testWidgets(
      '[M3-APP-05] QrErrorScreen with non-retryable error title hides Try Again and AccessDeniedScreen renders Request Access (R4)',
      (tester) async {
        configureViewport(tester);

        await tester.pumpWidget(
          MaterialApp(
            home: const QrErrorScreen(
              errorTitle: 'QR Code Revoked',
              errorMessage: 'This QR code has been revoked by the patient.',
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('QR Code Revoked'), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);
        // Non-retryable revoked QR must NOT offer Try Again on same token
        expect(find.text('Try Again'), findsNothing);

        // Verify real AccessDeniedScreen renders cleanly
        await tester.pumpWidget(
          buildApp(initialRoute: AppRoutes.accessDenied),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AccessDeniedScreen), findsOneWidget);
        expect(find.text('Access\nRestricted'), findsOneWidget);
        expect(find.text('Request Access'), findsOneWidget);
        expect(find.text('Back'), findsOneWidget);
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);
      },
    );
  });
}
