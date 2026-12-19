import 'dart:convert';
import 'dart:typed_data';

import 'package:careid_doctor/core/constants/api_constants.dart';
import 'package:careid_doctor/core/network/api_client.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';
import 'package:careid_doctor/features/appointments/appointment_details_screen.dart';
import 'package:careid_doctor/features/medical_records/medical_document_viewer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final pngBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  );
  // Valid 1x1 white JPEG
  final jpegBytes = base64Decode(
    '/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAP//////////////////////////////////////////////////////////////////////////////////////wgALCAABAAEBAREA/8QAFBABAAAAAAAAAAAAAAAAAAAAAP/aAAgBAQABPxA=',
  );
  final pdfBytes = Uint8List.fromList(utf8.encode('%PDF-1.4\n1 0 obj\n<<>>\nendobj\ntrailer\n<<>>\n%%EOF'));

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'careid_doctor_access_token': 'doc-token-123',
      'careid_doctor_profile_id': 'doc-101',
      'careid_doctor_roles': ['DOCTOR'],
    });
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
    MedicalDocumentViewerScreen.testHttpClient = null;
  });

  group('MedicalDocumentViewerScreen authenticated binary preview', () {
    testWidgets('1 & 4. Valid JPEG renders via authenticated download with Bearer header', (tester) async {
      String? seenAuthHeader;
      MedicalDocumentViewerScreen.testHttpClient = MockClient((req) async {
        seenAuthHeader = req.headers['Authorization'];
        return http.Response.bytes(
          jpegBytes,
          200,
          headers: {'content-type': 'image/jpeg'},
        );
      });

      final record = MedicalRecordItem(
        id: 'rec-jpeg',
        patientId: 'pat-1',
        title: 'Dental X-Ray',
        category: 'DENTAL',
        date: '2026-12-17',
        doctor: 'Patient',
        facility: 'Patient Vault',
        summary: '',
        hasDocument: true,
        documentUrl: '${ApiConstants.baseUrl}/attachments/file/att-dental.jpg',
        mimeType: 'image/jpeg',
        originalFileName: 'dental.jpg',
      );

      await tester.pumpWidget(
        MaterialApp(home: MedicalDocumentViewerScreen(recordArg: record)),
      );
      await tester.pumpAndSettle();

      expect(seenAuthHeader, 'Bearer doc-token-123');
      expect(find.byType(Image), findsAtLeastNWidgets(1));
      expect(find.textContaining('Original document unavailable'), findsNothing);
    });

    testWidgets('2. Valid PNG renders via presigned external URL without leaking Authorization header', (tester) async {
      String? seenAuthHeader = 'UNSET';
      MedicalDocumentViewerScreen.testHttpClient = MockClient((req) async {
        seenAuthHeader = req.headers['Authorization'];
        return http.Response.bytes(
          pngBytes,
          200,
          headers: {'content-type': 'image/png'},
        );
      });

      const record = MedicalRecordItem(
        id: 'rec-png',
        patientId: 'pat-1',
        title: 'Optometric Scan',
        category: 'VISION',
        date: '2026-12-18',
        doctor: 'Patient',
        facility: 'Patient Vault',
        summary: '',
        hasDocument: true,
        documentUrl: 'https://f005.backblazeb2.com/file/careid-bucket/att-vision.png?X-Amz-Signature=abc',
        mimeType: 'image/png',
        originalFileName: 'vision.png',
      );

      await tester.pumpWidget(
        const MaterialApp(home: MedicalDocumentViewerScreen(recordArg: record)),
      );
      await tester.pumpAndSettle();

      expect(seenAuthHeader, isNull);
      expect(find.byType(Image), findsAtLeastNWidgets(1));
      expect(find.textContaining('Original document unavailable'), findsNothing);
    });

    testWidgets('3. Valid PDF document renders via PdfPreview', (tester) async {
      MedicalDocumentViewerScreen.testHttpClient = MockClient((req) async {
        return http.Response.bytes(
          pdfBytes,
          200,
          headers: {'content-type': 'application/pdf'},
        );
      });

      final record = MedicalRecordItem(
        id: 'rec-pdf',
        patientId: 'pat-1',
        title: 'Lab PDF',
        category: 'LAB_REPORT',
        date: '2026-12-18',
        doctor: 'Patient',
        facility: 'Patient Vault',
        summary: '',
        hasDocument: true,
        documentUrl: '${ApiConstants.baseUrl}/attachments/file/att-lab.pdf',
        mimeType: 'application/pdf',
        originalFileName: 'lab.pdf',
      );

      await tester.pumpWidget(
        MaterialApp(home: MedicalDocumentViewerScreen(recordArg: record)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byType(PdfPreview), findsOneWidget);
      expect(find.textContaining('Original document unavailable'), findsNothing);
    });

    testWidgets('5 & 6. Expired authorization (401) and revoked consent (403) are rejected cleanly', (tester) async {
      for (final status in [401, 403]) {
        MedicalDocumentViewerScreen.testHttpClient = MockClient((req) async {
          return http.Response('{"message":"Forbidden"}', status);
        });

        final record = MedicalRecordItem(
          id: 'rec-$status',
          patientId: 'pat-1',
          title: 'Protected Record',
          category: 'MEDICAL',
          date: '2026-12-18',
          doctor: 'Patient',
          facility: 'Patient Vault',
          summary: '',
          hasDocument: true,
          documentUrl: '${ApiConstants.baseUrl}/attachments/file/att-$status.jpg',
          mimeType: 'image/jpeg',
        );

        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('auth_$status'),
            home: MedicalDocumentViewerScreen(recordArg: record),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Access denied or clinical consent has expired.'), findsOneWidget);
      }
    });

    testWidgets('8. Invalid file bytes (HTML/JSON error payload) are rejected cleanly', (tester) async {
      MedicalDocumentViewerScreen.testHttpClient = MockClient((req) async {
        return http.Response('<html>Not an image</html>', 200);
      });

      final record = MedicalRecordItem(
        id: 'rec-invalid',
        patientId: 'pat-1',
        title: 'Corrupt Record',
        category: 'MEDICAL',
        date: '2026-12-18',
        doctor: 'Patient',
        facility: 'Patient Vault',
        summary: '',
        hasDocument: true,
        documentUrl: '${ApiConstants.baseUrl}/attachments/file/att-corrupt.jpg',
        mimeType: 'image/jpeg',
      );

      await tester.pumpWidget(
        MaterialApp(home: MedicalDocumentViewerScreen(recordArg: record)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Invalid or unsupported document file.'), findsOneWidget);
    });
  });

  group('AppointmentDetailsScreen multiple attachments, missing attachment & responsive layout', () {
    testWidgets('7, 9 & 10. Multiple attachments picker, missing attachment error, and back navigation', (tester) async {
      ApiClient.testHttpClient = MockClient((req) async {
        final path = req.url.path;
        if (path.endsWith('/appointments/appt-multi-1')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'id': 'appt-multi-1',
                'appointmentNumber': 'APT-2026-900',
                'patientProfileId': 'pat-1',
                'doctorProfileId': 'doc-101',
                'clinicalSubjectType': 'SELF',
                'clinicalSubjectId': 'pat-1',
                'appointmentDate': '2026-12-18',
                'startTime': '10:00',
                'endTime': '10:30',
                'durationMinutes': 30,
                'type': 'IN_PERSON',
                'status': 'CONFIRMED',
                'doctor': {'id': 'doc-101', 'fullName': 'Dr. Victor Van Doom'},
                'patient': {'id': 'pat-1', 'fullName': 'Biswaswagat Pradhan'},
                'clinicalAlerts': [],
                'preAuthorizedVaultRecords': {
                  'authorized': true,
                  'sharedCount': 2,
                  'records': [
                    {
                      'id': 'rec-multi',
                      'title': 'Multi Attachment Record',
                      'recordType': 'LAB_REPORT',
                      'recordedAt': '2026-12-18T10:00:00.000Z',
                      'attachmentCount': 2,
                    },
                    {
                      'id': 'rec-missing',
                      'title': 'Missing Attachment Record',
                      'recordType': 'CONSULTATION',
                      'recordedAt': '2026-12-17T10:00:00.000Z',
                      'attachmentCount': 0,
                    },
                  ],
                },
              },
            }),
            200,
          );
        }
        if (path.endsWith('/medical-records/rec-multi/attachments')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': [
                {
                  'id': 'att-1',
                  'fileName': 'att-page1.png',
                  'originalName': 'page1.png',
                  'mimeType': 'image/png',
                  'fileSize': 1200,
                },
                {
                  'id': 'att-2',
                  'fileName': 'att-page2.png',
                  'originalName': 'page2.png',
                  'mimeType': 'image/png',
                  'fileSize': 1400,
                },
              ],
            }),
            200,
          );
        }
        if (path.endsWith('/attachments/att-2/download-url')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {'downloadUrl': '/api/v1/attachments/file/att-page2.png'},
            }),
            200,
          );
        }
        if (path.endsWith('/medical-records/rec-missing/attachments')) {
          return http.Response(jsonEncode({'success': true, 'data': []}), 200);
        }
        return http.Response(jsonEncode({'success': true, 'data': {}}), 200);
      });

      MedicalDocumentViewerScreen.testHttpClient = MockClient((req) async {
        return http.Response.bytes(
          pngBytes,
          200,
          headers: {'content-type': 'image/png'},
        );
      });

      const apptArg = Appointment(
        id: 'appt-multi-1',
        patient: Patient(
          id: 'pat-1',
          name: 'Biswaswagat Pradhan',
          age: 25,
          gender: 'Male',
          bloodGroup: 'B+',
          careId: 'CID-1001',
        ),
        date: '2026-12-18',
        time: '10:00',
        type: 'In Person',
        status: 'CONFIRMED',
      );

      await tester.pumpWidget(
        MaterialApp(
          routes: {
            AppRoutes.documentViewer: (_) => const MedicalDocumentViewerScreen(),
          },
          home: const AppointmentDetailsScreen(appointmentArg: apptArg),
        ),
      );
      await tester.pumpAndSettle();

      // Multiple attachments -> opens picker -> selecting page2.png opens viewer -> renders image -> back returns
      await tester.ensureVisible(find.byKey(const Key('vault_preview_btn_rec-multi')));
      await tester.tap(find.byKey(const Key('vault_preview_btn_rec-multi')));
      await tester.pumpAndSettle();
      expect(find.text('Select Original Document'), findsOneWidget);
      expect(find.text('page1.png'), findsOneWidget);
      expect(find.text('page2.png'), findsOneWidget);

      await tester.tap(find.text('page2.png'));
      await tester.pumpAndSettle();
      expect(find.byType(MedicalDocumentViewerScreen), findsOneWidget);
      expect(find.byType(Image), findsAtLeastNWidgets(1));

      Navigator.of(tester.element(find.byType(MedicalDocumentViewerScreen))).pop();
      await tester.pumpAndSettle();
      expect(find.text('Pre-authorized Vault Records'), findsOneWidget);

      // Missing attachment displays friendly error
      await tester.ensureVisible(find.byKey(const Key('vault_preview_btn_rec-missing')));
      await tester.tap(find.byKey(const Key('vault_preview_btn_rec-missing')));
      await tester.pumpAndSettle();
      expect(find.text('No original document attachment is available for this record.'), findsOneWidget);
    });

    testWidgets('Viewer renders cleanly without overflow at 360dp, 393dp, and 412dp', (tester) async {
      MedicalDocumentViewerScreen.testHttpClient = MockClient((req) async {
        return http.Response.bytes(
          pngBytes,
          200,
          headers: {'content-type': 'image/png'},
        );
      });

      final record = MedicalRecordItem(
        id: 'rec-resp',
        patientId: 'pat-1',
        title: 'Responsive Preview',
        category: 'VISION',
        date: '2026-12-18',
        doctor: 'Patient',
        facility: 'Patient Vault',
        summary: '',
        hasDocument: true,
        documentUrl: '${ApiConstants.baseUrl}/attachments/file/att-resp.png',
        mimeType: 'image/png',
      );

      for (final width in [360.0, 393.0, 412.0]) {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('viewer_$width'),
            home: MedicalDocumentViewerScreen(recordArg: record),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'No overflow at ${width}dp');
      }
      tester.view.resetPhysicalSize();
    });
  });
}
