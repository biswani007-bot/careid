import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/features/qr/data/qr_pdf_and_share_service.dart';
import 'package:care_id_patient_app/features/qr/data/qr_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../e2e/helpers/e2e_app_harness.dart';
import '../../e2e/helpers/synthetic_data.dart';
import '../support/qr_patient_e2e_backend.dart';
import '../support/qr_patient_e2e_fixtures.dart';

void main() {
  group('F6 Contract Harness — Tier 1: Patient Canonical QR Display & Sharing (Happy Path)', () {
    testWidgets(
      'F6-T1-1 [R6 #1,#8]: GET /qr/me and POST /qr/me/ensure issue canonical CAREID-QR-V1:<token> with qrUrl=null and zero PII/URLs',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        final meRes = await ApiClient.instance.get('/qr/me');
        expect(meRes.isSuccess, isTrue);
        expect(meRes.statusCode, equals(200));

        final meData =
            Map<String, dynamic>.from((meRes.data as Map)['data'] as Map);
        expect(meData['status'], equals('ACTIVE'));
        expect(meData['qrSharingEnabled'], isTrue);
        expect(meData['qrUrl'], isNull,
            reason: 'Newly issued Patient QR must not expose public qrUrl');

        final qrPayload = meData['qrPayload']?.toString();
        QrPatientE2eFixtures.assertCanonicalZeroPiiPayload(
          qrPayload,
          patientName: SyntheticData.patientA.fullName,
          phone: SyntheticData.patientA.phone,
          email: SyntheticData.patientA.email,
          careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
          patientId: FakeCareIdBackend.patientAProfileId,
          userId: FakeCareIdBackend.patientAUserId,
        );

        final ensureRes = await ApiClient.instance.post('/qr/me/ensure');
        expect(ensureRes.isSuccess, isTrue);
        final ensureData =
            Map<String, dynamic>.from((ensureRes.data as Map)['data'] as Map);
        expect(ensureData['qrPayload'], equals(qrPayload));
        expect(ensureData['qrUrl'], isNull);
      },
    );

    testWidgets(
      'F6-T1-2 [R6 #12]: POST /qr/me/replace rotates canonical CAREID-QR-V1:<token>, invalidates prior token, and preserves CareID number',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        final beforeRes = await ApiClient.instance.get('/qr/me');
        final beforeData =
            Map<String, dynamic>.from((beforeRes.data as Map)['data'] as Map);
        final initialPayload = beforeData['qrPayload'] as String;
        final initialCareId = beforeData['careIdNumber'] as String;

        final replaceRes = await ApiClient.instance.post('/qr/me/replace');
        expect(replaceRes.isSuccess, isTrue);
        final replaceData =
            Map<String, dynamic>.from((replaceRes.data as Map)['data'] as Map);
        final rotatedPayload = replaceData['qrPayload'] as String;

        expect(replaceData['replaced'], isTrue);
        expect(replaceData['careIdNumber'], equals(initialCareId));
        expect(replaceData['qrUrl'], isNull);
        expect(rotatedPayload, isNot(equals(initialPayload)));
        QrPatientE2eFixtures.assertCanonicalZeroPiiPayload(
          rotatedPayload,
          patientName: SyntheticData.patientA.fullName,
          careIdNumber: initialCareId,
        );
        expect(
          harness.qrBackend.patientARecord.invalidatedTokens,
          contains(initialPayload),
        );
      },
    );

    testWidgets(
      'F6-T1-3 [R6 #1]: QrPdfAndShareService.generateQrPngBytes renders deterministic 1024x1024 PNG encoding canonical payload',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);

        final pngA = await tester.runAsync(
          () => QrPdfAndShareService.instance.generateQrPngBytes(
            QrPatientE2eFixtures.patientACanonicalPayload,
          ),
        );
        final pngA2 = await tester.runAsync(
          () => QrPdfAndShareService.instance.generateQrPngBytes(
            QrPatientE2eFixtures.patientACanonicalPayload,
          ),
        );
        final pngB = await tester.runAsync(
          () => QrPdfAndShareService.instance.generateQrPngBytes(
            QrPatientE2eFixtures.patientBCanonicalPayload,
          ),
        );

        expect(pngA, isNotNull);
        expect(pngA!.sublist(0, 8),
            equals(<int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]));
        expect(pngA, equals(pngA2),
            reason: 'Identical canonical payload must render deterministic PNG');
        expect(pngA, isNot(equals(pngB)),
            reason: 'Distinct patient tokens must render distinct QR PNGs');

        final codec = await tester.runAsync(
          () => ui.instantiateImageCodec(pngA),
        );
        final frame = await tester.runAsync(() => codec!.getNextFrame());
        expect(frame!.image.width, equals(1024));
        expect(frame.image.height, equals(1024));
      },
    );

    testWidgets(
      'F6-T1-4 [R6 #1]: QrPdfAndShareService.downloadQrPdf writes valid %PDF-1.4 file with canonical QR and omits private clinical fields',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);

        final now = DateTime.utc(2026, 12, 3, 10, 30);
        final result = await tester.runAsync(
          () => QrPdfAndShareService.instance.downloadQrPdf(
            qrUrl: QrPatientE2eFixtures.patientACanonicalPayload,
            patientName: SyntheticData.patientA.fullName,
            careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
            issuedAt: now,
            expiresAt: now.add(const Duration(hours: 24)),
            now: now,
          ),
        );

        expect(result, isNotNull);
        expect(result!.fileName, equals('CareID_QR_CID-AAAAAAAA_20261203.pdf'));
        expect(result.qrUrl, equals(QrPatientE2eFixtures.patientACanonicalPayload));
        final file = File(result.filePath);
        expect(file.existsSync(), isTrue);

        final pdfHeader = ascii.decode(result.pdfBytes.sublist(0, 5));
        expect(pdfHeader, equals('%PDF-'));
        final pdfContent = latin1.decode(result.pdfBytes);
        expect(pdfContent.contains('%%EOF'), isTrue);
        // Never leak DOB, phone, email, or address as plaintext in PDF bytes
        expect(pdfContent.contains(SyntheticData.patientA.phone), isFalse);
        expect(pdfContent.contains(SyntheticData.patientA.email), isFalse);
        expect(pdfContent.contains(SyntheticData.patientA.address), isFalse);
        expect(pdfContent.contains(SyntheticData.patientA.dateOfBirth), isFalse);
      },
    );

    testWidgets(
      'F6-T1-5 [R6 #1]: shareQrImage & shareQrPdf invoke ShareParams with canonical artifact bytes without regenerating token',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        final imgRes = await tester.runAsync(
          () => QrPdfAndShareService.instance.shareQrImage(
            qrUrl: QrPatientE2eFixtures.patientACanonicalPayload,
            careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
          ),
        );
        expect(imgRes!.completed, isTrue);

        final pdfRes = await tester.runAsync(
          () => QrPdfAndShareService.instance.shareQrPdf(
            qrUrl: QrPatientE2eFixtures.patientACanonicalPayload,
            patientName: SyntheticData.patientA.fullName,
            careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
          ),
        );
        expect(pdfRes!.completed, isTrue);

        expect(harness.appHarness.capturedShares, hasLength(2));
        final firstShare = harness.appHarness.capturedShares[0];
        final secondShare = harness.appHarness.capturedShares[1];
        expect(firstShare.mimeTypes, equals(<String>['image/png']));
        expect(secondShare.mimeTypes, equals(<String>['application/pdf']));
        expect(firstShare.uri, isNull,
            reason: 'Sharing QR image must not attach a public URI');
        expect(
          harness.qrBackend.countRequests('POST', '/qr/me/replace'),
          equals(0),
          reason: 'Sharing must reuse active QR without regenerating token',
        );
      },
    );

    testWidgets(
      'F6-T1-6: QrService.getPreferences & updatePreferences persist sharing toggle and field visibility',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        final initialPrefs = await QrService.instance.getPreferences();
        expect(initialPrefs.isSuccess, isTrue);
        expect(initialPrefs.data!.qrSharingEnabled, isTrue);
        expect(initialPrefs.data!.fields.bloodGroup, isFalse);

        final updated = await QrService.instance.updatePreferences(
          initialPrefs.data!.copyWith(
            fields: initialPrefs.data!.fields.copyWith(bloodGroup: true),
          ),
        );
        expect(updated.isSuccess, isTrue);
        expect(updated.data!.fields.bloodGroup, isTrue);
        expect(
          QrService.instance.cachedPreferences?.fields.bloodGroup,
          isTrue,
        );
      },
    );
  });

  group('F6 Contract Harness — Tier 2: Boundary, Error Propagation & Timeout Cases', () {
    testWidgets(
      'F6-T2-1 [R6 #15]: HTTP 409 QR_SHARING_DISABLED preserves decodedData in ApiClient and extractErrorCode resolves QR_SHARING_DISABLED',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        harness.qrBackend.patientARecord.qrSharingEnabled = false;
        harness.qrBackend.patientARecord.status = 'DISABLED';

        // Flat error body variant
        final flatRes = await ApiClient.instance.post('/qr/me/ensure');
        expect(flatRes.isSuccess, isFalse);
        expect(flatRes.statusCode, equals(409));
        expect(flatRes.data, isA<Map<String, dynamic>>());
        expect(
          QrService.instance.extractErrorCode(flatRes),
          equals(QrPatientE2eFixtures.sharingDisabledCode),
        );
        expect(
          flatRes.errorMessage,
          contains('Public QR sharing is disabled'),
        );

        // Wrapped { data: { code } } error body variant
        harness.qrBackend.wrap409InDataEnvelope = true;
        final wrappedRes = await ApiClient.instance.post('/qr/me/ensure');
        expect(wrappedRes.isSuccess, isFalse);
        expect(wrappedRes.statusCode, equals(409));
        expect(
          QrService.instance.extractErrorCode(wrappedRes),
          equals(QrPatientE2eFixtures.sharingDisabledCode),
        );
      },
    );

    testWidgets(
      'F6-T2-2 [R6 #14]: TimeoutException during GET /qr/me returns statusCode 408 without throwing or fabricating fallback QR',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        harness.qrBackend.queueFaultForNextQrCall(
          QrBackendFaultMode.timeoutException,
        );

        final res = await ApiClient.instance.get('/qr/me');
        expect(res.isSuccess, isFalse);
        expect(res.statusCode, equals(408));
        expect(res.errorMessage?.toLowerCase(), contains('timed out'));
        expect(QrService.instance.cachedQrMe, isNull);
      },
    );

    testWidgets(
      'F6-T2-3 [R6 #15]: Backend 500 and 503 errors on /qr/me & /qr/me/replace propagate failure status and server error message',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        harness.qrBackend.queueFaultForNextQrCall(QrBackendFaultMode.server500);
        final err500 = await ApiClient.instance.get('/qr/me');
        expect(err500.isSuccess, isFalse);
        expect(err500.statusCode, equals(500));
        expect(err500.errorMessage, contains('Internal QR verification service error'));

        harness.qrBackend.queueFaultForNextQrCall(
          QrBackendFaultMode.serviceUnavailable503,
        );
        final err503 = await ApiClient.instance.post('/qr/me/replace');
        expect(err503.isSuccess, isFalse);
        expect(err503.statusCode, equals(503));
        expect(err503.errorMessage, contains('temporarily unavailable'));
      },
    );

    testWidgets(
      'F6-T2-4 [R6 #4]: Live expiry boundary — expiresAt <= now marks QrMeData inactive (isExpiredByClock=true, isActiveAndUsable=false)',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);

        final past = DateTime.now().toUtc().subtract(const Duration(seconds: 2));
        final expiredJson = QrPatientE2eFixtures.buildQrMeDataMap(
          id: 'qr-exp-1',
          status: 'ACTIVE',
          qrPayload: QrPatientE2eFixtures.patientACanonicalPayload,
          qrUrl: QrPatientE2eFixtures.patientACanonicalPayload,
          qrSharingEnabled: true,
          patientName: SyntheticData.patientA.fullName,
          careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
          issuedAt: past.subtract(const Duration(hours: 24)),
          expiresAt: past,
        );

        final parsed = QrMeData.fromJson(expiredJson);
        expect(parsed.status, equals(QrStatus.active));
        expect(parsed.isExpiredByClock, isTrue);
        expect(parsed.isActiveAndUsable, isFalse,
            reason: 'Expired QR must never be treated as active');
      },
    );

    testWidgets(
      'F6-T2-5 [R6 #1,#8]: Empty/whitespace payload throws ArgumentError in PDF/PNG generators and adversarial PII/URL payloads fail canonical validation',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);

        await expectLater(
          () => QrPdfAndShareService.instance.buildQrPdfBytes(
            qrUrl: '   ',
            patientName: SyntheticData.patientA.fullName,
            careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
          ),
          throwsArgumentError,
        );
        await expectLater(
          () => QrPdfAndShareService.instance.generateQrPngBytes(''),
          throwsArgumentError,
        );

        expect(
          QrPatientE2eFixtures.isCanonicalCareIdQrPayload(
            'https://qr.vnvision.in/q/${QrPatientE2eFixtures.patientACanonicalToken}',
          ),
          isFalse,
        );
        expect(
          QrPatientE2eFixtures.isCanonicalCareIdQrPayload(
            'CAREID-QR-V1:short',
          ),
          isFalse,
        );
        expect(
          QrPatientE2eFixtures.isCanonicalCareIdQrPayload(
            'CAREID-QR-V1:${FakeCareIdBackend.patientAProfileId}?name=Alex',
          ),
          isFalse,
        );
      },
    );

    testWidgets(
      'F6-T2-6 [R6 #5,#14]: POST /qr/me/revoke clears qrPayload and SocketException returns statusCode 0 offline error',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        final revokeRes = await ApiClient.instance.post('/qr/me/revoke');
        expect(revokeRes.isSuccess, isTrue);
        final revokeData =
            Map<String, dynamic>.from((revokeRes.data as Map)['data'] as Map);
        expect(revokeData['status'], equals('REVOKED'));
        expect(revokeData['qrPayload'], isNull);
        expect(revokeData['qrUrl'], isNull);
        expect(revokeData['revokedAt'], isNotNull);

        harness.qrBackend.queueFaultForNextQrCall(
          QrBackendFaultMode.socketRefused,
        );
        final offlineRes = await ApiClient.instance.get('/qr/me');
        expect(offlineRes.isSuccess, isFalse);
        expect(offlineRes.statusCode, equals(0));
        expect(offlineRes.errorMessage, contains('Unable to connect to CareID server'));
      },
    );
  });
}
