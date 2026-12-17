import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/records/presentation/models/record_detail_data.dart';

void main() {
  test('RecordDetailData.fromPrescriptionJson maps medicalAdvice, followUpInstructions & clinical assessment', () {
    final data = RecordDetailData.fromPrescriptionJson({
      'id': 'rx-12345678',
      'patientProfileId': 'pt-1',
      'doctorName': 'Dr. Sarah Jenkins, MD',
      'status': 'ACTIVE',
      'prescribedAt': '2026-12-17T10:00:00.000Z',
      'diagnosis': 'Acute Pharyngitis',
      'chiefComplaint': 'Sore throat',
      'symptoms': 'Fever 101F',
      'clinicalFindings': 'Pharyngeal erythema',
      'medicalAdvice': 'Rest and warm fluids',
      'followUpInstructions': 'Follow up in 5 days',
      'items': [
        {
          'drugName': 'Azithromycin',
          'dosage': '250 mg',
          'frequency': 'Once Daily (OD)',
          'durationDays': 5,
          'route': 'ORAL',
          'instructions': 'Take after meals',
        },
      ],
    });

    expect(data.primaryDiagnosis, 'Acute Pharyngitis');
    expect(data.providerName, 'Dr. Sarah Jenkins, MD');
    expect(data.treatmentPlan, 'Rest and warm fluids');
    expect(data.followUpInstructions, 'Follow up in 5 days');
    expect(data.doctorObservations, contains('Chief Complaint: Sore throat'));
    expect(data.doctorObservations, contains('Symptoms: Fever 101F'));
    expect(data.doctorObservations, contains('Clinical Findings: Pharyngeal erythema'));
    expect(data.prescribedMedications.length, 1);
  });
}
