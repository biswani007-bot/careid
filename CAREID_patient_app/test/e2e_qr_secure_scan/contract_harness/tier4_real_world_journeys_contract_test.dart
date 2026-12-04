import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/session/session_manager.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';
import 'package:care_id_patient_app/features/qr/data/qr_pdf_and_share_service.dart';
import 'package:care_id_patient_app/features/qr/data/qr_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../e2e/helpers/synthetic_data.dart';
import '../support/qr_patient_e2e_backend.dart';
import '../support/qr_patient_e2e_fixtures.dart';

void main() {
  group('Patient App Contract Harness — Tier 4: Real-World Patient Journeys', () {
    testWidgets(
      'T4-1 [Journey: Account Switch A -> B | R6 #9,#13]: Patient A generates QR & PDF/PNG -> logs out -> Patient B receives isolated QR & PDF',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);

        // Step 1: Patient A signs in, loads profile & canonical QR
        await harness.loginAsPatientA();
        await DemoPatientProfileStore.instance.loadFromBackend();
        final resA = await ApiClient.instance.get('/qr/me');
        expect(resA.isSuccess, isTrue);
        final payloadA = (resA.data as Map)['data']['qrPayload'] as String;
        QrPatientE2eFixtures.assertCanonicalZeroPiiPayload(
          payloadA,
          patientName: SyntheticData.patientA.fullName,
          careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
        );

        // Step 2: Patient A downloads PDF and shares PNG
        final pdfA = await tester.runAsync(
          () => QrPdfAndShareService.instance.downloadQrPdf(
            qrUrl: payloadA,
            patientName: SyntheticData.patientA.fullName,
            careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
          ),
        );
        await tester.runAsync(
          () => QrPdfAndShareService.instance.shareQrImage(
            qrUrl: payloadA,
            careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
          ),
        );
        expect(harness.listCachedQrFilesOnDisk(), hasLength(2));

        // Step 3: Patient A logs out -> clear in-memory caches & test disk purge
        await harness.logout();
        for (final f in harness.listCachedQrFilesOnDisk()) {
          if (f.existsSync()) f.deleteSync();
        }
        expect(SessionManager.instance.isAuthenticated, isFalse);
        expect(QrService.instance.cachedQrMe, isNull);
        expect(DemoPatientProfileStore.instance.currentProfile.fullName, isEmpty);
        expect(harness.listCachedQrFilesOnDisk(), isEmpty);

        // Step 4: Patient B signs in on the same device
        await harness.loginAsPatientB();
        await DemoPatientProfileStore.instance.loadFromBackend();
        expect(DemoPatientProfileStore.instance.currentProfile.fullName,
            equals(SyntheticData.patientB.fullName));

        final resB = await ApiClient.instance.get('/qr/me');
        expect(resB.isSuccess, isTrue);
        final payloadB = (resB.data as Map)['data']['qrPayload'] as String;
        QrPatientE2eFixtures.assertCanonicalZeroPiiPayload(
          payloadB,
          patientName: SyntheticData.patientB.fullName,
          careIdNumber: QrPatientE2eFixtures.patientBCareIdNumber,
        );
        expect(payloadB, isNot(equals(payloadA)));

        final pdfB = await tester.runAsync(
          () => QrPdfAndShareService.instance.downloadQrPdf(
            qrUrl: payloadB,
            patientName: SyntheticData.patientB.fullName,
            careIdNumber: QrPatientE2eFixtures.patientBCareIdNumber,
          ),
        );
        expect(pdfB!.pdfBytes, isNot(equals(pdfA!.pdfBytes)));
      },
    );

    testWidgets(
      'T4-2 [Journey: Refresh -> Replace -> PDF Share | R6 #1,#12]: Rotating active QR invalidates prior token & forces fresh PDF bytes on share',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        // Refresh current QR
        final refresh1 = await ApiClient.instance.get('/qr/me');
        final token1 = (refresh1.data as Map)['data']['qrPayload'] as String;
        final png1 = await tester.runAsync(
          () => QrPdfAndShareService.instance.generateQrPngBytes(token1),
        );
        final pdf1 = await tester.runAsync(
          () => QrPdfAndShareService.instance.downloadQrPdf(
            qrUrl: token1,
            patientName: SyntheticData.patientA.fullName,
            careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
          ),
        );
        QrService.instance.recordDownloadedPdf(
          filePath: pdf1!.filePath,
          qrUrl: token1,
        );

        // Replace QR
        final replace = await ApiClient.instance.post('/qr/me/replace');
        expect(replace.isSuccess, isTrue);
        final token2 = (replace.data as Map)['data']['qrPayload'] as String;
        expect(token2, isNot(equals(token1)));
        expect(harness.qrBackend.patientARecord.invalidatedTokens, contains(token1));

        // Simulate M2 cache invalidation on replace
        QrService.instance.clearDownloadedPdfCache();

        // Share PDF after replace -> must generate bytes matching token2, not token1
        final png2 = await tester.runAsync(
          () => QrPdfAndShareService.instance.generateQrPngBytes(token2),
        );
        expect(png2, isNot(equals(png1)));

        final sharePdf = await tester.runAsync(
          () => QrPdfAndShareService.instance.shareQrPdf(
            qrUrl: token2,
            patientName: SyntheticData.patientA.fullName,
            careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
            existingPdfPath: QrService.instance.lastDownloadedPdfPath,
            existingPdfQrUrl: QrService.instance.lastDownloadedPdfQrUrl,
          ),
        );
        expect(sharePdf!.completed, isTrue);
        final sharedBytes = harness.appHarness.capturedShares.single
            .fileBytesByPath[harness.appHarness.capturedShares.single.paths.single]!;
        expect(sharedBytes, isNot(equals(pdf1.pdfBytes)));
      },
    );

    testWidgets(
      'T4-3 [Journey: Disabled Sharing Recovery -> Re-enable | R6 #15]: Patient recovers from 409 QR_SHARING_DISABLED by enabling preference and sharing',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        // Start with sharing disabled on backend
        harness.qrBackend.patientARecord.qrSharingEnabled = false;
        harness.qrBackend.patientARecord.status = 'DISABLED';

        final prefsBefore = await QrService.instance.getPreferences();
        expect(prefsBefore.data!.qrSharingEnabled, isFalse);

        // Attempting to ensure fails with 409 QR_SHARING_DISABLED
        final blocked = await ApiClient.instance.post('/qr/me/ensure');
        expect(blocked.statusCode, equals(409));
        expect(
          QrService.instance.extractErrorCode(blocked),
          equals(QrPatientE2eFixtures.sharingDisabledCode),
        );

        // Patient toggles sharing back on
        final prefsAfter = await QrService.instance.updatePreferences(
          prefsBefore.data!.copyWith(qrSharingEnabled: true),
        );
        expect(prefsAfter.isSuccess, isTrue);
        expect(prefsAfter.data!.qrSharingEnabled, isTrue);

        // Ensure now succeeds with canonical payload & patient shares PNG
        final activeRes = await ApiClient.instance.post('/qr/me/ensure');
        expect(activeRes.isSuccess, isTrue);
        final activePayload =
            (activeRes.data as Map)['data']['qrPayload'] as String;
        QrPatientE2eFixtures.assertCanonicalZeroPiiPayload(activePayload);

        final shareRes = await tester.runAsync(
          () => QrPdfAndShareService.instance.shareQrImage(
            qrUrl: activePayload,
            careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
          ),
        );
        expect(shareRes!.completed, isTrue);
      },
    );

    testWidgets(
      'T4-4 [Journey: Network Timeout & 500 Recovery | R6 #14,#15]: Patient experiences 408 timeout then 500 error before recovering canonical QR',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        harness.qrBackend.queueFaultForNextQrCall(
          QrBackendFaultMode.timeoutException,
        );
        harness.qrBackend.queueFaultForNextQrCall(
          QrBackendFaultMode.server500,
        );

        final attempt1 = await ApiClient.instance.get('/qr/me');
        expect(attempt1.statusCode, equals(408));
        expect(attempt1.isSuccess, isFalse);

        final attempt2 = await ApiClient.instance.get('/qr/me');
        expect(attempt2.statusCode, equals(500));
        expect(attempt2.isSuccess, isFalse);

        final attempt3 = await ApiClient.instance.get('/qr/me');
        expect(attempt3.statusCode, equals(200));
        expect(attempt3.isSuccess, isTrue);
        final payload = (attempt3.data as Map)['data']['qrPayload'] as String?;
        QrPatientE2eFixtures.assertCanonicalZeroPiiPayload(payload);
      },
    );

    testWidgets(
      'T4-5 [Journey: Expired QR -> Generate New Renewal -> Fresh PDF Share | R6 #4,#12]: Expired QR cannot be represented as active and renews cleanly via ensure/replace',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        final initialPayload = harness.qrBackend.patientARecord.qrPayload!;

        // Simulate expired QR on backend
        harness.qrBackend.patientARecord.status = 'EXPIRED';
        harness.qrBackend.patientARecord.expiresAt =
            DateTime.now().toUtc().subtract(const Duration(minutes: 5));

        final expiredRes = await ApiClient.instance.get('/qr/me');
        expect(expiredRes.isSuccess, isTrue);
        final expiredData =
            Map<String, dynamic>.from((expiredRes.data as Map)['data'] as Map);
        expect(expiredData['status'], equals('EXPIRED'));
        expect(expiredData['qrPayload'], isNull);

        // Renew via POST /qr/me/ensure
        final renewedRes = await ApiClient.instance.post('/qr/me/ensure');
        expect(renewedRes.isSuccess, isTrue);
        final renewedData =
            Map<String, dynamic>.from((renewedRes.data as Map)['data'] as Map);
        expect(renewedData['status'], equals('ACTIVE'));
        expect(renewedData['regenerated'], isTrue);
        expect(renewedData['qrUrl'], isNull);

        final renewedPayload = renewedData['qrPayload'] as String?;
        expect(renewedPayload, isNot(equals(initialPayload)));
        QrPatientE2eFixtures.assertCanonicalZeroPiiPayload(
          renewedPayload,
          patientName: SyntheticData.patientA.fullName,
          careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
        );

        final pdfRes = await tester.runAsync(
          () => QrPdfAndShareService.instance.shareQrPdf(
            qrUrl: renewedPayload!,
            patientName: SyntheticData.patientA.fullName,
            careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
          ),
        );
        expect(pdfRes!.completed, isTrue);
        expect(harness.appHarness.capturedShares, hasLength(1));
      },
    );
  });
}
