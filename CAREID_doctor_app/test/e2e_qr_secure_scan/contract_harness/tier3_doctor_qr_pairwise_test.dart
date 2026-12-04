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

  group('Tier 3 — Cross-Feature Pairwise Interactions (F8 x F9 x F10)', () {
    testWidgets(
      '[T3-01] (F8 x F9) Allowlisted legacy /q/<token> URL with revoked token makes 0 outbound GETs and maps QR Code Revoked without Retry (R6 #5, #8)',
      (tester) async {
        await pumpScanner(tester);

        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.legacyPathUrl(
            'http://192.168.10.110:3001',
            QrDoctorE2eFixtures.revokedToken,
          ),
        );
        await tester.pumpAndSettle();

        expect(httpMock.outboundLegacyUrlFetchCount, 0);
        expect(httpMock.verifyCallCount, 1);
        expect(find.text('QR Code Revoked'), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);
        expect(find.byKey(const Key('qr_error_retry_button')), findsNothing);
      },
    );

    testWidgets(
      '[T3-02] (F8 x F10) Allowlisted legacy /q/<token> URL verifies Patient A and opens profile via backend entityId with 0 outbound fetches (R6 #8, #16)',
      (tester) async {
        await pumpScanner(tester);

        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.legacyPathUrl(
            'https://360api.vnvision.in',
            QrDoctorE2eFixtures.patientAToken,
          ),
        );
        await tester.pumpAndSettle();

        expect(httpMock.outboundLegacyUrlFetchCount, 0);
        await tester.tap(find.byKey(const Key('open_patient_actions_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('View Patient Profile'));
        await tester.pumpAndSettle();

        expect(
          find.text('Patient ID: ${QrDoctorE2eFixtures.patientAId}'),
          findsOneWidget,
        );
        expect(find.text('Aarav Mehta'), findsOneWidget);
        QrDoctorE2eFixtures.expectZeroForbiddenPrototypeValues(tester);
      },
    );

    testWidgets(
      '[T3-03] (F8 x F9) Rapid 3-frame scan during 408 timeout dispatches 1 request, then Retry recovers on 2nd attempt (R6 #14, #18)',
      (tester) async {
        httpMock.injectVerifyHttpStatus = 408;
        httpMock.verifyDelay = const Duration(milliseconds: 100);
        await pumpScanner(tester);

        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();

        expect(httpMock.verifyCallCount, 1);
        expect(find.text('Verification Timed Out'), findsOneWidget);

        httpMock.clearVerifyErrorInjections();
        await tester.tap(find.byKey(const Key('qr_error_retry_button')));
        await tester.pumpAndSettle();

        expect(httpMock.verifyCallCount, 2);
        expect(find.text('Aarav Mehta'), findsOneWidget);
      },
    );

    testWidgets(
      '[T3-04] (F9 x F10) Valid Patient B QR with restricted consent allows verification dialog but View Patient Records routes to AccessDeniedScreen (R6 #11, #17)',
      (tester) async {
        httpMock.recordAccessByPatientId[QrDoctorE2eFixtures.patientBId] =
            false;
        await pumpScanner(tester);

        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientBCanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(find.text('Priya Nair'), findsOneWidget);

        await tester.tap(find.byKey(const Key('open_patient_actions_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('View Patient Records'));
        await tester.pumpAndSettle();

        expect(find.byType(AccessDeniedScreen), findsOneWidget);
        expect(find.text('Access\nRestricted'), findsOneWidget);
        expect(find.text('Request Access'), findsOneWidget);
        expect(find.text('Thyroid TSH & Free T4 Assay - Priya'), findsNothing);
      },
    );

    testWidgets(
      '[T3-05] (F8 x F10) Patient A rotation invalidates old QR while new rotated canonical QR resolves to Patient A (R6 #12, #16)',
      (tester) async {
        httpMock.patientAQrRotated = true;
        await pumpScanner(tester);

        // Old QR rejected as rotated/revoked
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(find.text('QR Code Revoked'), findsOneWidget);
        expect(find.text('QR Code Expired'), findsNothing);

        await tester.tap(find.text('Scan Another QR'));
        await tester.pumpAndSettle();

        // New rotated canonical QR succeeds for Patient A
        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientARotatedCanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(find.text('Aarav Mehta'), findsOneWidget);
      },
    );

    testWidgets(
      '[T3-06] (F9 x F10) Doctor 401 session expired -> re-authentication -> Patient B scan succeeds cleanly (R6 #10, #13)',
      (tester) async {
        await QrDoctorSessionHelper.clearSession();
        await pumpScanner(tester);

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
      },
    );

    testWidgets(
      '[T3-07] (F8 x F9) Local malformed QR rejection unlocks scanner cleanly for subsequent valid Patient A scan (R6 #1, #6, #18)',
      (tester) async {
        await pumpScanner(tester);

        scannerController.emitBarcodeFrame('https://evil.example/q/bad');
        await tester.pumpAndSettle();
        expect(find.text('Invalid or Unsupported QR Code'), findsOneWidget);
        expect(httpMock.verifyCallCount, 0);
        expect(httpMock.outboundLegacyUrlFetchCount, 0);

        await tester.tap(find.text('Scan Another QR'));
        await tester.pumpAndSettle();
        expect(scannerController.isLocked, isFalse);

        scannerController.emitBarcodeFrame(
          QrDoctorE2eFixtures.patientACanonicalQr,
        );
        await tester.pumpAndSettle();
        expect(httpMock.verifyCallCount, 1);
        expect(find.text('Aarav Mehta'), findsOneWidget);
      },
    );

    testWidgets(
      '[T3-08] (F9 x F10) Restricted Patient A (403 AccessDenied) -> Back -> Authorized Patient B records (200) without cross-patient leak (R6 #9, #11, #17)',
      (tester) async {
        httpMock.recordAccessByPatientId[QrDoctorE2eFixtures.patientAId] =
            false;
        httpMock.recordAccessByPatientId[QrDoctorE2eFixtures.patientBId] = true;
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
        expect(find.text('Request Access'), findsOneWidget);

        await tester.ensureVisible(find.text('Back'));
        await tester.tap(find.text('Back'));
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
      },
    );
  });
}
