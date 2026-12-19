import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/features/records/data/health_records_service.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/choose_record_category_page.dart';

import 'features/insurance/_fake_http_client.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  tearDown(() {
    HealthRecordsService.isTestMode = false;
    ApiClient.instance.resetHttpClientForTesting();
  });

  testWidgets(
    'PET OCR save completes via reevaluate-subject without sending petId to PUT /records/:id',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final fakeClient = FakeHttpClient((call) {
        if (call.method == 'POST' &&
            call.uri.path.endsWith('/ocr/jobs/ocr-pet-1/reevaluate-subject')) {
          return StubHttpResponse.json(200, {
            'data': {
              'id': 'ocr-pet-1',
              'publishedMedicalRecordId': 'rec-pet-1',
              'attachment': {'id': 'att-1', 'medicalRecordId': 'rec-pet-1'},
            },
          });
        }
        if (call.method == 'PUT' && call.uri.path.contains('/records/')) {
          return StubHttpResponse.json(400, {
            'message': ['property petId should not exist'],
          });
        }
        return StubHttpResponse.json(200, {'data': {}});
      });
      ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

      Map<String, dynamic>? savedArgs;
      await tester.pumpWidget(
        MaterialApp(
          home: ChooseRecordCategoryPage(
            initialData: const {
              'ocrJobId': 'ocr-pet-1',
              'title': 'Annual Vet Checkup',
              'category': 'MEDICAL_RECORD',
              'documentType': 'Medical Record',
              'recipientType': 'PET',
              'petId': 'pet-1',
              'clinicalNotes': 'Routine exam normal.',
            },
            petLoaderOverride: () async => [
              {'id': 'pet-1', 'name': 'Buddy', 'species': 'Dog'},
            ],
          ),
          onGenerateRoute: (settings) {
            if (settings.name == AppRoutes.recordSavedSuccess) {
              savedArgs = settings.arguments as Map<String, dynamic>?;
              return MaterialPageRoute(
                builder: (_) => const Scaffold(body: Text('SavedSuccess')),
              );
            }
            return null;
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Confirm & Save'));
      await tester.pumpAndSettle();

      expect(find.text('SavedSuccess'), findsOneWidget);
      expect(savedArgs?['recipientType'], equals('PET'));
      expect(savedArgs?['petId'], equals('pet-1'));

      final reevalCalls = fakeClient.calls
          .where((c) => c.uri.path.endsWith('/reevaluate-subject'))
          .toList();
      expect(reevalCalls, hasLength(1));
      final reevalBody = jsonDecode(reevalCalls.single.bodyUtf8) as Map<String, dynamic>;
      expect(reevalBody['confirmSave'], isTrue);
      expect(reevalBody['recipientType'], equals('PET'));
      expect(reevalBody['petId'], equals('pet-1'));

      final putCalls = fakeClient.calls
          .where((c) => c.method == 'PUT' && c.uri.path.contains('/records/'))
          .toList();
      expect(putCalls, isEmpty);
    },
  );

  testWidgets(
    'PET OCR save with documentedDiagnosis sends only chiefComplaint to PUT /records/:id and succeeds even if optional follow-up fails',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final fakeClient = FakeHttpClient((call) {
        if (call.method == 'POST' &&
            call.uri.path.endsWith('/ocr/jobs/ocr-pet-2/reevaluate-subject')) {
          return StubHttpResponse.json(200, {
            'data': {
              'id': 'ocr-pet-2',
              'publishedMedicalRecordId': 'rec-pet-2',
            },
          });
        }
        if (call.method == 'PUT' && call.uri.path.endsWith('/records/rec-pet-2')) {
          return StubHttpResponse.json(500, {'message': 'Transient error'});
        }
        return StubHttpResponse.json(200, {'data': {}});
      });
      ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

      await tester.pumpWidget(
        MaterialApp(
          home: ChooseRecordCategoryPage(
            initialData: const {
              'ocrJobId': 'ocr-pet-2',
              'title': 'Ear Infection Visit',
              'category': 'MEDICAL_RECORD',
              'documentType': 'Medical Record',
              'recipientType': 'PET',
              'petId': 'pet-1',
              'documentedDiagnosis': 'Otitis externa',
            },
            petLoaderOverride: () async => [
              {'id': 'pet-1', 'name': 'Buddy', 'species': 'Dog'},
            ],
          ),
          routes: {
            AppRoutes.recordSavedSuccess: (_) =>
                const Scaffold(body: Text('SavedSuccess')),
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Confirm & Save'));
      await tester.pumpAndSettle();

      expect(find.text('SavedSuccess'), findsOneWidget);

      final putCalls = fakeClient.calls
          .where((c) => c.method == 'PUT' && c.uri.path.endsWith('/records/rec-pet-2'))
          .toList();
      expect(putCalls, hasLength(1));
      final putBody = jsonDecode(putCalls.single.bodyUtf8) as Map<String, dynamic>;
      expect(putBody, equals({'chiefComplaint': 'Otitis externa'}));
      expect(putBody.containsKey('petId'), isFalse);
      expect(putBody.containsKey('familyMemberId'), isFalse);
    },
  );

  testWidgets(
    'FAMILY_MEMBER and SELF OCR saves do not send immutable ownership fields to PUT /records/:id',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final fakeClient = FakeHttpClient((call) {
        if (call.method == 'POST' && call.uri.path.endsWith('/reevaluate-subject')) {
          return StubHttpResponse.json(200, {
            'data': {
              'id': 'ocr-fam-1',
              'publishedMedicalRecordId': 'rec-fam-1',
            },
          });
        }
        return StubHttpResponse.json(200, {'data': {}});
      });
      ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

      await tester.pumpWidget(
        MaterialApp(
          home: ChooseRecordCategoryPage(
            initialData: const {
              'ocrJobId': 'ocr-fam-1',
              'title': 'Pediatric Checkup',
              'category': 'GENERAL_MEDICAL',
              'documentType': 'Medical Record',
              'recipientType': 'FAMILY_MEMBER',
              'familyMemberId': 'fam-1',
            },
            familyLoaderOverride: () async => [
              {'id': 'fam-1', 'fullName': 'Alex Doe', 'relationship': 'Child'},
            ],
          ),
          routes: {
            AppRoutes.recordSavedSuccess: (_) =>
                const Scaffold(body: Text('SavedSuccess')),
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Confirm & Save'));
      await tester.pumpAndSettle();

      expect(find.text('SavedSuccess'), findsOneWidget);
      expect(
        fakeClient.calls.where((c) => c.method == 'PUT'),
        isEmpty,
      );
    },
  );

  testWidgets(
    'reevaluate-subject failure surfaces error without calling PUT /records/:id',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final fakeClient = FakeHttpClient((call) {
        if (call.method == 'POST' && call.uri.path.endsWith('/reevaluate-subject')) {
          return StubHttpResponse.json(403, {
            'message': 'You do not have permission to file records for this pet',
          });
        }
        return StubHttpResponse.json(200, {'data': {}});
      });
      ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

      await tester.pumpWidget(
        MaterialApp(
          home: ChooseRecordCategoryPage(
            initialData: const {
              'ocrJobId': 'ocr-pet-403',
              'medicalRecordId': 'rec-should-not-update',
              'title': 'Unauthorized Pet Doc',
              'category': 'MEDICAL_RECORD',
              'documentType': 'Medical Record',
              'recipientType': 'PET',
              'petId': 'pet-other',
            },
            petLoaderOverride: () async => [
              {'id': 'pet-other', 'name': 'OtherPet', 'species': 'Dog'},
            ],
          ),
          routes: {
            AppRoutes.recordSavedSuccess: (_) =>
                const Scaffold(body: Text('SavedSuccess')),
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Confirm & Save'));
      await tester.pumpAndSettle();

      expect(find.text('SavedSuccess'), findsNothing);
      expect(
        find.textContaining('You do not have permission to file records for this pet'),
        findsOneWidget,
      );
      expect(
        fakeClient.calls.where((c) => c.method == 'PUT'),
        isEmpty,
      );
    },
  );
}
