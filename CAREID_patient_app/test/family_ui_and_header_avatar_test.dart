import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/widgets/care_id_avatar_image.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/family_member_list_page.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/shared_health_card_dependent_page.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';

class _FakeHttpHeaders implements HttpHeaders {
  ContentType? _contentType;
  @override
  ContentType? get contentType => _contentType;
  @override
  set contentType(ContentType? value) => _contentType = value;
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {}
  @override
  String? value(String name) => null;
  @override
  void forEach(void Function(String name, List<String> values) action) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpClientResponse extends Stream<List<int>> implements HttpClientResponse {
  @override
  final int statusCode;
  final List<int> _body;
  final _FakeHttpHeaders _headers = _FakeHttpHeaders();

  _FakeHttpClientResponse(this.statusCode, this._body) {
    _headers.contentType = ContentType.json;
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
  }) =>
      Stream<List<int>>.fromIterable([_body]).listen(
        onData,
        onError: onError,
        onDone: onDone,
        cancelOnError: cancelOnError,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpClientRequest implements HttpClientRequest {
  final Uri uri;
  final Future<HttpClientResponse> Function(Uri uri) _handler;
  final _FakeHttpHeaders _headers = _FakeHttpHeaders();
  _FakeHttpClientRequest(this.uri, this._handler);
  @override
  HttpHeaders get headers => _headers;
  @override
  Encoding get encoding => utf8;
  @override
  set encoding(Encoding value) {}
  @override
  void write(Object? object) {}
  @override
  void add(List<int> data) {}
  @override
  Future<HttpClientResponse> close() => _handler(uri);
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpClient implements HttpClient {
  final Future<HttpClientResponse> Function(Uri uri) handler;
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

void main() {
  Future<HttpClientResponse> handler(Uri uri) async {
    if (uri.path.endsWith('/family/members')) {
      return _FakeHttpClientResponse(
        HttpStatus.ok,
        utf8.encode(jsonEncode({
          'data': [
            {
              'id': 'fm-1',
              'fullName': 'Riya Sharma',
              'relationship': 'DAUGHTER',
              'status': 'ACTIVE',
              'careIdNumber': 'CID-FM-001',
              'verified': true,
            },
          ],
        })),
      );
    }
    if (uri.path.endsWith('/family/invitations') ||
        uri.path.endsWith('/family/consents') ||
        uri.path.contains('/medical-records')) {
      return _FakeHttpClientResponse(HttpStatus.ok, utf8.encode(jsonEncode({'data': []})));
    }
    return _FakeHttpClientResponse(HttpStatus.notFound, utf8.encode('{}'));
  }

  setUp(() {
    ApiClient.instance.configureHttpClientForTesting(
      client: _FakeHttpClient(handler),
      clientFactory: () => _FakeHttpClient(handler),
      baseUrlOverride: 'https://careapi.vnvision.in/api/v1',
    );
    DemoPatientProfileStore.instance.updateProfile(
      const PatientProfile(
        fullName: 'Aarav Sharma',
        dateOfBirth: '1990-01-01',
        gender: 'Male',
        bloodGroup: 'O+',
        mobile: '+15551234567',
        email: 'aarav@example.com',
        address: '100 Main St',
        patientId: 'CID-10001',
        avatarAsset: '',
      ),
    );
  });

  tearDown(() {
    ApiClient.instance.resetHttpClientForTesting();
  });

  group('FamilyMemberListPage responsive layout', () {
    for (final width in <double>[360, 393, 412]) {
      testWidgets('displays full Family Management heading without overflow at ${width.toInt()}dp',
          (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          const MaterialApp(home: FamilyMemberListPage()),
        );
        await tester.pumpAndSettle();

        expect(find.text('Family Management'), findsOneWidget);
        expect(find.text('Add Family Member'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('SharedHealthCardDependentPage header avatar', () {
    testWidgets('uses CareIDAvatarImage bound to authenticated DemoPatientProfileStore, not hardcoded asset',
        (tester) async {
      // Wide surface avoids pre-existing Ahem-font overflow in unrelated body card rows
      tester.view.physicalSize = const Size(520, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const MaterialApp(
          home: SharedHealthCardDependentPage(
            familyMemberId: 'fm-1',
            initialMember: {
              'id': 'fm-1',
              'fullName': 'Riya Sharma',
              'relationship': 'DAUGHTER',
              'status': 'ACTIVE',
            },
          ),
        ),
      );
      await tester.pump();

      final headerAvatar = find.byKey(const Key('family_member_header_main_avatar'));
      expect(headerAvatar, findsOneWidget);
      expect(
        find.descendant(of: headerAvatar, matching: find.byType(CareIDAvatarImage)),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
