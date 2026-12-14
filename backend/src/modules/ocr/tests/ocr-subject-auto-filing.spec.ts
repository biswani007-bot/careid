import { ForbiddenException } from '@nestjs/common';
import { OCRJobService } from '../application/use-cases/ocr.service';

describe('OCR Subject Identity Matching & Auto-Filing', () => {
  const makeService = () => {
    const pages: any[] = [];
    const approvals: any[] = [];
    const repo: any = {
      findPatientProfileByUserId: jest.fn(async (userId: string) =>
        userId === 'guardian-1'
          ? { id: 'prof-1', firstName: 'PhaseThreeA', lastName: 'Synthetic54928981' }
          : null,
      ),
      findPetById: jest.fn(async (petId: string) =>
        petId === 'pet-luna'
          ? { id: 'pet-luna', name: 'Luna Vet E2E', ownerUserId: 'guardian-1', species: 'DOG' }
          : null,
      ),
      findFamilyMemberById: jest.fn(async (fmId: string) =>
        fmId === 'fm-maya'
          ? { id: 'fm-maya', fullName: 'Maya Dependent', patientProfileId: 'prof-1', status: 'ACTIVE' }
          : null,
      ),
      createMedicalAttachment: jest.fn(async (data: any) => ({
        id: 'att-1',
        ...data,
        virusScanStatus: 'CLEAN',
      })),
      createJob: jest.fn(async (data: any) => ({
        id: 'job-1',
        ...data,
        createdAt: new Date(),
        updatedAt: new Date(),
      })),
      updateJobStatus: jest.fn(async (id: string, status: string) => ({ id, status })),
      createPage: jest.fn(async (data: any) => {
        const page = { id: 'page-1', createdAt: new Date(), ...data };
        pages.push(page);
        return page;
      }),
      createExtractedField: jest.fn(async (data: any) => data),
      createAuditLog: jest.fn(async (data: any) => data),
      submitVerificationTransaction: jest.fn(async (jobId: string, actor: string, data: any) => {
        const ver = { id: 'ver-1', createdAt: new Date(), completedAt: new Date(), ...data };
        approvals.push({ jobId, actor, data: ver });
        return ver;
      }),
      findJobById: jest.fn(async (id: string) => ({
        id,
        status: approvals.length > 0 ? 'APPROVED' : 'REVIEW_REQUIRED',
        pages,
        extractedFields: [],
        verifications: approvals.map((a) => a.data),
        medicalAttachment: { id: 'att-1', patientProfileId: 'prof-1', virusScanStatus: 'CLEAN' },
        createdAt: new Date(),
        updatedAt: new Date(),
      })),
    };

    const logger: any = { log: jest.fn(), warn: jest.fn(), error: jest.fn(), debug: jest.fn() };
    const workerClient: any = {};
    const scanner: any = { scanAttachment: jest.fn(async () => ({ status: 'CLEAN' })) };
    const service = new OCRJobService(repo, logger, workerClient, scanner);
    return { service, repo, pages, approvals };
  };

  it('auto-approves pet document matching pet name without false guardian mismatch', async () => {
    const { service, pages, approvals } = makeService();
    await service.registerAiOcrJob({
      userId: 'guardian-1',
      recipientType: 'PET',
      petId: 'pet-luna',
      documentType: 'HEALTH_RECORD',
      fields: [
        { label: 'patientName', value: 'Luna Vet E2E', confidence: 0.95 },
        { label: 'documentType', value: 'MEDICAL_REPORT', confidence: 0.95 },
      ],
      overallConfidence: 0.92,
      filename: 'luna_wellness.jpg',
      fileBuffer: Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10]),
      mimeType: 'image/jpeg',
    });

    expect(pages[0].processingMetadata.recipientType).toBe('PET');
    expect(pages[0].processingMetadata.petId).toBe('pet-luna');
    expect(pages[0].processingMetadata.targetPatientName).toBe('Luna Vet E2E');
    expect(pages[0].processingMetadata.isIdentityMismatch).toBe(false);
    expect(approvals.length).toBe(1);
    expect(approvals[0].data.reviewStatus).toBe('APPROVED');
  });

  it('auto-approves family member document matching family member name', async () => {
    const { service, pages, approvals } = makeService();
    await service.registerAiOcrJob({
      userId: 'guardian-1',
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: 'fm-maya',
      documentType: 'HEALTH_RECORD',
      fields: [
        { label: 'patientName', value: 'Maya Dependent', confidence: 0.95 },
        { label: 'documentType', value: 'MEDICAL_REPORT', confidence: 0.95 },
      ],
      overallConfidence: 0.92,
      filename: 'maya_report.jpg',
      fileBuffer: Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10]),
      mimeType: 'image/jpeg',
    });

    expect(pages[0].processingMetadata.recipientType).toBe('FAMILY_MEMBER');
    expect(pages[0].processingMetadata.familyMemberId).toBe('fm-maya');
    expect(pages[0].processingMetadata.targetPatientName).toBe('Maya Dependent');
    expect(pages[0].processingMetadata.isIdentityMismatch).toBe(false);
    expect(approvals.length).toBe(1);
  });

  it('blocks auto-approval on genuine identity mismatch for pet upload', async () => {
    const { service, pages, approvals } = makeService();
    await service.registerAiOcrJob({
      userId: 'guardian-1',
      recipientType: 'PET',
      petId: 'pet-luna',
      documentType: 'HEALTH_RECORD',
      fields: [
        { label: 'patientName', value: 'Completely Different Dog', confidence: 0.95 },
        { label: 'documentType', value: 'MEDICAL_REPORT', confidence: 0.95 },
      ],
      overallConfidence: 0.92,
      filename: 'wrong_pet.jpg',
      fileBuffer: Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10]),
      mimeType: 'image/jpeg',
    });

    expect(pages[0].processingMetadata.isIdentityMismatch).toBe(true);
    expect(pages[0].processingMetadata.autoApprovalBlockedReason).toContain('IDENTITY_MISMATCH');
    expect(approvals.length).toBe(0);
  });

  it('rejects unauthorized pet subject upload', async () => {
    const { service } = makeService();
    await expect(
      service.registerAiOcrJob({
        userId: 'guardian-1',
        recipientType: 'PET',
        petId: 'other-users-pet',
        documentType: 'HEALTH_RECORD',
        fields: [{ label: 'patientName', value: 'Other Pet', confidence: 0.95 }],
        overallConfidence: 0.92,
        filename: 'other.jpg',
        fileBuffer: Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10]),
        mimeType: 'image/jpeg',
      }),
    ).rejects.toThrow(ForbiddenException);
  });
});
