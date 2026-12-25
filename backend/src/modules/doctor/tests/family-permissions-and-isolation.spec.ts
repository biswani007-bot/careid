import { ForbiddenException } from '@nestjs/common';
import { ClinicalSubjectScopeService } from '../../../common/services/clinical-subject-scope.service';
import { DoctorService } from '../application/use-cases/doctor.service';
import { DentalService } from '../../../modules/dental/dental.service';
import { VisionService } from '../../../modules/vision/vision.service';
import { MedicalRecordService } from '../../../modules/medical-record/application/use-cases/medical-record.service';
import { FamilyController } from '../../../modules/family/presentation/controllers/family.controller';
import { FamilyRepository } from '../../../modules/family/infrastructure/database/family.repository';

describe('Family Member Permissions & Doctor Patient Isolation', () => {
  describe('ClinicalSubjectScopeService category helpers', () => {
    it('returns only active, non-expired consent categories', async () => {
      const future = new Date(Date.now() + 86400_000);
      const past = new Date(Date.now() - 86400_000);
      const db: any = {
        consentRecord: {
          findMany: jest.fn().mockResolvedValue([
            { category: 'MEDICAL_RECORDS', isActive: true, expiresAt: null },
            { category: 'DENTAL_RECORDS', isActive: true, expiresAt: future },
            { category: 'VISION_RECORDS', isActive: true, expiresAt: past },
            { category: 'EMERGENCY_ACCESS', isActive: false, expiresAt: null },
          ]),
        },
      };
      const svc = new ClinicalSubjectScopeService(db);
      const active = await svc.getActiveFamilyMemberCategories('fm-1');
      expect(active.has('MEDICAL_RECORDS')).toBe(true);
      expect(active.has('DENTAL_RECORDS')).toBe(true);
      expect(active.has('VISION_RECORDS')).toBe(false);
      expect(active.has('EMERGENCY_ACCESS')).toBe(false);
    });

    it('maps record categories to the governing ConsentCategory', () => {
      const svc = new ClinicalSubjectScopeService({} as any);
      expect(svc.mapRecordCategoryToConsentCategory('DENTAL')).toBe('DENTAL_RECORDS');
      expect(svc.mapRecordCategoryToConsentCategory('DENTAL_XRAY')).toBe('DENTAL_RECORDS');
      expect(svc.mapRecordCategoryToConsentCategory('VISION')).toBe('VISION_RECORDS');
      expect(svc.mapRecordCategoryToConsentCategory('OPTICAL_RX')).toBe('VISION_RECORDS');
      expect(svc.mapRecordCategoryToConsentCategory('GENERAL_MEDICAL')).toBe('MEDICAL_RECORDS');
      expect(svc.mapRecordCategoryToConsentCategory('LAB_REPORT')).toBe('MEDICAL_RECORDS');
      expect(svc.mapRecordCategoryToConsentCategory(null)).toBe('MEDICAL_RECORDS');
    });
  });

  describe('DoctorService — PENDING doctor isolation', () => {
    it('returns zero patients for newly registered PENDING doctors without querying facility records', async () => {
      const repo: any = {
        findProfileByUserId: jest.fn().mockResolvedValue({
          id: 'doc-pending-1',
          userId: 'user-doc-pending-1',
          verificationStatus: 'PENDING',
          primarySpecialization: 'Cardiology',
          clinicalPracticeType: 'HUMAN_HEALTHCARE',
        }),
        getDoctorActiveFacilityIds: jest.fn(),
        findAuthorizedPatients: jest.fn(),
      };
      const mockLogger: any = { log: jest.fn(), warn: jest.fn(), error: jest.fn(), debug: jest.fn() };
      const service = new DoctorService(repo, {} as any, mockLogger);
      const res = await service.getAuthorizedPatients('user-doc-pending-1', { page: 1, limit: 20 });
      expect(res.data).toEqual([]);
      expect((res.meta as any).totalItems ?? (res.meta as any).total).toBe(0);
      expect(repo.getDoctorActiveFacilityIds).not.toHaveBeenCalled();
      expect(repo.findAuthorizedPatients).not.toHaveBeenCalled();
    });

    it('queries findAuthorizedPatients normally for VERIFIED doctors', async () => {
      const repo: any = {
        findProfileByUserId: jest.fn().mockResolvedValue({
          id: 'doc-verified-1',
          userId: 'user-doc-verified-1',
          verificationStatus: 'VERIFIED',
          primarySpecialization: 'Cardiology',
          clinicalPracticeType: 'HUMAN_HEALTHCARE',
        }),
        getDoctorActiveFacilityIds: jest.fn().mockResolvedValue(['fac-1']),
        findAuthorizedPatients: jest.fn().mockResolvedValue({ items: [], total: 0 }),
        db: { appointment: { findMany: jest.fn().mockResolvedValue([]) } },
      };
      const mockLogger: any = { log: jest.fn(), warn: jest.fn(), error: jest.fn(), debug: jest.fn() };
      const service = new DoctorService(repo, {} as any, mockLogger);
      const res = await service.getAuthorizedPatients('user-doc-verified-1', { page: 1, limit: 20 });
      expect(repo.findAuthorizedPatients).toHaveBeenCalledWith(
        'doc-verified-1',
        'user-doc-verified-1',
        ['fac-1'],
        { page: 1, limit: 20 },
      );
      expect(res.data).toEqual([]);
    });
  });

  describe('DoctorService — Family Member category permissions enforcement', () => {
    function buildDoctorService(activeCategories: string[]) {
      const db: any = {
        familyMember: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'fm-1',
            patientProfileId: 'pat-1',
            fullName: 'Riya Sharma',
            relationship: 'DAUGHTER',
            phone: '+15551234567',
            status: 'ACTIVE',
            archivedAt: null,
            patientProfile: { firstName: 'Aarav', lastName: 'Sharma', user: { email: 'a@example.com' } },
          }),
        },
        medicalRecord: {
          findMany: jest.fn().mockResolvedValue([
            { id: 'rec-med', category: 'GENERAL_MEDICAL', title: 'Blood Test', createdAt: new Date(), attachments: [], encounters: [], diagnoses: [] },
            { id: 'rec-den', category: 'DENTAL', title: 'Dental X-Ray', createdAt: new Date(), attachments: [], encounters: [], diagnoses: [] },
          ]),
        },
        prescription: { findMany: jest.fn().mockResolvedValue([{ id: 'rx-1', items: [] }]) },
        medicalReport: { findMany: jest.fn().mockResolvedValue([{ id: 'rep-1' }]) },
        laboratoryReport: { findMany: jest.fn().mockResolvedValue([{ id: 'lab-1' }]) },
        dentalRecord: { findMany: jest.fn().mockResolvedValue([{ id: 'den-1' }]) },
        visionRecord: { findMany: jest.fn().mockResolvedValue([{ id: 'vis-1' }]) },
        vitalSign: { findMany: jest.fn().mockResolvedValue([{ id: 'vit-1' }]) },
        consentRecord: {
          findMany: jest.fn().mockImplementation(async ({ where }: any) => {
            const cats = where?.category ? [where.category] : activeCategories;
            return cats
              .filter((c: string) => activeCategories.includes(c))
              .map((c: string) => ({ category: c, isActive: true, expiresAt: null }));
          }),
        },
      };
      const repo: any = {
        db,
        findProfileByUserId: jest.fn().mockResolvedValue({
          id: 'doc-1',
          userId: 'user-doc-1',
          fullName: 'Dr. Test',
          verificationStatus: 'VERIFIED',
          clinicalPracticeType: 'HUMAN_HEALTHCARE',
        }),
        createSecurityAuditLog: jest.fn(),
      };
      const scopeService = new ClinicalSubjectScopeService(db);
      jest.spyOn(scopeService, 'verifySubjectConsentForClinician').mockResolvedValue(undefined as any);
      const accessService: any = { verifyAccess: jest.fn().mockResolvedValue(undefined) };
      const mockLogger: any = { log: jest.fn(), warn: jest.fn(), error: jest.fn(), debug: jest.fn() };
      const service = new DoctorService(repo, {} as any, mockLogger, accessService, scopeService);
      return { service, db };
    }

    it('getFamilyMemberClinicalProfile exposes ONLY permitted categories and redacts emergency phone when OFF', async () => {
      const { service } = buildDoctorService(['DENTAL_RECORDS']);
      const res = await service.getFamilyMemberClinicalProfile('user-doc-1', 'fm-1');
      expect(res.data.dentalRecords).toHaveLength(1);
      expect(res.data.medicalRecords.map((r: any) => r.id)).toEqual(['rec-den']);
      expect(res.data.prescriptions).toEqual([]);
      expect(res.data.medicalReports).toEqual([]);
      expect(res.data.laboratoryReports).toEqual([]);
      expect(res.data.visionRecords).toEqual([]);
      expect(res.data.phone).toBeNull();
    });

    it('getFamilyMemberClinicalProfile includes phone when EMERGENCY_ACCESS is ON', async () => {
      const { service } = buildDoctorService(['EMERGENCY_ACCESS']);
      const res = await service.getFamilyMemberClinicalProfile('user-doc-1', 'fm-1');
      expect(res.data.phone).toBe('+15551234567');
      expect(res.data.medicalRecords).toEqual([]);
      expect(res.data.dentalRecords).toEqual([]);
      expect(res.data.visionRecords).toEqual([]);
    });

    it('getFamilyMemberMedicalRecords filters out disallowed record categories', async () => {
      const { service } = buildDoctorService(['DENTAL_RECORDS']);
      const res = await service.getFamilyMemberMedicalRecords('user-doc-1', 'fm-1', { page: 1, limit: 20 });
      expect(res.data.map((r: any) => r.id)).toEqual(['rec-den']);
      expect(res.meta.total).toBe(1);
    });

    it('denies vitals and prescriptions when MEDICAL_RECORDS is OFF', async () => {
      const { service } = buildDoctorService(['DENTAL_RECORDS']);
      await expect(service.getFamilyMemberVitals('user-doc-1', 'fm-1')).rejects.toThrow(ForbiddenException);
      await expect(service.getFamilyMemberPrescriptions('user-doc-1', 'fm-1')).rejects.toThrow(ForbiddenException);
    });
  });

  describe('FamilyController & FamilyRepository security hardening', () => {
    it('enforces @Roles(ADMIN, SUPER_ADMIN) on GET /family/admin/patient/:id', () => {
      const roles = Reflect.getMetadata('roles', FamilyController.prototype.getAdminPatientFamily);
      expect(roles).toEqual(['ADMIN', 'SUPER_ADMIN']);
    });

    it('revokeMemberDoctorGrant deactivates DOCTOR_ACCESS ConsentRecord when no active grants remain', async () => {
      const db: any = {
        securityConsentRecord: {
          findFirst: jest.fn().mockResolvedValue({
            id: 'grant-1',
            patientId: 'pat-1',
            evidenceReference: 'fm-1',
            authorizedDoctorId: 'doc-1',
          }),
          update: jest.fn().mockResolvedValue({ id: 'grant-1', authorizedDoctorId: 'doc-1' }),
          count: jest.fn().mockResolvedValue(0),
        },
        recordShareGrant: { updateMany: jest.fn().mockResolvedValue({ count: 1 }) },
        consentRecord: { updateMany: jest.fn().mockResolvedValue({ count: 1 }) },
      };
      const repo = new FamilyRepository(db);
      await repo.revokeMemberDoctorGrant('pat-1', 'fm-1', 'grant-1');
      expect(db.consentRecord.updateMany).toHaveBeenCalledWith(
        expect.objectContaining({
          where: expect.objectContaining({
            patientProfileId: 'pat-1',
            familyMemberId: 'fm-1',
            category: 'DOCTOR_ACCESS',
            isActive: true,
          }),
          data: expect.objectContaining({ isActive: false }),
        }),
      );
    });
  });

  describe('Pre-deployment Gate — Attachments, Downloads, Dental, Vision & Unrelated Patient Blocks', () => {
    function makeDeniedScopeService() {
      const db: any = {
        consentRecord: {
          findMany: jest.fn().mockResolvedValue([]), // Permission OFF
        },
      };
      return new ClinicalSubjectScopeService(db);
    }

    it('blocks VERIFIED doctor from reading family member dental records & detail when DENTAL_RECORDS is OFF', async () => {
      const repo: any = {
        findPatientProfile: jest.fn().mockResolvedValue({ id: 'pat-1', userId: 'user-pat-1' }),
        findByPatient: jest.fn().mockResolvedValue([{ id: 'den-1' }]),
        findById: jest.fn().mockResolvedValue({ id: 'den-1', patientProfileId: 'pat-1', familyMemberId: 'fm-1' }),
      };
      const svc = new DentalService(repo, undefined as any, makeDeniedScopeService());
      jest.spyOn(svc as any, 'resolveSubject').mockResolvedValue({ familyMemberId: 'fm-1', recipientType: 'FAMILY_MEMBER' });
      jest.spyOn(svc as any, 'verifyClinicalPatientAccess').mockResolvedValue(undefined);

      await expect(
        svc.getPatientDentalRecords('pat-1', 'user-doc-1', ['DOCTOR'], false, { familyMemberId: 'fm-1' }),
      ).rejects.toThrow(ForbiddenException);
      await expect(
        svc.getById('den-1', 'user-doc-1', ['DOCTOR']),
      ).rejects.toThrow(ForbiddenException);
    });

    it('blocks VERIFIED doctor from reading family member vision records & detail when VISION_RECORDS is OFF', async () => {
      const repo: any = {
        findPatientProfile: jest.fn().mockResolvedValue({ id: 'pat-1', userId: 'user-pat-1' }),
        findByPatient: jest.fn().mockResolvedValue([{ id: 'vis-1' }]),
        findById: jest.fn().mockResolvedValue({ id: 'vis-1', patientProfileId: 'pat-1', familyMemberId: 'fm-1' }),
      };
      const svc = new VisionService(repo, undefined as any, makeDeniedScopeService());
      jest.spyOn(svc as any, 'resolveSubject').mockResolvedValue({ familyMemberId: 'fm-1', recipientType: 'FAMILY_MEMBER' });
      jest.spyOn(svc as any, 'verifyClinicalPatientAccess').mockResolvedValue(undefined);

      await expect(
        svc.getPatientVisionRecords('pat-1', 'user-doc-1', ['DOCTOR'], false, { familyMemberId: 'fm-1' }),
      ).rejects.toThrow(ForbiddenException);
      await expect(
        svc.getById('vis-1', 'user-doc-1', ['DOCTOR']),
      ).rejects.toThrow(ForbiddenException);
    });

    it('blocks VERIFIED doctor from reading family member record detail, attachments, and download URL when permission is OFF', async () => {
      const sampleRecord: any = {
        id: '11111111-1111-4111-8111-111111111111',
        patientProfileId: 'pat-1',
        familyMemberId: 'fm-1',
        category: 'GENERAL_MEDICAL',
        recordType: 'LAB_REPORT',
        title: 'Lab',
        attachments: [],
      };
      const sampleAttachment: any = {
        id: '22222222-2222-4222-8222-222222222222',
        medicalRecordId: sampleRecord.id,
        patientProfileId: 'pat-1',
        familyMemberId: 'fm-1',
        category: 'LAB_REPORT',
        virusScanStatus: 'CLEAN',
        storageKey: 'records/test.pdf',
      };
      const repo: any = {
        findRecordById: jest.fn().mockResolvedValue(sampleRecord),
        findAttachmentsByRecord: jest.fn().mockResolvedValue([sampleAttachment]),
        findAttachmentById: jest.fn().mockResolvedValue(sampleAttachment),
        verifyDoctorAccessToPatient: jest.fn().mockResolvedValue(true),
      };
      const doctorAccess: any = { verifyAccess: jest.fn().mockResolvedValue(undefined) };
      const svc = new MedicalRecordService(
        repo,
        {} as any,
        undefined,
        undefined,
        doctorAccess,
        makeDeniedScopeService(),
      );

      await expect(svc.getRecordById('user-doc-1', sampleRecord.id, ['DOCTOR'])).rejects.toThrow(ForbiddenException);
      await expect(svc.getRecordAttachments('user-doc-1', sampleRecord.id, ['DOCTOR'])).rejects.toThrow(ForbiddenException);
      await expect(svc.getAttachmentById('user-doc-1', sampleAttachment.id, ['DOCTOR'])).rejects.toThrow(ForbiddenException);
      await expect(svc.getPresignedAttachmentUrl(sampleAttachment.id, 'user-doc-1', ['DOCTOR'])).rejects.toThrow(ForbiddenException);
    });

    it('blocks APPROVED/VERIFIED doctor from accessing unrelated patient when access guard denies', async () => {
      const mockLogger: any = { log: jest.fn(), warn: jest.fn(), error: jest.fn(), debug: jest.fn() };
      const repo: any = {
        findProfileByUserId: jest.fn().mockResolvedValue({
          id: 'doc-verified-2',
          userId: 'user-doc-verified-2',
          verificationStatus: 'VERIFIED',
          clinicalPracticeType: 'HUMAN_HEALTHCARE',
        }),
      };
      const doctorAccess: any = {
        verifyAccess: jest.fn().mockRejectedValue(
          new ForbiddenException('Access denied: No authorized relationship with patient'),
        ),
      };
      const svc = new DoctorService(repo, {} as any, mockLogger, doctorAccess, makeDeniedScopeService());
      await expect(
        svc.getPatientMedicalRecords('user-doc-verified-2', 'unrelated-patient-id', { page: 1, limit: 20 }),
      ).rejects.toThrow(ForbiddenException);
    });
  });
});
