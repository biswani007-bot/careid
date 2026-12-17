import 'package:care_id_patient_app/features/records/presentation/models/record_detail_data.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/dental_record_detail_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Record Metadata & OCR Text Sanitization', () {
    test('humanReadableCategoryLabel converts GENERAL_MEDICAL and enums cleanly', () {
      expect(humanReadableCategoryLabel('GENERAL_MEDICAL'), 'General Medical');
      expect(humanReadableCategoryLabel('LAB_REPORT'), 'Lab Report');
      expect(humanReadableCategoryLabel('PRESCRIPTION'), 'Prescription');
      expect(humanReadableCategoryLabel('IMMUNIZATION'), 'Immunization');
    });

    test('sanitizeOcrDisplayText rejects raw JSON and preserves readable text', () {
      expect(
        sanitizeOcrDisplayText('{"patientName":"Example","diagnosis":"Asthma"}'),
        isNull,
      );
      expect(
        sanitizeOcrDisplayText('[{"a":1}]'),
        isNull,
      );
      const readable = 'VALOR HEALTH SYSTEM\nMEDICAL RECORD\n\nPatient Name: Example Patient\nDiagnosis: Bronchial Asthma';
      expect(sanitizeOcrDisplayText(readable), readable);
    });

    test('RecordDetailData.fromBackendJson maps real attachment, ocrText, and uploadDate', () {
      final rec = RecordDetailData.fromBackendJson({
        'id': 'rec-100',
        'title': 'Valor Health Consultation',
        'category': 'GENERAL_MEDICAL',
        'subCategory': 'GENERAL_MEDICAL',
        'createdAt': '2026-12-17T04:56:07.000Z',
        'encounters': [
          {
            'encounterDate': '2026-11-14T12:00:00.000Z',
            'encounterType': 'GENERAL_MEDICAL',
            'providerName': 'Dr. Elena Vance, MD',
            'facilityName': 'Valor Health System',
          }
        ],
        'attachments': [
          {
            'id': 'att-original-1',
            'fileName': 'att-uuid.pdf',
            'originalName': 'Clinical_Record_Summary.pdf',
            'mimeType': 'application/pdf',
            'fileSize': 102400,
            'storageUrl': '/api/v1/attachments/file/att-uuid.pdf',
          }
        ],
        'ocrJobId': 'ocr-job-1',
        'ocrStatus': 'COMPLETED',
        'ocrText': 'VALOR HEALTH SYSTEM\nPatient Name: Example Patient',
      });

      expect(rec.recordType, 'General Medical');
      expect(rec.serviceDate, '2026-11-14');
      expect(rec.uploadedAt, '2026-12-17');
      expect(rec.attachments.length, 1);
      expect(rec.attachments.first.id, 'att-original-1');
      expect(rec.attachments.first.name, 'Clinical_Record_Summary.pdf');
      expect(rec.ocrText, 'VALOR HEALTH SYSTEM\nPatient Name: Example Patient');
    });
  });

  group('Record Details Extracted Document Text UI', () {
    testWidgets('displays readable OCR text below Attachments without JSON', (tester) async {
      final rec = RecordDetailData.fromBackendJson({
        'id': 'rec-101',
        'title': 'Clinical Consultation',
        'category': 'GENERAL_MEDICAL',
        'subCategory': 'GENERAL_MEDICAL',
        'createdAt': '2026-12-17T05:00:00.000Z',
        'encounters': [
          {'encounterDate': '2026-11-14T12:00:00.000Z', 'encounterType': 'GENERAL_MEDICAL'}
        ],
        'attachments': [
          {
            'id': 'att-101',
            'fileName': 'scan.png',
            'originalName': 'scan.png',
            'mimeType': 'image/png',
            'fileSize': 4096,
            'storageUrl': '/api/v1/attachments/file/scan.png',
          }
        ],
        'ocrText': 'VALOR HEALTH SYSTEM\nPrimary Diagnosis: Bronchial Asthma',
      });

      await tester.pumpWidget(
        MaterialApp(
          home: DentalRecordDetailPage(recordData: rec),
        ),
      );
      await tester.pump();

      expect(find.text('Attachments (1)'), findsOneWidget);
      expect(find.text('Extracted Document Text'), findsOneWidget);
      expect(find.textContaining('VALOR HEALTH SYSTEM'), findsOneWidget);
      expect(find.textContaining('Bronchial Asthma'), findsOneWidget);
      expect(find.text('General Medical'), findsWidgets);
    });

    testWidgets('shows empty state when OCR text is unavailable or JSON', (tester) async {
      final rec = RecordDetailData.fromBackendJson({
        'id': 'rec-102',
        'title': 'Lab Report',
        'category': 'LAB_REPORT',
        'ocrText': '{"raw":"json"}',
      });

      await tester.pumpWidget(
        MaterialApp(
          home: DentalRecordDetailPage(recordData: rec),
        ),
      );
      await tester.pump();

      expect(find.text('Extracted Document Text'), findsOneWidget);
      expect(find.text('OCR text is not available for this document.'), findsOneWidget);
    });
  });
}
