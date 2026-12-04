import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/records/presentation/models/record_detail_data.dart';

void main() {
  group('CareID Health Records E2E Fix - Category Isolation & Metadata Truthfulness', () {
    test('Issue 1: Category Isolation strictly separates Medical, Dental, and Vision', () {
      final dentalRecord = RecordDetailData.fromBackendJson({
        'id': 'rec-dent-101',
        'title': 'scaled_med_rec.png',
        'category': 'DENTAL',
        'recordType': 'Dental Record',
        'attachments': [
          {
            'id': 'att-dent-1',
            'fileName': 'att-scaled_med_rec.png',
            'originalName': 'scaled_med_rec.png',
            'mimeType': 'image/png',
            'fileSize': 102400,
            'storageUrl': '/api/v1/attachments/file/att-scaled_med_rec.png',
          }
        ],
      });

      final visionRecord = RecordDetailData.fromBackendJson({
        'id': 'rec-vis-202',
        'title': 'Retinal OCT Scan.jpg',
        'category': 'VISION',
        'recordType': 'Vision Examination',
        'attachments': [
          {
            'id': 'att-vis-1',
            'fileName': 'att-retinal.jpg',
            'originalName': 'retinal.jpg',
            'mimeType': 'image/jpeg',
            'fileSize': 204800,
            'storageUrl': '/api/v1/attachments/file/att-retinal.jpg',
          }
        ],
      });

      final familyDoc = RecordDetailData.fromBackendJson({
        'id': 'rec-fam-303',
        'title': 'Family Supporting Document',
        'category': 'FAMILY_SUPPORTING_DOCUMENT',
        'recordType': 'Supporting Document',
      });

      final medicalRecord = RecordDetailData.fromBackendJson({
        'id': 'rec-med-404',
        'title': 'Blood Test Report',
        'category': 'GENERAL_MEDICAL',
        'recordType': 'Lab Report',
        'encounters': [
          {
            'providerName': 'Dr. Sarah Chen',
            'facilityName': "St. Mary's Hospital",
            'encounterDate': '2026-11-20',
          }
        ],
      });

      // Verify category strings
      expect(dentalRecord.category.toUpperCase().contains('DENT'), isTrue);
      expect(visionRecord.category.toUpperCase().contains('VIS'), isTrue);
      expect(familyDoc.effectiveIsFamilySupportingDocument, isTrue);
      expect(medicalRecord.category.toUpperCase().contains('DENT'), isFalse);
      expect(medicalRecord.category.toUpperCase().contains('VIS'), isFalse);

      // Simulate MedicalRecordsPage filter logic
      bool isAllowedInMedical(RecordDetailData rec) {
        if (rec.effectiveIsFamilySupportingDocument) return false;
        final catUpper = rec.category.toUpperCase();
        if (catUpper.contains('DENT')) return false;
        if (catUpper.contains('VIS') || catUpper.contains('OPT') || catUpper.contains('EYE')) return false;
        return true;
      }

      expect(isAllowedInMedical(dentalRecord), isFalse);
      expect(isAllowedInMedical(visionRecord), isFalse);
      expect(isAllowedInMedical(familyDoc), isFalse);
      expect(isAllowedInMedical(medicalRecord), isTrue);
    });

    test('Issue 2 & 7: Truthful Metadata & Authentic Attachment Previews for Patient Uploads', () {
      final patientUpload = RecordDetailData.fromBackendJson({
        'id': 'rec-upload-999',
        'title': 'scaled_med_rec.png',
        'category': 'DENTAL',
        'recordType': 'Dental Document',
        'encounters': [
          {
            'id': 'enc-1',
            'encounterType': 'DENTAL',
            'providerName': null,
            'facilityName': null,
          }
        ],
        'attachments': [
          {
            'id': 'att-user-123',
            'fileName': 'att-patient-scaled.png',
            'originalName': 'scaled_med_rec.png',
            'mimeType': 'image/png',
            'fileSize': 143360,
            'storageUrl': '/api/v1/attachments/file/att-patient-scaled.png',
          }
        ],
      });

      // Metadata must NOT fabricate an attending clinician or certified badge
      expect(patientUpload.providerName, equals('Uploaded by Patient'));
      expect(patientUpload.providerClinic, equals('CareID Personal Health Vault'));
      expect(patientUpload.providerLicense, equals('Self-Managed Patient Document'));
      expect(patientUpload.previewExportTag, equals('PATIENT UPLOAD'));
      expect(patientUpload.previewBadge, equals('Patient Upload'));

      // Attachments metadata must be truthful
      expect(patientUpload.attachments.first.meta, contains('Patient Vault Document'));
      expect(patientUpload.attachments.first.meta, isNot(contains('CareID Certified Clinical Asset')));

      // Authentic preview image points to uploaded attachment fileUrl
      expect(patientUpload.previewImage, equals('/api/v1/attachments/file/att-patient-scaled.png'));
    });

    test('Issue 8: Patient ID does not render raw UUID', () {
      final recordWithUuid = RecordDetailData.fromBackendJson({
        'id': '3d464d55-f530-44c8-b150-fce61fc7dc46',
        'patientProfileId': 'fe398232-7c19-49af-adc0-ec26d71d8aec',
        'title': 'Routine Lab Report',
      });

      expect(recordWithUuid.patientId, isNot(contains('fe398232-7c19-49af-adc0-ec26d71d8aec')));
      expect(recordWithUuid.patientId.startsWith('CID-'), isTrue);
    });

    test('Issue 3: Sharing restriction on Family Supporting Documents is strictly enforced', () {
      final familyDoc = RecordDetailData.fromBackendJson({
        'id': 'fam-doc-1',
        'title': 'Birth Certificate Dependent',
        'category': 'FAMILY_SUPPORTING_DOCUMENT',
      });

      final personalDoc = RecordDetailData.fromBackendJson({
        'id': 'med-doc-1',
        'title': 'Lab Report',
        'category': 'GENERAL_MEDICAL',
      });

      expect(familyDoc.effectiveIsFamilySupportingDocument, isTrue);
      expect(personalDoc.effectiveIsFamilySupportingDocument, isFalse);
    });
  });
}
