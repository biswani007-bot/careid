import { ForbiddenException, Logger } from '@nestjs/common';
import { validate } from 'class-validator';
import { plainToInstance } from 'class-transformer';
import { UpdatePreferencesDto } from '../../patient/presentation/dto/update-preferences.dto';
import { ClinicalSubjectScopeService } from '../../../common/services/clinical-subject-scope.service';
import { FamilyService } from '../application/use-cases/family.service';
import { QrService } from '../../qr/application/use-cases/qr.service';
import { buildCanonicalQrPayload, hashQrToken, resolveQrRuntimeConfig } from '../../qr/infrastructure/security/qr-crypto.util';

describe('Task 10: Profile Visibility, QR Authorization & Family Permissions', () => {
  describe('Profile Visibility DTO & PUBLIC removal', () => {
    it('rejects PUBLIC visibility even from legacy mobile clients', async () => {
      const dto = plainToInstance(UpdatePreferencesDto, { profileVisibility: 'PUBLIC' });
      const errors = await validate(dto);
      expect(errors.length).toBeGreaterThan(0);
      expect(errors[0].property).toBe('profileVisibility');
    });

    it('accepts PRIVATE and CARE_TEAM visibilities', async () => {
      for (const vis of ['PRIVATE', 'CARE_TEAM']) {
        const dto = plainToInstance(UpdatePreferencesDto, { profileVisibility: vis });
        const errors = await validate(dto);
        expect(errors.length).toBe(0);
      }
    });
  });

  describe('QR Scan Authorization (Private vs Care Team)', () => {
    const buildQrService = (profileVisibility: string, hasGrant: boolean) => {
      const mockLogger: any = { log: jest.fn(), warn: jest.fn(), error: jest.fn(), debug: jest.fn() };
      const mockConfig: any = { get: jest.fn().mockReturnValue(undefined) };
      const rawToken = 'HumanTokenAbCdEfGhIjKlMnOpQrStUvWxYz';
      const tokenHash = hashQrToken(rawToken, resolveQrRuntimeConfig(mockConfig).pepper);
      const mockRepo: any = {
        findQrByTokenHash: jest.fn().mockResolvedValue({
          id: 'qr-1',
          entityType: 'PATIENT_IDENTITY',
          entityId: 'patient-prof-1',
          ownerId: 'patient-prof-1',
          status: 'ACTIVE',
          environment: 'LOCAL',
          signature: `sha256:${tokenHash}`,
          checksum: tokenHash,
          isDeleted: false,
          expiresAt: new Date(Date.now() + 86400_000),
          token: rawToken,
          tokenHash,
        }),
        findPatientIdentityProfileById: jest.fn().mockResolvedValue({
          id: 'patient-prof-1',
          userId: 'patient-user-1',
          patientNumber: 'PT-001',
          firstName: 'Alice',
          lastName: 'Patient',
          profileVisibility,
          qrSharingEnabled: true,
          user: { status: 'ACTIVE' },
        }),
        createScanLog: jest.fn().mockResolvedValue({}),
      };

      const mockDb: any = {
        user: {
          findUnique: jest.fn().mockResolvedValue({ id: 'doc-user-1', status: 'ACTIVE' }),
        },
        doctorProfile: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'doc-1',
            userId: 'doc-user-1',
            specialization: 'Cardiology',
            verificationStatus: 'VERIFIED',
            isActive: true,
            facilities: [
              {
                facilityId: 'fac-1',
                isActive: true,
                facility: { id: 'fac-1', verificationStatus: 'VERIFIED', isDeleted: false },
              },
            ],
          }),
        },
        familyMember: { findMany: jest.fn().mockResolvedValue([]) },
        securityConsentRecord: {
          findFirst: jest.fn().mockResolvedValue(
            hasGrant
              ? {
                  id: 'consent-1',
                  status: 'GRANTED',
                  accessLevel: 'FULL_RECORDS',
                  expiresAt: new Date(Date.now() + 86400_000),
                }
              : null,
          ),
        },
        consentRecord: { findFirst: jest.fn().mockResolvedValue(null) },
        appointment: { findFirst: jest.fn().mockResolvedValue(null) },
        patientReferral: { findFirst: jest.fn().mockResolvedValue(null) },
        recordShareGrant: { findFirst: jest.fn().mockResolvedValue(null) },
      };

      return { service: new QrService(mockRepo, mockLogger, mockConfig, mockDb), mockRepo };
    };

    it('denies Private patient QR scan for unrelated doctor without leaking PII', async () => {
      const { service } = buildQrService('PRIVATE', false);
      const res = await service.verifyQrPayload(
        { qrPayload: buildCanonicalQrPayload('HumanTokenAbCdEfGhIjKlMnOpQrStUvWxYz') } as any,
        'doc-user-1',
        ['DOCTOR'],
      );
      expect(res.isValid).toBe(false);
      expect(res.errorCode).toBe('CLINICAL_ACCESS_DENIED');
      expect(res.patient).toBeUndefined();
    });

    it('denies Care Team patient QR scan for unrelated/revoked doctor', async () => {
      const { service } = buildQrService('CARE_TEAM', false);
      const res = await service.verifyQrPayload(
        { qrPayload: buildCanonicalQrPayload('HumanTokenAbCdEfGhIjKlMnOpQrStUvWxYz') } as any,
        'doc-user-1',
        ['DOCTOR'],
      );
      expect(res.isValid).toBe(false);
      expect(res.errorCode).toBe('CLINICAL_ACCESS_DENIED');
      expect(res.patient).toBeUndefined();
    });

    it('allows Care Team patient QR scan for authorized doctor with active grant', async () => {
      const { service } = buildQrService('CARE_TEAM', true);
      const res = await service.verifyQrPayload(
        { qrPayload: buildCanonicalQrPayload('HumanTokenAbCdEfGhIjKlMnOpQrStUvWxYz') } as any,
        'doc-user-1',
        ['DOCTOR'],
      );
      expect(res.isValid).toBe(true);
      expect(res.clinicalAccess?.granted).toBe(true);
      expect(res.patient?.fullName).toBe('Alice Patient');
    });
  });

  describe('Family Member Category Permissions & Temporary Access', () => {
    it('allows active non-expired category and denies OFF, revoked, or expired permissions', async () => {
      const future = new Date(Date.now() + 86400_000);
      const past = new Date(Date.now() - 86400_000);

      const mockDb: any = {
        consentRecord: {
          findMany: jest.fn(({ where }) => {
            if (where.category === 'MEDICAL_RECORDS') {
              return Promise.resolve([{ isActive: true, expiresAt: future }]);
            }
            if (where.category === 'DENTAL_RECORDS') {
              return Promise.resolve([{ isActive: false, expiresAt: future }]);
            }
            if (where.category === 'VISION_RECORDS') {
              return Promise.resolve([{ isActive: true, expiresAt: past }]);
            }
            return Promise.resolve([]);
          }),
        },
      };

      const scope = new ClinicalSubjectScopeService(mockDb);
      await expect(scope.verifyFamilyMemberCategoryAccess('fm-1', 'MEDICAL_RECORDS')).resolves.toBeUndefined();
      await expect(scope.verifyFamilyMemberCategoryAccess('fm-1', 'DENTAL_RECORDS')).rejects.toThrow(
        ForbiddenException,
      );
      await expect(scope.verifyFamilyMemberCategoryAccess('fm-1', 'VISION_RECORDS')).rejects.toThrow(
        ForbiddenException,
      );
      await expect(scope.verifyFamilyMemberCategoryAccess('fm-1', 'EMERGENCY_ACCESS')).rejects.toThrow(
        ForbiddenException,
      );
    });

    it('acceptInvitation allows invitee and creates ConsentRecords only for enabled switches with expiry', async () => {
      const createdConsents: any[] = [];
      const mockRepo: any = {
        db: {
          user: {
            findUnique: jest.fn().mockResolvedValue({ phone: '+15550009999' }),
          },
        },
        findInvitationById: jest.fn().mockResolvedValue({
          id: 'inv-1',
          patientProfileId: 'pat-owner-1',
          inviteePhone: '+15550009999',
          inviteeName: 'Sam Family',
          relationship: 'Sibling',
          relationshipType: 'SIBLING',
          status: 'PENDING',
          permissions: {
            medicalRecords: true,
            dentalRecords: false,
            visionRecords: true,
            emergencyContact: false,
            temporaryAccess: true,
          },
          temporaryDurationDays: 90,
        }),
        findProfileByUserId: jest.fn().mockResolvedValue({ id: 'invitee-prof-1' }),
        updateInvitation: jest.fn().mockResolvedValue({}),
        createFamilyMember: jest.fn().mockResolvedValue({ id: 'fm-new-1' }),
        createConsentRecord: jest.fn().mockImplementation((_p, _fm, data) => {
          const row = { id: `c-${createdConsents.length + 1}`, ...data };
          createdConsents.push(row);
          return Promise.resolve(row);
        }),
        createConsentHistory: jest.fn().mockResolvedValue({}),
      };

      const familyService = new FamilyService(mockRepo);
      const res = await familyService.acceptInvitation('invitee-user-1', 'inv-1');
      expect(res.memberId).toBe('fm-new-1');
      expect(createdConsents.map((c) => c.category)).toEqual(['MEDICAL_RECORDS', 'VISION_RECORDS']);
      expect(createdConsents[0].expiresAt).toBeInstanceOf(Date);
    });
  });
});
