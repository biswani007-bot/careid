import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';

void main() {
  group('MedicalRecordItem.fromApiJson OCR & clinical mapping', () {
    test('prefers clinicalNotes over chiefComplaint and maps OCR fields', () {
      final item = MedicalRecordItem.fromApiJson(
        {
          'id': 'rec-1',
          'patientProfileId': 'pat-1',
          'title': 'CBC Lab Report',
          'category': 'LAB_REPORT',
          'status': 'FINAL',
          'isVerified': false,
          'verificationStatus': 'UNVERIFIED',
          'chiefComplaint': 'Routine check',
          'clinicalNotes': 'Patient fasting 12 hours.',
          'treatmentPlan': 'Follow up in 2 weeks',
          'followUpInstructions': 'Repeat CBC if fatigued',
          'recordedAt': '2026-12-20T14:30:00.000Z',
          'diagnoses': [
            {'description': 'Mild Anemia', 'code': 'D64.9'}
          ],
          'encounters': [
            {'providerName': 'Dr. Test', 'facilityName': 'Metro Hospital'}
          ],
          'ocrJobId': 'job-1',
          'ocrStatus': 'COMPLETED',
          'ocrText': 'Hemoglobin: 11.2 g/dL\nWBC: 6.8',
          'ocrConfidence': 0.94,
          'ocrExtractedFields': [
            {'fieldName': 'hemoglobin', 'fieldValue': '11.2 g/dL'}
          ],
          'attachments': [
            {
              'id': 'att-1',
              'originalName': 'cbc_page1.pdf',
              'mimeType': 'application/pdf',
              'fileSize': 12345,
              'storageUrl': '/api/v1/attachments/file/cbc_page1.pdf',
              'ocrJobId': 'job-1',
              'ocrStatus': 'COMPLETED',
              'ocrText': 'Hemoglobin: 11.2 g/dL',
              'ocrConfidence': 0.94,
            },
            {
              'id': 'att-2',
              'originalName': 'cbc_page2.pdf',
              'mimeType': 'application/pdf',
              'fileSize': 23456,
              'storageUrl': '/api/v1/attachments/file/cbc_page2.pdf',
              'ocrJobId': 'job-2',
              'ocrStatus': 'FAILED',
            },
          ],
        },
        apiBaseUrl: 'https://careapi.vnvision.in/api/v1',
        fallbackPatientName: 'Test Patient',
      );

      expect(item.summary, 'Patient fasting 12 hours.');
      expect(item.chiefComplaint, 'Routine check');
      expect(item.clinicalNotes, 'Patient fasting 12 hours.');
      expect(item.treatmentPlan, 'Follow up in 2 weeks');
      expect(item.followUpInstructions, 'Repeat CBC if fatigued');
      expect(item.isVerified, isFalse);
      expect(item.verificationStatus, 'UNVERIFIED');
      expect(item.diagnoses, ['Mild Anemia (D64.9)']);
      expect(item.attachmentId, 'att-1');
      expect(item.documentUrl, 'https://careapi.vnvision.in/api/v1/attachments/file/cbc_page1.pdf');
      expect(item.ocrJobId, 'job-1');
      expect(item.ocrStatus, 'COMPLETED');
      expect(item.ocrText, contains('Hemoglobin: 11.2 g/dL'));
      expect(item.ocrConfidence, 0.94);
      expect(item.ocrExtractedFields.length, 1);
      expect(item.attachments.length, 2);
      expect(item.attachments[1]['ocrStatus'], 'FAILED');
    });

    test('handles empty/null OCR data safely without fabricating values', () {
      final item = MedicalRecordItem.fromApiJson(
        {
          'id': 'rec-2',
          'patientProfileId': 'pat-1',
          'title': 'Uploaded Note',
          'status': 'DRAFT',
        },
        apiBaseUrl: 'https://careapi.vnvision.in/api/v1',
      );

      expect(item.ocrJobId, isNull);
      expect(item.ocrStatus, isNull);
      expect(item.ocrText, isNull);
      expect(item.ocrExtractedFields, isEmpty);
      expect(item.diagnoses, isEmpty);
      expect(item.isVerified, isNull);
      expect(item.aiInsights, isNull);
    });
  });
}
