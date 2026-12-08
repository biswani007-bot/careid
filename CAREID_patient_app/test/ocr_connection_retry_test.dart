import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/core/network/api_client.dart';

void main() {
  setUpAll(() {
    HttpOverrides.global = null;
  });

  test('ApiClient.uploadMultipart recovers from Connection closed before full header was received', () async {
    int attempts = 0;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    server.listen((HttpRequest req) async {
      attempts += 1;
      if (attempts == 1) {
        final socket = await req.response.detachSocket(writeHeaders: false);
        socket.destroy();
        return;
      }
      await req.drain<void>();
      req.response.statusCode = 200;
      req.response.headers.contentType = ContentType.json;
      req.response.write(jsonEncode({
        'success': true,
        'data': {'title': 'Recovered Lab Report', 'confidence': 0.92},
      }));
      await req.response.close();
    });

    final client = ApiClient.instance;
    client.configureHttpClientForTesting(
      client: HttpClient()..idleTimeout = const Duration(seconds: 3),
      clientFactory: () => HttpClient()..idleTimeout = const Duration(seconds: 3),
      baseUrlOverride: 'http://127.0.0.1:${server.port}/api/v1',
    );

    final res = await client.uploadMultipart(
      '/ocr/health-record/extract',
      fileBytes: [0x89, 0x50, 0x4E, 0x47],
      fileField: 'file',
      filename: 'lab.png',
      mimeType: 'image/png',
    );

    expect(attempts, 2);
    expect(res.isSuccess, isTrue);
    expect((res.data as Map)['data']['title'], 'Recovered Lab Report');
  });

  test('ApiClient.uploadMultipart returns clear error message when server drops all attempts', () async {
    int attempts = 0;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    server.listen((HttpRequest req) async {
      attempts += 1;
      final socket = await req.response.detachSocket(writeHeaders: false);
      socket.destroy();
    });

    final client = ApiClient.instance;
    client.configureHttpClientForTesting(
      client: HttpClient()..idleTimeout = const Duration(seconds: 3),
      clientFactory: () => HttpClient()..idleTimeout = const Duration(seconds: 3),
      baseUrlOverride: 'http://127.0.0.1:${server.port}/api/v1',
    );

    final res = await client.uploadMultipart(
      '/ocr/health-record/extract',
      fileBytes: [0x89, 0x50, 0x4E, 0x47],
      fileField: 'file',
      filename: 'lab.png',
      mimeType: 'image/png',
    );

    expect(attempts, 2);
    expect(res.isSuccess, isFalse);
    expect(res.errorMessage, contains('Connection to CareID server was interrupted'));
  });
}
