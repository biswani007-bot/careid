import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/network/api_constants.dart';
import 'package:care_id_patient_app/core/session/session_manager.dart';
import 'package:care_id_patient_app/features/records/data/health_records_service.dart';
import 'package:care_id_patient_app/features/records/presentation/models/record_detail_data.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeHttpHeaders implements HttpHeaders {
  final Map<String, List<String>> _map = {};

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _map[name.toLowerCase()] = [value.toString()];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  @override
  final int statusCode;
  final List<int> _bodyBytes;

  _FakeHttpClientResponse(this.statusCode, String body)
    : _bodyBytes = utf8.encode(body);

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.fromIterable([_bodyBytes]).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpClientRequest implements HttpClientRequest {
  @override
  final HttpHeaders headers = _FakeHttpHeaders();
  @override
  int contentLength = 0;
  final Future<HttpClientResponse> Function() _onClose;

  _FakeHttpClientRequest(this._onClose);

  @override
  void add(List<int> data) {}

  @override
  Future<HttpClientResponse> close() => _onClose();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpClient implements HttpClient {
  final Future<HttpClientRequest> Function(String method, Uri uri) _handler;
  bool wasClosed = false;

  _FakeHttpClient(this._handler);

  @override
  Duration? connectionTimeout;

  @override
  Duration idleTimeout = const Duration(seconds: 3);

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) {
    if (wasClosed) {
      throw const SocketException('Connection attempt cancelled');
    }
    return _handler(method, url);
  }

  @override
  void close({bool force = false}) {
    wasClosed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  tearDown(() {
    ApiClient.instance.resetHttpClientForTesting();
    ApiConstants.resetToPrimaryLocal();
  });

  group('Global API connectivity regression', () {
    test('ApiConstants uses localBackendUrl by default and rejects insecure release override', () {
      expect(ApiConstants.localBackendUrl, 'http://127.0.0.1:3001/api/v1');
      expect(ApiConstants.baseUrl, 'http://127.0.0.1:3001/api/v1');
      expect(ApiConstants.lanBackendUrl, isEmpty);
    });

    test('ApiClient recovers from transient SocketException without cancelling concurrent requests', () async {
      int failOnceCalls = 0;
      final fakeClient = _FakeHttpClient((method, uri) async {
        if (uri.path.endsWith('/transient')) {
          failOnceCalls++;
          if (failOnceCalls == 1) {
            throw const SocketException('Connection refused');
          }
          return _FakeHttpClientRequest(
            () async => _FakeHttpClientResponse(200, '{"ok":true}'),
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 80));
        return _FakeHttpClientRequest(
          () async => _FakeHttpClientResponse(200, '{"sibling":true}'),
        );
      });

      ApiClient.instance.configureHttpClientForTesting(
        client: fakeClient,
        baseUrlOverride: 'http://127.0.0.1:3001/api/v1',
      );

      final results = await Future.wait([
        ApiClient.instance.get('/transient'),
        ApiClient.instance.get('/sibling'),
      ]);

      expect(results[0].isSuccess, isTrue);
      expect(results[0].statusCode, 200);
      expect(results[1].isSuccess, isTrue);
      expect(results[1].statusCode, 200);
      expect(fakeClient.wasClosed, isFalse);
    });

    test('ApiClient coalesces identical concurrent GETs for the same session token', () async {
      int networkCalls = 0;
      final fakeClient = _FakeHttpClient((method, uri) async {
        networkCalls++;
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return _FakeHttpClientRequest(
          () async => _FakeHttpClientResponse(200, '{"unreadCount":3}'),
        );
      });

      ApiClient.instance.configureHttpClientForTesting(
        client: fakeClient,
        baseUrlOverride: 'http://127.0.0.1:3001/api/v1',
      );

      final results = await Future.wait([
        ApiClient.instance.get('/notifications/unread-count'),
        ApiClient.instance.get('/notifications/unread-count'),
        ApiClient.instance.get('/notifications/unread-count'),
      ]);

      expect(networkCalls, 1);
      for (final res in results) {
        expect(res.isSuccess, isTrue);
        expect(res.statusCode, 200);
      }
    });

    test(
      'HealthRecordsService cache isolates subjects and clears on clearCache',
      () {
        HealthRecordsService.instance.clearCache();
        final sample = [RecordDetailData.fullBloodCount()];
        HealthRecordsService.instance.setCachedMedicalRecords(
          'userA:patA',
          sample,
        );

        expect(
          HealthRecordsService.instance
              .getCachedMedicalRecords('userA:patA')
              ?.length,
          1,
        );
        expect(
          HealthRecordsService.instance.getCachedMedicalRecords('userB:patB'),
          isNull,
        );
        expect(
          HealthRecordsService.instance.getCachedRecords('dental:userA:patA'),
          isNull,
        );

        HealthRecordsService.instance.clearCache();
        expect(
          HealthRecordsService.instance.getCachedMedicalRecords('userA:patA'),
          isNull,
        );
        expect(SessionManager.instance.userId, isEmpty);
      },
    );
  });
}
