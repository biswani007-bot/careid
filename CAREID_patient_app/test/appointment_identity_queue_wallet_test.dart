import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/features/appointments/domain/models/appointment_models.dart';
import 'package:care_id_patient_app/features/appointments/presentation/pages/full_kiosk_pass_page.dart';
import 'package:care_id_patient_app/features/appointments/presentation/widgets/patient_queue_status_card.dart';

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

void main() {
  const sampleDoctor = Doctor(
    id: 'doc-1',
    name: 'Dr. Victor Van Doom',
    specialty: 'Orthopedics',
    category: 'Medical',
    clinic: 'CareID Central Clinic',
    address: '100 Main Street',
    avatarAsset: '',
    bio: 'Orthopedics specialist',
  );

  const sampleConsultation = ConsultationOption(
    id: 'consult-1',
    title: 'In-Person Consultation',
    description: 'Standard visit',
    duration: '30 mins',
    price: '\$75',
    iconSvg: '',
  );

  Map<String, dynamic> mockQueueResponse = {};

  Future<HttpClientResponse> handleRequest(Uri uri, String body) async {
    if (uri.path.contains('/queue/appointments/')) {
      return _FakeHttpClientResponse(
        HttpStatus.ok,
        utf8.encode(jsonEncode(mockQueueResponse)),
      );
    }
    return _FakeHttpClientResponse(HttpStatus.notFound, utf8.encode('{}'));
  }

  setUp(() {
    mockQueueResponse = {};
    ApiClient.instance.configureHttpClientForTesting(
      client: _FakeHttpClient(handleRequest),
      clientFactory: () => _FakeHttpClient(handleRequest),
      baseUrlOverride: 'https://careapi.vnvision.in/api/v1',
    );
  });

  tearDown(() {
    ApiClient.instance.resetHttpClientForTesting();
  });

  group('PatientAppointment family member identity', () {
    test('uses family member name and FM identifier, never booking account holder', () {
      final appt = PatientAppointment.fromBackendJson({
        'id': 'appt-fm-1',
        'recipientType': 'FAMILY_MEMBER',
        'familyMemberId': 'fm-1234567890',
        'familyMember': {
          'id': 'fm-1234567890',
          'fullName': 'Riya Sharma',
          'relationship': 'DAUGHTER',
        },
        'patient': {
          'firstName': 'Aarav',
          'lastName': 'Sharma',
          'patientNumber': 'CID-10001',
        },
        'doctor': {
          'id': 'doc-1',
          'firstName': 'Victor',
          'lastName': 'Van Doom',
        },
        'appointmentDate': '2026-12-29T00:00:00.000Z',
        'startTime': '15:00',
        'endTime': '16:00',
        'status': 'CONFIRMED',
      });

      expect(appt.isFamilyMember, isTrue);
      expect(appt.displaySubjectName, 'Riya Sharma');
      expect(appt.displaySubjectName, isNot(contains('Aarav')));
      expect(appt.displaySubjectIdentifier, isNot('CID-10001'));
      expect(appt.displaySubjectIdentifier, startsWith('FM-'));
    });

    test('never substitutes booking account holder when familyMember object is missing', () {
      final appt = PatientAppointment.fromBackendJson({
        'id': 'appt-fm-2',
        'recipientType': 'FAMILY_MEMBER',
        'familyMemberId': 'fm-missing-1',
        'patient': {
          'firstName': 'Aarav',
          'lastName': 'Sharma',
          'patientNumber': 'CID-10001',
        },
        'appointmentDate': '2026-12-29T00:00:00.000Z',
        'startTime': '15:00',
        'status': 'CONFIRMED',
      });

      expect(appt.isFamilyMember, isTrue);
      expect(appt.displaySubjectName, 'Family Member');
      expect(appt.displaySubjectName, isNot(contains('Aarav')));
      expect(appt.displaySubjectIdentifier, isNot('CID-10001'));
    });
  });

  group('PatientQueueStatusCard visibility', () {
    testWidgets('hides entire card when queueNumber is null', (tester) async {
      mockQueueResponse = {
        'appointmentId': 'appt-fixed-1',
        'queueNumber': null,
        'patientsAhead': 0,
        'queueVersion': 1,
      };

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PatientQueueStatusCard(appointmentId: 'appt-fixed-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Queue Token'), findsNothing);
      expect(find.textContaining('#null'), findsNothing);
      expect(find.textContaining('--:--'), findsNothing);
    });

    testWidgets('renders valid queue token and hides malformed ETA timestamps', (tester) async {
      mockQueueResponse = {
        'appointmentId': 'appt-queue-2',
        'queueNumber': 4,
        'patientsAhead': 2,
        'etaStartUtc': '',
        'etaEndUtc': 'invalid-date',
        'queueVersion': 2,
      };

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PatientQueueStatusCard(appointmentId: 'appt-queue-2'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Queue Token #4'), findsOneWidget);
      expect(find.text('Patients ahead of you: 2'), findsOneWidget);
      expect(find.textContaining('Estimated time:'), findsNothing);
      expect(find.textContaining('--:--'), findsNothing);
    });
  });

  group('FullKioskPassPage identity and Google Wallet button', () {
    for (final width in <double>[360, 393, 412]) {
      testWidgets('renders family member identity and Google Wallet button without overflow at ${width.toInt()}dp',
          (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final appt = PatientAppointment(
          id: '11111111-1111-4111-8111-111111111111',
          doctor: sampleDoctor,
          consultationType: sampleConsultation,
          appointmentDate: DateTime(2026, 12, 29),
          timeSlot: '03:00 PM',
          status: AppointmentStatus.upcoming,
          rawStatus: 'CONFIRMED',
          patientName: 'Aarav Sharma',
          careIdNumber: 'CID-10001',
          recipientType: 'FAMILY_MEMBER',
          familyMemberId: 'fm-999999',
          familyMemberName: 'Riya Sharma',
          familyMemberRelationship: 'DAUGHTER',
          reasonForVisit: 'Check-up',
          qrPassRef: 'KP-TEST-1',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: FullKioskPassPage(appointment: appt),
          ),
        );
        await tester.pump();

        expect(find.text('FAMILY MEMBER'), findsOneWidget);
        expect(find.text('Riya Sharma'), findsOneWidget);
        expect(find.text('Aarav Sharma'), findsNothing);
        expect(find.text('CID-10001'), findsNothing);
        expect(find.byKey(const Key('kiosk_add_to_google_wallet_button')), findsOneWidget);
        expect(find.text('Add to Google Wallet'), findsOneWidget);
        expect(find.text('Add to Google Pay'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
