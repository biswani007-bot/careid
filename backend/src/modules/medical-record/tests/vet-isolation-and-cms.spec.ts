import { BadRequestException, ForbiddenException } from '@nestjs/common';
import { MedicalRecordService } from '../application/use-cases/medical-record.service';
import { CmsService } from '@modules/cms/application/use-cases/cms.service';

describe('Veterinary/Human Record Isolation & CMS Policy Deduplication', () => {
  it('rejects veterinary record creation without petId', async () => {
    const repo: any = {
      findProfileByUserId: jest.fn().mockResolvedValue({ id: 'prof-1' }),
    };
    const service = new MedicalRecordService(repo, {} as any);

    await expect(
      service.createRecord(
        'user-1',
        {
          title: 'Northside Veterinary Clinic Exam',
          category: 'VETERINARY',
        } as any,
        ['PATIENT'],
      ),
    ).rejects.toThrow(BadRequestException);
  });

  it('filters veterinary records (including petId=null) out of human getRecords', async () => {
    const repo: any = {
      findProfileByUserId: jest.fn().mockResolvedValue({ id: 'prof-1' }),
      findRecordsByProfile: jest.fn().mockResolvedValue([
        {
          id: 'rec-human',
          patientProfileId: 'prof-1',
          petId: null,
          title: 'Annual Physical',
          encounters: [{ encounterType: 'GENERAL_MEDICAL', facilityName: 'Metro General' }],
          attachments: [],
          createdAt: new Date(),
          updatedAt: new Date(),
        },
        {
          id: 'rec-corrupted-vet',
          patientProfileId: 'prof-1',
          petId: null,
          title: 'Northside Veterinary Hospital & Specialty Clinic Medical Record',
          encounters: [{ encounterType: 'GENERAL_MEDICAL', facilityName: 'Northside Veterinary Hospital' }],
          attachments: [],
          createdAt: new Date(),
          updatedAt: new Date(),
        },
      ]),
      getFavoriteRecordIds: jest.fn().mockResolvedValue([]),
    };
    const service = new MedicalRecordService(repo, {} as any);
    const list = await service.getRecords('user-1');

    expect(list).toHaveLength(1);
    expect(list[0].id).toBe('rec-human');
  });

  it('blocks getRecordById for corrupted petId=null veterinary records', async () => {
    const repo: any = {
      findRecordById: jest.fn().mockResolvedValue({
        id: 'rec-corrupted-vet',
        patientProfileId: 'prof-1',
        petId: null,
        title: 'Northside Veterinary Hospital & Specialty Clinic Medical Record',
        encounters: [],
        attachments: [],
      }),
    };
    const service = new MedicalRecordService(repo, {} as any);

    await expect(service.getRecordById('user-1', 'rec-corrupted-vet', ['PATIENT'])).rejects.toThrow(
      ForbiddenException,
    );
  });

  it('deduplicates published CMS policies by policyType and version', async () => {
    const cmsRepo: any = {
      findPolicies: jest.fn().mockResolvedValue([
        { id: '1', policyType: 'TERMS', title: 'CareID Master Terms of Service', version: '3.1', content: 'Terms & Conditions of Service for CareID.', status: 'PUBLISHED', createdAt: new Date(), updatedAt: new Date() },
        { id: '2', policyType: 'TERMS', title: 'CareID Master Terms of Service', version: '3.1', content: 'Terms & Conditions of Service for CareID.', status: 'PUBLISHED', createdAt: new Date(), updatedAt: new Date() },
        { id: '3', policyType: 'PRIVACY', title: 'HIPAA & Patient Data Privacy Policy', version: '2.4', content: 'All PHI encrypted.', status: 'PUBLISHED', createdAt: new Date(), updatedAt: new Date() },
      ]),
    };
    const cmsService = new CmsService(cmsRepo, { log: jest.fn(), error: jest.fn(), warn: jest.fn() } as any);
    const result = await cmsService.getPolicies();

    expect(result).toHaveLength(2);
    expect(result.map((p) => `${p.policyType}:${p.version}`)).toEqual(['TERMS:3.1', 'PRIVACY:2.4']);
  });
});
