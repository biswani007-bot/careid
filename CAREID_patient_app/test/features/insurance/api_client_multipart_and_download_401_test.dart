import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/session/session_manager.dart';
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
      accessToken: 'expired-access-token',
      refreshToken: 'valid-refresh-token',
      patientId: 'pat-1',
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
    'uploadMultipart retries once with refreshed token on 401 and preserves identical multipart bytes',
    () async {
      final seenUploadBodies = <List<int>>[];
      final seenUploadAuthHeaders = <String?>[];
      var refreshCalls = 0;

      final fakeClient = FakeHttpClient((call) {
        if (call.uri.path.endsWith('/auth/token/refresh')) {
          refreshCalls++;
          expect(call.method, equals('POST'));
          final decoded = jsonDecode(call.bodyUtf8) as Map<String, dynamic>;
          expect(decoded['refreshToken'], equals('valid-refresh-token'));
          return StubHttpResponse.json(200, {
            'success': true,
            'data': {
              'accessToken': 'fresh-access-token',
              'refreshToken': 'fresh-refresh-token',
            },
          });
        }

        if (call.uri.path.endsWith('/attachments')) {
          seenUploadBodies.add(call.bodyBytes);
          final auth = call.header(HttpHeaders.authorizationHeader);
          seenUploadAuthHeaders.add(auth);
          if (auth == 'Bearer expired-access-token') {
            return StubHttpResponse.json(401, {
              'statusCode': 401,
              'message': 'Token expired',
            });
          }
          expect(auth, equals('Bearer fresh-access-token'));
          return StubHttpResponse.json(201, {
            'success': true,
            'data': {
              'id': 'att-123',
              'category': 'INSURANCE_DOCUMENT',
            },
          });
        }

        return StubHttpResponse.json(404, {'message': 'Not found'});
      });

      ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

      final res = await ApiClient.instance.uploadMultipart(
        '/attachments',
        fileField: 'file',
        fileBytes: const [1, 2, 3, 4, 5],
        filename: 'card.png',
        mimeType: 'image/png',
        fields: const {'category': 'INSURANCE_DOCUMENT'},
      );

      expect(res.isSuccess, isTrue);
      expect(res.statusCode, equals(201));
      expect(refreshCalls, equals(1));
      expect(seenUploadAuthHeaders, [
        'Bearer expired-access-token',
        'Bearer fresh-access-token',
      ]);
      expect(seenUploadBodies, hasLength(2));
      expect(seenUploadBodies[0], equals(seenUploadBodies[1]));
      expect(
        latin1.decode(seenUploadBodies[1], allowInvalid: true),
        contains('INSURANCE_DOCUMENT'),
      );
      expect(SessionManager.instance.accessToken, equals('fresh-access-token'));
      expect(
        SessionManager.instance.refreshToken,
        equals('fresh-refresh-token'),
      );
    },
  );

  test(
    'concurrent uploadMultipart 401 responses coalesce onto single-flight refreshToken call',
    () async {
      var refreshCalls = 0;
      final refreshCompleter = Completer<void>();

      final fakeClient = FakeHttpClient((call) async {
        if (call.uri.path.endsWith('/auth/token/refresh')) {
          refreshCalls++;
          await refreshCompleter.future;
          return StubHttpResponse.json(200, {
            'success': true,
            'data': {
              'accessToken': 'coalesced-access-token',
              'refreshToken': 'coalesced-refresh-token',
            },
          });
        }

        if (call.uri.path.endsWith('/attachments')) {
          final auth = call.header(HttpHeaders.authorizationHeader);
          if (auth == 'Bearer expired-access-token') {
            return StubHttpResponse.json(401, {'message': 'Expired'});
          }
          expect(auth, equals('Bearer coalesced-access-token'));
          return StubHttpResponse.json(201, {
            'success': true,
            'data': {'id': 'att-ok'},
          });
        }

        return StubHttpResponse.json(404, {'message': 'Not found'});
      });

      ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

      final f1 = ApiClient.instance.uploadMultipart(
        '/attachments',
        fileField: 'file',
        fileBytes: const [10, 20],
        filename: 'front.png',
        fields: const {'category': 'INSURANCE_DOCUMENT'},
      );
      final f2 = ApiClient.instance.uploadMultipart(
        '/attachments',
        fileField: 'file',
        fileBytes: const [30, 40],
        filename: 'back.png',
        fields: const {'category': 'INSURANCE_DOCUMENT'},
      );

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(refreshCalls, equals(1));
      refreshCompleter.complete();

      final results = await Future.wait([f1, f2]);
      expect(results[0].isSuccess, isTrue);
      expect(results[1].isSuccess, isTrue);
      expect(refreshCalls, equals(1));
    },
  );

  test(
    'uploadMultipart clears session when refresh returns 401 and preserves session when refresh returns 500',
    () async {
      var refreshStatus = 401;
      final fakeClient = FakeHttpClient((call) {
        if (call.uri.path.endsWith('/auth/token/refresh')) {
          return StubHttpResponse.json(refreshStatus, {
            'message': 'Refresh failed',
          });
        }
        return StubHttpResponse.json(401, {'message': 'Unauthorized'});
      });

      ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

      // 401 refresh -> clears session
      final res1 = await ApiClient.instance.uploadMultipart(
        '/attachments',
        fileField: 'file',
        fileBytes: const [1, 2],
        filename: 'a.png',
      );
      expect(res1.isSuccess, isFalse);
      expect(res1.statusCode, equals(401));
      expect(SessionManager.instance.isAuthenticated, isFalse);

      // Re-seed session and test 500 refresh -> preserves session
      await SessionManager.instance.setSession(
        accessToken: 'expired-access-token',
        refreshToken: 'valid-refresh-token',
        patientId: 'pat-1',
        userId: 'usr-1',
      );
      refreshStatus = 500;

      final res2 = await ApiClient.instance.uploadMultipart(
        '/attachments',
        fileField: 'file',
        fileBytes: const [1, 2],
        filename: 'b.png',
      );
      expect(res2.isSuccess, isFalse);
      expect(res2.statusCode, equals(401));
      expect(SessionManager.instance.isAuthenticated, isTrue);
      expect(
        SessionManager.instance.refreshToken,
        equals('valid-refresh-token'),
      );
    },
  );

  test(
    'uploadMultipart extracts NestJS string and array messages on 503 and 400 errors',
    () async {
      final fakeClient = FakeHttpClient((call) {
        if (call.uri.path.endsWith('/insurance/ocr')) {
          return StubHttpResponse.json(503, {
            'statusCode': 503,
            'message': 'OCR worker unavailable',
          });
        }
        return StubHttpResponse.json(400, {
          'statusCode': 400,
          'message': ['file is required', 'invalid mimeType'],
        });
      });

      ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

      final ocrRes = await ApiClient.instance.uploadMultipart(
        '/insurance/ocr',
        fileField: 'file',
        fileBytes: const [1, 2, 3],
        filename: 'scan.png',
        mimeType: 'image/png',
      );
      expect(ocrRes.isSuccess, isFalse);
      expect(ocrRes.statusCode, equals(503));
      expect(ocrRes.errorMessage, equals('OCR worker unavailable'));

      final badRes = await ApiClient.instance.uploadMultipart(
        '/attachments',
        fileField: 'file',
        fileBytes: const [1],
        filename: 'bad.bin',
      );
      expect(badRes.isSuccess, isFalse);
      expect(badRes.statusCode, equals(400));
      expect(badRes.errorMessage, equals('file is required, invalid mimeType'));
    },
  );

  test(
    'downloadBytes retries once on 401 with refreshed token and extracts JSON errors',
    () async {
      var refreshCalls = 0;
      const expectedBytes = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

      final fakeClient = FakeHttpClient((call) {
        if (call.uri.path.endsWith('/auth/token/refresh')) {
          refreshCalls++;
          return StubHttpResponse.json(200, {
            'success': true,
            'data': {
              'accessToken': 'new-dl-token',
              'refreshToken': 'new-dl-refresh',
            },
          });
        }

        if (call.uri.path.endsWith('/attachments/file/doc.png')) {
          final auth = call.header(HttpHeaders.authorizationHeader);
          if (auth == 'Bearer expired-access-token') {
            return StubHttpResponse.json(401, {'message': 'Expired'});
          }
          expect(auth, equals('Bearer new-dl-token'));
          return StubHttpResponse.bytes(200, expectedBytes);
        }

        if (call.uri.path.endsWith('/attachments/file/forbidden.png')) {
          return StubHttpResponse.json(403, {
            'statusCode': 403,
            'message': 'Forbidden attachment access',
          });
        }

        return StubHttpResponse.json(404, {'message': 'Not found'});
      });

      ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

      final okRes = await ApiClient.instance
          .downloadBytes('/attachments/file/doc.png');
      expect(okRes.isSuccess, isTrue);
      expect(okRes.data, equals(expectedBytes));
      expect(refreshCalls, equals(1));

      final errRes = await ApiClient.instance
          .downloadBytes('/attachments/file/forbidden.png');
      expect(errRes.isSuccess, isFalse);
      expect(errRes.statusCode, equals(403));
      expect(errRes.errorMessage, equals('Forbidden attachment access'));
    },
  );
}
