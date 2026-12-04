import 'dart:io';

import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/features/qr/data/qr_pdf_and_share_service.dart';
import 'package:care_id_patient_app/features/qr/data/qr_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../e2e/helpers/synthetic_data.dart';
import '../support/qr_patient_e2e_backend.dart';
import '../support/qr_patient_e2e_fixtures.dart';

void main() {
  group('Patient App Contract Harness — Tier 3: Cross-Feature Pairwise Interactions', () {
    testWidgets(
      'T3-1 [F6 x F7 | R6 #9,#13]: Patient A QR + PDF/PNG artifacts -> Account switch to Patient B isolates identity and prevents cross-contamination',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);

        // Patient A session
        await harness.loginAsPatientA();
        final resA = await ApiClient.instance.get('/qr/me');
        final dataA = Map<String, dynamic>.from((resA.data as Map)['data'] as Map);
        final payloadA = dataA['qrPayload'] as String;
        final pdfA = await tester.runAsync(
          () => QrPdfAndShareService.instance.downloadQrPdf(
            qrUrl: payloadA,
            patientName: SyntheticData.patientA.fullName,
            careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
          ),
        );
        QrService.instance.recordDownloadedPdf(
          filePath: pdfA!.filePath,
          qrUrl: payloadA,
        );

        // Account switch A -> B clears in-memory QR caches
        await harness.loginAsPatientB();
        expect(QrService.instance.cachedQrMe, isNull);
        expect(QrService.instance.lastDownloadedPdfPath, isNull);

        // Patient B fetches own QR and generates own PDF
        final resB = await ApiClient.instance.get('/qr/me');
        final dataB = Map<String, dynamic>.from((resB.data as Map)['data'] as Map);
        final payloadB = dataB['qrPayload'] as String;
        expect(payloadB, isNot(equals(payloadA)));

        final pdfB = await tester.runAsync(
          () => QrPdfAndShareService.instance.downloadQrPdf(
            qrUrl: payloadB,
            patientName: SyntheticData.patientB.fullName,
            careIdNumber: QrPatientE2eFixtures.patientBCareIdNumber,
          ),
        );
        expect(pdfB!.fileName, contains(QrPatientE2eFixtures.patientBCareIdNumber));
        expect(pdfB.pdfBytes, isNot(equals(pdfA.pdfBytes)));
      },
    );

    testWidgets(
      'T3-2 [F6 Refresh x Replace x PDF Share | R6 #12]: Refresh -> Download PDF -> Rotate QR -> Share PDF produces rotated QR bytes',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        final meRes = await ApiClient.instance.get('/qr/me');
        final initialPayload =
            (meRes.data as Map)['data']['qrPayload'] as String;

        final initialPdf = await tester.runAsync(
          () => QrPdfAndShareService.instance.downloadQrPdf(
            qrUrl: initialPayload,
            patientName: SyntheticData.patientA.fullName,
            careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
          ),
        );
        QrService.instance.recordDownloadedPdf(
          filePath: initialPdf!.filePath,
          qrUrl: initialPayload,
        );

        // Rotate via POST /qr/me/replace
        final replaceRes = await ApiClient.instance.post('/qr/me/replace');
        expect(replaceRes.isSuccess, isTrue);
        final rotatedPayload =
            (replaceRes.data as Map)['data']['qrPayload'] as String;
        expect(rotatedPayload, isNot(equals(initialPayload)));
        QrService.instance.clearDownloadedPdfCache();

        // Subsequent PDF share must NOT reuse initialPdf bytes
        final shareRes = await tester.runAsync(
          () => QrPdfAndShareService.instance.shareQrPdf(
            qrUrl: rotatedPayload,
            patientName: SyntheticData.patientA.fullName,
            careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
            existingPdfPath: QrService.instance.lastDownloadedPdfPath,
            existingPdfQrUrl: QrService.instance.lastDownloadedPdfQrUrl,
          ),
        );
        expect(shareRes!.completed, isTrue);
        final sharedCall = harness.appHarness.capturedShares.single;
        final sharedBytes = sharedCall.fileBytesByPath[sharedCall.paths.single]!;
        expect(sharedBytes, isNot(equals(initialPdf.pdfBytes)));
      },
    );

    testWidgets(
      'T3-3 [F6 Preferences x 409 Error x Recovery | R6 #15]: Disable sharing -> 409 QR_SHARING_DISABLED -> Re-enable -> Canonical QR restored',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        // Disable sharing
        final disableRes = await QrService.instance.updatePreferences(
          const QrPreferencesData(qrSharingEnabled: false),
        );
        expect(disableRes.isSuccess, isTrue);
        expect(disableRes.data!.qrSharingEnabled, isFalse);

        // Ensure must fail with 409 QR_SHARING_DISABLED
        final blockedRes = await ApiClient.instance.post('/qr/me/ensure');
        expect(blockedRes.statusCode, equals(409));
        expect(
          QrService.instance.extractErrorCode(blockedRes),
          equals(QrPatientE2eFixtures.sharingDisabledCode),
        );

        // Re-enable sharing
        final enableRes = await QrService.instance.updatePreferences(
          const QrPreferencesData(qrSharingEnabled: true),
        );
        expect(enableRes.isSuccess, isTrue);
        expect(enableRes.data!.qrSharingEnabled, isTrue);

        // Ensure succeeds with canonical payload
        final recoveredRes = await ApiClient.instance.post('/qr/me/ensure');
        expect(recoveredRes.isSuccess, isTrue);
        final recoveredPayload =
            (recoveredRes.data as Map)['data']['qrPayload'] as String?;
        QrPatientE2eFixtures.assertCanonicalZeroPiiPayload(recoveredPayload);
      },
    );

    testWidgets(
      'T3-4 [F6 Expiry x Replace Renewal | R6 #4,#12]: Expired QR transitions inactive by clock and renews via replace',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        // Set short-lived expiry in the past
        final expiredAt =
            DateTime.now().toUtc().subtract(const Duration(seconds: 1));
        harness.qrBackend.patientARecord.expiresAt = expiredAt;

        final meRes = await ApiClient.instance.get('/qr/me');
        final meMap = Map<String, dynamic>.from((meRes.data as Map)['data'] as Map);
        final parsedExpired = QrMeData.fromJson(<String, dynamic>{
          ...meMap,
          'qrUrl': meMap['qrPayload'],
        });
        expect(parsedExpired.isExpiredByClock, isTrue);
        expect(parsedExpired.isActiveAndUsable, isFalse);

        // Replace renews with future 24h expiry & fresh token
        final replaceRes = await ApiClient.instance.post('/qr/me/replace');
        expect(replaceRes.isSuccess, isTrue);
        final renewedMap =
            Map<String, dynamic>.from((replaceRes.data as Map)['data'] as Map);
        final parsedRenewed = QrMeData.fromJson(<String, dynamic>{
          ...renewedMap,
          'qrUrl': renewedMap['qrPayload'],
        });
        expect(parsedRenewed.isExpiredByClock, isFalse);
        expect(parsedRenewed.isActiveAndUsable, isTrue);
      },
    );

    testWidgets(
      'T3-5 [F6 Public URL Exclusion | R6 #1,#8]: Newly generated Patient QR never contains public URL and ShareParams shares binary artifacts only',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        final ensureRes = await ApiClient.instance.post('/qr/me/ensure');
        final data =
            Map<String, dynamic>.from((ensureRes.data as Map)['data'] as Map);
        expect(data['qrUrl'], isNull);
        final payload = data['qrPayload'] as String;
        QrPatientE2eFixtures.assertCanonicalZeroPiiPayload(payload);

        await tester.runAsync(
          () => QrPdfAndShareService.instance.shareQrImage(
            qrUrl: payload,
            careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
          ),
        );
        final share = harness.appHarness.capturedShares.single;
        expect(share.uri, isNull);
        expect(share.text, isNull);
        expect(File(share.paths.single).existsSync(), isTrue);
      },
    );
  });
}
