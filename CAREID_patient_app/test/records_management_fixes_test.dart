import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/features/records/data/health_records_service.dart';
import 'package:care_id_patient_app/features/records/presentation/models/record_detail_data.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/dental_records_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/medical_records_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/record_details_hub_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/upload_medical_record_page.dart';

void main() {
  setUp(() {
    HealthRecordsService.isTestMode = true;
    HealthRecordsService.instance.clearCache();
    HealthRecordsService.instance.clearSessionDeletedIdsForTest();
  });

  tearDown(() {
    HealthRecordsService.isTestMode = false;
  });

  group('Tasks 1 & 2: RecordDetailsHubPage renames', () {
    testWidgets('displays Family Management and Pet Management instead of old titles', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: RecordDetailsHubPage()),
      );
      await tester.pump();

      expect(find.text('My Health Records'), findsOneWidget);
      expect(find.text('Family Management'), findsOneWidget);
      expect(find.text('Pet Management'), findsOneWidget);
      expect(find.text('Family Health Records'), findsNothing);
      expect(find.text('Pet Records'), findsNothing);
    });
  });

  group('Task 3: Medical Record deletion cache & count consistency', () {
    test('markRecordDeletedLocally removes record from caches and updates count 4 -> 3', () async {
      final records = List.generate(
        4,
        (i) => RecordDetailData(
          id: 'rec-$i',
          title: 'Lab Report $i',
          category: 'GENERAL_MEDICAL',
          recordType: 'Lab Report',
          serviceDate: '2026-12-18',
          lastAccessed: 'Today',
          patientName: 'Test Patient',
          patientId: 'P-1',
          primaryDiagnosis: 'Routine',
          providerName: 'Dr. Test',
          providerLicense: 'MD-1',
          providerSpecialty: 'General',
          providerSubSpecialty: 'General',
          providerInitials: 'DT',
          providerClinic: 'Care Clinic',
          providerSuite: '100',
          previewImage: 'assets/images/dental_panoramic_xray.png',
          previewTag: 'LAB',
          previewBadge: 'VERIFIED',
          previewExportTag: 'LAB',
          previewCode: '#REC-$i',
          attachments: const [],
          doctorObservations: 'Normal',
          observationsDate: '2026-12-18',
        ),
      );

      HealthRecordsService.instance.setCachedMedicalRecords('u1:p1', records);
      expect(HealthRecordsService.instance.getCachedMedicalRecords('u1:p1')!.length, 4);

      await HealthRecordsService.instance.markRecordDeletedLocally('rec-1');

      final after = HealthRecordsService.instance.getCachedMedicalRecords('u1:p1')!;
      expect(after.length, 3);
      expect(after.any((r) => r.id == 'rec-1'), isFalse);
      expect(HealthRecordsService.instance.isRecordDeleted('rec-1'), isTrue);

      // Account switch / clearCache must reset session-only deleted IDs
      HealthRecordsService.instance.clearCache();
      expect(HealthRecordsService.instance.isRecordDeleted('rec-1'), isFalse);
    });

    test('deleteRecordOrOcrJob rejects prescription/referral deletion cleanly without false success', () async {
      final rx = RecordDetailData(
        id: 'rx-1',
        title: 'Amoxicillin 500mg',
        category: 'Prescription',
        recordType: 'Prescription',
        serviceDate: '2026-12-18',
        lastAccessed: 'Today',
        patientName: 'Test Patient',
        patientId: 'P-1',
        primaryDiagnosis: 'Infection',
        providerName: 'Dr. Test',
        providerLicense: 'MD-1',
        providerSpecialty: 'General',
        providerSubSpecialty: 'General',
        providerInitials: 'DT',
        providerClinic: 'Care Clinic',
        providerSuite: '100',
        previewImage: 'assets/images/dental_panoramic_xray.png',
        previewTag: 'RX',
        previewBadge: 'VERIFIED',
        previewExportTag: 'RX',
        previewCode: '#RX-1',
        attachments: const [],
        doctorObservations: 'Take twice daily',
        observationsDate: '2026-12-18',
      );

      final res = await HealthRecordsService.instance.deleteRecordOrOcrJob(rx);
      expect(res.isSuccess, isFalse);
      expect(res.statusCode, 403);
    });
  });

  group('MedicalRecordsPage card delete icon & hidden status badges', () {
    testWidgets('shows delete icon on Awaiting Review OCR card and hides status badges while keeping category badge', (tester) async {
      final awaitingOcr = RecordDetailData(
        id: '',
        ocrJobId: 'ocr-job-1',
        ocrUploadStatus: 'Awaiting Review',
        isOcrPendingItem: true,
        title: 'Uploaded Lab Scan',
        category: 'GENERAL_MEDICAL',
        recordType: 'Lab Report',
        serviceDate: '2026-12-18',
        lastAccessed: 'Awaiting Review',
        patientName: 'Test Patient',
        patientId: 'P-1',
        primaryDiagnosis: 'Pending',
        providerName: 'Uploaded Scan',
        providerLicense: 'Awaiting Review',
        providerSpecialty: 'Lab Report',
        providerSubSpecialty: 'Awaiting Review',
        providerInitials: 'SC',
        providerClinic: 'Pending verification',
        providerSuite: '',
        previewImage: 'assets/images/dental_panoramic_xray.png',
        previewTag: 'OCR',
        previewBadge: 'OCR',
        previewExportTag: 'OCR',
        previewCode: '#OCR-1',
        attachments: const [],
        doctorObservations: '',
        observationsDate: '2026-12-18',
      );

      final approvedRec = RecordDetailData(
        id: 'rec-approved-1',
        ocrUploadStatus: 'Approved',
        title: 'Approved Blood Panel',
        category: 'GENERAL_MEDICAL',
        recordType: 'Lab Report',
        serviceDate: '2026-12-17',
        lastAccessed: 'Approved',
        patientName: 'Test Patient',
        patientId: 'P-1',
        primaryDiagnosis: 'Normal',
        providerName: 'Dr. Test',
        providerLicense: 'MD-1',
        providerSpecialty: 'General',
        providerSubSpecialty: 'General',
        providerInitials: 'DT',
        providerClinic: 'Care Clinic',
        providerSuite: '100',
        previewImage: 'assets/images/dental_panoramic_xray.png',
        previewTag: 'LAB',
        previewBadge: 'VERIFIED',
        previewExportTag: 'LAB',
        previewCode: '#REC-2',
        attachments: const [],
        doctorObservations: 'Normal',
        observationsDate: '2026-12-17',
      );

      await tester.pumpWidget(
        MaterialApp(home: MedicalRecordsPage(testRecords: [awaitingOcr, approvedRec])),
      );
      await tester.pump();

      // Both cards should have delete icons
      expect(find.byIcon(Icons.delete_outline_rounded), findsNWidgets(2));
      // Category badge remains visible
      expect(find.text('GENERAL_MEDICAL'), findsNWidgets(2));
      // Status badges are hidden
      expect(find.text('Awaiting Review'), findsNothing);
      expect(find.text('Approved'), findsNothing);
      expect(find.text('Completed'), findsNothing);
      expect(find.text('Clinician Verified'), findsNothing);
    });
  });

  group('Tasks 4, 5 & 6: Dental + direct navigation, Dental preselection, and PDF/DICOM hidden', () {
    testWidgets('Dental + FAB navigates directly to UploadMedicalRecordPage with Dental selected and PDF/DICOM hidden', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: const DentalRecordsPage(),
          routes: {
            AppRoutes.uploadMedicalRecord: (_) => const UploadMedicalRecordPage(),
          },
        ),
      );
      await tester.pump();

      final fab = find.byKey(const Key('dental_records_fab'));
      expect(fab, findsOneWidget);
      await tester.tap(fab);
      await tester.pumpAndSettle();

      // Should open UploadMedicalRecordPage directly, NOT Add Dental Record modal
      expect(find.text('Add Dental Record'), findsNothing);
      expect(find.text('Upload Record'), findsWidgets);
      expect(find.text('Dental Record'), findsOneWidget);

      // PDF / DICOM must be hidden, while Scan Camera & Gallery remain visible
      expect(find.text('PDF / DICOM'), findsNothing);
      expect(find.text('Scan Camera'), findsOneWidget);
      expect(find.text('Gallery'), findsOneWidget);
    });
  });
}
