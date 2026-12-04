import 'package:flutter_test/flutter_test.dart';

import '../helpers/e2e_api_client.dart';
import '../helpers/synthetic_data.dart';

void main() {
  late E2eApiClient api;
  E2eAuthenticatedSession? sharedSessionA;
  E2eAuthenticatedSession? sharedSessionB;

  setUpAll(() async {
    final bootstrapApi = E2eApiClient();
    try {
      if (await bootstrapApi.isBackendReachable()) {
        sharedSessionA = await bootstrapApi.authenticateSyntheticPatient(
          SyntheticData.patientA,
        );
        sharedSessionB = await bootstrapApi.authenticateSyntheticPatient(
          SyntheticData.patientB,
        );
      }
    } finally {
      bootstrapApi.close();
    }
  });

  setUp(() {
    api = E2eApiClient();
  });

  tearDown(() {
    api.close();
  });

  Future<void> requireBackendReachable() async {
    final reachable = await api.isBackendReachable();
    expect(
      reachable,
      isTrue,
      reason:
          'Local integration backend at ${api.baseUrl} must be reachable for API E2E tests',
    );
  }

  Future<E2eAuthenticatedSession> ensureSessionA() async {
    return sharedSessionA ??=
        await api.authenticateSyntheticPatient(SyntheticData.patientA);
  }

  Future<E2eAuthenticatedSession> ensureSessionB() async {
    return sharedSessionB ??=
        await api.authenticateSyntheticPatient(SyntheticData.patientB);
  }

  group('API Contract E2E — Features 9 & 10: Privacy, Attachments & OCR', () {
    test(
      'API.1: Live OTP login works for Patient A & Patient B and /health + /ready return 200',
      () async {
        await requireBackendReachable();
        final health = await api.health();
        final ready = await api.ready();
        expect(health.statusCode, equals(200));
        expect(ready.statusCode, equals(200));

        final sessionA = await ensureSessionA();
        final sessionB = await ensureSessionB();

        expect(sessionA.accessToken, isNotEmpty);
        expect(sessionA.refreshToken, isNotEmpty);
        expect(sessionA.patientProfileId, isNotEmpty);

        expect(sessionB.accessToken, isNotEmpty);
        expect(sessionB.refreshToken, isNotEmpty);
        expect(sessionB.patientProfileId, isNotEmpty);
        expect(
          sessionA.patientProfileId,
          isNot(equals(sessionB.patientProfileId)),
        );
      },
    );

    test(
      'API.2: Fresh login persistence — policy created by Patient A persists across logout & fresh OTP login',
      () async {
        await requireBackendReachable();
        final sessionA1 =
            await api.authenticateSyntheticPatient(SyntheticData.patientA);
        E2eAuthenticatedSession? sessionA2;

        String? createdId;
        try {
          final createRes = await api.createPolicy(
            sessionA1.accessToken,
            SyntheticData.healthPolicy.toBackendPayload(),
          );
          expect(createRes.statusCode, equals(201));
          createdId = createRes.dataMap?['id']?.toString() ?? '';
          expect(createdId, isNotEmpty);
          expect(createRes.dataMap?['verificationStatus'], equals('PENDING'));

          // Logout and re-authenticate with a brand-new OTP session
          await api.logout(
            sessionA1.accessToken,
            refreshToken: sessionA1.refreshToken,
          );
          sessionA2 =
              await api.authenticateSyntheticPatient(SyntheticData.patientA);
          sharedSessionA = sessionA2;

          final policiesRes = await api.listPolicies(sessionA2.accessToken);
          expect(policiesRes.statusCode, equals(200));
          final policies = policiesRes.dataList ?? <Map<String, dynamic>>[];
          final matchedPolicy = policies.firstWhere(
            (p) => p['id']?.toString() == createdId,
            orElse: () => <String, dynamic>{},
          );
          expect(matchedPolicy, isNotEmpty);
          expect(
            matchedPolicy['providerName'],
            equals(SyntheticData.healthProvider),
          );
          expect(
            matchedPolicy['policyNumber'],
            equals(SyntheticData.healthPolicyNumber),
          );
          expect(matchedPolicy['insuranceType'], equals('Health'));

          final cardsRes = await api.listPatientInsuranceCards(
            sessionA2.accessToken,
            'me',
          );
          expect(cardsRes.statusCode, equals(200));
          final cards = cardsRes.dataList ?? <Map<String, dynamic>>[];
          final matchedCard = cards.firstWhere(
            (c) => c['id']?.toString() == createdId,
            orElse: () => <String, dynamic>{},
          );
          expect(
            matchedCard,
            isNotEmpty,
            reason:
                '/patients/me/insurance-cards must return multi-policy records matching /insurance/policies',
          );
          expect(
            matchedCard['providerName'],
            equals(SyntheticData.healthProvider),
          );
          expect(matchedCard['insuranceType'], equals('Health'));
        } finally {
          final cleanupToken = sessionA2?.accessToken ??
              (await ensureSessionA()).accessToken;
          await api.cleanupTracked(cleanupToken);
        }
      },
    );

    test(
      'API.3: Cross-patient 403 IDOR matrix across /patients/:id/insurance-cards, /insurance/policies/:id, and /insurance-cards/:id',
      () async {
        await requireBackendReachable();
        final sessionA = await ensureSessionA();
        final sessionB = await ensureSessionB();

        try {
          final createRes = await api.createPolicy(
            sessionA.accessToken,
            SyntheticData.healthPolicy.toBackendPayload(),
          );
          expect(createRes.statusCode, equals(201));
          final idA = createRes.dataMap?['id']?.toString() ?? '';
          expect(idA, isNotEmpty);

          // Patient B attempting Patient A's collection & mutation endpoints
          expect(
            (await api.listPatientInsuranceCards(
              sessionB.accessToken,
              sessionA.patientProfileId,
            ))
                .statusCode,
            equals(403),
          );
          expect(
            (await api.createPatientInsuranceCard(
              sessionB.accessToken,
              sessionA.patientProfileId,
              SyntheticData.dentalPolicy.toBackendPayload(),
            ))
                .statusCode,
            equals(403),
          );

          // Patient B attempting Patient A's /insurance/policies/:id
          expect(
            (await api.getPolicy(sessionB.accessToken, idA)).statusCode,
            equals(403),
          );
          expect(
            (await api.updatePolicy(
              sessionB.accessToken,
              idA,
              <String, dynamic>{'providerName': 'Unauthorized Update'},
            ))
                .statusCode,
            equals(403),
          );
          expect(
            (await api.deletePolicy(sessionB.accessToken, idA)).statusCode,
            equals(403),
          );

          // Patient B attempting Patient A's /insurance-cards/:id
          expect(
            (await api.getInsuranceCard(sessionB.accessToken, idA)).statusCode,
            equals(403),
          );
          expect(
            (await api.updateInsuranceCard(
              sessionB.accessToken,
              idA,
              <String, dynamic>{'providerName': 'Unauthorized Card Update'},
            ))
                .statusCode,
            equals(403),
          );
          expect(
            (await api.deleteInsuranceCard(sessionB.accessToken, idA))
                .statusCode,
            equals(403),
          );
        } finally {
          await api.cleanupTracked(sessionA.accessToken);
        }
      },
    );

    test(
      'API.4: Unauthenticated 401 rejection on policies, cards, attachments, and OCR',
      () async {
        await requireBackendReachable();

        expect(
          (await api.request('GET', '/insurance/policies')).statusCode,
          equals(401),
        );
        expect(
          (await api.request('GET', '/patients/me/insurance-cards')).statusCode,
          equals(401),
        );
        expect(
          (await api.uploadAttachment(
            '',
            bytes: SyntheticData.validPngBytes(),
            filename: 'unauth.png',
            mimeType: 'image/png',
          ))
              .statusCode,
          equals(401),
        );
        expect(
          (await api.downloadAttachmentFile('', 'sample.png')).statusCode,
          equals(401),
        );
        expect(
          (await api.scanInsuranceOcr(
            '',
            bytes: SyntheticData.validPngBytes(),
            filename: 'unauth_ocr.png',
          ))
              .statusCode,
          equals(401),
        );
      },
    );

    test(
      'API.5: Attachment upload (PNG, JPEG, PDF) with category INSURANCE_DOCUMENT, byte-exact owner download, and 403 cross-patient download',
      () async {
        await requireBackendReachable();
        final sessionA = await ensureSessionA();
        final sessionB = await ensureSessionB();

        final fixtures = <({
          List<int> bytes,
          String filename,
          String mimeType,
        })>[
          (
            bytes: SyntheticData.validPngBytes(),
            filename: 'e2e_front.png',
            mimeType: 'image/png',
          ),
          (
            bytes: SyntheticData.validJpegBytes(),
            filename: 'e2e_back.jpg',
            mimeType: 'image/jpeg',
          ),
          (
            bytes: SyntheticData.validPdfBytes(label: 'Synthetic Card PDF'),
            filename: 'e2e_policy.pdf',
            mimeType: 'application/pdf',
          ),
        ];

        for (final fx in fixtures) {
          final upRes = await api.uploadAttachment(
            sessionA.accessToken,
            bytes: fx.bytes,
            filename: fx.filename,
            mimeType: fx.mimeType,
            category: 'INSURANCE_DOCUMENT',
          );
          expect(upRes.statusCode, equals(201));
          final attMap = upRes.dataMap!;
          expect(attMap['category'], equals('INSURANCE_DOCUMENT'));
          final storageUrl = attMap['storageUrl']?.toString() ?? '';
          expect(storageUrl, isNotEmpty);

          // Owner download returns 200 with exact matching bytes
          final dlOwner =
              await api.downloadAttachmentFile(sessionA.accessToken, storageUrl);
          expect(dlOwner.statusCode, equals(200));
          expect(dlOwner.bodyBytes, equals(fx.bytes));

          // Patient B download returns 403
          final dlOther =
              await api.downloadAttachmentFile(sessionB.accessToken, storageUrl);
          expect(dlOther.statusCode, equals(403));
        }
      },
    );

    test(
      'API.6: Attachment validation boundaries reject >15MB, executable MZ magic bytes, and empty payloads',
      () async {
        await requireBackendReachable();
        final sessionA = await ensureSessionA();

        final oversizedRes = await api.uploadAttachment(
          sessionA.accessToken,
          bytes: SyntheticData.oversized16MbBytes(),
          filename: 'too_large.pdf',
          mimeType: 'application/pdf',
        );
        expect(oversizedRes.statusCode, isIn(<int>[400, 413, 415, 422]));

        final exeRes = await api.uploadAttachment(
          sessionA.accessToken,
          bytes: SyntheticData.invalidExecutableBytes(),
          filename: 'fake_image.png',
          mimeType: 'image/png',
        );
        expect(exeRes.statusCode, isIn(<int>[400, 413, 415, 422]));

        final emptyRes = await api.uploadAttachment(
          sessionA.accessToken,
          bytes: SyntheticData.emptyBytes(),
          filename: 'empty.png',
          mimeType: 'image/png',
        );
        expect(emptyRes.statusCode, isIn(<int>[400, 413, 415, 422]));
      },
    );

    test(
      'API.7: Policy-attachment linkage roundtrip, Edit PUT persistence, and DELETE soft-delete removal via both endpoints',
      () async {
        await requireBackendReachable();
        final sessionA = await ensureSessionA();

        try {
          final png = SyntheticData.validPngBytes();
          final upRes = await api.uploadAttachment(
            sessionA.accessToken,
            bytes: png,
            filename: 'linked_front.png',
            mimeType: 'image/png',
            category: 'INSURANCE_DOCUMENT',
          );
          expect(upRes.statusCode, equals(201));
          final attId = upRes.dataMap?['id']?.toString() ?? '';
          final storageUrl = upRes.dataMap?['storageUrl']?.toString() ?? '';

          // Create policy linked with attachment
          final create1 = await api.createPolicy(
            sessionA.accessToken,
            SyntheticData.healthPolicy.toBackendPayload(
              attachmentId: attId,
              documentUrl: storageUrl,
              documentName: 'linked_front.png',
              documentMimeType: 'image/png',
            ),
          );
          expect(create1.statusCode, equals(201));
          final id1 = create1.dataMap?['id']?.toString() ?? '';
          expect(id1, isNotEmpty);

          final get1 = await api.getPolicy(sessionA.accessToken, id1);
          expect(get1.statusCode, equals(200));
          expect(get1.dataMap?['attachmentId'], equals(attId));
          expect(get1.dataMap?['documentUrl'], equals(storageUrl));
          expect(get1.dataMap?['verificationStatus'], equals('PENDING'));

          // Edit PUT persistence for insuranceType, isPrimary, attachmentId, documentUrl
          final upRes2 = await api.uploadAttachment(
            sessionA.accessToken,
            bytes: SyntheticData.validJpegBytes(),
            filename: 'updated_front.jpg',
            mimeType: 'image/jpeg',
            category: 'INSURANCE_DOCUMENT',
          );
          expect(upRes2.statusCode, equals(201));
          final attId2 = upRes2.dataMap?['id']?.toString() ?? '';
          final storageUrl2 = upRes2.dataMap?['storageUrl']?.toString() ?? '';

          final putRes = await api.updatePolicy(
            sessionA.accessToken,
            id1,
            <String, dynamic>{
              'insuranceType': 'Dental',
              'isPrimary': false,
              'attachmentId': attId2,
              'documentUrl': storageUrl2,
            },
          );
          expect(putRes.statusCode, equals(200));

          final getAfterPut = await api.getPolicy(sessionA.accessToken, id1);
          expect(getAfterPut.statusCode, equals(200));
          expect(getAfterPut.dataMap?['insuranceType'], equals('Dental'));
          expect(getAfterPut.dataMap?['isPrimary'], equals(false));
          expect(getAfterPut.dataMap?['attachmentId'], equals(attId2));
          expect(getAfterPut.dataMap?['documentUrl'], equals(storageUrl2));

          // DELETE /insurance/policies/:id removes policy
          final delPolicyRes = await api.deletePolicy(sessionA.accessToken, id1);
          expect(delPolicyRes.is2xx, isTrue);
          expect(
            (await api.getPolicy(sessionA.accessToken, id1)).statusCode,
            equals(404),
          );
          final listAfterDel1 =
              (await api.listPolicies(sessionA.accessToken)).dataList ??
                  <Map<String, dynamic>>[];
          expect(listAfterDel1.any((p) => p['id'] == id1), isFalse);

          // Second policy created & deleted via /insurance-cards/:id
          final create2 = await api.createPatientInsuranceCard(
            sessionA.accessToken,
            'me',
            SyntheticData.visionPolicy.toBackendPayload(),
          );
          expect(create2.statusCode, equals(201));
          final id2 = create2.dataMap?['id']?.toString() ?? '';
          expect(id2, isNotEmpty);

          final delCardRes =
              await api.deleteInsuranceCard(sessionA.accessToken, id2);
          expect(delCardRes.is2xx, isTrue);
          expect(
            (await api.getInsuranceCard(sessionA.accessToken, id2)).statusCode,
            equals(404),
          );
        } finally {
          await api.cleanupTracked(sessionA.accessToken);
        }
      },
    );

    test(
      'API.8: POST /insurance/ocr returns 503 when OCR worker is OFF (never 200 with fake fields) and rejects invalid/oversized payloads',
      () async {
        await requireBackendReachable();
        final sessionA = await ensureSessionA();

        // Valid PNG while OCR worker is OFF -> must return 503 (not 200 or 500)
        final ocrOffRes = await api.scanInsuranceOcr(
          sessionA.accessToken,
          bytes: SyntheticData.validPngBytes(),
          filename: 'ocr_card.png',
          mimeType: 'image/png',
        );
        expect(ocrOffRes.statusCode, equals(503));
        expect(ocrOffRes.is2xx, isFalse);

        // >10MB file rejected
        final bigOcrRes = await api.scanInsuranceOcr(
          sessionA.accessToken,
          bytes: SyntheticData.oversized11MbBytes(),
          filename: 'oversized_11mb.png',
          mimeType: 'image/png',
        );
        expect(bigOcrRes.statusCode, isIn(<int>[400, 413]));

        // Invalid MZ magic bytes rejected
        final badMagicOcrRes = await api.scanInsuranceOcr(
          sessionA.accessToken,
          bytes: SyntheticData.invalidExecutableBytes(),
          filename: 'malicious_ocr.png',
          mimeType: 'image/png',
        );
        expect(badMagicOcrRes.statusCode, isIn(<int>[400, 415, 422]));
      },
    );
  });
}
