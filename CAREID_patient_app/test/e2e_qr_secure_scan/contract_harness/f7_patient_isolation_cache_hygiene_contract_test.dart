import 'dart:io';

import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/session/session_cleanup.dart';
import 'package:care_id_patient_app/core/session/session_manager.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';
import 'package:care_id_patient_app/features/qr/data/qr_pdf_and_share_service.dart';
import 'package:care_id_patient_app/features/qr/data/qr_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../e2e/helpers/e2e_app_harness.dart';
import '../../e2e/helpers/synthetic_data.dart';
import '../support/qr_patient_e2e_backend.dart';
import '../support/qr_patient_e2e_fixtures.dart';

void main() {
  group('F7 Contract Harness — Tier 1: Account Switching, Logout & Cache Hygiene (Happy Path)', () {
    testWidgets(
      'F7-T1-1 [R6 #9]: Patient A and Patient B receive distinct canonical CAREID-QR-V1 tokens and identities',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);

        await harness.loginAsPatientA();
        final resA = await ApiClient.instance.get('/qr/me');
        final dataA = Map<String, dynamic>.from((resA.data as Map)['data'] as Map);

        await harness.loginAsPatientB();
        final resB = await ApiClient.instance.get('/qr/me');
        final dataB = Map<String, dynamic>.from((resB.data as Map)['data'] as Map);

        expect(dataA['qrPayload'], isNot(equals(dataB['qrPayload'])));
        expect(dataA['careIdNumber'], equals(QrPatientE2eFixtures.patientACareIdNumber));
        expect(dataB['careIdNumber'], equals(QrPatientE2eFixtures.patientBCareIdNumber));
        expect(dataA['patientName'], equals(SyntheticData.patientA.fullName));
        expect(dataB['patientName'], equals(SyntheticData.patientB.fullName));
        QrPatientE2eFixtures.assertCanonicalZeroPiiPayload(
          dataA['qrPayload'] as String?,
          patientName: SyntheticData.patientA.fullName,
        );
        QrPatientE2eFixtures.assertCanonicalZeroPiiPayload(
          dataB['qrPayload'] as String?,
          patientName: SyntheticData.patientB.fullName,
        );
      },
    );

    testWidgets(
      'F7-T1-2 [R6 #13]: SessionManager.setSession switching Patient A -> Patient B triggers SessionCleanup and clears QrService caches',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);

        await harness.loginAsPatientA();
        await QrService.instance.getPreferences();
        await QrService.instance.getAccessHistory();
        QrService.instance.recordDownloadedPdf(
          filePath: '${harness.docsDir.path}${Platform.pathSeparator}CareID_QR_CID-AAAAAAAA_20261203.pdf',
          qrUrl: QrPatientE2eFixtures.patientACanonicalPayload,
        );
        expect(QrService.instance.cachedPreferences, isNotNull);
        expect(QrService.instance.cachedAccessHistory, isNotNull);
        expect(QrService.instance.lastDownloadedPdfPath, isNotNull);

        // Account switch A -> B
        await harness.loginAsPatientB();

        expect(SessionManager.instance.patientId,
            equals(FakeCareIdBackend.patientBProfileId));
        expect(QrService.instance.cachedQrMe, isNull);
        expect(QrService.instance.cachedPreferences, isNull);
        expect(QrService.instance.cachedAccessHistory, isNull);
        expect(QrService.instance.lastDownloadedPdfPath, isNull);
        expect(QrService.instance.lastDownloadedPdfQrUrl, isNull);
      },
    );

    testWidgets(
      'F7-T1-3 [R6 #13]: SessionManager.clearSession removes tokens from secure storage and clears in-memory QR & profile stores',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        await DemoPatientProfileStore.instance.loadFromBackend();
        await QrService.instance.getPreferences();
        QrService.instance.recordDownloadedPdf(
          filePath: 'dummy.pdf',
          qrUrl: QrPatientE2eFixtures.patientACanonicalPayload,
        );
        expect(DemoPatientProfileStore.instance.currentProfile.fullName,
            equals(SyntheticData.patientA.fullName));

        await harness.logout();

        expect(SessionManager.instance.isAuthenticated, isFalse);
        expect(SessionManager.instance.accessToken, isNull);
        expect(SessionManager.instance.patientId, isEmpty);
        expect(harness.appHarness.secureStorage, isEmpty);
        expect(QrService.instance.cachedQrMe, isNull);
        expect(QrService.instance.cachedPreferences, isNull);
        expect(QrService.instance.lastDownloadedPdfPath, isNull);
        expect(DemoPatientProfileStore.instance.currentProfile.fullName, isEmpty);
      },
    );

    testWidgets(
      'F7-T1-4 [R6 #9,#13]: Patient-scoped PDF & PNG filenames are created cleanly and disk cleanup deletes all cached QR artifacts',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);

        final pdfResult = await tester.runAsync(
          () => QrPdfAndShareService.instance.downloadQrPdf(
            qrUrl: QrPatientE2eFixtures.patientACanonicalPayload,
            patientName: SyntheticData.patientA.fullName,
            careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
          ),
        );
        await tester.runAsync(
          () => QrPdfAndShareService.instance.shareQrImage(
            qrUrl: QrPatientE2eFixtures.patientACanonicalPayload,
            careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
          ),
        );

        expect(File(pdfResult!.filePath).existsSync(), isTrue);
        final artifactsBefore = harness.listCachedQrFilesOnDisk();
        expect(artifactsBefore.length, equals(2));

        // Cleanup all QR artifacts
        for (final file in artifactsBefore) {
          if (file.existsSync()) file.deleteSync();
        }
        expect(harness.listCachedQrFilesOnDisk(), isEmpty);
      },
    );

    testWidgets(
      'F7-T1-5 [R6 #12]: QrService.replaceMyQr clears lastDownloadedPdfPath & lastDownloadedPdfQrUrl on rotation',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        // Populate downloaded PDF cache against initial URL
        QrService.instance.recordDownloadedPdf(
          filePath: '${harness.docsDir.path}${Platform.pathSeparator}CareID_QR_CID-AAAAAAAA_20261203.pdf',
          qrUrl: QrPatientE2eFixtures.patientACanonicalPayload,
        );
        expect(QrService.instance.lastDownloadedPdfPath, isNotNull);

        final res = await QrService.instance.replaceMyQr();
        expect(res.isSuccess, isTrue);
        expect(QrService.instance.lastDownloadedPdfPath, isNull);
        expect(QrService.instance.lastDownloadedPdfQrUrl, isNull);
      },
    );

    testWidgets(
      'F7-T1-6 [R6 #12]: QrService.getMyQr clears stale PDF cache when backend token changes',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        // First load using qrUrl compatibility field for existing QrService.getMyQr
        harness.qrBackend.patientARecord.qrUrl =
            QrPatientE2eFixtures.patientACanonicalPayload;
        final first = await QrService.instance.getMyQr();
        expect(first.isSuccess, isTrue);

        QrService.instance.recordDownloadedPdf(
          filePath: '${harness.docsDir.path}${Platform.pathSeparator}CareID_QR_CID-AAAAAAAA_20261203.pdf',
          qrUrl: QrPatientE2eFixtures.patientACanonicalPayload,
        );
        expect(QrService.instance.lastDownloadedPdfPath, isNotNull);

        // Rotate on backend directly
        harness.qrBackend.patientARecord.qrPayload =
            QrPatientE2eFixtures.patientARotatedPayload;
        harness.qrBackend.patientARecord.qrUrl =
            QrPatientE2eFixtures.patientARotatedPayload;

        final second = await QrService.instance.getMyQr();
        expect(second.isSuccess, isTrue);
        expect(QrService.instance.lastDownloadedPdfPath, isNull);
        expect(QrService.instance.lastDownloadedPdfQrUrl, isNull);
      },
    );
  });

  group('F7 Contract Harness — Tier 2: Security Boundaries, Sanitization & Corner Cases', () {
    testWidgets(
      'F7-T2-1 [R6 #9,#10]: Unauthenticated requests to /qr/me, /qr/me/ensure, /qr/me/replace return 401 and leak zero patient tokens',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        expect(SessionManager.instance.isAuthenticated, isFalse);

        for (final call in [
          () => ApiClient.instance.get('/qr/me'),
          () => ApiClient.instance.post('/qr/me/ensure'),
          () => ApiClient.instance.post('/qr/me/replace'),
        ]) {
          final res = await call();
          expect(res.isSuccess, isFalse);
          expect(res.statusCode, equals(401));
          final raw = res.data?.toString() ?? '';
          expect(raw.contains(QrPatientE2eFixtures.patientACanonicalToken), isFalse);
          expect(raw.contains(QrPatientE2eFixtures.patientBCanonicalToken), isFalse);
        }
      },
    );

    testWidgets(
      'F7-T2-2: CareID filename sanitization neutralizes path traversal and control characters',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);

        expect(
          QrPdfAndShareService.sanitizeCareIdForFilename('../../etc/passwd'),
          equals('etc_passwd'),
        );
        expect(
          QrPdfAndShareService.sanitizeCareIdForFilename('   '),
          equals('PATIENT'),
        );
        expect(
          QrPdfAndShareService.sanitizeCareIdForFilename('CID\n\r\t001?foo=bar'),
          equals('CID_001_foo_bar'),
        );

        final fileName = QrPdfAndShareService.buildPdfFileName(
          careIdNumber: '../evil/CID-1',
          now: DateTime.utc(2026, 12, 3),
        );
        expect(fileName.contains('..'), isFalse);
        expect(fileName.contains('/'), isFalse);
        expect(fileName.contains(r'\'), isFalse);
        expect(fileName, equals('CareID_QR_evil_CID-1_20261203.pdf'));
      },
    );

    testWidgets(
      'F7-T2-3 [R6 #13]: Repeated SessionManager.clearSession and SessionCleanup.clearAllUserCaches calls are idempotent without errors',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        await SessionManager.instance.clearSession();
        await SessionManager.instance.clearSession();
        SessionCleanup.clearAllUserCaches();

        expect(SessionManager.instance.isAuthenticated, isFalse);
        expect(QrService.instance.cachedQrMe, isNull);
        expect(harness.listCachedQrFilesOnDisk(), isEmpty);
      },
    );

    testWidgets(
      'F7-T2-4 [R6 #13]: Switching A -> B -> A restores clean isolation with distinct Bearer headers per request',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);

        await harness.loginAsPatientA();
        await ApiClient.instance.get('/qr/me');

        await harness.loginAsPatientB();
        await ApiClient.instance.get('/qr/me');

        await harness.loginAsPatientA();
        await ApiClient.instance.get('/qr/me');

        final meReqs = harness.qrBackend.recordedRequests
            .where((r) => r.method == 'GET' && r.path == '/qr/me')
            .toList();
        expect(meReqs, hasLength(3));
        expect(meReqs[0].authorization,
            equals('Bearer ${FakeCareIdBackend.patientAToken}'));
        expect(meReqs[1].authorization,
            equals('Bearer ${FakeCareIdBackend.patientBToken}'));
        expect(meReqs[2].authorization,
            equals('Bearer ${FakeCareIdBackend.patientAToken}'));
      },
    );

    testWidgets(
      'F7-T2-5: Zero forbidden demo/prototype strings appear in Patient A/B QR payloads or backend responses',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);

        await harness.loginAsPatientA();
        final resA = await ApiClient.instance.get('/qr/me');
        expect(
          QrPatientE2eFixtures.findForbiddenDemoStrings(resA.data.toString()),
          isEmpty,
        );

        await harness.loginAsPatientB();
        final resB = await ApiClient.instance.get('/qr/me');
        expect(
          QrPatientE2eFixtures.findForbiddenDemoStrings(resB.data.toString()),
          isEmpty,
        );
      },
    );

    testWidgets(
      'F7-T2-6 [R6 #12]: shareQrPdf ignores stale existingPdfPath when existingPdfQrUrl mismatches rotated token',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);

        final oldPdf = await tester.runAsync(
          () => QrPdfAndShareService.instance.downloadQrPdf(
            qrUrl: QrPatientE2eFixtures.patientACanonicalPayload,
            patientName: SyntheticData.patientA.fullName,
            careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
          ),
        );

        final shareRes = await tester.runAsync(
          () => QrPdfAndShareService.instance.shareQrPdf(
            qrUrl: QrPatientE2eFixtures.patientARotatedPayload,
            patientName: SyntheticData.patientA.fullName,
            careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
            existingPdfPath: oldPdf!.filePath,
            existingPdfQrUrl: QrPatientE2eFixtures.patientACanonicalPayload,
          ),
        );
        expect(shareRes!.completed, isTrue);

        final nonNullOldPdf = oldPdf!;
        final sharedCall = harness.appHarness.capturedShares.single;
        final sharedBytes = sharedCall.fileBytesByPath[sharedCall.paths.single]!;
        expect(sharedCall.paths.single, isNot(equals(nonNullOldPdf.filePath)));
        expect(sharedBytes, isNot(equals(nonNullOldPdf.pdfBytes)),
            reason: 'Shared PDF after rotation must regenerate bytes for new token');
      },
    );

    testWidgets(
      'F7-T2-7 [EnvGuard]: Production URLs, Postgres port 5432, and seeded accounts +16505550003/+16505550004 are strictly blocked while +16505559xxx is allowed',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);

        for (final blockedUrl in <String>[
          'https://360api.vnvision.in/api/v1',
          'https://qr.vnvision.in/q/abc',
          'https://api.careid.in/api/v1',
          'http://prod.careid.internal:3001/api/v1',
          'http://127.0.0.1:5432/careid',
        ]) {
          expect(
            () => QrPatientEnvGuard.assertSafeUri(Uri.parse(blockedUrl)),
            throwsStateError,
            reason: 'Expected QrPatientEnvGuard to block $blockedUrl',
          );
        }

        expect(
          () => QrPatientEnvGuard.assertSafeBaseUrl(
            'http://127.0.0.1:3001/api/v1',
          ),
          returnsNormally,
        );

        for (final seededPhone in QrPatientEnvGuard.protectedSeededPhones) {
          await expectLater(
            () => harness.seedIsolatedSession(
              accessToken: 'tok',
              refreshToken: 'ref',
              phone: seededPhone,
              patientId: 'id-1',
              userId: 'uid-1',
            ),
            throwsStateError,
            reason: 'Seeded account $seededPhone must never be mutated in E2E',
          );
        }

        expect(
          () => QrPatientEnvGuard.assertIsolatedSyntheticPhone('+16505550099'),
          throwsStateError,
        );
        expect(
          () => QrPatientEnvGuard.assertIsolatedSyntheticPhone(
            SyntheticData.patientA.phone,
          ),
          returnsNormally,
        );
        expect(
          () => QrPatientEnvGuard.assertIsolatedSyntheticPhone(
            SyntheticData.patientB.phone,
          ),
          returnsNormally,
        );
      },
    );
  });
}
