import { BadRequestException, ForbiddenException, NotFoundException } from '@nestjs/common';
import { ClinicalSubjectScopeService } from '../clinical-subject-scope.service';

describe('ClinicalSubjectScopeService — Subject Isolation & Consent Scoping', () => {
  let service: ClinicalSubjectScopeService;
  let mockDb: any;

  const fmAId = '11111111-1111-4111-8111-111111111111';
  const fmBId = '22222222-2222-4222-8222-222222222222';
  const foreignFmId = '33333333-3333-4333-8333-333333333333';
  const archivedFmId = '44444444-4444-4444-8444-444444444444';

  beforeEach(() => {
    mockDb = {
      patientProfile: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'pat-1',
          userId: 'user-pat-1',
          firstName: 'Main',
          lastName: 'Patient',
        }),
      },
      doctorProfile: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'doc-2',
          userId: 'user-doc-2',
          facilities: [{ facilityId: 'fac-1' }],
        }),
      },
      familyMember: {
        findMany: jest.fn().mockResolvedValue([{ id: fmAId }, { id: fmBId }]),
        findUnique: jest.fn(),
      },
      appointment: {
        findFirst: jest.fn().mockResolvedValue(null),
      },
      consentRecord: {
        findFirst: jest.fn().mockResolvedValue(null),
      },
      securityConsentRecord: {
        findFirst: jest.fn().mockResolvedValue(null),
      },
      patientReferral: {
        findFirst: jest.fn().mockResolvedValue(null),
      },
      recordShareGrant: {
        findFirst: jest.fn().mockResolvedValue(null),
      },
    };

    service = new ClinicalSubjectScopeService(mockDb);
  });

  describe('resolveSubjectScope', () => {
    it('rejects SELF with familyMemberId, FAMILY_MEMBER without familyMemberId, foreign, and archived members', async () => {
      await expect(
        service.resolveSubjectScope('pat-1', { recipientType: 'SELF', familyMemberId: fmAId }),
      ).rejects.toThrow(BadRequestException);

      await expect(
        service.resolveSubjectScope('pat-1', { recipientType: 'FAMILY_MEMBER' }),
      ).rejects.toThrow(BadRequestException);

      mockDb.familyMember.findUnique.mockResolvedValueOnce({
        id: foreignFmId,
        patientProfileId: 'other-pat',
        status: 'ACTIVE',
        archivedAt: null,
      });
      await expect(
        service.resolveSubjectScope('pat-1', { familyMemberId: foreignFmId }),
      ).rejects.toThrow(ForbiddenException);

      mockDb.familyMember.findUnique.mockResolvedValueOnce({
        id: archivedFmId,
        patientProfileId: 'pat-1',
        status: 'ARCHIVED',
        archivedAt: new Date(),
      });
      await expect(
        service.resolveSubjectScope('pat-1', { familyMemberId: archivedFmId }),
      ).rejects.toThrow(NotFoundException);

      mockDb.familyMember.findUnique.mockResolvedValueOnce(null);
      await expect(
        service.resolveSubjectScope('pat-1', { familyMemberId: 'not-a-uuid' }),
      ).rejects.toThrow(NotFoundException);
    });
  });

  describe('resolvePrescriptionContext', () => {
    const appointmentId = '55555555-5555-4555-8555-555555555555';
    const encounterId = '66666666-6666-4666-8666-666666666666';
    it('rejects appointment or encounter assigned to another clinician', async () => {
      mockDb.appointment.findUnique = jest.fn().mockResolvedValue({ patientProfileId: 'pat-1', doctorProfileId: 'doctor-other', familyMemberId: fmAId, recipientType: 'FAMILY_MEMBER', status: 'IN_PROGRESS', isDeleted: false });
      await expect(service.resolvePrescriptionContext('pat-1', appointmentId, undefined, 'doctor-current')).rejects.toThrow(ForbiddenException);
      mockDb.medicalEncounter = { findUnique: jest.fn().mockResolvedValue({ appointmentId, doctorProfileId: 'doctor-other', medicalRecord: { patientProfileId: 'pat-1', familyMemberId: fmAId, isDeleted: false } }) };
      await expect(service.resolvePrescriptionContext('pat-1', appointmentId, encounterId, 'doctor-current')).rejects.toThrow(ForbiddenException);
    });
    it.each([null, fmAId, fmBId])('resolves consistent appointment and encounter scope %s', async (familyMemberId) => {
      mockDb.appointment.findUnique = jest.fn().mockResolvedValue({ id: appointmentId, patientProfileId: 'pat-1', familyMemberId, recipientType: familyMemberId ? 'FAMILY_MEMBER' : 'SELF', status: 'IN_PROGRESS', isDeleted: false });
      mockDb.medicalEncounter = { findUnique: jest.fn().mockResolvedValue({ appointmentId, medicalRecord: { patientProfileId: 'pat-1', familyMemberId, isDeleted: false } }) };
      await expect(service.resolvePrescriptionContext('pat-1', undefined, encounterId)).resolves.toEqual({ familyMemberId, appointmentId });
    });
    it('rejects conflicting encounter scope and foreign encounter', async () => {
      mockDb.appointment.findUnique = jest.fn().mockResolvedValue({ patientProfileId: 'pat-1', familyMemberId: fmAId, recipientType: 'FAMILY_MEMBER', status: 'IN_PROGRESS', isDeleted: false });
      mockDb.medicalEncounter = { findUnique: jest.fn().mockResolvedValue({ appointmentId, medicalRecord: { patientProfileId: 'pat-1', familyMemberId: fmBId, isDeleted: false } }) };
      await expect(service.resolvePrescriptionContext('pat-1', appointmentId, encounterId)).rejects.toThrow(BadRequestException);
      mockDb.medicalEncounter.findUnique.mockResolvedValue({ appointmentId, medicalRecord: { patientProfileId: 'other', familyMemberId: fmAId, isDeleted: false } });
      await expect(service.resolvePrescriptionContext('pat-1', appointmentId, encounterId)).rejects.toThrow(ForbiddenException);
    });
  });

  describe('verifySubjectConsentForClinician — Bug #1 Cross-Subject share-doctor Isolation', () => {
    it('allows FM_A when FM_A was shared with Dr. 2, but denies SELF and FM_B (even when FM_B has active ConsentRecord)', async () => {
      const fmASecGrant = {
        id: 'sec-fm-a',
        patientId: 'pat-1',
        consentType: 'DATA_SHARING',
        status: 'GRANTED',
        authorizedDoctorId: 'doc-2',
        purpose: `FAMILY_MEMBER_SHARE:${fmAId}`,
        evidenceReference: fmAId,
      };

      const matchesCondition = (row: any, cond: any): boolean => {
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
        if (cond.NOT) {
          return !matchesCondition(row, cond.NOT);
        }
        if (cond.AND) {
          return cond.AND.every((c: any) => matchesCondition(row, c));
        }
        if (cond.OR) {
          return cond.OR.some((c: any) => matchesCondition(row, c));
        }
        return true;
      };

      mockDb.consentRecord.findFirst.mockImplementation(async ({ where }: any) => {
        if (where.familyMemberId === fmAId || where.familyMemberId === fmBId) {
          return { id: `cr-${where.familyMemberId}` };
        }
        return null;
      });

      mockDb.securityConsentRecord.findFirst.mockImplementation(async ({ where }: any) => {
        return matchesCondition(fmASecGrant, where) ? fmASecGrant : null;
      });

      await expect(
        service.verifySubjectConsentForClinician('user-doc-2', 'pat-1', ['DOCTOR'], fmAId),
      ).resolves.toBeUndefined();

      await expect(
        service.verifySubjectConsentForClinician('user-doc-2', 'pat-1', ['DOCTOR'], null),
      ).rejects.toThrow(ForbiddenException);

      await expect(
        service.verifySubjectConsentForClinician('user-doc-2', 'pat-1', ['DOCTOR'], fmBId),
      ).rejects.toThrow(ForbiddenException);
    });

    it('still allows account-wide DOCTOR_INITIATED_CLINICAL_REGISTRATION consent on SELF', async () => {
      mockDb.securityConsentRecord.findFirst.mockResolvedValue({
        id: 'sec-walkin',
        purpose: 'DOCTOR_INITIATED_CLINICAL_REGISTRATION',
        evidenceReference: 'IN_PERSON_WALK_IN_VERBAL_CONSENT',
      });

      await expect(
        service.verifySubjectConsentForClinician('user-doc-2', 'pat-1', ['DOCTOR'], null),
      ).resolves.toBeUndefined();
    });
  });
});
