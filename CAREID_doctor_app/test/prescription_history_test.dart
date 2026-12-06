import 'dart:convert';
import 'package:careid_doctor/core/network/api_client.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';
import 'package:careid_doctor/features/prescriptions/prescription_history_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const dependentPatient = Patient(
    id: 'fm-hist-001',
    name: 'Riya Mehta',
    age: 8,
    gender: 'Female',
    bloodGroup: 'A+',
    careId: 'CARE-DEP-08',
    clinicalSubjectType: 'FAMILY_MEMBER',
    clinicalSubjectId: 'fm-hist-001',
    familyMemberId: 'fm-hist-001',
    bookingAccountId: 'guard-hist-001',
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

  testWidgets(
    'PrescriptionHistoryScreen fetches dependent prescriptions via family endpoint and forwards Repeat/View Details args',
    (WidgetTester tester) async {
      final calledPaths = <String>[];
      Object? previewArgs;
      Object? builderArgs;

      ApiClient.testHttpClient = MockClient((req) async {
        calledPaths.add(req.url.toString());
        if (req.url.path.endsWith('/doctors/patients/guard-hist-001/prescriptions') &&
            req.url.queryParameters['familyMemberId'] == 'fm-hist-001' &&
            req.url.queryParameters['recipientType'] == 'FAMILY_MEMBER') {
          return http.Response(
            jsonEncode({
              'success': true,
              'statusCode': 200,
              'data': [
                {
                  'id': 'rx-fm-1',
                  'patientProfileId': 'guard-hist-001',
                  'familyMemberId': 'fm-hist-001',
                  'recipientType': 'FAMILY_MEMBER',
                  'clinicalSubjectName': 'Riya Mehta',
                  'status': 'ACTIVE',
                  'createdAt': '2026-12-01T10:00:00Z',
                  'doctor': {'fullName': 'Dr. Kavita Rao'},
                  'items': [
                    {
                      'id': 'item-1',
                      'drugName': 'Cetirizine',
                      'dosage': '5mg',
                      'frequency': 'Once Daily (OD)',
                      'durationDays': 7,
                      'route': 'ORAL',
                      'instructions': 'At bedtime',
                    },
                  ],
                },
              ],
            }),
            200,
          );
        }
        if (req.url.path.endsWith('/doctors/patients/guard-hist-001')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'statusCode': 200,
              'data': {
                'id': 'guard-hist-001',
                'fullName': 'Aarav Mehta',
                'familyMembers': [
                  {'id': 'fm-hist-001', 'fullName': 'Riya Mehta', 'relationship': 'Daughter'},
                ],
              },
            }),
            200,
          );
        }
        return http.Response('{"success":true,"statusCode":200,"data":[]}', 200);
      });

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          initialRoute: AppRoutes.prescriptionHistory,
          onGenerateRoute: (settings) {
            if (settings.name == AppRoutes.prescriptionPreview) {
              previewArgs = settings.arguments;
              return MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(),
                  body: const Text('Prescription Preview View'),
                ),
              );
            }
            if (settings.name == AppRoutes.prescriptionBuilder) {
              builderArgs = settings.arguments;
              return MaterialPageRoute(
                builder: (_) => const Scaffold(body: Text('Prescription Builder View')),
              );
            }
            return MaterialPageRoute(
              settings: RouteSettings(name: AppRoutes.prescriptionHistory, arguments: dependentPatient),
              builder: (_) => const PrescriptionHistoryScreen(),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(
        calledPaths.any((p) {
          final uri = Uri.parse(p);
          return uri.path.endsWith('/doctors/patients/guard-hist-001/prescriptions') &&
              uri.queryParameters['familyMemberId'] == 'fm-hist-001' &&
              uri.queryParameters['recipientType'] == 'FAMILY_MEMBER';
        }),
        isTrue,
      );
      expect(find.text('Prescription History'), findsOneWidget);
      expect(find.text('CLINICAL SUBJECT'), findsOneWidget);
      expect(find.text('Cetirizine 5mg'), findsOneWidget);
      expect(find.textContaining('Dr. Kavita Rao'), findsOneWidget);

      await tester.tap(find.text('View Details').first);
      await tester.pumpAndSettle();
      expect(find.text('Prescription Preview View'), findsOneWidget);
      expect((previewArgs as Map)['familyMemberId'], 'fm-hist-001');
      expect((previewArgs as Map)['recipientType'], 'FAMILY_MEMBER');

      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Repeat').first);
      await tester.pumpAndSettle();
      expect(find.text('Prescription Builder View'), findsOneWidget);
      expect((builderArgs as Map)['familyMemberId'], 'fm-hist-001');
      expect((builderArgs as Map)['repeatItems'], isNotEmpty);
    },
  );
}
