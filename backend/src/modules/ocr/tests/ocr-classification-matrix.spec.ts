import { PrismaOcrRepository } from '../infrastructure/database/ocr.repository';

describe('OCR Classification Matrix (Explicit Category & Subcategory Precedence)', () => {
  const matrix: Array<{
    category: string;
    subCategory: string;
    expectedEncounterType: string;
  }> = [
    { category: 'GENERAL_MEDICAL', subCategory: 'Lab Report', expectedEncounterType: 'LAB_REPORT' },
    { category: 'GENERAL_MEDICAL', subCategory: 'Immunization', expectedEncounterType: 'IMMUNIZATION' },
    { category: 'GENERAL_MEDICAL', subCategory: 'Prescription', expectedEncounterType: 'PRESCRIPTION' },
    { category: 'DENTAL', subCategory: 'Lab Report', expectedEncounterType: 'DENTAL_LAB_REPORT' },
    { category: 'DENTAL', subCategory: 'Immunization', expectedEncounterType: 'DENTAL_IMMUNIZATION' },
    { category: 'DENTAL', subCategory: 'Prescription', expectedEncounterType: 'DENTAL_PRESCRIPTION' },
    { category: 'VISION', subCategory: 'Lab Report', expectedEncounterType: 'VISION_LAB_REPORT' },
    { category: 'VISION', subCategory: 'Immunization', expectedEncounterType: 'VISION_IMMUNIZATION' },
    { category: 'VISION', subCategory: 'Prescription', expectedEncounterType: 'VISION_PRESCRIPTION' },
    { category: 'PET', subCategory: 'Lab Report', expectedEncounterType: 'PET' },
  ];

  for (const tc of matrix) {
    it(`maps ${tc.category} + ${tc.subCategory} -> ${tc.expectedEncounterType} over OCR guesses`, async () => {
      let createdEncounterType: string | undefined;
      const tx: any = {
        oCRJob: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'job-1',
            documentType: 'CLINICAL_NOTE',
            medicalAttachmentId: 'att-1',
            submittedBy: 'user-1',
            completedAt: null,
            // OCR guess intentionally disagrees with explicit selection
            extractedFields: [
              { fieldName: 'documentType', fieldValue: 'GENERAL_REPORT' },
              { fieldName: 'title', fieldValue: 'Short Medical Report' },
            ],
          }),
          update: jest.fn().mockResolvedValue({}),
        },
        medicalAttachment: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'att-1',
            patientProfileId: 'prof-1',
            familyMemberId: 'fm-1',
            medicalRecordId: null,
            category: 'GENERAL_MEDICAL_REPORT',
            originalName: 'scan.png',
            createdAt: new Date(),
          }),
          update: jest.fn().mockResolvedValue({}),
        },
        medicalRecord: {
          create: jest.fn().mockImplementation(async ({ data }: any) => {
            createdEncounterType = data.encounters?.create?.encounterType;
            return { id: 'rec-1' };
          }),
        },
        oCRVerification: {
          findFirst: jest.fn().mockResolvedValue(null),
          create: jest.fn().mockResolvedValue({}),
        },
        oCRAuditLog: { create: jest.fn().mockResolvedValue({}) },
      };

      const db: any = { $transaction: jest.fn(async (fn: any) => fn(tx)) };
      const repo = new PrismaOcrRepository(db);

      const res = await repo.confirmPatientOcrRecordTransaction('job-1', 'user-1', {
        category: tc.category,
        subCategory: tc.subCategory,
        familyMemberId: 'fm-1',
      });

      expect(res.created).toBe(true);
      expect(createdEncounterType).toBe(tc.expectedEncounterType);
    });
  }

  it('updates existing canonical record idempotently when medicalRecordId already linked', async () => {
    const updateRecord = jest.fn().mockResolvedValue({ id: 'rec-existing' });
    const createRecord = jest.fn();
    const updateEncounter = jest.fn().mockResolvedValue({});

    const tx: any = {
      oCRJob: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'job-2',
          documentType: 'LAB_REPORT',
          medicalAttachmentId: 'att-2',
          extractedFields: [],
        }),
        update: jest.fn().mockResolvedValue({}),
      },
      medicalAttachment: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'att-2',
          patientProfileId: 'prof-1',
          familyMemberId: 'fm-1',
          medicalRecordId: 'rec-existing',
          category: 'LAB_RESULT',
          originalName: 'lab.png',
          createdAt: new Date(),
        }),
      },
      medicalRecord: { update: updateRecord, create: createRecord },
      medicalEncounter: {
        findFirst: jest.fn().mockResolvedValue({ id: 'enc-1' }),
        update: updateEncounter,
      },
      oCRVerification: {
        findFirst: jest.fn().mockResolvedValue({ id: 'ver-1' }),
        update: jest.fn().mockResolvedValue({}),
      },
      oCRAuditLog: { create: jest.fn().mockResolvedValue({}) },
    };

    const db: any = { $transaction: jest.fn(async (fn: any) => fn(tx)) };
    const repo = new PrismaOcrRepository(db);

    const res = await repo.confirmPatientOcrRecordTransaction('job-2', 'user-1', {
      category: 'DENTAL',
      subCategory: 'Lab Report',
      familyMemberId: 'fm-1',
    });

    expect(res).toEqual({ medicalRecordId: 'rec-existing', created: false });
    expect(createRecord).not.toHaveBeenCalled();
    expect(updateRecord).toHaveBeenCalledTimes(1);
    expect(updateEncounter).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { id: 'enc-1' },
        data: expect.objectContaining({ encounterType: 'DENTAL_LAB_REPORT' }),
      }),
    );
  });
});
