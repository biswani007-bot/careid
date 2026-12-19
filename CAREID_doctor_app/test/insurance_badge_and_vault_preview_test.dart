import 'dart:convert';
import 'package:careid_doctor/core/network/api_client.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';
import 'package:careid_doctor/features/appointments/appointment_details_screen.dart';
import 'package:careid_doctor/features/patients/patient_profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'careid_doctor_access_token': 'doc-token',
      'careid_doctor_profile_id': 'doc-101',
      'careid_doctor_roles': ['DOCTOR'],
    });
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
  });

  Map<String, dynamic> buildAppointmentWithVaultRecords() {
    return {
      'id': 'appt-vault-001',
      'appointmentNumber': 'APT-2026-500',
      'patientProfileId': 'pat-001',
      'bookingAccountId': 'pat-001',
      'doctorProfileId': 'doc-101',
      'clinicalSubjectType': 'SELF',
      'clinicalSubjectId': 'pat-001',
      'recipientType': 'SELF',
      'appointmentDate': '2026-12-18',
      'startTime': '10:00',
      'endTime': '10:30',
      'durationMinutes': 30,
      'type': 'IN_PERSON',
      'consultationType': 'Follow-up',
      'status': 'CONFIRMED',
      'reasonForVisit': 'Review uploaded records',
      'timezone': 'Asia/Kolkata',
      'bookingSource': 'DIRECT',
      'doctor': {
        'id': 'doc-101',
        'fullName': 'Dr. Sarah Jenkins',
        'primarySpecialization': 'General Medicine',
      },
      'patient': {
        'id': 'pat-001',
        'fullName': 'Biswaswagat Pradhan',
      },
      'clinicalAlerts': [],
      'preAuthorizedVaultRecords': {
        'authorized': true,
        'sharedCount': 4,
        'records': [
          {
            'id': 'rec-img-1',
            'title': 'Clinical Optometric Record',
            'recordType': 'LAB_REPORT',
            'recordedAt': '2026-12-18T10:00:00.000Z',
            'attachmentCount': 1,
          },
          {
            'id': 'rec-pdf-2',
            'title': 'Clinical Dental Record',
            'recordType': 'LAB_REPORT',
            'recordedAt': '2026-12-17T10:00:00.000Z',
            'attachmentCount': 1,
          },
          {
            'id': 'rec-empty-3',
            'title': 'Clinical Visit Record',
            'recordType': 'CONSULTATION',
            'recordedAt': '2026-12-16T10:00:00.000Z',
            'attachmentCount': 0,
          },
          {
            'id': 'rec-revoked-4',
            'title': 'Patient Medical Record',
            'recordType': 'GENERAL_MEDICAL',
            'recordedAt': '2026-12-15T10:00:00.000Z',
            'attachmentCount': 1,
          },
        ],
      },
    };
  }

  testWidgets('Patient Profile Insurance hides DRAFT badge and preserves provider, policy, OCR badge, and View Card', (tester) async {
    ApiClient.testHttpClient = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/patients/pat-001')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'id': 'pat-001',
              'firstName': 'Biswaswagat',
              'lastName': 'Pradhan',
              'gender': 'Male',
              'bloodGroup': 'B_POSITIVE',
              'patientNumber': 'CID-1001',
            },
          }),
          200,
        );
      }
      if (path.endsWith('/patients/pat-001/insurance-cards')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': [
              {
                'id': 'ins-1',
                'providerName': 'Alliance Health Care',
                'policyNumber': 'ALN-294810574',
                'status': 'DRAFT',
                'ocrStatus': 'APPROVED',
                'documentUrl': '/api/v1/attachments/file/att-ins.jpg',
              },
            ],
          }),
          200,
        );
      }
      return http.Response(jsonEncode({'success': true, 'data': []}), 200);
    });

    final patient = const Patient(
      id: 'pat-001',
      name: 'Biswaswagat Pradhan',
      age: 25,
      gender: 'Male',
      bloodGroup: 'B+',
      careId: 'CID-1001',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PatientProfileScreen(patientArg: patient),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Insurance').first);
    await tester.pumpAndSettle();

    expect(find.text('Alliance Health Care'), findsOneWidget);
    expect(find.text('Policy: ••••0574'), findsOneWidget);
    expect(find.text('Document OCR: Approved'), findsOneWidget);
    expect(find.text('View Card'), findsOneWidget);
    expect(find.text('DRAFT'), findsNothing);

    await tester.tap(find.text('View Card'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Alliance Health Care'), findsWidgets);
  });

  testWidgets('Appointment Details Pre-authorized Vault Records previews image/PDF originals and handles empty/403 states', (tester) async {
    MedicalRecordItem? pushedViewerRecord;

    ApiClient.testHttpClient = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/appointments/appt-vault-001')) {
        return http.Response(
          jsonEncode({'success': true, 'data': buildAppointmentWithVaultRecords()}),
          200,
        );
      }
      if (path.endsWith('/medical-records/rec-img-1/attachments')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': [
              {
                'id': 'att-img-1',
                'medicalRecordId': 'rec-img-1',
                'fileName': 'att-vision.jpg',
                'originalName': 'vision_scan.jpg',
                'mimeType': 'image/jpeg',
                'fileSize': 12345,
                'storageKey': 'attachments/att-vision.jpg',
                'storageUrl': '/api/v1/attachments/file/att-vision.jpg',
              },
            ],
          }),
          200,
        );
      }
      if (path.endsWith('/attachments/att-img-1/download-url')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'downloadUrl': '/api/v1/attachments/file/att-vision.jpg'},
          }),
          200,
        );
      }
      if (path.endsWith('/medical-records/rec-pdf-2/attachments')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': [
              {
                'id': 'att-pdf-2',
                'medicalRecordId': 'rec-pdf-2',
                'fileName': 'att-dental.pdf',
                'originalName': 'dental_report.pdf',
                'mimeType': 'application/pdf',
                'fileSize': 45678,
                'storageKey': 'attachments/att-dental.pdf',
                'storageUrl': '/api/v1/attachments/file/att-dental.pdf',
              },
            ],
          }),
          200,
        );
      }
      if (path.endsWith('/attachments/att-pdf-2/download-url')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'downloadUrl': '/api/v1/attachments/file/att-dental.pdf'},
          }),
          200,
        );
      }
      if (path.endsWith('/medical-records/rec-empty-3/attachments')) {
        return http.Response(jsonEncode({'success': true, 'data': []}), 200);
      }
      if (path.endsWith('/medical-records/rec-revoked-4/attachments')) {
        return http.Response(
          jsonEncode({'success': false, 'message': 'Consent revoked'}),
          403,
        );
      }
      return http.Response(jsonEncode({'success': true, 'data': {}}), 200);
    });

    const apptArg = Appointment(
      id: 'appt-vault-001',
      patient: Patient(
        id: 'pat-001',
        name: 'Biswaswagat Pradhan',
        age: 25,
        gender: 'Male',
        bloodGroup: 'B+',
        careId: 'CID-1001',
      ),
      date: '2026-12-18',
      time: '10:00',
      type: 'Follow-up',
      status: 'CONFIRMED',
    );

    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: (settings) {
          if (settings.name == AppRoutes.documentViewer) {
            pushedViewerRecord = settings.arguments as MedicalRecordItem;
            return MaterialPageRoute(
              builder: (_) => Scaffold(
                appBar: AppBar(title: const Text('Mock Viewer')),
                body: Text('Viewing ${pushedViewerRecord!.originalFileName}'),
              ),
            );
          }
          return null;
        },
        home: const AppointmentDetailsScreen(
          appointmentArg: apptArg,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pre-authorized Vault Records'), findsOneWidget);
    expect(find.text('4 Shared'), findsOneWidget);
    expect(find.byKey(const Key('vault_preview_btn_rec-img-1')), findsOneWidget);
    expect(find.byKey(const Key('vault_preview_btn_rec-pdf-2')), findsOneWidget);

    // 1. Preview original image & return via back button
    await tester.ensureVisible(find.byKey(const Key('vault_preview_btn_rec-img-1')));
    await tester.tap(find.byKey(const Key('vault_preview_btn_rec-img-1')));
    await tester.pumpAndSettle();
    expect(pushedViewerRecord, isNotNull);
    expect(pushedViewerRecord!.originalFileName, 'vision_scan.jpg');
    expect(pushedViewerRecord!.mimeType, 'image/jpeg');
    expect(pushedViewerRecord!.documentUrl, endsWith('/api/v1/attachments/file/att-vision.jpg'));

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Pre-authorized Vault Records'), findsOneWidget);

    // 2. Preview original PDF & return
    await tester.ensureVisible(find.byKey(const Key('vault_preview_btn_rec-pdf-2')));
    await tester.tap(find.byKey(const Key('vault_preview_btn_rec-pdf-2')));
    await tester.pumpAndSettle();
    expect(pushedViewerRecord!.originalFileName, 'dental_report.pdf');
    expect(pushedViewerRecord!.mimeType, 'application/pdf');
    await tester.pageBack();
    await tester.pumpAndSettle();

    // 3. Missing attachment shows user-friendly SnackBar
    await tester.ensureVisible(find.byKey(const Key('vault_preview_btn_rec-empty-3')));
    await tester.tap(find.byKey(const Key('vault_preview_btn_rec-empty-3')));
    await tester.pumpAndSettle();
    expect(find.text('No original document attachment is available for this record.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // 4. Revoked consent (HTTP 403) blocks access cleanly
    await tester.ensureVisible(find.byKey(const Key('vault_preview_btn_rec-revoked-4')));
    await tester.tap(find.byKey(const Key('vault_preview_btn_rec-revoked-4')));
    await tester.pumpAndSettle();
    expect(find.text('Access denied or clinical consent has been revoked.'), findsOneWidget);
  });

  testWidgets('Appointment Details Vault Records renders without overflow at 360dp, 393dp, and 412dp', (tester) async {
    ApiClient.testHttpClient = MockClient((request) async {
      if (request.url.path.endsWith('/appointments/appt-vault-001')) {
        return http.Response(
          jsonEncode({'success': true, 'data': buildAppointmentWithVaultRecords()}),
          200,
        );
      }
      return http.Response(jsonEncode({'success': true, 'data': {}}), 200);
    });

    const apptArg = Appointment(
      id: 'appt-vault-001',
      patient: Patient(
        id: 'pat-001',
        name: 'Biswaswagat Pradhan',
        age: 25,
        gender: 'Male',
        bloodGroup: 'B+',
        careId: 'CID-1001',
      ),
      date: '2026-12-18',
      time: '10:00',
      type: 'Follow-up',
      status: 'CONFIRMED',
    );

    for (final width in [360.0, 393.0, 412.0]) {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey('vp_$width'),
          home: const AppointmentDetailsScreen(
            appointmentArg: apptArg,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull, reason: 'No overflow at ${width}dp');
      expect(find.byKey(const Key('vault_preview_btn_rec-img-1')), findsOneWidget);
    }
    tester.view.resetPhysicalSize();
  });
}
