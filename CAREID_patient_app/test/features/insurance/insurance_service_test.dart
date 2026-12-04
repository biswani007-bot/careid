import 'dart:convert';

import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/session/session_manager.dart';
import 'package:care_id_patient_app/features/insurance/data/insurance_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '_fake_http_client.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const secureStorageChannel =
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  final Map<String, String> secureStore = {};

  setUp(() async {
    secureStore.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, (call) async {
      final args = (call.arguments as Map?)?.cast<String, dynamic>() ?? {};
      switch (call.method) {
        case 'read':
          return secureStore[args['key']];
        case 'write':
          secureStore[args['key'].toString()] = args['value'].toString();
          return null;
        case 'delete':
          secureStore.remove(args['key']);
          return null;
        case 'deleteAll':
          secureStore.clear();
          return null;
        case 'readAll':
          return Map<String, String>.from(secureStore);
        default:
          return null;
      }
    });
    await SessionManager.instance.clearSession();
    await SessionManager.instance.setSession(
      accessToken: 'svc-access-token',
      refreshToken: 'svc-refresh-token',
      patientId: '',
      userId: 'usr-1',
    );
  });

  tearDown(() async {
    ApiClient.instance.resetHttpClientForTesting();
    await SessionManager.instance.clearSession();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, null);
  });

  test(
    'getInsuranceCards and createInsuranceCard fall back to me when patientId is empty (never /patients//insurance-cards)',
    () async {
      final fakeClient = FakeHttpClient((call) {
        if (call.uri.path.endsWith('/patients/me/insurance-cards') &&
            call.method == 'GET') {
          return StubHttpResponse.json(200, {
            'success': true,
            'data': [
              {'id': 'card-1', 'providerName': 'Apex Mutual Health'},
            ],
          });
        }
        if (call.uri.path.endsWith('/patients/me/insurance-cards') &&
            call.method == 'POST') {
          return StubHttpResponse.json(201, {
            'success': true,
            'data': {'id': 'card-created'},
          });
        }
        return StubHttpResponse.json(404, {'message': 'Unexpected path'});
      });
      ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

      final listRes = await InsuranceService.instance.getInsuranceCards();
      expect(listRes.isSuccess, isTrue);
      expect(listRes.data, hasLength(1));

      final createRes = await InsuranceService.instance.createInsuranceCard({
        'providerName': 'Apex Mutual Health',
        'policyNumber': 'APX-1',
      });
      expect(createRes.isSuccess, isTrue);
      expect((createRes.data as Map)['data']['id'], equals('card-created'));

      for (final call in fakeClient.calls) {
        expect(call.uri.path, isNot(contains('//')));
        expect(call.uri.path, isNot(endsWith('/verify')));
      }
    },
  );

  test(
    'uploadAttachment sends category INSURANCE_DOCUMENT, preserves raw envelope, and downloadAttachmentBytes normalizes /api/v1/',
    () async {
      final fakeClient = FakeHttpClient((call) {
        if (call.uri.path.endsWith('/attachments') && call.method == 'POST') {
          expect(call.bodyLatin1, contains('INSURANCE_DOCUMENT'));
          return StubHttpResponse.json(201, {
            'success': true,
            'data': {
              'id': 'att-99',
              'storageUrl': '/api/v1/attachments/file/card_front.png',
              'category': 'INSURANCE_DOCUMENT',
            },
          });
        }
        if (call.uri.path.endsWith('/attachments/file/card_front.png') &&
            call.method == 'GET') {
          expect(call.uri.path, isNot(contains('/api/v1/api/v1/')));
          return StubHttpResponse.bytes(200, [1, 2, 3, 4]);
        }
        return StubHttpResponse.json(404, {'message': 'Not found'});
      });
      ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

      final uploadRes = await InsuranceService.instance.uploadAttachment(
        fileBytes: const [1, 2, 3, 4],
        filename: 'card_front.png',
        mimeType: 'image/png',
      );
      expect(uploadRes.isSuccess, isTrue);
      expect(
        (uploadRes.data as Map)['data']['category'],
        equals('INSURANCE_DOCUMENT'),
      );

      final dl1 = await InsuranceService.instance.downloadAttachmentBytes(
        '/api/v1/attachments/file/card_front.png',
      );
      final dl2 = await InsuranceService.instance.downloadAttachmentBytes(
        'card_front.png',
      );
      expect(dl1.isSuccess, isTrue);
      expect(dl1.data, equals([1, 2, 3, 4]));
      expect(dl2.isSuccess, isTrue);
      expect(dl2.data, equals([1, 2, 3, 4]));
    },
  );

  test(
    'deleteInsuranceCard hits DELETE /insurance-cards/:id and policy CRUD routes match M0 contracts',
    () async {
      final fakeClient = FakeHttpClient((call) {
        return StubHttpResponse.json(200, {
          'success': true,
          'data': {'id': 'pol-42'},
        });
      });
      ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

      await InsuranceService.instance.getPolicyById('pol-42');
      await InsuranceService.instance.updatePolicy('pol-42', {'status': 'ACTIVE'});
      await InsuranceService.instance.getInsuranceCardById('pol-42');
      await InsuranceService.instance
          .updateInsuranceCard('pol-42', {'status': 'ACTIVE'});
      await InsuranceService.instance.deleteInsuranceCard('pol-42');
      await InsuranceService.instance.deletePolicy('pol-42');

      final paths = fakeClient.calls
          .map((c) => '${c.method} ${c.uri.path}')
          .toList();
      expect(paths, [
        'GET /api/v1/insurance/policies/pol-42',
        'PUT /api/v1/insurance/policies/pol-42',
        'GET /api/v1/insurance-cards/pol-42',
        'PUT /api/v1/insurance-cards/pol-42',
        'DELETE /api/v1/insurance-cards/pol-42',
        'DELETE /api/v1/insurance/policies/pol-42',
      ]);
      expect(
        fakeClient.calls.any((c) => c.uri.path.contains('/insurance/cards/')),
        isFalse,
      );
      expect(
        fakeClient.calls.any((c) => c.uri.path.endsWith('/verify')),
        isFalse,
      );
    },
  );

  test(
    'scanInsuranceCard surfaces 503 cleanly with real mimeType and confirmOcrScan omits fake coverageDetails',
    () async {
      final fakeClient = FakeHttpClient((call) {
        if (call.uri.path.endsWith('/insurance/ocr')) {
          expect(call.bodyLatin1, contains('Content-Type: application/pdf'));
          return StubHttpResponse.json(503, {
            'statusCode': 503,
            'message': 'OCR service temporarily offline',
          });
        }
        if (call.uri.path.endsWith('/insurance/ocr/confirm')) {
          final body = jsonDecode(call.bodyUtf8) as Map<String, dynamic>;
          final confirmed = body['confirmedData'] as Map<String, dynamic>;
          expect(confirmed.containsKey('coverageDetails'), isFalse);
          return StubHttpResponse.json(201, {
            'success': true,
            'data': {'policyId': 'pol-99'},
          });
        }
        return StubHttpResponse.json(404, {'message': 'Not found'});
      });
      ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

      final ocrRes = await InsuranceService.instance.scanInsuranceCard(
        fileBytes: utf8.encode('%PDF-1.4\n'),
        filename: 'card.pdf',
        mimeType: 'application/pdf',
      );
      expect(ocrRes.isSuccess, isFalse);
      expect(ocrRes.statusCode, equals(503));
      expect(ocrRes.errorMessage, equals('OCR service temporarily offline'));

      final confirmRes = await InsuranceService.instance.confirmOcrScan(
        ocrId: '11111111-1111-4111-8111-111111111111',
        providerName: 'Apex Mutual Health',
        policyNumber: 'APX-2026-00419',
      );
      expect(confirmRes.isSuccess, isTrue);
    },
  );

  test(
    'getPolicies and getInsuranceCards filter non-Map list elements safely',
    () async {
      final fakeClient = FakeHttpClient((call) {
        return StubHttpResponse.json(200, {
          'success': true,
          'data': [
            {'id': 'pol-ok', 'providerName': 'Apex'},
            null,
            'unexpected-string',
            42,
          ],
        });
      });
      ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

      final polRes = await InsuranceService.instance.getPolicies();
      final cardRes = await InsuranceService.instance.getInsuranceCards();

      expect(polRes.isSuccess, isTrue);
      expect(polRes.data, hasLength(1));
      expect(polRes.data!.single['id'], equals('pol-ok'));

      expect(cardRes.isSuccess, isTrue);
      expect(cardRes.data, hasLength(1));
      expect(cardRes.data!.single['id'], equals('pol-ok'));
    },
  );
}
