import { evaluateFamilySupportingDocumentOcrMatch } from '../application/use-cases/family-document-matcher';

describe('FamilyDocumentMatcher (Task 4)', () => {
  it('Case 1: auto-approves when document type, normalized name, DOB, and confidence >= 0.80 all match', () => {
    const res = evaluateFamilySupportingDocumentOcrMatch({
      memberFullName: 'Leo Tester',
      memberNotes: 'DOB: 2018-05-12',
      guardianFullName: 'Guardian Tester',
      documentCategory: 'IDENTITY',
      documentSubtype: 'BIRTH_CERTIFICATE',
      fields: [
        { label: 'fullName', value: 'Leo  Tester', confidence: 0.96 },
        { label: 'dateOfBirth', value: '12/05/2018', confidence: 0.95 },
      ],
      overallConfidence: 0.92,
    });
    expect(res.autoApproved).toBe(true);
    expect(res.status).toBe('COMPLETED');
    expect(res.blockedReasons).toEqual([]);
  });

  it('Case 2: routes to manual review on name or DOB mismatch', () => {
    const nameMismatch = evaluateFamilySupportingDocumentOcrMatch({
      memberFullName: 'Leo Tester',
      memberNotes: 'DOB: 2018-05-12',
      documentCategory: 'IDENTITY',
      fields: [
        { label: 'fullName', value: 'Another Person', confidence: 0.95 },
        { label: 'dateOfBirth', value: '2018-05-12', confidence: 0.95 },
      ],
      overallConfidence: 0.94,
    });
    expect(nameMismatch.autoApproved).toBe(false);
    expect(nameMismatch.status).toBe('REVIEW_REQUIRED');
    expect(nameMismatch.blockedReasons).toContain('IDENTITY_NAME_MISMATCH');

    const dobMismatch = evaluateFamilySupportingDocumentOcrMatch({
      memberFullName: 'Leo Tester',
      memberNotes: 'DOB: 2018-05-12',
      documentCategory: 'IDENTITY',
      fields: [
        { label: 'fullName', value: 'Leo Tester', confidence: 0.95 },
        { label: 'dateOfBirth', value: '2015-01-01', confidence: 0.95 },
      ],
      overallConfidence: 0.95,
    });
    expect(dobMismatch.autoApproved).toBe(false);
    expect(dobMismatch.blockedReasons).toContain('IDENTITY_DOB_MISMATCH');
  });

  it('Case 3: never auto-approves on name alone or low confidence', () => {
    const nameOnly = evaluateFamilySupportingDocumentOcrMatch({
      memberFullName: 'Leo Tester',
      memberNotes: null,
      documentCategory: 'IDENTITY',
      fields: [{ label: 'fullName', value: 'Leo Tester', confidence: 0.96 }],
      overallConfidence: 0.96,
    });
    expect(nameOnly.autoApproved).toBe(false);
    expect(nameOnly.blockedReasons).toContain('INSUFFICIENT_IDENTITY_PROOF_NAME_ONLY');

    const lowConf = evaluateFamilySupportingDocumentOcrMatch({
      memberFullName: 'Leo Tester',
      memberNotes: 'DOB: 2018-05-12',
      documentCategory: 'IDENTITY',
      fields: [
        { label: 'fullName', value: 'Leo Tester', confidence: 0.65 },
        { label: 'dateOfBirth', value: '2018-05-12', confidence: 0.65 },
      ],
      overallConfidence: 0.65,
    });
    expect(lowConf.autoApproved).toBe(false);
    expect(lowConf.blockedReasons).toContain('LOW_OCR_CONFIDENCE');
  });
});
