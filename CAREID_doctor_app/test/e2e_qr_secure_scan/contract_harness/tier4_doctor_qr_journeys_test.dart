import 'package:careid_doctor/features/qr_scan/access_denied_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import '../support/qr_doctor_contract_shell.dart';
import '../support/qr_doctor_e2e_fixtures.dart';
import '../support/qr_doctor_http_mock.dart';
import '../support/qr_doctor_session_helper.dart';

void main() {
  late QrDoctorHttpMock httpMock;
  late http.Client mockClient;
  late ContractQrScannerController scannerController;

  setUp(() async {
    await QrDoctorSessionHelper.seedDoctorSession();
    httpMock = QrDoctorHttpMock();
    mockClient = httpMock.createClient();
    scannerController = ContractQrScannerController();
  });

  tearDown(() async {
    mockClient.close();
    await QrDoctorSessionHelper.clearSession();
  });

  Future<void> pumpScanner(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      ContractDoctorQrAppShell(
        key: UniqueKey(),
        httpClient: mockClient,
        scannerController: scannerController,
      ),
    );
    await tester.pumpAndSettle();
  }

  group('Tier 4 — Real-World Doctor Clinical Workflows', () {
    testWidgets(
      '[T4-01] Clinic Check-In & Consent Boundary: Scan Patient A -> Profile -> Restricted Records (403 AccessDenied) -> Consent Granted -> Records (200)',
      (tester) async {
        httpMock.recordAccessByPatientId[QrDoctorE2eFixtures.patientAId] =
            false;
        await pumpScanner(tester);

        // Step 1: Scan Patient A canonical QR
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(find.text('Aarav Mehta'), findsOneWidget);

        // Step 2: Open dialog -> Cancel first -> Re-open -> View Patient Profile
        await tester.tap(find.byKey(const Key('open_patient_actions_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('Patient Verified'), findsOneWidget);

        await tester.tap(find.byKey(const Key('open_patient_actions_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('View Patient Profile'));
        await tester.pumpAndSettle();
        expect(find.text('Patient Profile'), findsOneWidget);
        expect(find.text('Aarav Mehta'), findsOneWidget);
        expect(find.textContaining('Sulfa Drugs'), findsOneWidget);

        // Step 3: Return to scanner, re-scan Patient A -> View Patient Records (403 -> AccessDeniedScreen)
        await tester.tap(find.text('Scan Another QR'));
        await tester.pumpAndSettle();
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('open_patient_actions_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('View Patient Records'));
        await tester.pumpAndSettle();

        expect(find.byType(AccessDeniedScreen), findsOneWidget);
        expect(find.text('Request Access'), findsOneWidget);

        // Step 4: Consent granted -> Back to scanner -> Scan Patient A -> View Patient Records (200)
        httpMock.recordAccessByPatientId[QrDoctorE2eFixtures.patientAId] = true;
        await tester.ensureVisible(find.text('Back'));
        await tester.tap(find.text('Back'));
        await tester.pumpAndSettle();
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('open_patient_actions_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('View Patient Records'));
        await tester.pumpAndSettle();

        expect(find.text('Medical Records — Aarav Mehta'), findsOneWidget);
        expect(
          find.text('Pulmonary Spirometry Panel - Aarav'),
          findsOneWidget,
        );
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);
      },
    );

    testWidgets(
      '[T4-02] Multi-Patient Shift Switching (Patient A -> Patient B): Strict Profile & Records State Isolation',
      (tester) async {
        await pumpScanner(tester);

        // Patient A Profile & Records
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('open_patient_actions_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('View Patient Profile'));
        await tester.pumpAndSettle();
        expect(find.text('Aarav Mehta'), findsOneWidget);
        expect(find.textContaining('Sulfa Drugs'), findsOneWidget);

        await tester.tap(find.text('Scan Another QR'));
        await tester.pumpAndSettle();
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('open_patient_actions_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('View Patient Records'));
        await tester.pumpAndSettle();
        expect(
          find.text('Pulmonary Spirometry Panel - Aarav'),
          findsOneWidget,
        );

        // Switch to Patient B
        await tester.pageBack();
        await tester.pumpAndSettle();
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientBCanonicalQr,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('open_patient_actions_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('View Patient Profile'));
        await tester.pumpAndSettle();

        expect(find.text('Priya Nair'), findsOneWidget);
        expect(find.textContaining('Shellfish'), findsOneWidget);
        expect(find.text('Aarav Mehta'), findsNothing);
        expect(find.textContaining('Sulfa Drugs'), findsNothing);

        await tester.tap(find.text('Scan Another QR'));
        await tester.pumpAndSettle();
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientBCanonicalQr,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('open_patient_actions_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('View Patient Records'));
        await tester.pumpAndSettle();

        expect(
          find.text('Thyroid TSH & Free T4 Assay - Priya'),
          findsOneWidget,
        );
        expect(
          find.text('Pulmonary Spirometry Panel - Aarav'),
          findsNothing,
        );
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);
      },
    );

    testWidgets(
      '[T4-03] Error & Concurrency Recovery Journey: 4 Rapid Frames during 503 -> Retry -> 408 Timeout -> Retry -> Verified Patient A',
      (tester) async {
        httpMock.injectVerifyHttpStatus = 503;
        httpMock.verifyDelay = const Duration(milliseconds: 100);
        await pumpScanner(tester);

        for (int i = 0; i < 4; i++) {
          scannerController.emitBarcodeFrame(
            QrDoctorE2eFixtures.patientACanonicalQr,
          );
        }
        await tester.pump(const Duration(milliseconds: 180));
        await tester.pumpAndSettle();

        expect(httpMock.verifyCallCount, 1);
        expect(find.text('Service Unavailable'), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);
        expect(find.byKey(const Key('qr_error_retry_button')), findsOneWidget);

        // Retry hits 408 Timeout
        httpMock.injectVerifyHttpStatus = 408;
        await tester.tap(find.byKey(const Key('qr_error_retry_button')));
        await tester.pump(const Duration(milliseconds: 180));
        await tester.pumpAndSettle();

        expect(httpMock.verifyCallCount, 2);
        expect(find.text('Verification Timed Out'), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);

        // Second Retry succeeds
        httpMock.clearVerifyErrorInjections();
        await tester.tap(find.byKey(const Key('qr_error_retry_button')));
        await tester.pumpAndSettle();

        expect(httpMock.verifyCallCount, 3);
        expect(find.text('Aarav Mehta'), findsOneWidget);
      },
    );

    testWidgets(
      '[T4-04] Legacy Migration & Security Rejection Journey: Phishing URL + Card Number + JSON Spoof Rejected, then Allowlisted Legacy URL Verified',
      (tester) async {
        await pumpScanner(tester);

        final rejectedSamples = [
          QrDoctorE2eFixtures.rejectedArbitraryUrls.first,
          QrDoctorE2eFixtures.rejectedCardNumbers.first,
          QrDoctorE2eFixtures.rejectedJsonPatientIdPayloads.first,
        ];

        for (final sample in rejectedSamples) {
          scannerController.emitBarcodeFrame(sample);
          await tester.pumpAndSettle();
          expect(find.text('Invalid or Unsupported QR Code'), findsOneWidget);
          expect(find.text('QR Code Expired'), findsNothing);
          expect(httpMock.verifyCallCount, 0);
          expect(httpMock.outboundLegacyUrlFetchCount, 0);
          await tester.tap(find.text('Scan Another QR'));
          await tester.pumpAndSettle();
        }

        // Now scan allowlisted legacy URL for Patient B
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.legacyPathUrl(
            'http://localhost:3001',
            QrDoctorE2eFixtures.patientBToken,
          ),
        );
        await tester.pumpAndSettle();

        expect(httpMock.outboundLegacyUrlFetchCount, 0);
        expect(httpMock.verifyCallCount, 1);
        expect(find.text('Priya Nair'), findsOneWidget);
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);
      },
    );

    testWidgets(
      '[T4-05] QR Rotation + Doctor 401 Session Expiry Re-Auth Journey: Old Rotated QR Rejected -> Session Expires -> Re-Sign-In -> New Rotated QR Opens Profile & Records',
      (tester) async {
        httpMock.patientAQrRotated = true;
        await pumpScanner(tester);

        // Step 1: Old Patient A QR is rejected as revoked/rotated
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(find.text('QR Code Revoked'), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);
        expect(find.byKey(const Key('qr_error_retry_button')), findsNothing);

        await tester.tap(find.text('Scan Another QR'));
        await tester.pumpAndSettle();

        // Step 2: Doctor JWT expires before scanning rotated QR -> 401 Sign In Again
        await QrDoctorSessionHelper.clearSession();
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientARotatedCanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(find.text('Doctor Session Expired'), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);

        await tester.tap(find.byKey(const Key('qr_error_signin_button')));
        await tester.pumpAndSettle();
        await QrDoctorSessionHelper.seedDoctorSession();
        await tester.tap(find.text('Return to Scanner'));
        await tester.pumpAndSettle();

        // Step 3: Re-authenticated doctor scans rotated Patient A canonical QR -> Profile
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientARotatedCanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(find.text('Aarav Mehta'), findsOneWidget);

        await tester.tap(find.byKey(const Key('open_patient_actions_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('View Patient Profile'));
        await tester.pumpAndSettle();

        expect(find.text('Patient Profile'), findsOneWidget);
        expect(
          find.text('Patient ID: ${QrDoctorE2eFixtures.patientAId}'),
          findsOneWidget,
        );
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);
      },
    );
  });
}
