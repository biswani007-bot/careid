import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/core/state/app_data_sync_manager.dart';
import 'package:care_id_patient_app/core/widgets/care_id_bottom_nav_bar.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/shared_medical_records_page.dart';
import 'package:care_id_patient_app/features/records/data/health_records_service.dart';
import 'package:care_id_patient_app/features/records/presentation/models/record_detail_data.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/choose_record_category_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/record_saved_success_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/upload_medical_record_page.dart';

import 'features/insurance/_fake_http_client.dart';

RecordDetailData _makeRecord({
  required String id,
  required String title,
  required String category,
  required String recordType,
  String? familyMemberId = 'fm-1',
  String providerName = 'Dr. House',
}) {
  return RecordDetailData(
    id: id,
    familyMemberId: familyMemberId,
    title: title,
    category: category,
    recordType: recordType,
    serviceDate: '2026-12-01',
    lastAccessed: 'Today',
    patientName: 'Alex Doe',
    patientId: familyMemberId ?? 'SELF',
    primaryDiagnosis: 'Routine',
    providerName: providerName,
    providerLicense: 'MD-1',
    providerSpecialty: category,
    providerSubSpecialty: category,
    providerInitials: 'DH',
    providerClinic: 'CareID Clinic',
    providerSuite: '100',
    previewImage: 'assets/images/dental_panoramic_xray.png',
    previewTag: category,
    previewBadge: 'VERIFIED',
    previewExportTag: category,
    previewCode: '#$id',
    attachments: const [],
    doctorObservations: 'Normal',
    observationsDate: '2026-12-01',
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  tearDown(() {
    ApiClient.instance.resetHttpClientForTesting();
    HealthRecordsService.isTestMode = false;
  });

  final sampleRecords = <RecordDetailData>[
    _makeRecord(
      id: 'm-lab',
      title: 'CBC Blood Panel',
      category: 'GENERAL_MEDICAL',
      recordType: 'Lab Report',
    ),
    _makeRecord(
      id: 'm-imm',
      title: 'MMR Booster',
      category: 'GENERAL_MEDICAL',
      recordType: 'Immunization',
    ),
    _makeRecord(
      id: 'm-rx',
      title: 'Amoxicillin Rx',
      category: 'GENERAL_MEDICAL',
      recordType: 'Prescription',
    ),
    _makeRecord(
      id: 'v-lab',
      title: 'OCT Retina Scan',
      category: 'VISION',
      recordType: 'Lab Report',
    ),
    _makeRecord(
      id: 'v-imm',
      title: 'Ophthalmic Prophylaxis',
      category: 'VISION',
      recordType: 'Immunization',
    ),
    _makeRecord(
      id: 'v-rx',
      title: 'Eyeglass Prescription',
      category: 'VISION',
      recordType: 'Prescription',
    ),
    _makeRecord(
      id: 'd-lab',
      title: 'Dental Culture Lab',
      category: 'DENTAL',
      recordType: 'Lab Report',
    ),
    _makeRecord(
      id: 'd-imm',
      title: 'Oral Vaccine',
      category: 'DENTAL',
      recordType: 'Immunization',
    ),
    _makeRecord(
      id: 'd-rx',
      title: 'Chlorhexidine Rx',
      category: 'DENTAL',
      recordType: 'Prescription',
    ),
    // Cross-subject leakage records (must NEVER appear)
    _makeRecord(
      id: 'self-1',
      title: 'Guardian Own Record',
      category: 'GENERAL_MEDICAL',
      recordType: 'Lab Report',
      familyMemberId: null,
    ),
    _makeRecord(
      id: 'other-fm-1',
      title: 'Other Family Secret',
      category: 'GENERAL_MEDICAL',
      recordType: 'Lab Report',
      familyMemberId: 'fm-other',
    ),
    _makeRecord(
      id: 'pet-1',
      title: 'Roxy Vet Record',
      category: 'PET',
      recordType: 'Lab Report',
      familyMemberId: 'fm-1',
    ),
  ];

  testWidgets(
    '1-9. Three main tabs (Medical default), three subcategories per tab, strict filtering, search, and subject isolation',
    (tester) async {
      tester.view.physicalSize = const Size(600, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: SharedMedicalRecordsPage(
            initialFamilyMemberId: 'fm-1',
            testMembers: const [
              {
                'id': 'fm-1',
                'name': 'Alex Doe (Child)',
                'rawName': 'Alex Doe',
                'relationship': 'Child',
                'initial': 'A',
                'avatar': '',
              },
            ],
            testRecordsByMemberId: {'fm-1': sampleRecords},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1-2. Exactly 3 main tabs, Medical selected by default, no All Records
      expect(find.text('All Records'), findsNothing);
      expect(find.text('Medical'), findsOneWidget);
      expect(find.text('Vision'), findsOneWidget);
      expect(find.text('Dental'), findsOneWidget);

      // 3-5. Three subcategories visible
      expect(find.text('Lab Report'), findsOneWidget);
      expect(find.text('Immunization'), findsOneWidget);
      expect(find.text('Prescription'), findsOneWidget);

      // Medical records shown, Vision/Dental/SELF/PET/OtherFM excluded
      expect(find.text('CBC Blood Panel'), findsOneWidget);
      expect(find.text('MMR Booster'), findsOneWidget);
      expect(find.text('Amoxicillin Rx'), findsOneWidget);
      expect(find.text('OCT Retina Scan'), findsNothing);
      expect(find.text('Dental Culture Lab'), findsNothing);
      expect(find.text('Guardian Own Record'), findsNothing);
      expect(find.text('Other Family Secret'), findsNothing);
      expect(find.text('Roxy Vet Record'), findsNothing);

      // 6. Subcategory filtering in Medical
      await tester.tap(find.text('Lab Report'));
      await tester.pump();
      expect(find.text('CBC Blood Panel'), findsOneWidget);
      expect(find.text('MMR Booster'), findsNothing);
      expect(find.text('Amoxicillin Rx'), findsNothing);

      await tester.tap(find.text('Immunization'));
      await tester.pump();
      expect(find.text('MMR Booster'), findsOneWidget);
      expect(find.text('CBC Blood Panel'), findsNothing);

      await tester.tap(find.text('Prescription'));
      await tester.pump();
      expect(find.text('Amoxicillin Rx'), findsOneWidget);
      expect(find.text('MMR Booster'), findsNothing);

      // Switching to Vision resets subcategory so all Vision records show
      await tester.tap(find.text('Vision'));
      await tester.pump();
      expect(find.text('OCT Retina Scan'), findsOneWidget);
      expect(find.text('Ophthalmic Prophylaxis'), findsOneWidget);
      expect(find.text('Eyeglass Prescription'), findsOneWidget);

      await tester.tap(find.text('Prescription'));
      await tester.pump();
      expect(find.text('Eyeglass Prescription'), findsOneWidget);
      expect(find.text('OCT Retina Scan'), findsNothing);

      // Switching to Dental resets subcategory so all Dental records show
      await tester.tap(find.text('Dental'));
      await tester.pump();
      expect(find.text('Dental Culture Lab'), findsOneWidget);
      expect(find.text('Oral Vaccine'), findsOneWidget);
      expect(find.text('Chlorhexidine Rx'), findsOneWidget);

      // 7. Search works with selected filters
      await tester.tap(find.text('Lab Report'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Culture');
      await tester.pump();
      expect(find.text('Dental Culture Lab'), findsOneWidget);
      expect(find.text('Oral Vaccine'), findsNothing);
    },
  );

  testWidgets(
    '10-11. + Add Record button sits above bottom navigation and opens upload flow with locked family member context',
    (tester) async {
      tester.view.physicalSize = const Size(600, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      Map<String, dynamic>? capturedUploadArgs;
      await tester.pumpWidget(
        MaterialApp(
          home: SharedMedicalRecordsPage(
            initialFamilyMemberId: 'fm-1',
            testMembers: const [
              {
                'id': 'fm-1',
                'name': 'Alex Doe (Child)',
                'rawName': 'Alex Doe',
                'relationship': 'Child',
                'initial': 'A',
                'avatar': '',
              },
            ],
            testRecordsByMemberId: const {'fm-1': []},
          ),
          onGenerateRoute: (settings) {
            if (settings.name == AppRoutes.uploadMedicalRecord) {
              capturedUploadArgs = settings.arguments as Map<String, dynamic>?;
              return MaterialPageRoute(
                settings: settings,
                builder: (_) => const UploadMedicalRecordPage(),
              );
            }
            return null;
          },
        ),
      );
      await tester.pumpAndSettle();

      // Empty state context-appropriate text & + Add Record remains accessible
      expect(
        find.text('No medical records found for this family member.'),
        findsOneWidget,
      );

      final fabFinder = find.byKey(const Key('shared_records_add_record_button'));
      final navFinder = find.byType(CareIDBottomNavBar);
      expect(fabFinder, findsOneWidget);
      expect(navFinder, findsOneWidget);

      final fabRect = tester.getRect(fabFinder);
      final navRect = tester.getRect(navFinder);
      expect(fabRect.bottom, lessThanOrEqualTo(navRect.top));
      expect(fabRect.right, greaterThan(navRect.center.dx));

      await tester.tap(fabFinder);
      await tester.pumpAndSettle();

      expect(find.byType(UploadMedicalRecordPage), findsOneWidget);
      expect(capturedUploadArgs?['recipientType'], equals('FAMILY_MEMBER'));
      expect(capturedUploadArgs?['familyMemberId'], equals('fm-1'));
      expect(capturedUploadArgs?['memberName'], equals('Alex Doe'));
      expect(capturedUploadArgs?['lockOwner'], isTrue);
      expect(capturedUploadArgs?['returnToFamilySharedRecords'], isTrue);
      expect(find.textContaining('Alex Doe'), findsOneWidget);
    },
  );

  testWidgets(
    '12-13. Locked family member ownership cannot switch to SELF and save returns to SharedMedicalRecordsPage & refreshes',
    (tester) async {
      tester.view.physicalSize = const Size(600, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final fakeClient = FakeHttpClient((call) {
        if (call.method == 'POST' &&
            call.uri.path.endsWith('/ocr/jobs/ocr-fm-1/reevaluate-subject')) {
          return StubHttpResponse.json(200, {
            'data': {'id': 'ocr-fm-1', 'publishedMedicalRecordId': 'rec-fm-new'},
          });
        }
        return StubHttpResponse.json(200, {'data': {}});
      });
      ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

      var sharedRecordsOpened = false;
      Map<String, dynamic>? returnArgs;
      await tester.pumpWidget(
        MaterialApp(
          home: ChooseRecordCategoryPage(
            initialData: const {
              'ocrJobId': 'ocr-fm-1',
              'title': 'Alex Lab Report',
              'category': 'GENERAL_MEDICAL',
              'documentType': 'Lab Report',
              'recipientType': 'FAMILY_MEMBER',
              'familyMemberId': 'fm-1',
              'memberName': 'Alex Doe',
              'relationship': 'Child',
              'lockOwner': true,
              'returnToFamilySharedRecords': true,
            },
            familyLoaderOverride: () async => [
              {'id': 'fm-1', 'fullName': 'Alex Doe', 'relationship': 'Child'},
            ],
          ),
          onGenerateRoute: (settings) {
            if (settings.name == AppRoutes.recordSavedSuccess) {
              return MaterialPageRoute(
                settings: settings,
                builder: (_) => const RecordSavedSuccessPage(),
              );
            }
            if (settings.name == AppRoutes.sharedMedicalRecords) {
              sharedRecordsOpened = true;
              returnArgs = settings.arguments as Map<String, dynamic>?;
              return MaterialPageRoute(
                settings: settings,
                builder: (_) => const Scaffold(body: Text('SharedRecordsRefreshed')),
              );
            }
            return null;
          },
        ),
      );
      await tester.pumpAndSettle();

      // Attempt to tap SELF while locked to FAMILY_MEMBER -> must remain FAMILY_MEMBER
      final selfChip = find.byKey(const Key('destination_chip_self'));
      if (selfChip.evaluate().isNotEmpty) {
        await tester.tap(selfChip);
        await tester.pump();
      }

      final initialTick = AppDataSyncManager.instance.recordsTick.value;
      await tester.tap(find.text('Confirm & Save'));
      await tester.pumpAndSettle();

      expect(find.byType(RecordSavedSuccessPage), findsOneWidget);
      expect(
        AppDataSyncManager.instance.recordsTick.value,
        greaterThan(initialTick),
      );

      final reevalCall = fakeClient.calls
          .where((c) => c.uri.path.endsWith('/reevaluate-subject'))
          .single;
      expect(reevalCall.bodyUtf8, contains('"recipientType":"FAMILY_MEMBER"'));
      expect(reevalCall.bodyUtf8, contains('"familyMemberId":"fm-1"'));

      await tester.tap(find.byKey(const Key('record_saved_view_all_button')));
      await tester.pumpAndSettle();

      expect(sharedRecordsOpened, isTrue);
      expect(returnArgs?['familyMemberId'], equals('fm-1'));
      expect(find.text('SharedRecordsRefreshed'), findsOneWidget);
    },
  );

  testWidgets(
    '14. Responsive layout, full header, equal tabs, single-row chips, centered empty state, and FAB position at 360dp, 393dp, and 412dp',
    (tester) async {
      for (final width in [360.0, 393.0, 412.0]) {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('shared_$width'),
            home: const SharedMedicalRecordsPage(
              initialFamilyMemberId: 'fm-1',
              testMembers: [
                {
                  'id': 'fm-1',
                  'name': 'Alex Doe (Child)',
                  'rawName': 'Alex Doe',
                  'relationship': 'Child',
                  'initial': 'A',
                  'avatar': '',
                },
              ],
              testRecordsByMemberId: {'fm-1': []},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Shared Records'), findsOneWidget);

        // Main tabs on a single horizontal row
        final medRect = tester.getRect(find.text('Medical'));
        final visRect = tester.getRect(find.text('Vision'));
        final denRect = tester.getRect(find.text('Dental'));
        expect((medRect.center.dy - visRect.center.dy).abs(), lessThan(2.0));
        expect((visRect.center.dy - denRect.center.dy).abs(), lessThan(2.0));

        // Subcategory chips on a single horizontal row without wrapping
        final labRect = tester.getRect(find.text('Lab Report'));
        final immRect = tester.getRect(find.text('Immunization'));
        final rxRect = tester.getRect(find.text('Prescription'));
        expect((labRect.center.dy - immRect.center.dy).abs(), lessThan(2.0));
        expect((immRect.center.dy - rxRect.center.dy).abs(), lessThan(2.0));
        expect(rxRect.right, lessThanOrEqualTo(width));

        // Empty state centered horizontally below filters and above bottom nav
        final emptyRect = tester.getRect(
          find.text('No medical records found for this family member.'),
        );
        expect((emptyRect.center.dx - width / 2).abs(), lessThan(20.0));
        expect(emptyRect.top, greaterThan(rxRect.bottom));

        // + Add Record above bottom navigation
        final fabRect = tester.getRect(
          find.byKey(const Key('shared_records_add_record_button')),
        );
        final navRect = tester.getRect(find.byType(CareIDBottomNavBar));
        expect(fabRect.bottom, lessThanOrEqualTo(navRect.top));
        expect(fabRect.right, lessThanOrEqualTo(width));
      }
      tester.view.resetPhysicalSize();
    },
  );
}
