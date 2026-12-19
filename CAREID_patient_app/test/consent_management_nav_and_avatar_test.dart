import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/widgets/care_id_avatar_image.dart';
import 'package:care_id_patient_app/core/widgets/care_id_bottom_nav_bar.dart';
import 'package:care_id_patient_app/features/qr/presentation/pages/manage_shared_access_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeHttpHeaders implements HttpHeaders {
  final Map<String, List<String>> _values = {};
  ContentType? _contentType;

  @override
  ContentType? get contentType => _contentType;

  @override
  set contentType(ContentType? value) => _contentType = value;

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _values[name.toLowerCase()] = [value.toString()];
  }

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {
    _values.putIfAbsent(name.toLowerCase(), () => []).add(value.toString());
  }

  @override
  String? value(String name) => _values[name.toLowerCase()]?.firstOrNull;

  @override
  void forEach(void Function(String name, List<String> values) action) {
    _values.forEach(action);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpClientResponse extends Stream<List<int>> implements HttpClientResponse {
  @override
  final int statusCode;
  final List<int> _body;
  final _FakeHttpHeaders _headers = _FakeHttpHeaders();

  _FakeHttpClientResponse(this.statusCode, this._body, {String contentType = 'application/json'}) {
    _headers.contentType = ContentType.parse(contentType);
  }

  @override
  int get contentLength => _body.length;

  @override
  HttpHeaders get headers => _headers;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.fromIterable([_body]).listen(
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
  final Uri uri;
  final Future<HttpClientResponse> Function(Uri uri, String body) _handler;
  final _FakeHttpHeaders _headers = _FakeHttpHeaders();
  final BytesBuilder _buffer = BytesBuilder();

  _FakeHttpClientRequest(this.uri, this._handler);

  @override
  HttpHeaders get headers => _headers;

  @override
  Encoding get encoding => utf8;

  @override
  set encoding(Encoding value) {}

  @override
  void write(Object? object) {
    if (object != null) _buffer.add(utf8.encode(object.toString()));
  }

  @override
  void add(List<int> data) => _buffer.add(data);

  @override
  Future<HttpClientResponse> close() => _handler(uri, utf8.decode(_buffer.takeBytes()));

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpClient implements HttpClient {
  final Future<HttpClientResponse> Function(Uri uri, String body) handler;

  _FakeHttpClient(this.handler);

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _FakeHttpClientRequest(url, handler);

  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpOverrides extends HttpOverrides {
  final Future<HttpClientResponse> Function(Uri uri, String body) handler;
  _FakeHttpOverrides(this.handler);

  @override
  HttpClient createHttpClient(SecurityContext? context) => _FakeHttpClient(handler);
}

void main() {
  final pngBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  );
  String? lastSearchQuery;
  String? lastGrantedDoctorId;

  Future<HttpClientResponse> handleRequest(Uri uri, String body) async {
    final path = uri.path;
    if (path.endsWith('/security/consents/active')) {
      return _FakeHttpClientResponse(
        200,
        utf8.encode(jsonEncode({
          'data': [
            {
              'id': 'consent-1',
              'doctorId': 'doc-existing',
              'doctorName': 'Dr. Existing Grant',
              'purpose': 'Cardiology Consultation',
              'status': 'GRANTED',
              'grantedAt': '2026-12-10T10:00:00Z',
            },
          ],
        })),
      );
    }
    if (path.endsWith('/security/consents')) {
      return _FakeHttpClientResponse(200, utf8.encode(jsonEncode({'data': []})));
    }
    if (path.endsWith('/doctors/search')) {
      lastSearchQuery = uri.queryParameters['q'];
      final allDoctors = [
        {
          'id': 'doc-1',
          'fullName': 'Dr. Alice Photo',
          'primarySpecialization': 'Cardiology',
          'verificationStatus': 'VERIFIED',
          'profilePhotoUrl': 'https://careapi.vnvision.in/api/v1/doctors/photo/file/doc1.png',
        },
        // Duplicate of doc-1 (same id -> must be deduplicated)
        {
          'id': 'doc-1',
          'fullName': 'Dr. Alice Photo',
          'primarySpecialization': 'Cardiology',
          'verificationStatus': 'VERIFIED',
          'profilePhotoUrl': 'https://careapi.vnvision.in/api/v1/doctors/photo/file/doc1.png',
        },
        // Distinct doctor with no photo
        {
          'id': 'doc-2',
          'fullName': 'Dr. Bob NoPhoto',
          'primarySpecialization': 'Neurology',
          'verificationStatus': 'VERIFIED',
          'profilePhotoUrl': null,
        },
        // Distinct doctor with same name as doc-2 (different id -> must NOT merge)
        {
          'id': 'doc-3',
          'fullName': 'Dr. Bob NoPhoto',
          'primarySpecialization': 'Pediatrics',
          'verificationStatus': 'VERIFIED',
          'profilePhotoUrl': 'https://careapi.vnvision.in/api/v1/doctors/photo/file/broken.png',
        },
      ];
      final q = (lastSearchQuery ?? '').toLowerCase();
      final filtered = q == 'dr.' || q.isEmpty
          ? allDoctors
          : allDoctors
              .where((d) =>
                  d['fullName'].toString().toLowerCase().contains(q) ||
                  d['primarySpecialization'].toString().toLowerCase().contains(q))
              .toList();
      return _FakeHttpClientResponse(200, utf8.encode(jsonEncode({'data': filtered})));
    }
    if (path.endsWith('/doctors/photo/file/doc1.png')) {
      return _FakeHttpClientResponse(200, pngBytes, contentType: 'image/png');
    }
    if (path.endsWith('/doctors/photo/file/broken.png')) {
      return _FakeHttpClientResponse(404, utf8.encode('Not Found'));
    }
    if (path.endsWith('/security/consents/grant')) {
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      lastGrantedDoctorId = decoded['authorizedDoctorId']?.toString();
      return _FakeHttpClientResponse(
        201,
        utf8.encode(jsonEncode({'data': {'id': 'consent-new'}})),
      );
    }
    return _FakeHttpClientResponse(404, utf8.encode('Not Found'));
  }

  setUp(() {
    HttpOverrides.global = _FakeHttpOverrides(handleRequest);
    ApiClient.instance.configureHttpClientForTesting(
      client: _FakeHttpClient(handleRequest),
      clientFactory: () => _FakeHttpClient(handleRequest),
      baseUrlOverride: 'https://careapi.vnvision.in/api/v1',
    );
  });

  tearDown(() {
    ApiClient.instance.configureHttpClientForTesting(baseUrlOverride: null);
    HttpOverrides.global = null;
  });

  group('ManageSharedAccessPage Consent Management UI Fix', () {
    testWidgets('highlights Profile (index 3) instead of Records (index 1) and shows existing grants', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ManageSharedAccessPage(),
        ),
      );
      await tester.pumpAndSettle();

      final navBar = tester.widget<CareIDBottomNavBar>(find.byType(CareIDBottomNavBar));
      expect(navBar.currentIndex, 3);
      expect(navBar.currentIndex, isNot(1));

      expect(find.text('Cardiology Consultation'), findsAtLeastNWidgets(1));
      expect(find.text('Revoke Access'), findsOneWidget);
    });

    testWidgets('renders CareIDAvatarImage in Add Verified Doctor, deduplicates by id, supports search & select', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ManageSharedAccessPage(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add Doctor'));
      await tester.pumpAndSettle();

      expect(find.text('Add Verified Doctor'), findsOneWidget);

      // Deduplicated: doc-1 appears once even though backend returned 2 identical IDs
      expect(find.text('Dr. Alice Photo'), findsOneWidget);
      // Distinct doctors sharing the same name both appear
      expect(find.text('Dr. Bob NoPhoto'), findsNWidgets(2));

      // Uses CareIDAvatarImage instead of hardcoded 'D' CircleAvatar
      expect(find.byType(CareIDAvatarImage), findsAtLeastNWidgets(3));
      expect(find.text('D'), findsNothing);

      // Broken image URL (404) does not crash and falls back cleanly
      expect(tester.takeException(), isNull);
      expect(find.byIcon(Icons.person), findsAtLeastNWidgets(1));

      // Search functionality works
      await tester.enterText(find.byType(TextField), 'Alice');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(lastSearchQuery, 'Alice');
      expect(find.text('Dr. Alice Photo'), findsOneWidget);
      expect(find.text('Dr. Bob NoPhoto'), findsNothing);

      // Select Doctor opens confirmation dialog & grants access
      await tester.tap(find.text('Select').first);
      await tester.pumpAndSettle();
      expect(find.text('Grant Medical Access'), findsOneWidget);
      await tester.tap(find.text('Grant Access'));
      await tester.pumpAndSettle();
      expect(lastGrantedDoctorId, 'doc-1');
    });

    testWidgets('renders cleanly at 360dp, 393dp, and 412dp widths without overflow', (tester) async {
      for (final width in [360.0, 393.0, 412.0]) {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('vp_$width'),
            home: const ManageSharedAccessPage(),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull, reason: 'No overflow at ${width}dp');

        await tester.tap(find.text('Add Doctor'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'No bottom sheet overflow at ${width}dp');
      }
      tester.view.resetPhysicalSize();
    });

    testWidgets('anchors CareIDBottomNavBar flush to physical screen bottom with gesture insets and keyboard', (tester) async {
      for (final width in [360.0, 393.0, 412.0]) {
        const height = 915.0;
        tester.view.physicalSize = Size(width, height);
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('anchor_$width'),
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, height),
                padding: const EdgeInsets.only(top: 24, bottom: 24),
                viewPadding: const EdgeInsets.only(top: 24, bottom: 24),
                viewInsets: const EdgeInsets.only(bottom: 280),
              ),
              child: const ManageSharedAccessPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
        expect(scaffold.bottomNavigationBar, isA<CareIDBottomNavBar>());

        final navBar = tester.widget<CareIDBottomNavBar>(find.byType(CareIDBottomNavBar));
        expect(navBar.currentIndex, 3);

        final navRect = tester.getRect(find.byType(CareIDBottomNavBar));
        expect(navRect.bottom, closeTo(height, 0.5));
        expect(find.byType(SingleChildScrollView), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      tester.view.resetPhysicalSize();
    });
  });
}
