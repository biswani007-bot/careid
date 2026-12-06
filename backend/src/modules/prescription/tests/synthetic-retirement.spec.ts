import { ForbiddenException, BadRequestException } from '@nestjs/common';
import { PrescriptionService } from '../prescription.service';
import { PrescriptionRepository } from '../prescription.repository';
import { DrugInteractionService } from '../drug-interaction.service';

describe('Synthetic test-data retirement & RX-09 screening regression', () => {
  const originalEnv = process.env.NODE_ENV;
  const patientId = 'aa2ede22-e198-4283-aa73-dbdfc3e01429';
  const adminUserId = '55332dd3-139c-4122-a566-ae1b30a2bab6';

  const makeRepoAndService = () => {
    const db: any = {
      patientProfile: { findUnique: jest.fn().mockResolvedValue({ knownAllergies: ['Penicillin'] }) },
      clinicalDiagnosis: { findMany: jest.fn().mockResolvedValue([]) },
      prescription: {
        findMany: jest.fn().mockResolvedValue([]),
        findUnique: jest.fn(),
        update: jest.fn(),
      },
      appointment: { findMany: jest.fn().mockResolvedValue([]) },
      auditLog: { create: jest.fn().mockResolvedValue({ id: 'audit-1' }) },
      $transaction: jest.fn(async (cb: any) => cb(db)),
    };
    const repo = new PrescriptionRepository(db);
    const doctorAccessService: any = { assertDoctorCanAccessPatient: jest.fn().mockResolvedValue(undefined) };
    const scopeService: any = { resolvePrescriptionBookingProfile: jest.fn() };
    const service = new PrescriptionService(
      repo,
      new DrugInteractionService(),
      undefined,
      doctorAccessService,
      scopeService,
    );
    return { db, repo, service };
  };

  afterEach(() => {
    process.env.NODE_ENV = originalEnv;
  });

  it('blocks retirement in production runtime', async () => {
    process.env.NODE_ENV = 'production';
    const { service } = makeRepoAndService();
    await expect(
      service.retireSyntheticTestPrescription(
        adminUserId,
        '0f380849-e5ee-4211-99ad-ffb5e3c363e8',
        'Retirement of obsolete PhaseC Web Self synthetic integration-test data; historical clinical provenance unavailable.',
        ['ADMIN'],
      ),
    ).rejects.toThrow(ForbiddenException);
  });

  it('rejects non-admin roles (never impersonates clinician)', async () => {
    process.env.NODE_ENV = 'test';
    const { service } = makeRepoAndService();
    await expect(
      service.retireSyntheticTestPrescription(
        'doctor-user',
        '0f380849-e5ee-4211-99ad-ffb5e3c363e8',
        'Retirement of obsolete PhaseC Web Self synthetic integration-test data; historical clinical provenance unavailable.',
        ['DOCTOR'],
      ),
    ).rejects.toThrow(ForbiddenException);
  });

  it('rejects records with clinical appointment or encounter associations', async () => {
    process.env.NODE_ENV = 'test';
    const { db, service } = makeRepoAndService();
    db.prescription.findUnique.mockResolvedValueOnce({
      id: 'rx-clinical',
      status: 'ACTIVE',
      appointmentId: 'apt-1',
      encounterId: 'enc-1',
      title: 'Prescription for PhaseC Web Self',
      diagnosis: 'PhaseC Web Self',
      _count: { refills: 0 },
      patientProfile: { firstName: 'PhaseThreeA Synthetic', user: { phone: '+16505557863' } },
    });
    await expect(
      service.retireSyntheticTestPrescription(
        adminUserId,
        'rx-clinical',
        'Retirement of obsolete PhaseC Web Self synthetic integration-test data; historical clinical provenance unavailable.',
        ['ADMIN'],
      ),
    ).rejects.toThrow(ForbiddenException);
  });

  it('rejects non-synthetic real clinical records even if unanchored', async () => {
    process.env.NODE_ENV = 'test';
    const { db, service } = makeRepoAndService();
    db.prescription.findUnique.mockResolvedValueOnce({
      id: 'rx-real',
      status: 'ACTIVE',
      appointmentId: null,
      encounterId: null,
      title: 'Hypertension Follow-up',
      diagnosis: 'Essential hypertension',
      _count: { refills: 0 },
      patientProfile: { firstName: 'Alice', user: { phone: '+14155551234' } },
    });
    await expect(
      service.retireSyntheticTestPrescription(
        adminUserId,
        'rx-real',
        'Retirement of obsolete PhaseC Web Self synthetic integration-test data; historical clinical provenance unavailable.',
        ['ADMIN'],
      ),
    ).rejects.toThrow(ForbiddenException);
  });

  it('requires documented reason of at least 10 characters', async () => {
    process.env.NODE_ENV = 'test';
    const { service } = makeRepoAndService();
    await expect(
      service.retireSyntheticTestPrescription(adminUserId, '0f380849-e5ee-4211-99ad-ffb5e3c363e8', 'short', ['ADMIN']),
    ).rejects.toThrow(BadRequestException);
  });

  it('auditably retires disposable synthetic record and writes AuditLog', async () => {
    process.env.NODE_ENV = 'test';
    const { db, service } = makeRepoAndService();
    const candidate = {
      id: '0f380849-e5ee-4211-99ad-ffb5e3c363e8',
      status: 'ACTIVE',
      isVerified: true,
      patientProfileId: patientId,
      familyMemberId: null,
      appointmentId: null,
      encounterId: null,
      title: 'Prescription for PhaseC Web Self',
      diagnosis: 'PhaseC Web Self',
      discontinueReason: null,
      _count: { refills: 0 },
      patientProfile: { firstName: 'PhaseThreeA', user: { phone: '+16505557863' } },
    };
    const updatedRow = {
      ...candidate,
      status: 'RETIRED_SYNTHETIC_TEST_DATA',
      discontinueReason:
        'Retirement of obsolete PhaseC Web Self synthetic integration-test data; historical clinical provenance unavailable.',
      updatedAt: new Date('2026-12-06T03:00:00.000Z'),
    };
    db.prescription.findUnique.mockResolvedValueOnce(candidate).mockResolvedValueOnce(candidate);
    db.prescription.update.mockResolvedValueOnce(updatedRow);

    const res = await service.retireSyntheticTestPrescription(
      adminUserId,
      candidate.id,
      updatedRow.discontinueReason,
      ['ADMIN'],
      '127.0.0.1',
    );

    expect(res.status).toBe('RETIRED_SYNTHETIC_TEST_DATA');
    expect(res.auditLogId).toBe('audit-1');
    expect(db.auditLog.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          userId: adminUserId,
          action: 'SYNTHETIC_TEST_DATA_RETIREMENT',
        }),
      }),
    );
  });

  it('queries only ACTIVE/VERIFIED current medications so retired synthetic rows are excluded while unverified ACTIVE rows still block', async () => {
    const { db, repo } = makeRepoAndService();
    db.prescription.findMany.mockResolvedValueOnce([
      {
        appointmentId: 'apt-valid',
        encounterId: 'enc-valid',
        encounter: { medicalRecord: { patientProfileId: patientId, familyMemberId: null, isDeleted: false } },
        items: [{ drugName: 'Cetirizine' }],
      },
    ]);
    db.appointment.findMany.mockResolvedValueOnce([{ id: 'apt-valid' }]);

    const clean = await repo.getSubjectScreeningData(patientId, null);
    expect(db.prescription.findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { patientProfileId: patientId, familyMemberId: null, status: { in: ['ACTIVE', 'VERIFIED'] } },
      }),
    );
    expect(clean.missingData).toEqual([]);
    expect(clean.currentMedicationNames).toEqual(['Cetirizine']);

    db.prescription.findMany.mockResolvedValueOnce([
      { appointmentId: null, encounterId: null, encounter: null, items: [{ drugName: 'Warfarin' }] },
    ]);
    const blocked = await repo.getSubjectScreeningData(patientId, null);
    expect(blocked.missingData).toContain('MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED');
  });
});
