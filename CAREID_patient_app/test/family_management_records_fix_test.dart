import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/core/widgets/care_id_bottom_nav_bar.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/family_member_list_page.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/shared_health_card_dependent_page.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/shared_medical_records_page.dart';
import 'package:care_id_patient_app/features/family/presentation/widgets/family_member_avatar.dart';
import 'package:care_id_patient_app/features/records/data/health_records_service.dart';
import 'package:care_id_patient_app/features/records/presentation/models/record_detail_data.dart';

RecordDetailData _makeRecord({
  required String id,
  required String title,
  required String category,
  String recordType = 'GENERAL_MEDICAL',
  String? familyMemberId,
  String? ocrJobId,
}) {
  return RecordDetailData(
    id: id,
    ocrJobId: ocrJobId,
    familyMemberId: familyMemberId,
    title: title,
    category: category,
    recordType: recordType,
    serviceDate: '2026-12-18',
    lastAccessed: 'Today',
    patientName: 'Member',
    patientId: familyMemberId ?? 'SELF',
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
    attachments: const [],
    doctorObservations: 'Normal',
    observationsDate: '2026-12-18',
  );
}

void main() {
  setUp(() {
    HealthRecordsService.isTestMode = true;
    HealthRecordsService.instance.clearCache();
    HealthRecordsService.instance.clearSessionDeletedIdsForTest();
  });

  tearDown(() {
    HealthRecordsService.isTestMode = false;
  });

  testWidgets('1 & 2. FamilyMemberListPage hides Insurance row and displays single plus icon on Add Family Member', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: FamilyMemberListPage(
          testMembers: [
            {
              'id': 'fm-1',
              'fullName': 'Maya Lin',
              'relationship': 'Daughter',
              'careIdNumber': 'CARE-FM-1001',
              'status': 'ACTIVE',
              'verificationStatus': 'UNVERIFIED',
            },
          ],
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Insurance'), findsNothing);
    expect(find.text('UNVERIFIED'), findsNothing);
    expect(find.text('Health Card Status'), findsOneWidget);
    expect(find.text('Consent Status'), findsOneWidget);
    expect(find.text('Add Family Member'), findsOneWidget);
    expect(find.text('+ Add Family Member'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const Key('add_family_member_button')),
        matching: find.byIcon(Icons.add_rounded),
      ),
      findsOneWidget,
    );
  });

  testWidgets('3-10. SharedMedicalRecordsPage isolates selected dependent, excludes guardian/Member B/duplicates/deleted, and filters All/Medical/Vision/Dental', (tester) async {
    await HealthRecordsService.instance.markRecordDeletedLocally('rec-deleted');

    final memberARecords = [
      _makeRecord(
        id: 'rec-med-1',
        title: 'Member A Blood Panel',
        category: 'GENERAL_MEDICAL',
        recordType: 'LAB_REPORT',
        familyMemberId: 'fm-A',
      ),
      // Duplicate of rec-med-1
      _makeRecord(
        id: 'rec-med-1',
        title: 'Member A Blood Panel',
        category: 'GENERAL_MEDICAL',
        recordType: 'LAB_REPORT',
        familyMemberId: 'fm-A',
      ),
      _makeRecord(
        id: 'rec-vis-1',
        title: 'Member A Eye Exam',
        category: 'VISION',
        recordType: 'VISION',
        familyMemberId: 'fm-A',
      ),
      _makeRecord(
        id: 'rec-den-1',
        title: 'Member A Dental X-Ray',
        category: 'DENTAL',
        recordType: 'DENTAL',
        familyMemberId: 'fm-A',
      ),
      // Deleted record must be excluded
      _makeRecord(
        id: 'rec-deleted',
        title: 'Deleted Member A Record',
        category: 'GENERAL_MEDICAL',
        familyMemberId: 'fm-A',
      ),
      // Guardian record (familyMemberId == null) must NEVER leak
      _makeRecord(
        id: 'rec-guardian',
        title: 'Guardian Personal Record',
        category: 'GENERAL_MEDICAL',
        familyMemberId: null,
      ),
      // Member B record must NEVER leak into Member A
      _makeRecord(
        id: 'rec-member-b',
        title: 'Member B Secret Record',
        category: 'GENERAL_MEDICAL',
        familyMemberId: 'fm-B',
      ),
    ];

    final memberBRecords = [
      _makeRecord(
        id: 'rec-member-b',
        title: 'Member B Secret Record',
        category: 'GENERAL_MEDICAL',
        familyMemberId: 'fm-B',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: const SharedHealthCardDependentPage(
          familyMemberId: 'fm-A',
          initialMember: {
            'id': 'fm-A',
            'familyMemberId': 'fm-A',
            'fullName': 'Member Alpha',
            'relationship': 'Daughter',
            'status': 'ACTIVE',
            'originTabIndex': 1,
          },
        ),
        routes: {
          AppRoutes.sharedMedicalRecords: (_) => SharedMedicalRecordsPage(
                testMembers: const [
                  {'id': 'fm-B', 'name': 'Member Beta (Son)', 'rawName': 'Member Beta', 'relationship': 'Son', 'initial': 'M', 'avatar': ''},
                  {'id': 'fm-A', 'name': 'Member Alpha (Daughter)', 'rawName': 'Member Alpha', 'relationship': 'Daughter', 'initial': 'M', 'avatar': ''},
                ],
                testRecordsByMemberId: {
                  'fm-A': memberARecords,
                  'fm-B': memberBRecords,
                },
              ),
        },
      ),
    );
    await tester.pump();

    final viewRecordsBtn = find.byKey(const Key('dependent_view_records_button'));
    await tester.ensureVisible(viewRecordsBtn);
    await tester.tap(viewRecordsBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(SharedMedicalRecordsPage), findsOneWidget);

    // Selected member identity card shows ONLY Member Alpha + Daughter + avatar
    final idCard = find.byKey(const Key('selected_member_identity_card'));
    expect(idCard, findsOneWidget);
    expect(
      find.descendant(
        of: idCard,
        matching: find.byType(FamilyMemberAvatar),
      ),
      findsOneWidget,
    );
    expect(find.descendant(of: idCard, matching: find.text('Member Alpha')), findsOneWidget);
    expect(find.descendant(of: idCard, matching: find.text('Daughter')), findsOneWidget);
    expect(find.text('Member Beta (Son)'), findsNothing);
    expect(find.text('Member Beta'), findsNothing);

    // No FAMILY MEMBERS selector, Add Member action, or circular + member button; + Add Record FAB is present
    expect(find.text('FAMILY MEMBERS'), findsNothing);
    expect(find.text('Add Member'), findsNothing);
    expect(find.text('Add'), findsNothing);
    expect(find.byKey(const Key('shared_records_add_record_button')), findsOneWidget);

    // Records tab (index 1) remains highlighted
    final nav = tester.widget<CareIDBottomNavBar>(
      find.descendant(
        of: find.byType(SharedMedicalRecordsPage),
        matching: find.byType(CareIDBottomNavBar),
      ),
    );
    expect(nav.currentIndex, 1);

    // Medical is selected by default: shows Member A's medical record, excludes duplicate, deleted, guardian, and Member B
    expect(find.text('Member A Blood Panel'), findsOneWidget);
    expect(find.text('Member A Eye Exam'), findsNothing);
    expect(find.text('Member A Dental X-Ray'), findsNothing);
    expect(find.text('Deleted Member A Record'), findsNothing);
    expect(find.text('Guardian Personal Record'), findsNothing);
    expect(find.text('Member B Secret Record'), findsNothing);

    // Category tabs: Medical, Vision, Dental (All Records removed)
    expect(find.text('All Records'), findsNothing);
    expect(find.text('Medical'), findsOneWidget);
    expect(find.text('Vision'), findsOneWidget);
    expect(find.text('Dental'), findsOneWidget);

    // Medical filter
    await tester.tap(find.text('Medical'));
    await tester.pump();
    expect(find.text('Member A Blood Panel'), findsOneWidget);
    expect(find.text('Member A Eye Exam'), findsNothing);
    expect(find.text('Member A Dental X-Ray'), findsNothing);

    // Vision filter
    await tester.tap(find.text('Vision'));
    await tester.pump();
    expect(find.text('Member A Eye Exam'), findsOneWidget);
    expect(find.text('Member A Blood Panel'), findsNothing);
    expect(find.text('Member A Dental X-Ray'), findsNothing);

    // Dental filter
    await tester.tap(find.text('Dental'));
    await tester.pump();
    expect(find.text('Member A Dental X-Ray'), findsOneWidget);
    expect(find.text('Member A Blood Panel'), findsNothing);
    expect(find.text('Member A Eye Exam'), findsNothing);

    // Search remains functional
    await tester.tap(find.text('Medical'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Blood');
    await tester.pump();
    expect(find.text('Member A Blood Panel'), findsOneWidget);
    expect(find.text('Member A Eye Exam'), findsNothing);
  });

  testWidgets('Missing or invalid member ID shows explicit error state instead of falling back', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SharedMedicalRecordsPage(
          testMembers: const [
            {'id': 'fm-1', 'name': 'Other Member', 'rawName': 'Other Member', 'relationship': 'Son', 'initial': 'O', 'avatar': ''},
          ],
          testRecordsByMemberId: const {'fm-1': []},
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('selected_member_error_card')), findsOneWidget);
    expect(find.text('Other Member'), findsNothing);
  });

  testWidgets('9. Empty state when selected family member has no records in category', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SharedMedicalRecordsPage(
          initialFamilyMemberId: 'fm-empty',
          testMembers: const [
            {'id': 'fm-empty', 'name': 'Empty Member (Son)', 'rawName': 'Empty Member', 'initial': 'E', 'avatar': ''},
          ],
          testRecordsByMemberId: const {'fm-empty': []},
        ),
      ),
    );
    await tester.pump();

    expect(find.text('No medical records found for this family member.'), findsOneWidget);
  });

  for (final width in [360.0, 393.0, 412.0]) {
    testWidgets('11. Responsive layout at ${width}dp has no overflow', (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: SharedMedicalRecordsPage(
            initialFamilyMemberId: 'fm-1',
            testMembers: const [
              {
                'id': 'fm-1',
                'rawName': 'Maya Alexandra Lin',
                'relationship': 'Daughter',
                'initial': 'M',
                'avatar': '',
              },
            ],
            testRecordsByMemberId: const {'fm-1': []},
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }
}
