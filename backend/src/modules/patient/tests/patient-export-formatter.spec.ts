import {
  classifyClinicalRecordForExport,
  formatExportDateHuman,
  formatStructuredClinicalDetails,
} from '../../../common/utils/patient-export-formatter';

describe('PatientExportFormatter', () => {
  it('converts medication and lab JSON into readable clinical lines without raw JSON', () => {
    const raw = JSON.stringify({
      title: 'Medical Prescription',
      schemaVersion: '1.0',
      ocrJobId: 'job-123',
      documentedDiagnosis: 'Bronchial Asthma',
      clinicalNotes: 'Use rescue inhaler as needed.',
      medications: [
        {
          name: 'Amoxicillin',
          strength: '500mg',
          dosageForm: 'capsules',
          dose: '1 capsule',
          route: 'PO',
          frequency: 'three times daily',
          duration: '10 days',
          quantity: '30 capsules',
          refills: '0',
        },
      ],
      laboratoryInvestigations: [
        {
          test: 'Hemoglobin',
          value: '14.2',
          unit: 'g/dL',
          referenceRange: '13.5 - 17.5',
        },
      ],
    });

    const formatted = formatStructuredClinicalDetails(raw);
    expect(formatted.diagnosis).toBe('Bronchial Asthma');
    expect(formatted.clinicalLines).toContain('Clinical Notes: Use rescue inhaler as needed.');
    expect(formatted.clinicalLines.join('\n')).not.toContain('schemaVersion');
    expect(formatted.clinicalLines.join('\n')).not.toContain('ocrJobId');
    expect(formatted.medications.length).toBe(1);
    expect(formatted.medications[0]).toContain('Medication Name: Amoxicillin');
    expect(formatted.medications[0]).toContain('Administration Route: By mouth');
    expect(formatted.labs.length).toBe(1);
    expect(formatted.labs[0]).toContain('Test Name: Hemoglobin');
    expect(formatted.labs[0]).toContain('Reference Range: 13.5 - 17.5');
  });

  it('classifies legacy veterinary records (petId null) and insurance cards accurately', () => {
    const legacyVet = {
      petId: null,
      title: 'Northside Veterinary Hospital & Specialty Clinic Medical Record',
      encounters: [{ encounterType: 'GENERAL_MEDICAL', facilityName: 'Northside Veterinary Hospital' }],
      attachments: [],
    };
    expect(classifyClinicalRecordForExport(legacyVet)).toEqual({
      isVeterinary: true,
      isInsurance: false,
    });

    const insCard = {
      petId: null,
      title: 'Insurance Card Scan',
      encounters: [],
      attachments: [{ category: 'INSURANCE_DOCUMENT' }],
    };
    expect(classifyClinicalRecordForExport(insCard)).toEqual({
      isVeterinary: false,
      isInsurance: true,
    });
  });

  it('formats ISO dates without timezone day-shift', () => {
    expect(formatExportDateHuman('2026-12-08T00:00:00.000Z')).toBe('08 December 2026');
    expect(formatExportDateHuman(null)).toBe('Not recorded');
  });
});
