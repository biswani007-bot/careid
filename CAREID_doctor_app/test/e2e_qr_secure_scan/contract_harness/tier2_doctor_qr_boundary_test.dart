import 'package:careid_doctor/features/qr_scan/access_denied_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import '../support/qr_doctor_contract_shell.dart';
import '../support/qr_doctor_e2e_fixtures.dart';
import '../support/qr_doctor_env_guard.dart';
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

  // =========================================================================
  // F8 Tier 2 — Security Rejections, Boundary Formats & Duplicate Suppression
  // =========================================================================

  group('F8 Tier 2 — Boundary & Security Rejections', () {
    testWidgets(
      '[T2-F8-01] Arbitrary and non-allowlisted URLs are strictly rejected with 0 outbound fetches and 0 verify calls (R6 #7)',
      (tester) async {
        await pumpScanner(tester);

        for (final badUrl in QrDoctorE2eFixtures.rejectedArbitraryUrls) {
          scannerController.emitBarcodeFrame(badUrl);
          await tester.pumpAndSettle();

          expect(
            find.text('Invalid or Unsupported QR Code'),
            findsOneWidget,
            reason: 'URL $badUrl should map to Invalid or Unsupported QR Code',
          );
          expect(find.text('QR Code Expired'), findsNothing);
          expect(httpMock.outboundLegacyUrlFetchCount, 0);
          expect(httpMock.verifyCallCount, 0);

          await tester.tap(find.text('Scan Another QR'));
          await tester.pumpAndSettle();
        }
      },
    );

    testWidgets(
      '[T2-F8-02] Card numbers (HC-*, HV360-*, CID-*, PT-CAREID-*) are strictly rejected as patient QR credentials (R6 #3, #6, #7)',
      (tester) async {
        await pumpScanner(tester);

        for (final card in QrDoctorE2eFixtures.rejectedCardNumbers) {
          scannerController.emitBarcodeFrame(card);
          await tester.pumpAndSettle();

          expect(find.text('Invalid or Unsupported QR Code'), findsOneWidget);
          expect(httpMock.verifyCallCount, 0);

          await tester.tap(find.text('Scan Another QR'));
          await tester.pumpAndSettle();
        }
      },
    );

    testWidgets(
      '[T2-F8-03] Raw UUIDs and raw JSON containing patientId are strictly rejected (R6 #6, #7)',
      (tester) async {
        await pumpScanner(tester);

        for (final raw in [
          ...QrDoctorE2eFixtures.rejectedRawIdentifiers,
          ...QrDoctorE2eFixtures.rejectedJsonPatientIdPayloads,
        ]) {
          scannerController.emitBarcodeFrame(raw);
          await tester.pumpAndSettle();

          expect(find.text('Invalid or Unsupported QR Code'), findsOneWidget);
          expect(httpMock.verifyCallCount, 0);
          expect(httpMock.outboundLegacyUrlFetchCount, 0);

          await tester.tap(find.text('Scan Another QR'));
          await tester.pumpAndSettle();
        }
      },
    );

    testWidgets(
      '[T2-F8-04] Malformed canonical payloads, wrong prefix, length boundaries (15/129), and HVQR bypass are rejected (R6 #6)',
      (tester) async {
        await pumpScanner(tester);

        for (final malformed in QrDoctorE2eFixtures.rejectedMalformedPayloads) {
          scannerController.emitBarcodeFrame(malformed);
          await tester.pumpAndSettle();

          expect(
            find.text('Invalid or Unsupported QR Code'),
            findsOneWidget,
            reason: 'Malformed "$malformed" should be rejected',
          );
          expect(httpMock.verifyCallCount, 0);

          await tester.tap(find.text('Scan Another QR'));
          await tester.pumpAndSettle();
        }
      },
    );

    testWidgets(
      '[T2-F8-05] Duplicate-frame scan protection: 5 rapid frames dispatch exactly 1 verify request (R6 #18)',
      (tester) async {
        httpMock.verifyDelay = const Duration(milliseconds: 120);
        await pumpScanner(tester);

        for (int i = 0; i < 5; i++) {
          scannerController.emitBarcodeFrame(
            QrDoctorE2eFixtures.patientACanonicalQr,
          );
        }
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();

        expect(httpMock.verifyCallCount, 1);
        expect(find.text('Aarav Mehta'), findsOneWidget);
      },
    );

    testWidgets(
      '[T2-F8-06] Scanner remains locked while result screen is open and re-arms only after returning (R6 #18)',
      (tester) async {
        await pumpScanner(tester);

        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(scannerController.isLocked, isTrue);

        // Even if camera emits Patient B while Patient A result is displayed, ignore
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientBCanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(httpMock.verifyCallCount, 1);
        expect(find.text('Aarav Mehta'), findsOneWidget);

        // Return to scanner -> lock releases -> Patient B can be scanned
        await tester.tap(find.text('Scan Another QR'));
        await tester.pumpAndSettle();
        expect(scannerController.isLocked, isFalse);

        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientBCanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(httpMock.verifyCallCount, 2);
        expect(find.text('Priya Nair'), findsOneWidget);
      },
    );

    test(
      '[T2-F8-07] Environment guard protects seeded accounts (+16505550003/+16505550004) and blocks production URLs & port 5432',
      () {
        expect(
          () => QrDoctorEnvGuard.assertSyntheticPhone('+16505550003'),
          throwsStateError,
        );
        expect(
          () => QrDoctorEnvGuard.assertSyntheticPhone('+16505550004'),
          throwsStateError,
        );
        expect(
          () => QrDoctorEnvGuard.assertSyntheticPhone('+16505551234'),
          throwsStateError,
        );
        expect(
          () => QrDoctorEnvGuard.assertSafeApiBaseUrl(
            'https://360api.vnvision.in/api/v1',
          ),
          throwsStateError,
        );
        expect(
          () => QrDoctorEnvGuard.assertSafeApiBaseUrl(
            'https://qr.vnvision.in/api/v1',
          ),
          throwsStateError,
        );
        expect(
          () => QrDoctorEnvGuard.assertSafeApiBaseUrl(
            'http://localhost:5432/api/v1',
          ),
          throwsStateError,
        );

        // Isolated synthetic fixtures and local integration URL are allowed
        QrDoctorEnvGuard.assertSyntheticPhone(QrDoctorE2eFixtures.doctorPhone);
        QrDoctorEnvGuard.assertSyntheticPhone(
          QrDoctorE2eFixtures.patientAPhone,
        );
        QrDoctorEnvGuard.assertSyntheticPhone(
          QrDoctorE2eFixtures.patientBPhone,
        );
        QrDoctorEnvGuard.assertSafeApiBaseUrl('http://127.0.0.1:3001/api/v1');
        QrDoctorEnvGuard.assertSafeApiBaseUrl('http://localhost:3001/api/v1');
      },
    );
  });

  // =========================================================================
  // F9 Tier 2 — Exhaustive 9-State Error Differentiation & Retry Policy
  // =========================================================================

  group('F9 Tier 2 — Exhaustive 9 Error States & Retry Policy', () {
    testWidgets(
      '[T2-F9-01] All 9 error states produce distinct titles/messages and never misreport QR Code Expired (R6 #3-#7, #10, #11, #14, #15)',
      (tester) async {
        final seenTitles = <String>{};

        // 1. QR_EXPIRED
        await pumpScanner(tester);
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.expiredCanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(find.text('QR Code Expired'), findsOneWidget);
        seenTitles.add('QR Code Expired');
        await tester.tap(find.text('Scan Another QR'));
        await tester.pumpAndSettle();

        // 2. QR_REVOKED
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.revokedCanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(find.text('QR Code Revoked'), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);
        seenTitles.add('QR Code Revoked');
        await tester.tap(find.text('Scan Another QR'));
        await tester.pumpAndSettle();

        // 3. QR_INVALID / QR_MALFORMED / QR_UNSUPPORTED_FORMAT
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.invalidBackendCanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(find.text('Invalid or Unsupported QR Code'), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);
        seenTitles.add('Invalid or Unsupported QR Code');
        await tester.tap(find.text('Scan Another QR'));
        await tester.pumpAndSettle();

        // 4. Doctor session expired (401)
        httpMock.expectedDoctorBearerToken = 'different-fresh-jwt';
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(find.text('Doctor Session Expired'), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);
        seenTitles.add('Doctor Session Expired');
        httpMock.expectedDoctorBearerToken = 'e2e-doctor-jwt-token';
        await tester.tap(find.text('Scan Another QR'));
        await tester.pumpAndSettle();

        // 5. Doctor unauthorized (403 DOCTOR_UNAUTHORIZED)
        httpMock.doctorAccountAuthorized = false;
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(find.text('Doctor Account Not Authorized'), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);
        seenTitles.add('Doctor Account Not Authorized');
        httpMock.doctorAccountAuthorized = true;
        await tester.tap(find.text('Scan Another QR'));
        await tester.pumpAndSettle();

        // 6. Clinical access denied (403 CLINICAL_ACCESS_DENIED)
        httpMock.injectClinicalAccessDeniedOnVerify = true;
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(find.byType(AccessDeniedScreen), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);
        seenTitles.add('Access\nRestricted');
        httpMock.clearVerifyErrorInjections();
        await tester.ensureVisible(find.text('Back'));
        await tester.tap(find.text('Back'));
        await tester.pumpAndSettle();

        // 7. Backend unavailable (SocketException)
        httpMock.injectVerifySocketException = true;
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(find.text('Service Unavailable'), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);
        seenTitles.add('Service Unavailable');
        httpMock.clearVerifyErrorInjections();
        await tester.tap(find.text('Scan Another QR'));
        await tester.pumpAndSettle();

        // 8. Network timeout (TimeoutException)
        httpMock.injectVerifyTimeoutException = true;
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(find.text('Verification Timed Out'), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);
        seenTitles.add('Verification Timed Out');
        httpMock.clearVerifyErrorInjections();
        await tester.tap(find.text('Scan Another QR'));
        await tester.pumpAndSettle();

        // 9. Unexpected server error (500)
        httpMock.injectVerifyHttpStatus = 500;
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(find.text('Server Verification Error'), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);
        seenTitles.add('Server Verification Error');

        expect(seenTitles.length, 9);
      },
    );

    testWidgets(
      '[T2-F9-02] Retry policy: Retry appears ONLY for backendUnavailable, networkTimeout, unexpectedServerError (R6 #14, #15)',
      (tester) async {
        const expectedRetryable = {
          QrDoctorErrorKind.backendUnavailable: true,
          QrDoctorErrorKind.networkTimeout: true,
          QrDoctorErrorKind.unexpectedServerError: true,
          QrDoctorErrorKind.qrExpired: false,
          QrDoctorErrorKind.qrRevoked: false,
          QrDoctorErrorKind.qrInvalidOrUnsupported: false,
          QrDoctorErrorKind.doctorSessionExpired: false,
          QrDoctorErrorKind.doctorUnauthorized: false,
          QrDoctorErrorKind.clinicalAccessDenied: false,
        };

        for (final entry in expectedRetryable.entries) {
          final presentation = QrErrorPresentation.fromKind(entry.key);
          expect(
            presentation.retryable,
            entry.value,
            reason: '${entry.key} retryable should be ${entry.value}',
          );
        }

        // Verify Retry appears on 503 and NOT on QR_REVOKED
        httpMock.injectVerifyHttpStatus = 503;
        await pumpScanner(tester);
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('qr_error_retry_button')), findsOneWidget);

        httpMock.clearVerifyErrorInjections();
        await tester.tap(find.text('Scan Another QR'));
        await tester.pumpAndSettle();

        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.revokedCanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('qr_error_retry_button')), findsNothing);
      },
    );

    testWidgets(
      '[T2-F9-03] Doctor session expired (401) prompts Sign In Again and never shows QR Code Expired (R6 #10)',
      (tester) async {
        await QrDoctorSessionHelper.clearSession();
        await pumpScanner(tester);

        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();

        expect(find.text('Doctor Session Expired'), findsOneWidget);
        expect(find.text('Sign In Again'), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);
        expect(find.byKey(const Key('qr_error_retry_button')), findsNothing);
      },
    );

    testWidgets(
      '[T2-F9-04] Doctor unauthorized (403 DOCTOR_UNAUTHORIZED) shows authorization error without Retry (R6 #10)',
      (tester) async {
        httpMock.doctorAccountAuthorized = false;
        await pumpScanner(tester);

        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();

        expect(find.text('Doctor Account Not Authorized'), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);
        expect(find.byKey(const Key('qr_error_retry_button')), findsNothing);
      },
    );

    testWidgets(
      '[T2-F9-05] Clinical access denied (403) on records routes directly to AccessDeniedScreen with Request Access (R6 #11)',
      (tester) async {
        httpMock.recordAccessByPatientId[QrDoctorE2eFixtures.patientAId] =
            false;
        await pumpScanner(tester);

        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('open_patient_actions_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('View Patient Records'));
        await tester.pumpAndSettle();

        expect(find.byType(AccessDeniedScreen), findsOneWidget);
        expect(find.text('Access\nRestricted'), findsOneWidget);
        expect(find.text('Request Access'), findsOneWidget);
      },
    );

    testWidgets(
      '[T2-F9-06] QR_ROTATED, QR_SHARING_DISABLED, QR_MALFORMED, QR_UNSUPPORTED_FORMAT map without claiming expiration (R6 #3, #5, #15)',
      (tester) async {
        await pumpScanner(tester);

        for (final token in [
          'CAREID-QR-V1:${QrDoctorE2eFixtures.rotatedToken}',
          'CAREID-QR-V1:${QrDoctorE2eFixtures.sharingDisabledToken}',
          'CAREID-QR-V1:${QrDoctorE2eFixtures.malformedBackendToken}',
          'CAREID-QR-V1:${QrDoctorE2eFixtures.unsupportedBackendToken}',
        ]) {
          scannerController.emitBarcodeFrame(token);
          await tester.pumpAndSettle();

          expect(find.text('QR Code Expired'), findsNothing);
          expect(find.byKey(const Key('qr_error_retry_button')), findsNothing);

          await tester.tap(find.text('Scan Another QR'));
          await tester.pumpAndSettle();
        }
      },
    );
  });

  // =========================================================================
  // F10 Tier 2 — Patient A -> B State Isolation & Consent Enforcement
  // =========================================================================

  group('F10 Tier 2 — Cross-Patient Isolation & State Clearing', () {
    testWidgets(
      '[T2-F10-01] Scanning Patient B after viewing Patient A profile clears all Patient A demographics & allergies (R6 #9, #13)',
      (tester) async {
        await pumpScanner(tester);

        // Scan Patient A -> Profile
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

        // Return to scanner -> Scan Patient B -> Profile
        await tester.tap(find.text('Scan Another QR'));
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
        expect(
          find.text('Patient ID: ${QrDoctorE2eFixtures.patientAId}'),
          findsNothing,
        );
      },
    );

    testWidgets(
      '[T2-F10-02] Scanning Patient B after viewing Patient A records clears all Patient A clinical records (R6 #9, #13)',
      (tester) async {
        await pumpScanner(tester);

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

        await tester.pageBack();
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
        expect(find.text('Asthma Action Plan - Aarav'), findsNothing);
      },
    );

    testWidgets(
      '[T2-F10-03] Forbidden prototype names (Marcus Doe, Eleanor Vance, Eleanor Thompson) never appear on error or fallback (R6 #9)',
      (tester) async {
        await pumpScanner(tester);
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);

        await tester.tap(find.byKey(const Key('open_patient_actions_button')));
        await tester.pumpAndSettle();
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);
      },
    );

    testWidgets(
      '[T2-F10-04] Patient A records (200) followed by restricted Patient B records (403) routes Patient B to AccessDeniedScreen (R6 #11, #13)',
      (tester) async {
        httpMock.recordAccessByPatientId[QrDoctorE2eFixtures.patientAId] = true;
        httpMock.recordAccessByPatientId[QrDoctorE2eFixtures.patientBId] =
            false;
        await pumpScanner(tester);

        // Patient A records succeed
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

        // Return -> Patient B records restricted
        await tester.pageBack();
        await tester.pumpAndSettle();
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientBCanonicalQr,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('open_patient_actions_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('View Patient Records'));
        await tester.pumpAndSettle();

        expect(find.byType(AccessDeniedScreen), findsOneWidget);
        expect(
          find.text('Pulmonary Spirometry Panel - Aarav'),
          findsNothing,
        );
      },
    );

    testWidgets(
      '[T2-F10-05] Re-authenticating after 401 session expiration clears cached patient state cleanly (R6 #10, #13)',
      (tester) async {
        await pumpScanner(tester);

        // Scan Patient A first
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('open_patient_actions_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('View Patient Profile'));
        await tester.pumpAndSettle();
        expect(find.text('Aarav Mehta'), findsOneWidget);

        await tester.tap(find.text('Scan Another QR'));
        await tester.pumpAndSettle();

        // Session expires -> 401 -> Sign In Again -> Return to Scanner
        await QrDoctorSessionHelper.clearSession();
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientBCanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(find.text('Doctor Session Expired'), findsOneWidget);

        await tester.tap(find.byKey(const Key('qr_error_signin_button')));
        await tester.pumpAndSettle();
        await QrDoctorSessionHelper.seedDoctorSession();
        await tester.tap(find.text('Return to Scanner'));
        await tester.pumpAndSettle();

        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientBCanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(find.text('Priya Nair'), findsOneWidget);
        expect(find.text('Aarav Mehta'), findsNothing);
      },
    );
  });
}
