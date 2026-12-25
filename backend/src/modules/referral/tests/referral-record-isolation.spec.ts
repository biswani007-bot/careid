import { PrismaReferralRepository } from '../infrastructure/database/referral.repository';

describe('ReferralRepository.validateMedicalRecordBelongsToPatient (Clinical Subject Isolation)', () => {
  const buildRepo = (records: Record<string, { id: string; patientProfileId: string; familyMemberId: string | null }>) => {
    const db: any = {
      medicalRecord: {
        findUnique: jest.fn().mockImplementation(async ({ where }: any) => records[where.id] || null),
      },
    };
    return new PrismaReferralRepository(db);
  };

  const sampleRecords = {
    'rec-self': { id: 'rec-self', patientProfileId: 'acct-1', familyMemberId: null },
    'rec-fm-a': { id: 'rec-fm-a', patientProfileId: 'acct-1', familyMemberId: 'fm-a' },
    'rec-fm-b': { id: 'rec-fm-b', patientProfileId: 'acct-1', familyMemberId: 'fm-b' },
    'rec-other-acct': { id: 'rec-other-acct', patientProfileId: 'acct-2', familyMemberId: 'fm-a' },
  };

  it('Test A: allows SELF record for SELF referral and rejects family member record', async () => {
    const repo = buildRepo(sampleRecords);
    await expect(repo.validateMedicalRecordBelongsToPatient('rec-self', 'acct-1', null)).resolves.toBe(true);
    await expect(repo.validateMedicalRecordBelongsToPatient('rec-fm-a', 'acct-1', null)).resolves.toBe(false);
  });

  it('Test B: allows Family Member A record for Family Member A referral', async () => {
    const repo = buildRepo(sampleRecords);
    await expect(repo.validateMedicalRecordBelongsToPatient('rec-fm-a', 'acct-1', 'fm-a')).resolves.toBe(true);
  });

  it('Test C: rejects Family Member B record attached to Family Member A referral', async () => {
    const repo = buildRepo(sampleRecords);
    await expect(repo.validateMedicalRecordBelongsToPatient('rec-fm-b', 'acct-1', 'fm-a')).resolves.toBe(false);
  });

  it('Test E (tampered): rejects main patient SELF record attached to Family Member A referral', async () => {
    const repo = buildRepo(sampleRecords);
    await expect(repo.validateMedicalRecordBelongsToPatient('rec-self', 'acct-1', 'fm-a')).resolves.toBe(false);
  });

  it('rejects record belonging to a different booking account even if familyMemberId matches', async () => {
    const repo = buildRepo(sampleRecords);
    await expect(repo.validateMedicalRecordBelongsToPatient('rec-other-acct', 'acct-1', 'fm-a')).resolves.toBe(false);
  });
});
