import 'dart:convert';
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

  // =========================================================================
  // F8 Tier 1 — Camera Scanner, Canonical Parsing & Allowlisted Legacy URLs
  // =========================================================================

  group('F8 Tier 1 — Doctor QR Parsing & Verification', () {
    testWidgets(
      '[T1-F8-01] Canonical CAREID-QR-V1:<token> parses locally and verifies via authenticated POST /qr/verify (R6 #1, #2)',
      (tester) async {
        await pumpScanner(tester);

        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();

        expect(httpMock.verifyCallCount, 1);
        expect(httpMock.outboundLegacyUrlFetchCount, 0);
        expect(
          httpMock.lastVerifyRequestBody?['token'],
          QrDoctorE2eFixtures.patientAToken,
        );
        final verifyReq = httpMock.recordedRequests.firstWhere(
          (r) => r.url.path.endsWith('/qr/verify'),
        );
        expect(
          verifyReq.headers['Authorization'],
          'Bearer e2e-doctor-jwt-token',
        );
        expect(find.text('Aarav Mehta'), findsOneWidget);
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);
      },
    );

    testWidgets(
      '[T1-F8-02] All 6 allowlisted legacy /q/<token> origins extract token locally with zero outbound GETs (R6 #8)',
      (tester) async {
        for (final origin in QrDoctorE2eFixtures.allowlistedLegacyOrigins) {
          final parsed = QrContractPayloadParser.parse(
            QrDoctorE2eFixtures.legacyPathUrl(
              origin,
              QrDoctorE2eFixtures.patientAToken,
            ),
          );
          expect(parsed.isAccepted, isTrue, reason: 'Origin $origin failed');
          expect(parsed.sourceKind, 'LEGACY_URL');
          expect(parsed.token, QrDoctorE2eFixtures.patientAToken);
        }

        // End-to-end widget verification for allowlisted legacy origin
        await pumpScanner(tester);
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.legacyPathUrl(
            'https://qr.vnvision.in',
            QrDoctorE2eFixtures.patientBToken,
          ),
        );
        await tester.pumpAndSettle();

        expect(httpMock.outboundLegacyUrlFetchCount, 0);
        expect(httpMock.verifyCallCount, 1);
        expect(
          httpMock.lastVerifyRequestBody?['token'],
          QrDoctorE2eFixtures.patientBToken,
        );
        expect(find.text('Priya Nair'), findsOneWidget);
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);
      },
    );

    testWidgets(
      '[T1-F8-03] Allowlisted legacy /q?token=<token> query format and whitespace-padded canonical payload resolve cleanly (R6 #1, #8)',
      (tester) async {
        await pumpScanner(tester);
        scannerController.emitBarcodeFrame(
          '  ${QrDoctorE2eFixtures.legacyQueryUrl('http://10.0.2.2:3001', QrDoctorE2eFixtures.patientAToken)}  ',
        );
        await tester.pumpAndSettle();

        expect(httpMock.outboundLegacyUrlFetchCount, 0);
        expect(httpMock.verifyCallCount, 1);
        expect(find.text('Aarav Mehta'), findsOneWidget);

        await tester.tap(find.text('Scan Another QR'));
        await tester.pumpAndSettle();

        scannerController.emitBarcodeFrame(
          '  ${QrDoctorE2eFixtures.patientBCanonicalQr} \n',
        );
        await tester.pumpAndSettle();
        expect(httpMock.verifyCallCount, 2);
        expect(find.text('Priya Nair'), findsOneWidget);
      },
    );

    testWidgets(
      '[T1-F8-04] Boundary valid canonical tokens (16-char min, 43-char base64url, 128-char max) verify cleanly (R6 #1)',
      (tester) async {
        for (final payload in [
          QrDoctorE2eFixtures.minLengthCanonicalQr,
          QrDoctorE2eFixtures.base64Url43CanonicalQr,
          QrDoctorE2eFixtures.maxLengthCanonicalQr,
        ]) {
          final res = QrContractPayloadParser.parse(payload);
          expect(res.isAccepted, isTrue, reason: 'Failed on $payload');
        }

        await pumpScanner(tester);
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.base64Url43CanonicalQr,
        );
        await tester.pumpAndSettle();

        expect(httpMock.verifyCallCount, 1);
        expect(
          httpMock.lastVerifyRequestBody?['token'],
          QrDoctorE2eFixtures.base64Url43Token,
        );
        expect(find.text('Aarav Mehta'), findsOneWidget);
      },
    );

    testWidgets(
      '[T1-F8-05] Verification loading state (Verifying Secure QR) displays while POST /qr/verify is in flight (R6 #2)',
      (tester) async {
        httpMock.verifyDelay = const Duration(milliseconds: 250);
        await pumpScanner(tester);

        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('Verifying Secure QR'), findsOneWidget);
        expect(find.text('Patient Verified'), findsNothing);

        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();

        expect(find.text('Patient Verified'), findsOneWidget);
        expect(find.text('Aarav Mehta'), findsOneWidget);
      },
    );

    testWidgets(
      '[T1-F8-06] Scanner displays zero hardcoded HVQR bypass triggers and zero prototype names (R6 #1, #2)',
      (tester) async {
        await pumpScanner(tester);

        expect(
          find.text(QrDoctorE2eFixtures.hardcodedPrototypeTrigger),
          findsNothing,
        );
        expect(httpMock.verifyCallCount, 0);
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);
      },
    );
  });

  // =========================================================================
  // F9 Tier 1 — Granular Error Mapping & Retry Policy
  // =========================================================================

  group('F9 Tier 1 — Granular Error Mapping & Retry Policy', () {
    testWidgets(
      '[T1-F9-01] Backend QR_EXPIRED renders QR Code Expired without Retry button (R6 #4)',
      (tester) async {
        await pumpScanner(tester);
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.expiredCanonicalQr,
        );
        await tester.pumpAndSettle();

        expect(find.text('QR Code Expired'), findsOneWidget);
        expect(find.byKey(const Key('qr_error_retry_button')), findsNothing);
        expect(find.text('Scan Another QR'), findsOneWidget);
      },
    );

    testWidgets(
      '[T1-F9-02] Backend QR_REVOKED renders QR Code Revoked instead of QR Code Expired and hides Retry (R6 #5)',
      (tester) async {
        await pumpScanner(tester);
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.revokedCanonicalQr,
        );
        await tester.pumpAndSettle();

        expect(find.text('QR Code Revoked'), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);
        expect(find.byKey(const Key('qr_error_retry_button')), findsNothing);
      },
    );

    testWidgets(
      '[T1-F9-03] Backend QR_INVALID and QR_MALFORMED render Invalid or Unsupported QR Code without Retry (R6 #3, #6)',
      (tester) async {
        await pumpScanner(tester);
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.invalidBackendCanonicalQr,
        );
        await tester.pumpAndSettle();

        expect(find.text('Invalid or Unsupported QR Code'), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);
        expect(find.byKey(const Key('qr_error_retry_button')), findsNothing);
      },
    );

    testWidgets(
      '[T1-F9-04] Network timeout (408) renders Verification Timed Out with Retry and recovers on retry (R6 #14)',
      (tester) async {
        httpMock.injectVerifyHttpStatus = 408;
        await pumpScanner(tester);

        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();

        expect(find.text('Verification Timed Out'), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);
        expect(find.byKey(const Key('qr_error_retry_button')), findsOneWidget);

        // Backend recovers and Retry succeeds
        httpMock.clearVerifyErrorInjections();
        await tester.tap(find.byKey(const Key('qr_error_retry_button')));
        await tester.pumpAndSettle();

        expect(httpMock.verifyCallCount, 2);
        expect(find.text('Aarav Mehta'), findsOneWidget);
      },
    );

    testWidgets(
      '[T1-F9-05] HTTP 500 server error renders Server Verification Error (not QR Code Expired) with Retry (R6 #15)',
      (tester) async {
        httpMock.injectVerifyHttpStatus = 500;
        await pumpScanner(tester);

        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();

        expect(find.text('Server Verification Error'), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);
        expect(find.byKey(const Key('qr_error_retry_button')), findsOneWidget);
      },
    );
  });

  // =========================================================================
  // F10 Tier 1 — Verified Dialog, Profile/Records Navigation & Entity ID
  // =========================================================================

  group('F10 Tier 1 — Verified Identity Dialog & Navigation', () {
    testWidgets(
      '[T1-F10-01] Verification success opens Patient QR Scanned Successfully dialog with all 3 actions (R6 #2)',
      (tester) async {
        await pumpScanner(tester);
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('open_patient_actions_button')));
        await tester.pumpAndSettle();

        expect(find.text('Patient QR Scanned Successfully'), findsOneWidget);
        expect(find.text('View Patient Profile'), findsOneWidget);
        expect(find.text('View Patient Records'), findsOneWidget);
        expect(find.text('Cancel'), findsOneWidget);
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);
      },
    );

    testWidgets(
      '[T1-F10-02] View Patient Profile navigates using backend-resolved entityId and renders Patient A profile (R6 #16)',
      (tester) async {
        await pumpScanner(tester);
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('open_patient_actions_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('View Patient Profile'));
        await tester.pumpAndSettle();

        expect(find.text('Patient Profile'), findsOneWidget);
        expect(
          find.text('Patient ID: ${QrDoctorE2eFixtures.patientAId}'),
          findsOneWidget,
        );
        expect(find.text('Aarav Mehta'), findsOneWidget);
        expect(find.textContaining('Sulfa Drugs'), findsOneWidget);
        expect(httpMock.profileFetchCount, 1);
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);
      },
    );

    testWidgets(
      '[T1-F10-03] View Patient Records navigates when authorized and renders Patient A records (R6 #17)',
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
          find.text('Medical Records — Aarav Mehta'),
          findsOneWidget,
        );
        expect(
          find.text('Pulmonary Spirometry Panel - Aarav'),
          findsOneWidget,
        );
        expect(
          find.text('Thyroid TSH & Free T4 Assay - Priya'),
          findsNothing,
        );
      },
    );

    testWidgets(
      '[T1-F10-04] Cancel dismisses the Patient QR Scanned Successfully dialog without navigating (R6 #16)',
      (tester) async {
        await pumpScanner(tester);
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('open_patient_actions_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        expect(find.text('Patient QR Scanned Successfully'), findsNothing);
        expect(find.text('Patient Verified'), findsOneWidget);
        expect(httpMock.profileFetchCount, 0);
        expect(httpMock.recordsFetchCount, 0);
      },
    );

    testWidgets(
      '[T1-F10-05] Client never trusts spoofed patientId; JSON payload with patientId is rejected and verify uses server entityId (R6 #9, #16)',
      (tester) async {
        final spoofedPayload = jsonEncode({
          'token': QrDoctorE2eFixtures.patientAToken,
          'patientId': QrDoctorE2eFixtures.patientBId,
        });
        // Even a JSON wrapper attempting to pair token A with patientId B is rejected locally
        expect(QrContractPayloadParser.parse(spoofedPayload).isAccepted, isFalse);

        // When canonical token A is scanned, request sends token only (no patientId)
        await pumpScanner(tester);
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();

        expect(
          httpMock.lastVerifyRequestBody?.containsKey('patientId'),
          isFalse,
        );
        expect(
          find.text('Entity: ${QrDoctorE2eFixtures.patientAId}'),
          findsOneWidget,
        );
        expect(find.text('Aarav Mehta'), findsOneWidget);
        expect(find.text('Priya Nair'), findsNothing);
      },
    );
  });
}
