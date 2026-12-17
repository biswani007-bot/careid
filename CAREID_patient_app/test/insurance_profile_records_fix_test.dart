import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/insurance/domain/models/insurance_models.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/insurance_card_details_page.dart';
import 'package:care_id_patient_app/features/onboarding/presentation/pages/add_insurance_page.dart';
import 'package:care_id_patient_app/features/profile/presentation/pages/profile_settings_hub_page.dart';
import 'package:care_id_patient_app/features/records/data/health_records_service.dart';
import 'package:care_id_patient_app/features/records/presentation/models/record_detail_data.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/dental_record_detail_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/dental_records_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/medical_records_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/vision_record_detail_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/vision_records_page.dart';
import 'package:care_id_patient_app/features/records/presentation/widgets/records_filter_modal.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    HealthRecordsService.isTestMode = false;
  });

  group('Task 1 & 2 — AddInsurancePage', () {
    testWidgets('renders Open Camera and Skip buttons cleanly', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: AddInsurancePage()));
      await tester.pump();

      expect(find.text('Open Camera'), findsOneWidget);
      expect(find.text("I'll do this later"), findsOneWidget);
    });
  });

  group('Task 5 — Fixed Add Record (+) FAB Position at 360dp, 393dp, 412dp', () {
    for (final width in [360.0, 393.0, 412.0]) {
      testWidgets('MedicalRecordsPage FAB stays bottom-right at ${width}dp when empty', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(const MaterialApp(home: MedicalRecordsPage()));
        await tester.pump();

        final fab = find.byKey(const Key('medical_records_fab'));
        expect(fab, findsOneWidget);
        final rect = tester.getRect(fab);
        expect(rect.right, greaterThan(width - 32));
        expect(rect.bottom, greaterThan(650));
      });

      testWidgets('DentalRecordsPage FAB stays bottom-right at ${width}dp when empty', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(const MaterialApp(home: DentalRecordsPage()));
        await tester.pump();

        final fab = find.byKey(const Key('dental_records_fab'));
        expect(fab, findsOneWidget);
        final rect = tester.getRect(fab);
        expect(rect.right, greaterThan(width - 32));
        expect(rect.bottom, greaterThan(650));
      });

      testWidgets('VisionRecordsPage FAB stays bottom-right at ${width}dp when empty', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(const MaterialApp(home: VisionRecordsPage()));
        await tester.pump();

        final fab = find.byKey(const Key('vision_records_fab'));
        expect(fab, findsOneWidget);
        final rect = tester.getRect(fab);
        expect(rect.right, greaterThan(width - 32));
        expect(rect.bottom, greaterThan(650));
      });
    }
  });

  group('Task 6 — Medical, Dental & Vision Filters', () {
    final ocrReviewed = RecordDetailData.fromBackendJson({
      'id': 'rec-1',
      'title': 'CBC Lab Report',
      'category': 'LAB_REPORT',
      'recordType': 'Lab Report',
      'serviceDate': '2026-12-10',
      'clinicalNotes': 'Summary [OCR-VERIFIED:job-1]',
      'ocrUploadStatus': 'APPROVED',
      'isVerified': false,
    });
    final awaitingReview = RecordDetailData.fromBackendJson({
      'id': 'rec-2',
      'title': 'Prescription Scan',
      'category': 'PRESCRIPTION',
      'recordType': 'Prescription',
      'serviceDate': '2026-12-11',
      'clinicalNotes': 'Pending review',
      'isOcrPendingItem': true,
      'isVerified': false,
    });

    test('filters OCR Reviewed, Awaiting Review, and clears back to All', () {
      final ocrBySourceType = RecordDetailData.fromBackendJson({
        'id': 'rec-3',
        'title': 'Prescription Document',
        'category': 'LAB_REPORT',
        'recordType': 'Lab Report',
        'serviceDate': '2026-12-08',
        'sourceType': 'Uploaded via OCR',
        'clinicalNotes': 'Extracted notes',
        'isVerified': false,
      });

      const ocrOpt = RecordsFilterOptions(statusFilter: 'OCR Reviewed');
      expect(matchesRecordsStatusFilter(ocrReviewed, ocrOpt), isTrue);
      expect(matchesRecordsStatusFilter(ocrBySourceType, ocrOpt), isTrue);
      expect(matchesRecordsStatusFilter(awaitingReview, ocrOpt), isFalse);

      const awaitOpt = RecordsFilterOptions(statusFilter: 'Awaiting Review');
      expect(matchesRecordsStatusFilter(ocrReviewed, awaitOpt), isFalse);
      expect(matchesRecordsStatusFilter(awaitingReview, awaitOpt), isTrue);

      const clearOpt = RecordsFilterOptions();
      expect(matchesRecordsStatusFilter(ocrReviewed, clearOpt), isTrue);
      expect(matchesRecordsStatusFilter(awaitingReview, clearOpt), isTrue);
    });
  });

  group("Task 8 — Doctor's Observations Removed from Record Details", () {
    final dummyRecord = RecordDetailData.fromBackendJson({
      'id': 'den-1',
      'title': 'Dental X-Ray',
      'category': 'DENTAL',
      'recordType': 'Dental',
      'serviceDate': '2026-12-01',
      'clinicalNotes': 'Routine checkup notes',
    });

    testWidgets('DentalRecordDetailPage hides Doctor Observations', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          onGenerateRoute: (_) => MaterialPageRoute(
            settings: RouteSettings(arguments: dummyRecord),
            builder: (_) => const DentalRecordDetailPage(),
          ),
        ),
      );
      await tester.pump();
      expect(find.text("Doctor's Observations"), findsNothing);
    });

    testWidgets('VisionRecordDetailPage hides Doctor Observations', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          onGenerateRoute: (_) => MaterialPageRoute(
            settings: RouteSettings(arguments: dummyRecord),
            builder: (_) => const VisionRecordDetailPage(),
          ),
        ),
      );
      await tester.pump();
      expect(find.text("Doctor's Observations"), findsNothing);
    });
  });

  group('Task 9 — Hide Insurance Summary Card from Profile', () {
    testWidgets('ProfileSettingsHubPage hides Insurance summary card', (
      tester,
    ) async {
      await tester.pumpWidget(const MaterialApp(home: ProfileSettingsHubPage()));
      await tester.pump();

      expect(find.text('Card'), findsOneWidget);
      expect(find.text('Records'), findsAtLeastNWidgets(1));
      expect(find.text('Pending Verification'), findsNothing);
    });
  });

  group('Task 10 — Remove Policy Status: DRAFT & Misleading Copy', () {
    testWidgets('InsuranceCardDetailsPage hides DRAFT banner and badge while preserving OCR status', (
      tester,
    ) async {
      final draftPolicy = InsurancePolicy(
        id: 'pol-1',
        providerName: 'CareShield Health',
        policyNumber: 'POL-9988',
        groupNumber: 'GRP-10',
        expiryDate: '2028-12-31',
        coverageDetails: 'Standard Health Coverage',
        status: 'DRAFT',
        verificationStatus: 'PENDING_VERIFICATION',
        ocrStatus: 'APPROVED',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: InsuranceCardDetailsPage(policyOverride: draftPolicy),
        ),
      );
      await tester.pump();

      expect(find.textContaining('Policy Status: DRAFT'), findsNothing);
      expect(find.text('DRAFT'), findsNothing);
      expect(find.text('Document OCR: Approved'), findsOneWidget);
      expect(
        find.text(
          'Insurance card details have been reviewed and saved. Coverage verification has not been completed.',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('Policy details are active in your vault'),
        findsNothing,
      );
    });
  });
}
