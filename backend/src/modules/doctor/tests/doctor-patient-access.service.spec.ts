import { ForbiddenException } from '@nestjs/common';
import { DoctorPatientAccessService } from '../application/services/doctor-patient-access.service';
import { DoctorRepository } from '../infrastructure/database/doctor.repository';
import { ClinicalSubjectScopeService } from '@common/services/clinical-subject-scope.service';

describe('DoctorPatientAccessService — F4 Consent, Grant Scoping & Revocation', () => {
  let service: DoctorPatientAccessService;
  let repository: DoctorRepository;
  let mockDb: any;

  const doctorProfile = {
    id: 'doc-1',
    userId: 'user-doc-1',
    fullName: 'Dr. Alice',
    clinicalPracticeType: 'HUMAN_HEALTHCARE',
    verificationStatus: 'VERIFIED',
  };

  const patientProfile = {
    id: 'pat-1',
    userId: 'user-pat-1',
  };

  beforeEach(() => {
    mockDb = {
      doctorProfile: {
        findUnique: jest.fn().mockResolvedValue(doctorProfile),
      },
      doctorFacility: {
        findMany: jest.fn().mockResolvedValue([{ facilityId: 'fac-1' }]),
      },
      patientProfile: {
        findFirst: jest.fn().mockResolvedValue(patientProfile),
        findUnique: jest.fn().mockResolvedValue(patientProfile),
      },
      securityConsentRecord: {
        findFirst: jest.fn().mockResolvedValue(null),
      },
      patientReferral: {
        findFirst: jest.fn().mockResolvedValue(null),
      },
      recordShareGrant: {
        findMany: jest.fn().mockResolvedValue([]),
      },
      appointment: {
        findFirst: jest.fn().mockResolvedValue(null),
      },
      medicalRecord: {
        findMany: jest.fn().mockResolvedValue([]),
      },
      securityPlatformAuditLog: {
        create: jest.fn().mockResolvedValue({}),
      },
    };

    repository = new DoctorRepository(mockDb);
    service = new DoctorPatientAccessService(repository, mockDb);
  });

  it('denies EHR vault access on unconsented SCHEDULED appointment', async () => {
    mockDb.appointment.findFirst.mockResolvedValue({ id: 'appt-1', status: 'SCHEDULED' });

    await expect(
      service.verifyAccess('user-doc-1', 'pat-1', ['DOCTOR']),
    ).rejects.toThrow(ForbiddenException);

    const vault = await service.getAuthorizedVaultRecordsForAppointment(
      'user-doc-1',
      'pat-1',
      ['DOCTOR'],
      { appointmentStatus: 'SCHEDULED' },
    );
    expect(vault).toEqual({ authorized: false, sharedCount: 0, records: [] });
  });

  it('allows clinical relationship on active appointment, but never on NO_SHOW/CANCELLED', async () => {
    mockDb.appointment.findFirst.mockResolvedValueOnce({ id: 'appt-1', status: 'CONFIRMED' });
    const ok = await service.verifyClinicalRelationship('user-doc-1', 'pat-1', ['DOCTOR']);
    expect(ok.isAuthorized).toBe(true);
    expect(ok.authSource).toBe('APPOINTMENT');

    expect(mockDb.appointment.findFirst).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          status: { in: ['SCHEDULED', 'CONFIRMED', 'IN_PROGRESS', 'COMPLETED', 'RESCHEDULED'] },
        }),
      }),
    );

    const vaultNoShow = await service.getAuthorizedVaultRecordsForAppointment(
      'user-doc-1',
      'pat-1',
      ['DOCTOR'],
      { appointmentStatus: 'NO_SHOW' },
    );
    expect(vaultNoShow).toEqual({ authorized: false, sharedCount: 0, records: [] });
  });

  it('immediately revokes vault access when SecurityConsentRecord is WITHDRAWN', async () => {
    mockDb.securityConsentRecord.findFirst.mockResolvedValueOnce({
      id: 'consent-1',
      status: 'GRANTED',
      withdrawnAt: null,
    });
    mockDb.medicalRecord.findMany.mockResolvedValueOnce([
      {
        id: 'rec-1',
        title: 'Lab Panel',
        chiefComplaint: 'Fatigue',
        clinicalNotes: null,
        createdAt: new Date('2026-11-01T00:00:00Z'),
        encounters: [],
        _count: { attachments: 1 },
      },
    ]);

    const beforeWithdraw = await service.getAuthorizedVaultRecordsForAppointment(
      'user-doc-1',
      'pat-1',
      ['DOCTOR'],
      { appointmentStatus: 'SCHEDULED' },
    );
    expect(beforeWithdraw.authorized).toBe(true);
    expect(beforeWithdraw.sharedCount).toBe(1);

    // Consent withdrawn -> findFirst with { status: 'GRANTED', withdrawnAt: null } returns null
    mockDb.securityConsentRecord.findFirst.mockResolvedValue(null);
    mockDb.appointment.findFirst.mockResolvedValue({ id: 'appt-1', status: 'SCHEDULED' });

    const afterWithdraw = await service.getAuthorizedVaultRecordsForAppointment(
      'user-doc-1',
      'pat-1',
      ['DOCTOR'],
      { appointmentStatus: 'SCHEDULED' },
    );
    expect(afterWithdraw).toEqual({ authorized: false, sharedCount: 0, records: [] });

    await expect(
      service.verifyAccess('user-doc-1', 'pat-1', ['DOCTOR'], { recordId: 'rec-1' }),
    ).rejects.toThrow(ForbiddenException);
  });

  it('scopes vault access strictly to active RecordShareGrant and blocks immediately upon revocation', async () => {
    mockDb.recordShareGrant.findMany.mockResolvedValue([
      { medicalRecordId: 'rec-granted-1' },
    ]);
    mockDb.medicalRecord.findMany.mockResolvedValueOnce([
      {
        id: 'rec-granted-1',
        title: 'MRI Lumbar',
        chiefComplaint: 'Back pain',
        clinicalNotes: null,
        createdAt: new Date('2026-11-10T00:00:00Z'),
        encounters: [{ encounterType: 'IMAGING', encounterDate: new Date('2026-11-10T00:00:00Z') }],
        _count: { attachments: 2 },
      },
    ]);

    const allowed = await service.verifyAccess('user-doc-1', 'pat-1', ['DOCTOR'], {
      recordId: 'rec-granted-1',
    });
    expect(allowed.isAuthorized).toBe(true);
    expect(allowed.authSource).toBe('SHARE_GRANT');

    await expect(
      service.verifyAccess('user-doc-1', 'pat-1', ['DOCTOR'], { recordId: 'rec-unshared-2' }),
    ).rejects.toThrow(ForbiddenException);

    const vault = await service.getAuthorizedVaultRecordsForAppointment(
      'user-doc-1',
      'pat-1',
      ['DOCTOR'],
      { appointmentStatus: 'CONFIRMED' },
    );
    expect(vault.sharedCount).toBe(1);
    expect(vault.records[0].id).toBe('rec-granted-1');

    // Revoke grant
    mockDb.recordShareGrant.findMany.mockResolvedValue([]);
    const afterRevoke = await service.getAuthorizedVaultRecordsForAppointment(
      'user-doc-1',
      'pat-1',
      ['DOCTOR'],
      { appointmentStatus: 'CONFIRMED' },
    );
    expect(afterRevoke).toEqual({ authorized: false, sharedCount: 0, records: [] });
  });

  it('prevents cross-subject consent escalation when only FM_A is shared via FAMILY_MEMBER_SHARE', async () => {
    const fmA = '11111111-1111-4111-8111-111111111111';
    const fmB = '22222222-2222-4222-8222-222222222222';
    const fmASecGrant = {
      id: 'sec-fm-a',
      patientId: 'pat-1',
      consentType: 'DATA_SHARING',
      status: 'GRANTED',
      withdrawnAt: null,
      authorizedDoctorId: 'doc-1',
      purpose: `FAMILY_MEMBER_SHARE:${fmA}`,
      evidenceReference: fmA,
    };

    const matchesCond = (row: any, cond: any): boolean => {
      if (!cond) return true;
      if (cond.purpose !== undefined) {
        if (cond.purpose === null) return row.purpose == null;
        if (typeof cond.purpose === 'string') return row.purpose === cond.purpose;
        if (cond.purpose.startsWith) return String(row.purpose || '').startsWith(cond.purpose.startsWith);
      }
      if (cond.evidenceReference !== undefined) {
        if (cond.evidenceReference === null) return row.evidenceReference == null;
        if (typeof cond.evidenceReference === 'string') return row.evidenceReference === cond.evidenceReference;
        if (Array.isArray(cond.evidenceReference.notIn)) {
          return row.evidenceReference != null && !cond.evidenceReference.notIn.includes(row.evidenceReference);
        }
      }
      if (cond.NOT) return !matchesCond(row, cond.NOT);
      if (cond.AND) return cond.AND.every((c: any) => matchesCond(row, c));
      if (cond.OR) return cond.OR.some((c: any) => matchesCond(row, c));
      return true;
    };

    mockDb.familyMember = {
      findMany: jest.fn().mockResolvedValue([{ id: fmA }, { id: fmB }]),
      findUnique: jest.fn().mockImplementation(async ({ where }: any) => {
        if (where.id === fmA) return { id: fmA, patientProfileId: 'pat-1', fullName: 'Alpha', status: 'ACTIVE', archivedAt: null };
        if (where.id === fmB) return { id: fmB, patientProfileId: 'pat-1', fullName: 'Beta', status: 'ACTIVE', archivedAt: null };
        return null;
      }),
    };
    mockDb.consentRecord = {
      findFirst: jest.fn().mockImplementation(async ({ where }: any) => {
        if (where.familyMemberId === fmA || where.familyMemberId === fmB) return { id: `cr-${where.familyMemberId}` };
        return null;
      }),
    };
    mockDb.securityConsentRecord.findFirst.mockImplementation(async ({ where }: any) =>
      matchesCond(fmASecGrant, where) ? fmASecGrant : null,
    );

    const scopeService = new ClinicalSubjectScopeService(mockDb);
    const scopedAccessService = new DoctorPatientAccessService(repository, mockDb, scopeService);

    const ok = await scopedAccessService.verifyAccess('user-doc-1', 'pat-1', ['DOCTOR'], {
      familyMemberId: fmA,
    });
    expect(ok.isAuthorized).toBe(true);

    await expect(
      scopedAccessService.verifyAccess('user-doc-1', 'pat-1', ['DOCTOR'], { familyMemberId: null }),
    ).rejects.toThrow(ForbiddenException);

    await expect(
      scopedAccessService.verifyAccess('user-doc-1', 'pat-1', ['DOCTOR'], { familyMemberId: undefined }),
    ).rejects.toThrow(ForbiddenException);

    await expect(
      scopedAccessService.verifyAccess('user-doc-1', 'pat-1', ['DOCTOR'], { familyMemberId: fmB }),
    ).rejects.toThrow(ForbiddenException);
  });
});
