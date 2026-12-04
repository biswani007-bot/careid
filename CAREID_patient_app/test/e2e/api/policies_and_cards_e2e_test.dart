import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../helpers/e2e_api_client.dart';
import '../helpers/synthetic_data.dart';

void main() {
  group('E2E-M2 Live Backend API Contracts — Policies, Cards, Attachments & IDOR',
      () {
    late E2eApiClient api;
    late E2eAuthenticatedSession sessionA;
    late E2eAuthenticatedSession sessionB;
    final List<String> createdIdsA = <String>[];
    final List<String> createdIdsB = <String>[];

    Future<void> deleteExistingPoliciesFor(E2eAuthenticatedSession session) async {
      final listRes = await api.listPolicies(session.accessToken);
      final items = listRes.dataList ?? const <Map<String, dynamic>>[];
      for (final item in items) {
        final id = item['id']?.toString() ?? '';
        if (id.isNotEmpty) {
          await api.deletePolicyOrCard(session.accessToken, id);
        }
      }
      final cardsRes = await api.listPatientInsuranceCards(
        session.accessToken,
        session.patientProfileId,
      );
      final cards = cardsRes.dataList ?? const <Map<String, dynamic>>[];
      for (final card in cards) {
        final id = card['id']?.toString() ?? '';
        if (id.isNotEmpty) {
          await api.deletePolicyOrCard(session.accessToken, id);
        }
      }
    }

    setUpAll(() async {
      api = E2eApiClient();
      final reachable = await api.isBackendReachable();
      expect(
        reachable,
        isTrue,
        reason:
            'Local integration backend http://localhost:3001/api/v1 must be reachable',
      );
      sessionA = await api.authenticateSyntheticPatient(SyntheticData.patientA);
      sessionB = await api.authenticateSyntheticPatient(SyntheticData.patientB);
      await deleteExistingPoliciesFor(sessionA);
      await deleteExistingPoliciesFor(sessionB);
    });

    tearDown(() async {
      for (final id in List<String>.from(createdIdsA)) {
        await api.deletePolicyOrCard(sessionA.accessToken, id);
      }
      createdIdsA.clear();

      for (final id in List<String>.from(createdIdsB)) {
        await api.deletePolicyOrCard(sessionB.accessToken, id);
      }
      createdIdsB.clear();

      await api.cleanupTracked(sessionA.accessToken);
    });

    tearDownAll(() {
      api.close();
    });

    test('API-01: /health and /ready return HTTP 200', () async {
      final health = await api.health();
      final ready = await api.ready();
      expect(health.statusCode, equals(200));
      expect(ready.statusCode, equals(200));
    });

    test(
      'API-02: POST & GET /insurance/policies persist insuranceType, isPrimary, expiryDate, and PENDING status',
      () async {
        final createRes = await api.createPolicy(
          sessionA.accessToken,
          SyntheticData.healthPolicy.toBackendPayload(),
        );
        expect(
          createRes.statusCode,
          equals(201),
          reason: 'Response (${createRes.statusCode}): ${createRes.rawBody}',
        );
        final created = createRes.dataMap;
        expect(created, isNotNull);
        final id = created!['id']?.toString() ?? '';
        expect(id, isNotEmpty);
        createdIdsA.add(id);

        expect(created['providerName'], equals(SyntheticData.healthProvider));
        expect(created['policyNumber'], equals(SyntheticData.healthPolicyNumber));
        expect(created['insuranceType'], equals('Health'));
        expect(created['isPrimary'], isTrue);
        expect(created['verificationStatus'], equals('PENDING'));
        expect(created['isVerified'], isNot(isTrue));
        expect(
          SyntheticData.findForbiddenDemoStrings(createRes.rawBody),
          isEmpty,
        );

        final getRes = await api.getPolicy(sessionA.accessToken, id);
        expect(getRes.statusCode, equals(200));
        expect(getRes.dataMap?['id'], equals(id));
        expect(getRes.dataMap?['insuranceType'], equals('Health'));
        expect(getRes.dataMap?['isPrimary'], isTrue);
        expect(getRes.dataMap?['verificationStatus'], equals('PENDING'));

        final listRes = await api.listPolicies(sessionA.accessToken);
        expect(listRes.statusCode, equals(200));
        final ids = (listRes.dataList ?? <Map<String, dynamic>>[])
            .map((e) => e['id']?.toString())
            .toList();
        expect(ids, contains(id));
      },
    );

    test(
      'API-03: Unauthenticated requests return 401 and missing required fields return 400',
      () async {
        final unauthList = await api.request('GET', '/insurance/policies');
        expect(unauthList.statusCode, equals(401));

        final unauthCreate = await api.request(
          'POST',
          '/insurance/policies',
          body: SyntheticData.healthPolicy.toBackendPayload(),
        );
        expect(unauthCreate.statusCode, equals(401));

        final badEmpty = await api.createPolicy(
          sessionA.accessToken,
          <String, dynamic>{},
        );
        expect(badEmpty.statusCode, equals(400));

        final badNoNumber = await api.createPolicy(
          sessionA.accessToken,
          <String, dynamic>{
            'providerName': SyntheticData.healthProvider,
            'expiryDate': SyntheticData.futureExpiryIso,
          },
        );
        expect(badNoNumber.statusCode, equals(400));
      },
    );

    test(
      'API-04: Multi-policy creation for same patient succeeds without 409 unique conflict',
      () async {
        // Create secondary Dental policy first, primary Health second, Vision third
        final dentalRes = await api.createPolicy(
          sessionA.accessToken,
          SyntheticData.dentalPolicy.toBackendPayload(),
        );
        expect(dentalRes.statusCode, equals(201));
        final dentalId = dentalRes.dataMap?['id']?.toString() ?? '';
        expect(dentalId, isNotEmpty);
        createdIdsA.add(dentalId);

        final healthRes = await api.createPolicy(
          sessionA.accessToken,
          SyntheticData.healthPolicy.toBackendPayload(),
        );
        expect(healthRes.statusCode, equals(201));
        final healthId = healthRes.dataMap?['id']?.toString() ?? '';
        expect(healthId, isNotEmpty);
        createdIdsA.add(healthId);

        final visionRes = await api.createPolicy(
          sessionA.accessToken,
          SyntheticData.visionPolicy.toBackendPayload(),
        );
        expect(visionRes.statusCode, equals(201));
        final visionId = visionRes.dataMap?['id']?.toString() ?? '';
        expect(visionId, isNotEmpty);
        createdIdsA.add(visionId);

        final listRes = await api.listPolicies(sessionA.accessToken);
        expect(listRes.statusCode, equals(200));
        final items = listRes.dataList ?? <Map<String, dynamic>>[];
        final returnedIds = items.map((p) => p['id']?.toString()).toSet();
        expect(returnedIds, containsAll(<String>[dentalId, healthId, visionId]));

        final dentalItem = items.firstWhere((p) => p['id'] == dentalId);
        final healthItem = items.firstWhere((p) => p['id'] == healthId);
        expect(dentalItem['isPrimary'], isFalse);
        expect(healthItem['isPrimary'], isTrue);
      },
    );

    test(
      'API-05: /patients/:patientId/insurance-cards ("me" and own ID) parity with /insurance/policies',
      () async {
        final createRes = await api.createPatientInsuranceCard(
          sessionA.accessToken,
          'me',
          SyntheticData.dentalPolicy.toBackendPayload(),
        );
        expect(
          createRes.statusCode,
          equals(201),
          reason: 'Response (${createRes.statusCode}): ${createRes.rawBody}',
        );
        final id = createRes.dataMap?['id']?.toString() ?? '';
        expect(id, isNotEmpty);
        createdIdsA.add(id);

        final meList = await api.listPatientInsuranceCards(
          sessionA.accessToken,
          'me',
        );
        expect(meList.statusCode, equals(200));
        expect(meList.dataList, isNotNull);
        final meMatch = meList.dataList!.where((p) => p['id'] == id).toList();
        expect(meMatch, hasLength(1));
        expect(meMatch.single['insuranceType'], equals('Dental'));
        expect(meMatch.single['isPrimary'], isFalse);
        expect(meMatch.single['verificationStatus'], equals('PENDING'));

        final idList = await api.listPatientInsuranceCards(
          sessionA.accessToken,
          sessionA.patientProfileId,
        );
        expect(idList.statusCode, equals(200));
        expect(
          idList.dataList?.any((p) => p['id'] == id),
          isTrue,
        );
      },
    );

    test(
      'API-06: GET /insurance-cards/:id returns exact created card for owner',
      () async {
        final createRes = await api.createPatientInsuranceCard(
          sessionA.accessToken,
          sessionA.patientProfileId,
          SyntheticData.visionPolicy.toBackendPayload(),
        );
        expect(
          createRes.statusCode,
          equals(201),
          reason: 'Response (${createRes.statusCode}): ${createRes.rawBody}',
        );
        final id = createRes.dataMap?['id']?.toString() ?? '';
        expect(id, isNotEmpty);
        createdIdsA.add(id);

        final getRes = await api.getInsuranceCard(sessionA.accessToken, id);
        expect(getRes.statusCode, equals(200));
        expect(getRes.dataMap?['id'], equals(id));
        expect(getRes.dataMap?['providerName'], equals(SyntheticData.visionProvider));
        expect(getRes.dataMap?['insuranceType'], equals('Vision'));
      },
    );

    test(
      'API-07: PUT /insurance/policies/:id & PUT /insurance-cards/:id persist extended field updates',
      () async {
        final createRes = await api.createPolicy(
          sessionA.accessToken,
          SyntheticData.dentalPolicy.toBackendPayload(),
        );
        expect(
          createRes.statusCode,
          equals(201),
          reason: 'Response (${createRes.statusCode}): ${createRes.rawBody}',
        );
        final id = createRes.dataMap?['id']?.toString() ?? '';
        expect(id, isNotEmpty);
        createdIdsA.add(id);

        final putPolicy = await api.updatePolicy(
          sessionA.accessToken,
          id,
          <String, dynamic>{
            'providerName': SyntheticData.otherProvider,
            'insuranceType': 'Other',
            'isPrimary': true,
            'expiryDate': '2030-05-15',
          },
        );
        expect(putPolicy.statusCode, equals(200));

        final afterPolicyPut = await api.getPolicy(sessionA.accessToken, id);
        expect(afterPolicyPut.statusCode, equals(200));
        expect(
          afterPolicyPut.dataMap?['providerName'],
          equals(SyntheticData.otherProvider),
        );
        expect(afterPolicyPut.dataMap?['insuranceType'], equals('Other'));
        expect(afterPolicyPut.dataMap?['isPrimary'], isTrue);

        final putCard = await api.updateInsuranceCard(
          sessionA.accessToken,
          id,
          <String, dynamic>{
            'insuranceType': 'Vision',
            'isPrimary': false,
          },
        );
        expect(putCard.statusCode, equals(200));

        final afterCardPut = await api.getInsuranceCard(sessionA.accessToken, id);
        expect(afterCardPut.statusCode, equals(200));
        expect(afterCardPut.dataMap?['insuranceType'], equals('Vision'));
        expect(afterCardPut.dataMap?['isPrimary'], isFalse);
      },
    );

    test(
      'API-08: DELETE /insurance/policies/:id & DELETE /insurance-cards/:id soft-delete and exclude from lists',
      () async {
        final pol1 = await api.createPolicy(
          sessionA.accessToken,
          SyntheticData.healthPolicy.toBackendPayload(),
        );
        expect(pol1.statusCode, equals(201));
        final id1 = pol1.dataMap?['id']?.toString() ?? '';
        expect(id1, isNotEmpty);
        createdIdsA.add(id1);

        final del1 = await api.deletePolicy(sessionA.accessToken, id1);
        expect(del1.statusCode, equals(200));
        createdIdsA.remove(id1);

        final getAfterDel1 = await api.getPolicy(sessionA.accessToken, id1);
        expect(getAfterDel1.statusCode, equals(404));

        final pol2 = await api.createPatientInsuranceCard(
          sessionA.accessToken,
          'me',
          SyntheticData.dentalPolicy.toBackendPayload(),
        );
        expect(pol2.statusCode, equals(201));
        final id2 = pol2.dataMap?['id']?.toString() ?? '';
        expect(id2, isNotEmpty);
        createdIdsA.add(id2);

        final del2 = await api.deleteInsuranceCard(sessionA.accessToken, id2);
        expect(del2.statusCode, equals(200));
        createdIdsA.remove(id2);

        final listAfter = await api.listPolicies(sessionA.accessToken);
        expect(listAfter.statusCode, equals(200));
        final remainingIds = (listAfter.dataList ?? <Map<String, dynamic>>[])
            .map((p) => p['id']?.toString())
            .toList();
        expect(remainingIds, isNot(contains(id1)));
        expect(remainingIds, isNot(contains(id2)));
      },
    );

    test(
      'API-09: POST /attachments accepts INSURANCE_DOCUMENT PNG/PDF and rejects invalid MZ executable',
      () async {
        final pngUpload = await api.uploadAttachment(
          sessionA.accessToken,
          bytes: SyntheticData.validPngBytes(),
          filename: 'synthetic_front.png',
          mimeType: 'image/png',
          category: 'INSURANCE_DOCUMENT',
        );
        expect(pngUpload.statusCode, equals(201));
        expect(pngUpload.dataMap?['category'], equals('INSURANCE_DOCUMENT'));
        expect(pngUpload.dataMap?['id']?.toString(), isNotEmpty);
        expect(pngUpload.dataMap?['storageUrl']?.toString(), isNotEmpty);

        final pdfUpload = await api.uploadAttachment(
          sessionA.accessToken,
          bytes: SyntheticData.validPdfBytes(),
          filename: 'synthetic_card.pdf',
          mimeType: 'application/pdf',
          category: 'INSURANCE_DOCUMENT',
        );
        expect(pdfUpload.statusCode, equals(201));
        expect(pdfUpload.dataMap?['category'], equals('INSURANCE_DOCUMENT'));

        final exeUpload = await api.uploadAttachment(
          sessionA.accessToken,
          bytes: SyntheticData.invalidExecutableBytes(),
          filename: 'evil.png',
          mimeType: 'image/png',
          category: 'INSURANCE_DOCUMENT',
        );
        expect(exeUpload.statusCode, equals(400));
      },
    );

    test(
      'API-10: Policy linked with attachment retains attachmentId/documentUrl and owner can download bytes',
      () async {
        final pngBytes = SyntheticData.validPngBytes(r: 0x33, g: 0x44, b: 0x55);
        final uploadRes = await api.uploadAttachment(
          sessionA.accessToken,
          bytes: pngBytes,
          filename: 'linked_card.png',
          mimeType: 'image/png',
        );
        expect(uploadRes.statusCode, equals(201));
        final attachmentId = uploadRes.dataMap?['id']?.toString() ?? '';
        final storageUrl = uploadRes.dataMap?['storageUrl']?.toString() ?? '';
        expect(attachmentId, isNotEmpty);
        expect(storageUrl, isNotEmpty);

        final createRes = await api.createPolicy(
          sessionA.accessToken,
          SyntheticData.healthPolicy.toBackendPayload(
            attachmentId: attachmentId,
            documentUrl: storageUrl,
            documentName: 'linked_card.png',
            documentMimeType: 'image/png',
          ),
        );
        expect(
          createRes.statusCode,
          equals(201),
          reason: 'Response (${createRes.statusCode}): ${createRes.rawBody}',
        );
        final policyId = createRes.dataMap?['id']?.toString() ?? '';
        expect(policyId, isNotEmpty);
        createdIdsA.add(policyId);

        final getRes = await api.getPolicy(sessionA.accessToken, policyId);
        expect(getRes.statusCode, equals(200));
        expect(getRes.dataMap?['attachmentId'], equals(attachmentId));
        expect(getRes.dataMap?['documentUrl'], equals(storageUrl));

        final downloadRes = await api.downloadAttachmentFile(
          sessionA.accessToken,
          storageUrl,
        );
        expect(downloadRes.statusCode, equals(200));
        expect(downloadRes.bodyBytes, equals(pngBytes));
      },
    );

    test(
      'API-11: POST /insurance/ocr returns 503 when OCR worker is OFF without fabricating extraction data',
      () async {
        final ocrRes = await api.scanInsuranceOcr(
          sessionA.accessToken,
          bytes: SyntheticData.validPngBytes(),
          filename: 'scan_test.png',
        );
        expect(
          ocrRes.statusCode,
          equals(503),
          reason: 'Response (${ocrRes.statusCode}): ${ocrRes.rawBody}',
        );
        expect(
          SyntheticData.findForbiddenDemoStrings(ocrRes.rawBody),
          isEmpty,
        );
      },
    );

    test(
      'API-12: Cross-patient IDOR on /patients/:patientId/insurance-cards GET & POST returns 403',
      () async {
        final idorGet = await api.listPatientInsuranceCards(
          sessionB.accessToken,
          sessionA.patientProfileId,
        );
        expect(idorGet.statusCode, equals(403));

        final idorPost = await api.createPatientInsuranceCard(
          sessionB.accessToken,
          sessionA.patientProfileId,
          SyntheticData.otherPolicy.toBackendPayload(),
        );
        expect(idorPost.statusCode, equals(403));
        if (idorPost.is2xx) {
          final leakedId = idorPost.dataMap?['id']?.toString() ?? '';
          if (leakedId.isNotEmpty) {
            createdIdsA.add(leakedId);
          }
        }
      },
    );

    test(
      'API-13: Cross-patient IDOR on /insurance/policies/:id, /insurance-cards/:id, and /attachments/file returns 403',
      () async {
        final uploadRes = await api.uploadAttachment(
          sessionA.accessToken,
          bytes: SyntheticData.validPngBytes(),
          filename: 'private_doc.png',
          mimeType: 'image/png',
        );
        expect(uploadRes.statusCode, equals(201));
        final storageUrl = uploadRes.dataMap?['storageUrl']?.toString() ?? '';

        final createRes = await api.createPolicy(
          sessionA.accessToken,
          SyntheticData.healthPolicy.toBackendPayload(
            attachmentId: uploadRes.dataMap?['id']?.toString(),
            documentUrl: storageUrl,
          ),
        );
        expect(
          createRes.statusCode,
          equals(201),
          reason: 'Response (${createRes.statusCode}): ${createRes.rawBody}',
        );
        final policyId = createRes.dataMap?['id']?.toString() ?? '';
        expect(policyId, isNotEmpty);
        createdIdsA.add(policyId);

        expect(
          (await api.getPolicy(sessionB.accessToken, policyId)).statusCode,
          equals(403),
        );
        expect(
          (await api.getInsuranceCard(sessionB.accessToken, policyId)).statusCode,
          equals(403),
        );
        expect(
          (await api.updateInsuranceCard(
            sessionB.accessToken,
            policyId,
            <String, dynamic>{'providerName': 'Tampered Provider'},
          ))
              .statusCode,
          equals(403),
        );
        expect(
          (await api.deleteInsuranceCard(sessionB.accessToken, policyId))
              .statusCode,
          equals(403),
        );
        expect(storageUrl, isNotEmpty);
        if (storageUrl.isNotEmpty) {
          expect(
            (await api.downloadAttachmentFile(sessionB.accessToken, storageUrl))
                .statusCode,
            equals(403),
          );
        }
      },
    );

    test(
      'API-14: Policies persist in backend across logout and fresh OTP login reload',
      () async {
        final polRes = await api.createPolicy(
          sessionA.accessToken,
          SyntheticData.healthPolicy.toBackendPayload(),
        );
        expect(polRes.statusCode, equals(201));
        final id = polRes.dataMap?['id']?.toString() ?? '';
        expect(id, isNotEmpty);
        createdIdsA.add(id);

        await api.logout(
          sessionA.accessToken,
          refreshToken: sessionA.refreshToken,
        );

        // Fresh OTP authentication
        sessionA = await api.authenticateSyntheticPatient(SyntheticData.patientA);
        final listRes = await api.listPolicies(sessionA.accessToken);
        expect(listRes.statusCode, equals(200));
        final items = listRes.dataList ?? <Map<String, dynamic>>[];
        final reloaded = items.where((p) => p['id'] == id).toList();
        expect(reloaded, hasLength(1));
        expect(
          reloaded.single['providerName'],
          equals(SyntheticData.healthProvider),
        );
        expect(
          reloaded.single['policyNumber'],
          equals(SyntheticData.healthPolicyNumber),
        );
        expect(
          utf8.decode(listRes.bodyBytes),
          contains(SyntheticData.healthPolicyNumber),
        );
      },
    );
  });
}
