import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/core/utils/document_picker_helper.dart';
import 'package:care_id_patient_app/features/records/data/health_records_service.dart';
import 'package:care_id_patient_app/features/records/presentation/models/record_detail_data.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/choose_record_category_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/medical_records_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/ocr_processing_report_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/upload_medical_record_page.dart';
import 'package:care_id_patient_app/features/records/presentation/widgets/care_id_wallet_document_card.dart';

import 'features/insurance/_fake_http_client.dart';

String? _extractMultipartField(String body, String fieldName) {
  final pattern = RegExp(
    'Content-Disposition: form-data; name="${RegExp.escape(fieldName)}"\\r?\\n\\r?\\n([^\\r\\n]+)',
  );
  return pattern.firstMatch(body)?.group(1);
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  tearDown(() {
    DocumentPickerHelper.testDocumentFixture = null;
    HealthRecordsService.isTestMode = false;
    ApiClient.instance.resetHttpClientForTesting();
  });

  testWidgets('OCR HTTP 503 never displays completed progress and offers retry', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    final fakeClient = FakeHttpClient((call) => StubHttpResponse.json(503, {'message': 'OCR temporarily unavailable'}));
    ApiClient.instance.configureHttpClientForTesting(client: fakeClient);
    await tester.pumpWidget(MaterialApp(onGenerateRoute: (_) => MaterialPageRoute(settings: RouteSettings(arguments: {'fileBytes': Uint8List.fromList([1,2,3,4]), 'filename': 'synthetic.png', 'category': 'GENERAL_MEDICAL'}), builder: (_) => const OcrProcessingReportPage()), onGenerateInitialRoutes: (_) => [MaterialPageRoute(settings: RouteSettings(arguments: {'fileBytes': Uint8List.fromList([1,2,3,4]), 'filename': 'synthetic.png', 'category': 'GENERAL_MEDICAL'}), builder: (_) => const OcrProcessingReportPage())]));
    await tester.pumpAndSettle();
    expect(find.text('Processing Error'), findsOneWidget);
    expect(find.text('FAILED'), findsOneWidget);
    expect(find.text('100%'), findsNothing);
    expect(find.text('ACTIVE'), findsNothing);
    expect(find.text('Retry OCR'), findsOneWidget);
    expect(find.text('Enter details manually'), findsOneWidget);
  });

  group('UploadMedicalRecordPage OCR Route Category Mapping', () {
    Future<Map<String, dynamic>> runDirectUploadTest(
      WidgetTester tester, {
      required String categoryCardTitle,
      String? subCategoryLabel,
      String sourceLabel = 'Gallery',
      String filename = 'doc.jpg',
      String mimeType = 'image/jpeg',
    }) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final dummyBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]);
      DocumentPickerHelper.testDocumentFixture = PickedDocument(
        bytes: dummyBytes,
        name: filename,
        path: '/tmp/$filename',
        mimeType: mimeType,
        size: dummyBytes.length,
      );

      final fakeClient = FakeHttpClient((call) {
        if (call.uri.path.endsWith('/records/upload')) {
          return StubHttpResponse.json(201, {
            'data': {'id': 'rec-created-1'},
          });
        }
        return StubHttpResponse.json(200, {'data': []});
      });
      ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

      Map<String, dynamic>? ocrArgs;
      await tester.pumpWidget(
        MaterialApp(
          home: const UploadMedicalRecordPage(),
          routes: {
            AppRoutes.ocrProcessingReport: (context) {
              ocrArgs = Map<String, dynamic>.from(ModalRoute.of(context)!.settings.arguments as Map);
              return const Scaffold(body: Text('OCR review'));
            },
            AppRoutes.recordSavedSuccess: (_) => const Scaffold(
                  body: Text('SavedSuccess'),
                ),
          },
        ),
      );
      await tester.pumpAndSettle();

      final catFinder = find.text(categoryCardTitle);
      await tester.ensureVisible(catFinder);
      await tester.tap(catFinder);
      await tester.pumpAndSettle();

      if (subCategoryLabel != null) {
        final subFinder = find.text(subCategoryLabel);
        await tester.ensureVisible(subFinder);
        await tester.tap(subFinder);
        await tester.pumpAndSettle();
      }

      final sourceFinder = find.text(sourceLabel);
      await tester.ensureVisible(sourceFinder);
      await tester.tap(sourceFinder);
      await tester.pumpAndSettle();

      final submitFinder = find.byKey(const Key('upload_continue_to_ocr_button'));
      await tester.ensureVisible(submitFinder);
      await tester.tap(submitFinder);
      await tester.pumpAndSettle();

      expect(fakeClient.calls.where((c) => c.uri.path.endsWith('/records/upload')), isEmpty);
      expect(find.text('OCR review'), findsOneWidget);
      expect(ocrArgs, isNotNull);
      return ocrArgs!;
    }

    testWidgets('Pet Record -> Vaccination sends category PET and recordType Vaccination', (tester) async {
      final call = await runDirectUploadTest(
        tester,
        categoryCardTitle: 'Pet Record',
        subCategoryLabel: 'Vaccination',
        filename: 'pet_vax.jpg',
      );
      expect(call['category'], equals('PET'));
      expect(call['documentType'], equals('Vaccination'));
    });

    testWidgets('Medical Record -> Lab Report sends category LAB_REPORT', (tester) async {
      final call = await runDirectUploadTest(
        tester,
        categoryCardTitle: 'Medical Record',
        subCategoryLabel: 'Lab Report',
        sourceLabel: 'PDF / DICOM',
        filename: 'cbc.pdf',
        mimeType: 'application/pdf',
      );
      expect(call['category'], equals('LAB_REPORT'));
      expect(call['documentType'], equals('Lab Report'));
    });

    testWidgets('Medical Record -> Clinical Note sends category CLINICAL_NOTE', (tester) async {
      final call = await runDirectUploadTest(
        tester,
        categoryCardTitle: 'Medical Record',
        subCategoryLabel: 'Clinical Note',
        filename: 'soap_note.jpg',
      );
      expect(call['category'], equals('CLINICAL_NOTE'));
      expect(call['documentType'], equals('Clinical Note'));
    });

    testWidgets('Medical Record -> Prescription sends category GENERAL_MEDICAL', (tester) async {
      final call = await runDirectUploadTest(
        tester,
        categoryCardTitle: 'Medical Record',
        subCategoryLabel: 'Prescription',
        filename: 'rx.jpg',
      );
      expect(call['category'], equals('GENERAL_MEDICAL'));
      expect(call['documentType'], equals('Prescription'));
    });

    testWidgets('Dental Record sends category DENTAL', (tester) async {
      final call = await runDirectUploadTest(
        tester,
        categoryCardTitle: 'Dental Record',
        filename: 'dental_xray.jpg',
      );
      expect(call['category'], equals('DENTAL'));
      expect(call['documentType'], equals('Dental X-Ray'));
    });

    testWidgets('Vision Record sends category VISION', (tester) async {
      final call = await runDirectUploadTest(
        tester,
        categoryCardTitle: 'Vision Record',
        filename: 'oct_scan.jpg',
      );
      expect(call['category'], equals('VISION'));
      expect(call['documentType'], equals('Retinal Scan'));
    });
  });

  group('UploadMedicalRecordPage Initial Arguments Mapping', () {
    Future<Map<String, dynamic>> runWithInitialArgs(
      WidgetTester tester, {
      required Map<String, dynamic> args,
    }) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final dummyBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 9, 8, 7]);
      DocumentPickerHelper.testDocumentFixture = PickedDocument(
        bytes: dummyBytes,
        name: args['filename']?.toString() ?? 'doc.jpg',
        path: '/tmp/doc.jpg',
        mimeType: 'image/jpeg',
        size: dummyBytes.length,
      );

      final fakeClient = FakeHttpClient((call) {
        if (call.uri.path.endsWith('/records/upload')) {
          return StubHttpResponse.json(201, {
            'data': {'id': 'rec-args-1'},
          });
        }
        return StubHttpResponse.json(200, {'data': []});
      });
      ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

      Map<String, dynamic>? ocrArgs;
      await tester.pumpWidget(
        MaterialApp(
          initialRoute: AppRoutes.uploadMedicalRecord,
          onGenerateRoute: (settings) {
            if (settings.name == AppRoutes.uploadMedicalRecord) {
              return MaterialPageRoute(
                settings: RouteSettings(
                  name: AppRoutes.uploadMedicalRecord,
                  arguments: {
                    'fileBytes': dummyBytes,
                    ...args,
                  },
                ),
                builder: (_) => const UploadMedicalRecordPage(),
              );
            }
            if (settings.name == AppRoutes.recordSavedSuccess) {
              return MaterialPageRoute(
                builder: (_) => const Scaffold(body: Text('SavedSuccess')),
              );
            }
            if (settings.name == AppRoutes.ocrProcessingReport) {
              ocrArgs = Map<String, dynamic>.from(settings.arguments as Map);
              return MaterialPageRoute(settings: settings, builder: (_) => const Scaffold(body: Text('OCR review')));
            }
            return null;
          },
        ),
      );
      await tester.pumpAndSettle();

      // Gallery must enter the same review flow instead of uploading directly.
      final galleryFinder = find.text('Gallery');
      await tester.ensureVisible(galleryFinder);
      await tester.tap(galleryFinder);
      await tester.pumpAndSettle();

      final submitFinder = find.byKey(const Key('upload_continue_to_ocr_button'));
      await tester.ensureVisible(submitFinder);
      await tester.tap(submitFinder);
      await tester.pumpAndSettle();

      expect(fakeClient.calls.where((c) => c.uri.path.endsWith('/records/upload')), isEmpty);
      expect(find.text('OCR review'), findsOneWidget);
      expect(ocrArgs, isNotNull);
      return ocrArgs!;
    }

    testWidgets('Initial args PET + Vet Visit selects Pet Record and uploads PET', (tester) async {
      final call = await runWithInitialArgs(
        tester,
        args: {'category': 'PET', 'subCategory': 'Vet Visit', 'filename': 'vet.jpg'},
      );
      expect(call['category'], equals('PET'));
      expect(call['documentType'], equals('Vet Visit'));
    });

    testWidgets('Initial args LAB_REPORT uploads LAB_REPORT', (tester) async {
      final call = await runWithInitialArgs(
        tester,
        args: {'category': 'LAB_REPORT', 'filename': 'cbc.pdf'},
      );
      expect(call['category'], equals('LAB_REPORT'));
      expect(call['documentType'], equals('Lab Report'));
    });

    testWidgets('Initial args CLINICAL_NOTE uploads CLINICAL_NOTE', (tester) async {
      final call = await runWithInitialArgs(
        tester,
        args: {'category': 'CLINICAL_NOTE', 'filename': 'soap.pdf'},
      );
      expect(call['category'], equals('CLINICAL_NOTE'));
      expect(call['documentType'], equals('Clinical Note'));
    });
  });

  group('OcrProcessingReportPage & ChooseRecordCategoryPage Category Preservation', () {
    testWidgets('OcrProcessingReportPage preserves PET, LAB_REPORT, and CLINICAL_NOTE', (tester) async {
      for (final entry in <String, String>{
        'PET': 'Vaccination',
        'LAB_REPORT': 'Lab Report',
        'CLINICAL_NOTE': 'Clinical Note',
      }.entries) {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final fakeClient = FakeHttpClient((call) {
          return StubHttpResponse.json(200, {
            'data': {
              'title': 'Extracted ${entry.key}',
              'summaryText': 'OCR summary',
              'confidence': 0.96,
            },
          });
        });
        ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

        Map<String, dynamic>? forwardedArgs;
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('ocr_${entry.key}'),
            initialRoute: AppRoutes.ocrProcessingReport,
            onGenerateRoute: (settings) {
              if (settings.name == AppRoutes.ocrProcessingReport) {
                return MaterialPageRoute(
                  settings: RouteSettings(
                    name: AppRoutes.ocrProcessingReport,
                    arguments: {
                      'fileBytes': Uint8List.fromList([1, 2, 3, 4]),
                      'filename': 'scan.jpg',
                      'category': entry.key,
                      'subCategory': entry.value,
                    },
                  ),
                  builder: (_) => const OcrProcessingReportPage(),
                );
              }
              if (settings.name == AppRoutes.reviewHealthRecord) {
                forwardedArgs = settings.arguments as Map<String, dynamic>?;
                return MaterialPageRoute(
                  builder: (_) => const Scaffold(body: Text('ReviewPage')),
                );
              }
              return null;
            },
          ),
        );

        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();

        expect(find.text('ReviewPage'), findsOneWidget);
        expect(forwardedArgs?['category'], equals(entry.key));
      }
    });

    testWidgets('ChooseRecordCategoryPage renders Pet Records on 360x720 without overflow and saves PET', (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final fakeClient = FakeHttpClient((call) {
        return StubHttpResponse.json(201, {
          'data': {'id': 'rec-pet-ocr-1'},
        });
      });
      ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

      await tester.pumpWidget(
        MaterialApp(
          home: ChooseRecordCategoryPage(
            initialData: {
              'title': 'Rabies Vaccination',
              'category': 'PET',
              'documentType': 'Vaccination',
              'fileBytes': Uint8List.fromList([1, 2, 3, 4]),
              'filename': 'pet_vax.jpg',
            },
          ),
          routes: {
            AppRoutes.recordSavedSuccess: (_) => const Scaffold(
                  body: Text('SavedSuccess'),
                ),
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Pet Records'), findsOneWidget);

      await tester.tap(find.text('Confirm & Save'));
      await tester.pumpAndSettle();

      expect(find.text('SavedSuccess'), findsOneWidget);
      final uploadCall = fakeClient.calls
          .where((c) => c.method == 'POST' && c.uri.path.endsWith('/records/upload'))
          .single;
      expect(_extractMultipartField(uploadCall.bodyUtf8, 'category'), equals('PET'));
    });

    testWidgets('ChooseRecordCategoryPage preserves LAB_REPORT and CLINICAL_NOTE under Medical / Health Records', (tester) async {
      for (final cat in ['LAB_REPORT', 'CLINICAL_NOTE']) {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final fakeClient = FakeHttpClient((call) {
          return StubHttpResponse.json(201, {
            'data': {'id': 'rec-$cat'},
          });
        });
        ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('choose_$cat'),
            home: ChooseRecordCategoryPage(
              initialData: {
                'title': 'Test $cat',
                'category': cat,
                'documentType': cat == 'LAB_REPORT' ? 'Lab Report' : 'Clinical Note',
                'fileBytes': Uint8List.fromList([5, 6, 7, 8]),
                'filename': '$cat.jpg',
              },
            ),
            routes: {
              AppRoutes.recordSavedSuccess: (_) => const Scaffold(
                    body: Text('SavedSuccess'),
                  ),
            },
          ),
        );
        await tester.pumpAndSettle();

        // Tap Dental then back to Medical / Health Records to confirm preserved medical subcategory
        await tester.tap(find.text('Dental Records'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Medical Report'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Confirm & Save'));
        await tester.pumpAndSettle();

        final uploadCall = fakeClient.calls
            .where((c) => c.method == 'POST' && c.uri.path.endsWith('/records/upload'))
            .single;
        expect(_extractMultipartField(uploadCall.bodyUtf8, 'category'), equals(cat));
      }
    });
  });

  group('RecordDetailData & MedicalRecordsPage Category Normalization and Isolation', () {
    test('RecordDetailData.fromBackendJson normalizes PET, LAB_REPORT, CLINICAL_NOTE, DENTAL, VISION, CONSULTATION, GENERAL_MEDICAL', () {
      expect(
        RecordDetailData.fromBackendJson({'id': '1', 'category': 'PET'}).category,
        equals('Pet'),
      );
      expect(
        RecordDetailData.fromBackendJson({'id': '2', 'category': 'PET_VACCINATION_RECORD'}).category,
        equals('Pet'),
      );
      expect(
        RecordDetailData.fromBackendJson({'id': '3', 'category': 'VETERINARY'}).category,
        equals('Pet'),
      );
      expect(
        RecordDetailData.fromBackendJson({'id': '4', 'category': 'LAB_REPORT'}).category,
        equals('Lab Report'),
      );
      expect(
        RecordDetailData.fromBackendJson({'id': '5', 'category': 'LAB_RESULT'}).category,
        equals('Lab Report'),
      );
      expect(
        RecordDetailData.fromBackendJson({'id': '6', 'category': 'CLINICAL_NOTE'}).category,
        equals('Clinical Note'),
      );
      expect(
        RecordDetailData.fromBackendJson({'id': '7', 'category': 'SOAP'}).category,
        equals('Clinical Note'),
      );
      expect(
        RecordDetailData.fromBackendJson({'id': '8', 'category': 'DENTAL'}).category,
        equals('Dental'),
      );
      expect(
        RecordDetailData.fromBackendJson({'id': '9', 'category': 'VISION'}).category,
        equals('Vision'),
      );
      expect(
        RecordDetailData.fromBackendJson({'id': '10', 'category': 'GENERAL_MEDICAL', 'subCategory': 'CONSULTATION'}).category,
        equals('Consultation'),
      );
      expect(
        RecordDetailData.fromBackendJson({'id': '11', 'category': 'GENERAL_MEDICAL'}).category,
        equals('Medical'),
      );
    });

    testWidgets('MedicalRecordsPage defensively excludes Pet/Dental/Vision and retains Lab Report, Clinical Note, and Medical', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final fakeClient = FakeHttpClient((call) {
        if (call.uri.path.endsWith('/records')) {
          return StubHttpResponse.json(200, {
            'data': [
              {
                'id': 'rec-pet-1',
                'title': 'Barnaby Rabies Vaccine',
                'category': 'PET',
                'recordType': 'Vaccination',
              },
              {
                'id': 'rec-dent-1',
                'title': 'Bitewing Dental X-Ray',
                'category': 'DENTAL',
                'recordType': 'Dental X-Ray',
              },
              {
                'id': 'rec-vis-1',
                'title': 'Annual Retinal Scan',
                'category': 'VISION',
                'recordType': 'Retinal Scan',
              },
              {
                'id': 'rec-lab-1',
                'title': 'Comprehensive Metabolic Panel',
                'category': 'LAB_REPORT',
                'recordType': 'Lab Report',
              },
              {
                'id': 'rec-clin-1',
                'title': 'Follow-up Progress Summary',
                'category': 'CLINICAL_NOTE',
                'recordType': 'Clinical Note',
              },
              {
                'id': 'rec-med-1',
                'title': 'Annual Physical Exam',
                'category': 'GENERAL_MEDICAL',
                'recordType': 'Prescription',
              },
            ],
          });
        }
        if (call.uri.path.contains('/patients/me')) {
          return StubHttpResponse.json(200, {
            'data': {'id': 'patient-test-123', 'fullName': 'Test Patient'},
          });
        }
        return StubHttpResponse.json(200, {'data': []});
      });
      ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

      await tester.pumpWidget(
        const MaterialApp(
          home: MedicalRecordsPage(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));

      // Defensive exclusion of Pet, Dental, Vision
      expect(find.text('Barnaby Rabies Vaccine'), findsNothing);
      expect(find.text('Bitewing Dental X-Ray'), findsNothing);
      expect(find.text('Annual Retinal Scan'), findsNothing);

      // Human medical records retained
      expect(find.text('Comprehensive Metabolic Panel'), findsOneWidget);
      expect(find.text('Follow-up Progress Summary'), findsOneWidget);
      expect(find.text('Annual Physical Exam'), findsOneWidget);

      // Consultations filter chip matches Clinical Note
      final consultationsChip = find.text('Consultations');
      await tester.ensureVisible(consultationsChip);
      await tester.pump();
      await tester.tap(consultationsChip);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Follow-up Progress Summary'), findsOneWidget);
      expect(find.text('Comprehensive Metabolic Panel'), findsNothing);
      expect(find.text('Barnaby Rabies Vaccine'), findsNothing);
    });

    testWidgets('CareIdWalletDocumentCard renders PET, LAB_REPORT, and CLINICAL_NOTE labels', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  CareIdWalletDocumentCard(category: 'PET', title: 'Pet Shot'),
                  CareIdWalletDocumentCard(category: 'LAB_REPORT', title: 'CBC'),
                  CareIdWalletDocumentCard(category: 'CLINICAL_NOTE', title: 'SOAP'),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('PET VETERINARY RECORD'), findsOneWidget);
      expect(find.text('DIAGNOSTIC LAB REPORT'), findsOneWidget);
      expect(find.text('CLINICAL CONSULTATION NOTE'), findsOneWidget);
    });
  });
}
