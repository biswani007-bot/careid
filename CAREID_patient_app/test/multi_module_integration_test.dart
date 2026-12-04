import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/records/presentation/models/record_detail_data.dart';

void main() {
  group('CareID Multi-Module Integration & Security Rules', () {
    test('Family supporting documents are correctly identified for sharing restriction', () {
      final familyDoc = RecordDetailData(
        title: 'Family Supporting Document - Birth Certificate',
        category: 'GENERAL_MEDICAL',
        recordType: 'Family Supporting Document',
        serviceDate: '2026-11-27',
        lastAccessed: 'Just now',
        patientName: 'Leo',
        patientId: 'CID-12345',
        primaryDiagnosis: 'N/A',
        providerName: 'Attending Clinician',
        providerLicense: 'N/A',
        providerSpecialty: 'Pediatrics',
        providerSubSpecialty: 'General',
        providerInitials: 'AC',
        providerClinic: 'CareID Clinic',
        providerSuite: 'Suite 101',
        previewImage: '',
        previewTag: 'Document',
        previewBadge: 'Care ID',
        previewExportTag: 'SUPPORTING DOCUMENT',
        previewCode: 'DOC-123',
        attachments: [],
        doctorObservations: 'Family birth certificate',
        observationsDate: '2026-11-27',
      );

      expect(familyDoc.effectiveIsFamilySupportingDocument, isTrue);
    });

    test('Standard medical and dental records allow sharing', () {
      final dentalDoc = RecordDetailData.dentalXRay();
      expect(dentalDoc.effectiveIsFamilySupportingDocument, isFalse);

      final bloodCount = RecordDetailData.fullBloodCount();
      expect(bloodCount.effectiveIsFamilySupportingDocument, isFalse);
    });

    test('fromPrescriptionJson does not include dummy illustration preview and permits clinical view', () {
      final rxJson = {
        'id': 'rx-test-uuid',
        'patientProfileId': 'patient-123',
        'status': 'ACTIVE',
        'diagnosisCode': 'J06.9 Acute upper respiratory infection',
        'doctorName': 'Dr. Marcus Vance, MD',
        'prescribedAt': '2026-11-27T10:00:00.000Z',
        'items': [
          {
            'drugName': 'Amoxicillin Trihydrate',
            'dosage': '500mg',
            'form': 'Capsule',
            'frequency': 'Three times daily',
            'durationDays': 7,
          }
        ]
      };

      final rxDetail = RecordDetailData.fromPrescriptionJson(rxJson);
      expect(rxDetail.previewImage, isEmpty);
      expect(rxDetail.previewExportTag, equals('DIGITAL PRESCRIPTION RECORD'));
      expect(rxDetail.effectiveIsFamilySupportingDocument, isFalse);
      expect(rxDetail.title, contains('Amoxicillin Trihydrate (500mg)'));
      expect(rxDetail.providerName, equals('Dr. Marcus Vance, MD'));
    });
  });
}
