import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/core/state/app_data_sync_manager.dart';
import 'package:care_id_patient_app/features/pet/data/pet_service.dart';
import 'package:care_id_patient_app/features/pet/presentation/pages/add_pet_page.dart';
import 'package:care_id_patient_app/features/pet/presentation/pages/pet_profile_page.dart';
import 'package:care_id_patient_app/features/pet/presentation/pages/pet_records_page.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';
import 'package:care_id_patient_app/features/records/data/health_records_service.dart';
import 'package:care_id_patient_app/features/records/presentation/models/record_detail_data.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/choose_record_category_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/medical_records_page.dart';

import 'features/insurance/_fake_http_client.dart';

RecordDetailData _makeRec({
  required String id,
  required String title,
  required String category,
  String? ocrJobId,
  bool isAmbiguousOwnership = false,
  List<RecordAttachment> attachments = const [],
}) {
  return RecordDetailData(
    id: id,
    ocrJobId: ocrJobId,
    title: title,
    category: category,
    recordType: category,
    serviceDate: '2026-12-18',
    lastAccessed: 'Today',
    patientName: 'Self',
    patientId: 'SELF',
    primaryDiagnosis: 'Routine',
    providerName: 'Dr. Test',
    providerLicense: 'MD-1',
    providerSpecialty: category,
    providerSubSpecialty: category,
    providerInitials: 'DT',
    providerClinic: 'Care Clinic',
    providerSuite: '100',
    previewImage: 'assets/images/dental_panoramic_xray.png',
    previewTag: category,
    previewBadge: 'VERIFIED',
    previewExportTag: category,
    previewCode: '#$id',
    attachments: attachments,
    doctorObservations: 'Normal',
    observationsDate: '2026-12-18',
    isAmbiguousOwnership: isAmbiguousOwnership,
  );
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  tearDown(() {
    ApiClient.instance.resetHttpClientForTesting();
    HealthRecordsService.isTestMode = false;
    DemoPatientProfileStore.instance.isTestMode = false;
    HealthRecordsService.instance.clearCache();
    HealthRecordsService.instance.clearSessionDeletedIdsForTest();
  });

  testWidgets('1. Pet registration without photo submits only POST /pets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final fakeClient = FakeHttpClient((call) {
      if (call.method == 'GET' && call.uri.path.endsWith('/pets/species')) {
        return StubHttpResponse.json(200, {
          'data': [
            {'name': 'DOG', 'label': 'Canine (Dog)'},
          ],
        });
      }
      if (call.method == 'POST' && call.uri.path.endsWith('/pets')) {
        return StubHttpResponse.json(201, {
          'data': {'id': 'pet-new-1', 'name': 'Luna', 'species': 'DOG'},
        });
      }
      return StubHttpResponse.json(200, {'data': {}});
    });
    ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

    await tester.pumpWidget(const MaterialApp(home: AddPetPage()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'Luna');
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Canine (Dog)').last);
    await tester.pumpAndSettle();

    final submitBtn = find.byType(ElevatedButton);
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    expect(
      fakeClient.calls.where((c) => c.method == 'POST' && c.uri.path.endsWith('/pets')),
      hasLength(1),
    );
    expect(
      fakeClient.calls.where((c) => c.uri.path.contains('/photo')),
      isEmpty,
    );
  });

  testWidgets('2. Pet registration with valid photo uploads via PUT /pets/:id/photo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final fakeClient = FakeHttpClient((call) {
      if (call.method == 'GET' && call.uri.path.endsWith('/pets/species')) {
        return StubHttpResponse.json(200, {
          'data': [
            {'name': 'DOG', 'label': 'Canine (Dog)'},
          ],
        });
      }
      if (call.method == 'POST' && call.uri.path.endsWith('/pets')) {
        return StubHttpResponse.json(201, {
          'data': {'id': 'pet-new-2', 'name': 'Milo', 'species': 'DOG'},
        });
      }
      if (call.method == 'PUT' && call.uri.path.endsWith('/pets/pet-new-2/photo')) {
        return StubHttpResponse.json(200, {
          'data': {'id': 'pet-new-2', 'photoUrl': '/api/v1/pets/pet-new-2/photo'},
        });
      }
      return StubHttpResponse.json(200, {'data': {}});
    });
    ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

    final validPng = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AddPetPage(
          testPhotoPicker: (_) async => (
            bytes: validPng,
            filename: 'milo.png',
            mimeType: 'image/png',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('add_pet_photo_pick_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add_pet_photo_gallery_option')));
    await tester.pumpAndSettle();

    expect(find.text('Change Photo'), findsOneWidget);
    expect(find.byKey(const Key('add_pet_photo_remove_button')), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, 'Milo');
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Canine (Dog)').last);
    await tester.pumpAndSettle();

    final submitBtn = find.byType(ElevatedButton);
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    expect(
      fakeClient.calls.where(
        (c) => c.method == 'PUT' && c.uri.path.endsWith('/pets/pet-new-2/photo'),
      ),
      hasLength(1),
    );
  });

  test('3. PetService.uploadPetPhoto rejects unsupported format and >5MiB files', () async {
    final badFormat = await PetService.instance.uploadPetPhoto(
      'pet-1',
      fileBytes: [1, 2, 3],
      filename: 'malware.exe',
      mimeType: 'application/octet-stream',
    );
    expect(badFormat.isSuccess, isFalse);
    expect(badFormat.statusCode, equals(400));

    final oversized = await PetService.instance.uploadPetPhoto(
      'pet-1',
      fileBytes: Uint8List(PetService.maxPhotoBytes + 1),
      filename: 'huge.jpg',
      mimeType: 'image/jpeg',
    );
    expect(oversized.isSuccess, isFalse);
    expect(oversized.statusCode, equals(413));
  });

  testWidgets('4. PetRecordsPage and PetProfilePage show paw fallback when photoUrl is absent', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final pet = {
      'id': 'pet-1',
      'name': 'Roxy',
      'species': 'DOG',
      'breed': 'Rottweiler',
      'gender': 'FEMALE',
      'weight': 35.0,
    };

    await tester.pumpWidget(
      MaterialApp(
        home: PetRecordsPage(
          loadPetsOverride: () async => ApiResponse.success(200, [pet]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.pets_rounded), findsWidgets);

    await tester.pumpWidget(
      MaterialApp(
        home: PetProfilePage(
          initialPet: pet,
          loadPetDetail: (_) async => pet,
          loadPetRecords: (_) async => const [],
          loadPetAppointments: (_) async => const [],
          loadPetQr: (_) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.pets_rounded), findsWidgets);
  });

  testWidgets('5. OWNERSHIP UNVERIFIED badge is absent from MedicalRecordsPage cards', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    HealthRecordsService.isTestMode = true;
    await tester.pumpWidget(
      MaterialApp(
        home: MedicalRecordsPage(
          testRecords: [
            _makeRec(
              id: 'rec-ambig-1',
              title: 'paracetamol (10mg)',
              category: 'PRESCRIPTION',
              isAmbiguousOwnership: true,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('paracetamol (10mg)'), findsOneWidget);
    expect(find.text('OWNERSHIP UNVERIFIED'), findsNothing);
    expect(find.text('PRESCRIPTION'), findsOneWidget);
  });

  test('6-9 & 12-13. Consistent counts, OCR deduplication, subject isolation, and same-title preservation', () async {
    final fakeClient = FakeHttpClient((call) {
      if (call.uri.path.endsWith('/records/dental')) {
        return StubHttpResponse.json(200, {
          'data': [
            {'id': 'dent-1', 'title': 'Dental X-Ray', 'category': 'DENTAL'},
          ],
        });
      }
      if (call.uri.path.endsWith('/records/vision')) {
        return StubHttpResponse.json(200, {
          'data': [
            {'id': 'vis-1', 'title': 'Eye Exam', 'category': 'VISION'},
          ],
        });
      }
      if (call.uri.path.endsWith('/records')) {
        return StubHttpResponse.json(200, {
          'data': [
            {'id': 'med-1', 'title': 'Outpatient Visit', 'category': 'GENERAL_MEDICAL', 'ocrJobId': 'job-1'},
            {'id': 'med-2', 'title': 'Outpatient Visit', 'category': 'GENERAL_MEDICAL'}, // Legitimate second visit with same title
          ],
        });
      }
      if (call.uri.path.endsWith('/patients/me/prescriptions')) {
        return StubHttpResponse.json(200, {
          'data': [
            {
              'id': 'rx-1',
              'medicationName': 'Paracetamol',
              'status': 'ACTIVE',
              'recipientType': 'SELF',
            },
          ],
        });
      }
      if (call.uri.path.endsWith('/referrals')) {
        return StubHttpResponse.json(200, {'data': []});
      }
      if (call.uri.path.endsWith('/ocr/jobs')) {
        return StubHttpResponse.json(200, {
          'data': [
            // Already published as med-1 -> must NOT create a duplicate!
            {'id': 'job-1', 'publishedMedicalRecordId': 'med-1', 'category': 'GENERAL_MEDICAL', 'status': 'COMPLETED'},
            // PET job -> must NOT inflate SELF Medical/Dental/Vision counts!
            {'id': 'job-pet', 'category': 'PET', 'petId': 'pet-1', 'status': 'COMPLETED'},
          ],
        });
      }
      return StubHttpResponse.json(200, {'data': {}});
    });
    ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

    final counts = await HealthRecordsService.instance.fetchConsistentSelfRecordCounts();
    expect(counts, isNotNull);
    expect(counts!.medical, equals(3)); // med-1 + med-2 (same title, diff ID) + rx-1; job-1 & job-pet excluded
    expect(counts.dental, equals(1));
    expect(counts.vision, equals(1));
  });

  testWidgets('10-11. Repeated Confirm & Save taps only issue one POST and notify recordsTick', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final fakeClient = FakeHttpClient((call) {
      if (call.method == 'POST' && call.uri.path.endsWith('/reevaluate-subject')) {
        return StubHttpResponse.json(200, {
          'data': {'id': 'ocr-self-1', 'publishedMedicalRecordId': 'rec-self-1'},
        });
      }
      return StubHttpResponse.json(200, {'data': {}});
    });
    ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

    final initialTick = AppDataSyncManager.instance.recordsTick.value;
    await tester.pumpWidget(
      MaterialApp(
        home: const ChooseRecordCategoryPage(
          initialData: {
            'ocrJobId': 'ocr-self-1',
            'title': 'Blood Panel',
            'category': 'GENERAL_MEDICAL',
            'documentType': 'Lab Report',
          },
        ),
        routes: {
          AppRoutes.recordSavedSuccess: (_) => const Scaffold(body: Text('SavedSuccess')),
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Confirm & Save'));
    await tester.tap(find.text('Confirm & Save'));
    await tester.pumpAndSettle();

    expect(find.text('SavedSuccess'), findsOneWidget);
    expect(AppDataSyncManager.instance.recordsTick.value, greaterThan(initialTick));
    expect(
      fakeClient.calls.where((c) => c.uri.path.endsWith('/reevaluate-subject')),
      hasLength(1),
    );
  });

  testWidgets('14. Responsive layouts at 360dp, 393dp, and 412dp have zero overflow', (
    tester,
  ) async {
    HealthRecordsService.isTestMode = true;
    DemoPatientProfileStore.instance.isTestMode = true;
    for (final width in [360.0, 393.0, 412.0]) {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey('med_$width'),
          home: const MedicalRecordsPage(testRecords: []),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    tester.view.resetPhysicalSize();
  });
}
