import 'dart:convert';
import 'package:careid_doctor/core/network/api_client.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/features/prescriptions/prescription_preview_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'careid_doctor_access_token': 'test-token',
    });
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
  });

  testWidgets(
    'PrescriptionPreviewScreen loads dependent prescription via family profile, shows clinicalSubjectName and verification state',
    (WidgetTester tester) async {
      final calledPaths = <String>[];
      ApiClient.testHttpClient = MockClient((req) async {
        calledPaths.add(req.url.path);
        if (req.url.path.endsWith('/prescriptions/rx-dep-100')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'statusCode': 200,
              'data': {
                'id': 'rx-dep-100',
                'title': 'Rx: Pediatric Allergy',
                'patientProfileId': 'guard-100',
                'bookingAccountId': 'guard-100',
                'familyMemberId': 'fm-100',
                'recipientType': 'FAMILY_MEMBER',
                'clinicalSubjectName': 'Riya Mehta',
                'clinicalSubjectRelationship': 'Daughter',
                'guardianName': 'Aarav Mehta',
                'status': 'ACTIVE',
                'isVerified': true,
                'verificationStatus': 'VERIFIED',
                'facilityName': 'CareID Pediatric Clinic',
                'doctorName': 'Dr. Kavita Rao',
                'createdAt': '2026-12-03T09:00:00Z',
                'items': [
                  {
                    'drugName': 'Cetirizine',
                    'dosage': '5mg',
                    'frequency': 'Once Daily',
                    'durationDays': 7,
                    'route': 'ORAL',
                  },
                ],
              },
            }),
            200,
          );
        }
        if (req.url.path.endsWith('/doctors/clinical-subjects/family/fm-100/profile')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'statusCode': 200,
              'data': {
                'id': 'fm-100',
                'fullName': 'Riya Mehta',
                'gender': 'Female',
                'dateOfBirth': '2018-04-12',
                'relationship': 'Daughter',
              },
            }),
            200,
          );
        }
        if (req.url.path.endsWith('/doctors/me')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'statusCode': 200,
              'data': {'id': 'doc-1', 'fullName': 'Dr. Kavita Rao', 'primarySpecialization': 'Pediatrics'},
            }),
            200,
          );
        }
        return http.Response('{"success":false,"statusCode":404}', 404);
      });

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          initialRoute: AppRoutes.prescriptionPreview,
          onGenerateRoute: (settings) {
            return MaterialPageRoute(
              settings: const RouteSettings(
                name: AppRoutes.prescriptionPreview,
                arguments: {
                  'prescriptionId': 'rx-dep-100',
                  'patientProfileId': 'guard-100',
                  'familyMemberId': 'fm-100',
                  'recipientType': 'FAMILY_MEMBER',
                },
              ),
              builder: (_) => const PrescriptionPreviewScreen(),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(calledPaths.any((p) => p.endsWith('/doctors/clinical-subjects/family/fm-100/profile')), isTrue);
      expect(calledPaths.any((p) => p.contains('/doctors/patients/guard-100')), isFalse);
      expect(find.text('Prescription Preview'), findsOneWidget);
      expect(find.text('Riya Mehta'), findsOneWidget);
      expect(find.text('FAMILY_MEMBER • Daughter'), findsOneWidget);
      expect(find.text('Guardian: Aarav Mehta'), findsOneWidget);
      expect(find.text('1. Cetirizine 5mg'), findsOneWidget);
      expect(find.text('Verified'), findsOneWidget);
      expect(find.text('Finalized & Verified'), findsOneWidget);
    },
  );
}
