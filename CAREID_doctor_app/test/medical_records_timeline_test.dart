import 'dart:convert';
import 'package:careid_doctor/core/network/api_client.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';
import 'package:careid_doctor/features/medical_records/medical_records_timeline_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const selfPatient = Patient(
    id: 'pat-rec-001',
    name: 'Aarav Mehta',
    age: 34,
    gender: 'Male',
    bloodGroup: 'O+',
    careId: 'CARE-101',
  );

  const dependentPatient = Patient(
    id: 'fm-rec-001',
    name: 'Riya Mehta',
    age: 8,
    gender: 'Female',
    bloodGroup: 'A+',
    careId: 'CARE-DEP-01',
    clinicalSubjectType: 'FAMILY_MEMBER',
    clinicalSubjectId: 'fm-rec-001',
    familyMemberId: 'fm-rec-001',
    bookingAccountId: 'pat-rec-001',
    guardianName: 'Aarav Mehta',
    relationship: 'Daughter',
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'careid_doctor_access_token': 'test-token',
    });
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
  });

  Widget createTestWidget({dynamic patientArg}) {
    return MaterialApp(
      routes: {
        AppRoutes.medicalRecords: (context) =>
            MedicalRecordsTimelineScreen(patientArg: patientArg),
        AppRoutes.dentalRecords: (context) =>
            const Scaffold(body: Text('Dental Records Screen')),
        AppRoutes.visionRecords: (context) =>
            const Scaffold(body: Text('Vision Records Screen')),
        AppRoutes.medicalRecordDetails: (context) =>
            const Scaffold(body: Text('Record Details Page')),
        AppRoutes.accessDenied: (context) =>
            const Scaffold(body: Text('Access Denied Page')),
        AppRoutes.appointmentsOverview: (context) =>
            const Scaffold(body: Text('Appointments Overview Page')),
      },
      home: MedicalRecordsTimelineScreen(patientArg: patientArg),
    );
  }

  testWidgets('MedicalRecordsTimelineScreen loads SELF patient records and supports search/filter', (
    WidgetTester tester,
  ) async {
    final requestedPaths = <String>[];
    ApiClient.testHttpClient = MockClient((req) async {
      requestedPaths.add(req.url.path);
      if (req.url.path.endsWith('/doctors/patients/pat-rec-001/medical-records')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'statusCode': 200,
            'message': 'OK',
            'data': [
              {
                'id': 'rec-1',
                'title': 'Comprehensive Metabolic Panel (CMP)',
                'category': 'Lab Reports',
                'recordType': 'LAB',
                'createdAt': '2026-11-10T09:00:00Z',
                'chiefComplaint': 'Routine metabolic check',
                'status': 'FINAL',
              },
              {
                'id': 'rec-2',
                'title': '12-Lead Electrocardiogram (ECG)',
                'category': 'Medical',
                'recordType': 'CLINICAL',
                'createdAt': '2026-11-05T09:00:00Z',
                'chiefComplaint': 'Baseline cardiac screening',
                'status': 'FINAL',
              },
            ],
          }),
          200,
        );
      }
      if (req.url.path.endsWith('/doctors/patients/pat-rec-001')) {
        return http.Response(
          jsonEncode({'success': true, 'statusCode': 200, 'data': {'id': 'pat-rec-001', 'fullName': 'Aarav Mehta'}}),
          200,
        );
      }
      return http.Response('{"success":true,"statusCode":200,"data":[]}', 200);
    });

    tester.view.physicalSize = const Size(427, 1328);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(createTestWidget(patientArg: selfPatient));
    await tester.pumpAndSettle();

    expect(requestedPaths.any((p) => p.endsWith('/doctors/patients/pat-rec-001/medical-records')), isTrue);
    expect(find.text('Health  Records'), findsOneWidget);
    expect(find.text('CLINICAL SUBJECT'), findsOneWidget);
    expect(find.text('Comprehensive Metabolic Panel (CMP)'), findsOneWidget);
    expect(find.text('12-Lead Electrocardiogram (ECG)'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Metabolic');
    await tester.pumpAndSettle();
    expect(find.text('Comprehensive Metabolic Panel (CMP)'), findsOneWidget);
    expect(find.text('12-Lead Electrocardiogram (ECG)'), findsNothing);
  });

  testWidgets('MedicalRecordsTimelineScreen routes FAMILY_MEMBER to family clinical-subjects endpoint', (
    WidgetTester tester,
  ) async {
    final requestedPaths = <String>[];
    ApiClient.testHttpClient = MockClient((req) async {
      requestedPaths.add(req.url.path);
      if (req.url.path.endsWith('/doctors/clinical-subjects/family/fm-rec-001/medical-records')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'statusCode': 200,
            'message': 'OK',
            'data': [
              {
                'id': 'fm-rec-item-1',
                'title': 'Pediatric Immunization Record - Riya',
                'category': 'Medical',
                'recordType': 'CLINICAL',
                'createdAt': '2026-11-18T10:00:00Z',
                'chiefComplaint': 'Annual vaccine booster',
                'status': 'FINAL',
              },
            ],
          }),
          200,
        );
      }
      return http.Response('{"success":true,"statusCode":200,"data":[]}', 200);
    });

    tester.view.physicalSize = const Size(427, 1328);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(createTestWidget(patientArg: dependentPatient));
    await tester.pumpAndSettle();

    expect(
      requestedPaths.any((p) => p.endsWith('/doctors/clinical-subjects/family/fm-rec-001/medical-records')),
      isTrue,
    );
    expect(
      requestedPaths.any((p) => p.endsWith('/doctors/patients/pat-rec-001/medical-records')),
      isFalse,
    );
    expect(find.text('Pediatric Immunization Record - Riya'), findsOneWidget);
    expect(find.text('Family Member'), findsOneWidget);
  });
}
