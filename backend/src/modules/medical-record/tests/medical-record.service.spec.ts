import { Test, TestingModule } from '@nestjs/testing';
import * as fs from 'fs';
import { MedicalRecordService } from '../application/use-cases/medical-record.service';
import { NotFoundException, BadRequestException, ForbiddenException } from '@nestjs/common';
import { DoctorPatientAccessService } from '@modules/doctor/application/services/doctor-patient-access.service';

jest.mock('fs', () => {
  const actual = jest.requireActual('fs');
  return {
    ...actual,
    existsSync: jest.fn((...args: any[]) => actual.existsSync(...args)),
    mkdirSync: jest.fn((...args: any[]) => actual.mkdirSync(...args)),
    writeFileSync: jest.fn((...args: any[]) => actual.writeFileSync(...args)),
  };
});

const mockProfileId = 'profile-uuid-1';
const mockUserId = 'user-uuid-1';
const mockRecordId = 'record-uuid-1';
const mockAttachmentId = 'attachment-uuid-1';

const mockRepo = {
  findProfileByUserId: jest.fn(),
  createRecord: jest.fn(),
  findRecordById: jest.fn(),
  findRecordsByProfile: jest.fn(),
  updateRecord: jest.fn(),
  softDeleteRecord: jest.fn(),
  restoreRecord: jest.fn(),
  searchRecords: jest.fn(),
  getTimeline: jest.fn(),
  createAttachment: jest.fn(),
  findAttachmentById: jest.fn(),
  findAttachmentsByRecord: jest.fn(),
  findAttachmentsByProfile: jest.fn(),
  updateAttachment: jest.fn(),
  softDeleteAttachment: jest.fn(),
  restoreAttachment: jest.fn(),
  createAttachmentVersion: jest.fn(),
  findAttachmentVersions: jest.fn(),
  createAuditLog: jest.fn(),
  findPatientProfileById: jest.fn(),
  verifyDoctorAccessToPatient: jest.fn(),
  updatePatientProfilePhoto: jest.fn(),
  findAttachmentByFileName: jest.fn(),
  createAddendum: jest.fn(),
  findAddendaByRecordId: jest.fn(),
  createShareGrant: jest.fn(),
  findShareGrantsByRecordId: jest.fn(),
  revokeShareGrant: jest.fn(),
};

import { QrService } from '@modules/qr/application/use-cases/qr.service';

const mockQrService = {
  generateQr: jest.fn(),
  verifyQrPayload: jest.fn(),
  rotateQr: jest.fn(),
  revokeQr: jest.fn(),
};

describe('MedicalRecordService', () => {
  let service: MedicalRecordService;

  beforeEach(async () => {
    jest.clearAllMocks();
    const module: TestingModule = await Test.createTestingModule({
      providers: [
        MedicalRecordService,
        { provide: 'IMedicalRecordRepository', useValue: mockRepo },
        { provide: QrService, useValue: mockQrService },
      ],
    }).compile();
    service = module.get<MedicalRecordService>(MedicalRecordService);
  });


  describe('createRecord', () => {
    it('should throw if patient profile is not found', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue(null);
      await expect(service.createRecord(mockUserId, { title: 'Test Record' })).rejects.toThrow(NotFoundException);
    });

    it('should calculate BMI when height and weight are provided and create record', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      const mockCreated = {
        id: mockRecordId,
        patientProfileId: mockProfileId,
        title: 'Routine Checkup',
        status: 'FINAL',
        isDeleted: false,
        encounters: [],
        diagnoses: [],
        vitalSigns: [{ heightCm: 175, weightKg: 70, bmi: 22.9 }],
        procedures: [],
        attachments: [],
        createdAt: new Date(),
        updatedAt: new Date(),
      };
      mockRepo.createRecord.mockResolvedValue(mockCreated);
      mockRepo.createAuditLog.mockResolvedValue({});

      const result = await service.createRecord(mockUserId, {
        title: 'Routine Checkup',
        vitalSigns: { heightCm: 175, weightKg: 70 },
      });

      expect(result.id).toBe(mockRecordId);
      expect(result.title).toBe('Routine Checkup');
      expect(mockRepo.createAuditLog).toHaveBeenCalledWith(expect.objectContaining({
        action: 'CREATED',
        medicalRecordId: mockRecordId,
      }));
    });
  });

  describe('updateRecord', () => {
    it('should throw if record is archived', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findRecordById.mockResolvedValue({
        id: mockRecordId,
        patientProfileId: mockProfileId,
        status: 'ARCHIVED',
      });

      await expect(service.updateRecord(mockUserId, mockRecordId, { title: 'New Title' })).rejects.toThrow(BadRequestException);
    });

    it('should throw if record belongs to another user', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findRecordById.mockResolvedValue({
        id: mockRecordId,
        patientProfileId: 'other-profile',
        status: 'FINAL',
      });

      await expect(service.updateRecord(mockUserId, mockRecordId, { title: 'New Title' })).rejects.toThrow(ForbiddenException);
    });
  });

  describe('uploadAttachment', () => {
    it('should reject unsupported MIME type', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      await expect(service.uploadAttachment(mockUserId, null, {
        fileName: 'test.exe',
        originalName: 'test.exe',
        fileSize: 1000,
        mimeType: 'application/x-msdownload',
        storageKey: 'key',
        storageUrl: 'url',
      })).rejects.toThrow(BadRequestException);
    });

    it('should reject file exceeding 15MB size limit', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      await expect(service.uploadAttachment(mockUserId, null, {
        fileName: 'large.pdf',
        originalName: 'large.pdf',
        fileSize: 20 * 1024 * 1024,
        mimeType: 'application/pdf',
        storageKey: 'key',
        storageUrl: 'url',
      })).rejects.toThrow(BadRequestException);
    });

    it('should upload valid PDF attachment successfully', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      const mockCreatedAtt = {
        id: mockAttachmentId,
        patientProfileId: mockProfileId,
        fileName: 'report.pdf',
        originalName: 'report.pdf',
        fileSize: 1048576,
        mimeType: 'application/pdf',
        category: 'LAB_RESULT',
        storageKey: 'key',
        storageUrl: 'https://storage.provider.com/report.pdf',
        version: 1,
        isDeleted: false,
        virusScanStatus: 'PENDING',
        createdAt: new Date(),
        updatedAt: new Date(),
      };
      mockRepo.createAttachment.mockResolvedValue(mockCreatedAtt);
      mockRepo.createAuditLog.mockResolvedValue({});

      const result = await service.uploadAttachment(mockUserId, null, {
        fileName: 'report.pdf',
        originalName: 'report.pdf',
        fileSize: 1048576,
        mimeType: 'application/pdf',
        category: 'LAB_RESULT' as any,
        storageKey: 'key',
        storageUrl: 'https://storage.provider.com/report.pdf',
      });

      expect(result.id).toBe(mockAttachmentId);
      expect(result.virusScanStatus).toBe('PENDING');
    });

    it('should preserve INSURANCE_DOCUMENT category instead of downgrading to OTHER', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.createAttachment.mockImplementation(async (data: any) => ({
        id: 'att-ins-1',
        ...data,
        version: 1,
        isDeleted: false,
        createdAt: new Date(),
        updatedAt: new Date(),
      }));
      mockRepo.createAuditLog.mockResolvedValue({});

      const result = await service.uploadAttachment(mockUserId, null, {
        fileName: 'insurance_card.pdf',
        originalName: 'insurance_card.pdf',
        fileSize: 204800,
        mimeType: 'application/pdf',
        category: 'INSURANCE_DOCUMENT' as any,
        storageKey: 'attachments/insurance_card.pdf',
        storageUrl: 'https://storage.provider.com/insurance_card.pdf',
      });

      expect(mockRepo.createAttachment).toHaveBeenCalledWith(expect.objectContaining({
        category: 'INSURANCE_DOCUMENT',
      }));
      expect(result.category).toBe('INSURANCE_DOCUMENT');
    });

    it('should reject attachment with extension mismatch against declared MIME', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      await expect(service.uploadAttachment(mockUserId, null, {
        fileName: 'script.exe',
        originalName: 'script.exe',
        fileSize: 1048576,
        mimeType: 'application/pdf',
        storageKey: 'key',
        storageUrl: 'https://storage.provider.com/script.exe',
      })).rejects.toThrow(BadRequestException);
    });

    it('should reject attachment with path traversal in fileName', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      await expect(service.uploadAttachment(mockUserId, null, {
        fileName: '../../secret.pdf',
        originalName: 'secret.pdf',
        fileSize: 1048576,
        mimeType: 'application/pdf',
        storageKey: 'key',
        storageUrl: 'https://storage.provider.com/secret.pdf',
      })).rejects.toThrow(BadRequestException);
    });

    it('should reject attachment with path traversal in storageKey', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      await expect(service.uploadAttachment(mockUserId, null, {
        fileName: 'report.pdf',
        originalName: 'report.pdf',
        fileSize: 1048576,
        mimeType: 'application/pdf',
        storageKey: '../../etc/shadow',
        storageUrl: 'https://storage.provider.com/report.pdf',
      })).rejects.toThrow(BadRequestException);
    });

    it('should reject attachment targeting cloud metadata service', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      await expect(service.uploadAttachment(mockUserId, null, {
        fileName: 'report.pdf',
        originalName: 'report.pdf',
        fileSize: 1048576,
        mimeType: 'application/pdf',
        storageKey: 'key',
        storageUrl: 'http://169.254.169.254/latest/meta-data/',
      })).rejects.toThrow(BadRequestException);
    });

    describe('PROFILE_PHOTO integration', () => {
      const validJpegBuffer = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01, 0x01, 0x01, 0x00, 0x60]);

      it('should successfully upload profile photo when initiated by authorized doctor', async () => {
        mockRepo.findPatientProfileById.mockResolvedValue({ id: 'target-patient-uuid', userId: 'pat-user-uuid' });
        mockRepo.verifyDoctorAccessToPatient.mockResolvedValue(true);
        const mockCreatedPhotoAtt = {
          id: 'photo-att-1',
          patientProfileId: 'target-patient-uuid',
          fileName: 'att-target-patient-uuid-photo.jpg',
          originalName: 'avatar.jpg',
          fileSize: 2048,
          mimeType: 'image/jpeg',
          category: 'IMAGE',
          storageKey: 'attachments/att-target-patient-uuid-photo.jpg',
          storageUrl: '/api/v1/attachments/file/att-target-patient-uuid-photo.jpg',
          version: 1,
          isDeleted: false,
          virusScanStatus: 'PENDING',
          createdAt: new Date(),
          updatedAt: new Date(),
        };
        mockRepo.createAttachment.mockResolvedValue(mockCreatedPhotoAtt);
        mockRepo.updatePatientProfilePhoto.mockResolvedValue(undefined);

        const file = {
          originalname: 'avatar.jpg',
          mimetype: 'image/jpeg',
          size: 2048,
          buffer: validJpegBuffer,
        };

        const result = await service.uploadAttachment(
          'doctor-user-uuid',
          null,
          { patientProfileId: 'target-patient-uuid', category: 'PROFILE_PHOTO' },
          ['DOCTOR'],
          file,
        );

        expect(mockRepo.verifyDoctorAccessToPatient).toHaveBeenCalledWith('doctor-user-uuid', 'target-patient-uuid');
        expect(mockRepo.createAttachment).toHaveBeenCalledWith(expect.objectContaining({
          category: 'IMAGE',
          patientProfileId: 'target-patient-uuid',
        }));
        expect(mockRepo.updatePatientProfilePhoto).toHaveBeenCalledWith(
          'target-patient-uuid',
          expect.stringContaining('/api/v1/attachments/file/'),
          expect.stringContaining('attachments/'),
        );
        expect(result.category).toBe('PROFILE_PHOTO');
      });

      it('should reject profile photo upload if image content is invalid or corrupted', async () => {
        mockRepo.findPatientProfileById.mockResolvedValue({ id: 'target-patient-uuid', userId: 'pat-user-uuid' });
        mockRepo.verifyDoctorAccessToPatient.mockResolvedValue(true);

        const corruptedBuffer = Buffer.from([0x00, 0x01, 0x02, 0x03, 0x04]);
        const file = {
          originalname: 'corrupted.jpg',
          mimetype: 'image/jpeg',
          size: 100,
          buffer: corruptedBuffer,
        };

        await expect(
          service.uploadAttachment(
            'doctor-user-uuid',
            null,
            { patientProfileId: 'target-patient-uuid', category: 'PROFILE_PHOTO' },
            ['DOCTOR'],
            file,
          ),
        ).rejects.toThrow(BadRequestException);
      });

      it('should reject profile photo exceeding 5MB limit', async () => {
        mockRepo.findPatientProfileById.mockResolvedValue({ id: 'target-patient-uuid', userId: 'pat-user-uuid' });
        mockRepo.verifyDoctorAccessToPatient.mockResolvedValue(true);

        const file = {
          originalname: 'huge.jpg',
          mimetype: 'image/jpeg',
          size: 6 * 1024 * 1024,
          buffer: validJpegBuffer,
        };

        await expect(
          service.uploadAttachment(
            'doctor-user-uuid',
            null,
            { patientProfileId: 'target-patient-uuid', category: 'PROFILE_PHOTO' },
            ['DOCTOR'],
            file,
          ),
        ).rejects.toThrow(BadRequestException);
      });

      it('should reject profile photo association if doctor is not authorized for patient', async () => {
        mockRepo.findPatientProfileById.mockResolvedValue({ id: 'target-patient-uuid', userId: 'pat-user-uuid' });
        mockRepo.verifyDoctorAccessToPatient.mockResolvedValue(false);

        const file = {
          originalname: 'avatar.jpg',
          mimetype: 'image/jpeg',
          size: 2048,
          buffer: validJpegBuffer,
        };

        await expect(
          service.uploadAttachment(
            'unrelated-doc-uuid',
            null,
            { patientProfileId: 'target-patient-uuid', category: 'PROFILE_PHOTO' },
            ['DOCTOR'],
            file,
          ),
        ).rejects.toThrow(ForbiddenException);
      });
    });
  });

  describe('updateAttachment', () => {
    it('should increment version when a new storage key is provided', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findAttachmentById.mockResolvedValue({
        id: mockAttachmentId,
        patientProfileId: mockProfileId,
        version: 1,
        fileSize: 1048576,
      });

      const mockUpdated = {
        id: mockAttachmentId,
        patientProfileId: mockProfileId,
        version: 2,
        fileSize: 2048576,
        fileName: 'v2.pdf',
        originalName: 'v2.pdf',
        mimeType: 'application/pdf',
        category: 'LAB_RESULT',
        storageKey: 'key2',
        storageUrl: 'url2',
        isDeleted: false,
        virusScanStatus: 'PENDING',
        createdAt: new Date(),
        updatedAt: new Date(),
      };
      mockRepo.updateAttachment.mockResolvedValue(mockUpdated);

      const result = await service.updateAttachment(mockUserId, mockAttachmentId, {
        storageKey: 'key2',
        storageUrl: 'url2',
        fileSize: 2048576,
      });

      expect(result.version).toBe(2);
    });
  });

  describe('Health Records Categorization & PDF Export (PRD Compliant)', () => {
    it('should categorize dental and vision records correctly and filter by category', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      const records = [
        {
          id: 'rec-1',
          patientProfileId: mockProfileId,
          title: 'Routine General Checkup',
          chiefComplaint: 'Headache',
          status: 'FINAL',
          isDeleted: false,
          encounters: [{ encounterType: 'CONSULTATION' }],
          createdAt: new Date(),
          updatedAt: new Date(),
        },
        {
          id: 'rec-2',
          patientProfileId: mockProfileId,
          title: 'Dental Cavity Filling',
          chiefComplaint: 'Toothache in lower molar',
          status: 'FINAL',
          isDeleted: false,
          encounters: [{ encounterType: 'DENTAL' }],
          createdAt: new Date(),
          updatedAt: new Date(),
        },
        {
          id: 'rec-3',
          patientProfileId: mockProfileId,
          title: 'Ophthalmology Eye Exam',
          chiefComplaint: 'Blurry vision',
          status: 'FINAL',
          isDeleted: false,
          encounters: [{ encounterType: 'VISION' }],
          createdAt: new Date(),
          updatedAt: new Date(),
        },
      ];
      mockRepo.findRecordsByProfile.mockResolvedValue(records);

      const dentalResults = await service.getRecords(mockUserId, 'DENTAL');
      expect(dentalResults).toHaveLength(1);
      expect(dentalResults[0].category).toBe('DENTAL');
      expect(dentalResults[0].id).toBe('rec-2');

      const visionResults = await service.getRecords(mockUserId, 'VISION');
      expect(visionResults).toHaveLength(1);
      expect(visionResults[0].category).toBe('VISION');
      expect(visionResults[0].id).toBe('rec-3');

      const medicalResults = await service.getRecords(mockUserId, 'GENERAL_MEDICAL');
      expect(medicalResults).toHaveLength(1);
      expect(medicalResults[0].category).toBe('GENERAL_MEDICAL');
      expect(medicalResults[0].id).toBe('rec-1');
    });

    it('should generate a valid PDF 1.4 buffer for patient self-service clinical record export', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({
        id: mockProfileId,
        fullName: 'Test Patient',
        patientNumber: 'P-12345',
      });
      mockRepo.findRecordsByProfile.mockResolvedValue([
        {
          id: 'rec-1',
          title: 'Annual Physical',
          chiefComplaint: 'Routine checkup',
          clinicalNotes: 'All clear',
          status: 'FINAL',
          createdAt: new Date(),
          updatedAt: new Date(),
        },
      ]);
      mockRepo.getTimeline.mockResolvedValue([]);
      mockRepo.createAuditLog.mockResolvedValue({});

      const pdfBuffer = await service.exportRecordsPdf(mockUserId);
      expect(Buffer.isBuffer(pdfBuffer)).toBe(true);
      expect(pdfBuffer.toString('latin1', 0, 8)).toContain('%PDF-1.4');
      expect(mockRepo.createAuditLog).toHaveBeenCalledWith(expect.objectContaining({
        action: 'PATIENT_EXPORT_PDF_GENERATED',
      }));
    });
  });

  describe('M1 Category Preservation & Access Hardening', () => {
    let hardenedService: MedicalRecordService;
    const mockDoctorAccessService = {
      verifyAccess: jest.fn(),
    };

    beforeEach(async () => {
      jest.clearAllMocks();
      mockDoctorAccessService.verifyAccess.mockReset();
      const actualFs = jest.requireActual('fs');
      (fs.existsSync as jest.Mock).mockImplementation((...args: any[]) => actualFs.existsSync(...args));
      (fs.mkdirSync as jest.Mock).mockImplementation((...args: any[]) => actualFs.mkdirSync(...args));
      (fs.writeFileSync as jest.Mock).mockImplementation((...args: any[]) => actualFs.writeFileSync(...args));

      const module: TestingModule = await Test.createTestingModule({
        providers: [
          MedicalRecordService,
          { provide: 'IMedicalRecordRepository', useValue: mockRepo },
          { provide: QrService, useValue: mockQrService },
          { provide: DoctorPatientAccessService, useValue: mockDoctorAccessService },
        ],
      }).compile();
      hardenedService = module.get<MedicalRecordService>(MedicalRecordService);
    });

    afterEach(() => {
      const actualFs = jest.requireActual('fs');
      (fs.existsSync as jest.Mock).mockImplementation((...args: any[]) => actualFs.existsSync(...args));
      (fs.mkdirSync as jest.Mock).mockImplementation((...args: any[]) => actualFs.mkdirSync(...args));
      (fs.writeFileSync as jest.Mock).mockImplementation((...args: any[]) => actualFs.writeFileSync(...args));
    });

    it('uploadRecordWithFile should preserve LAB_REPORT, CLINICAL_NOTE, PET, DENTAL, VISION categories and derive matching attachment categories', async () => {
      (fs.existsSync as jest.Mock).mockReturnValue(true);
      (fs.mkdirSync as jest.Mock).mockImplementation(() => undefined as any);
      (fs.writeFileSync as jest.Mock).mockImplementation(() => undefined);

      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.createAuditLog.mockResolvedValue({});

      const createdRecords = new Map<string, any>();
      let seq = 0;
      mockRepo.createRecord.mockImplementation(async (profileId: string, data: any) => {
        seq += 1;
        const rec = {
          id: `rec-up-${seq}`,
          patientProfileId: profileId,
          petId: data.petId ?? null,
          title: data.title,
          chiefComplaint: data.chiefComplaint,
          clinicalNotes: data.clinicalNotes,
          status: 'FINAL',
          isDeleted: false,
          encounters: data.encounter ? [{ encounterType: data.encounter.encounterType }] : [],
          diagnoses: [],
          vitalSigns: [],
          procedures: [],
          attachments: [],
          addenda: [],
          createdAt: new Date(),
          updatedAt: new Date(),
        };
        createdRecords.set(rec.id, rec);
        return rec;
      });
      mockRepo.findRecordById.mockImplementation(async (id: string) => createdRecords.get(id) || null);
      mockRepo.createAttachment.mockImplementation(async (data: any) => {
        const att = {
          id: `att-up-${seq}`,
          ...data,
          version: 1,
          isDeleted: false,
          virusScanStatus: 'PENDING',
          createdAt: new Date(),
          updatedAt: new Date(),
        };
        const rec = createdRecords.get(data.medicalRecordId);
        if (rec) rec.attachments.push(att);
        return att;
      });

      (mockRepo as any).findPetById = jest.fn().mockImplementation(async (petId: string) => {
        if (petId === 'pet-owned-1') {
          return { id: 'pet-owned-1', ownerUserId: mockUserId, name: 'Barnaby', species: 'Dog' };
        }
        return null;
      });

      const pdfBuffer = Buffer.from('%PDF-1.4\n1 0 obj\n<<>>\nendobj\ntrailer\n<<>>\n%%EOF');
      const cases = [
        { category: 'LAB_REPORT', recordType: 'Blood Panel', expectedCat: 'LAB_REPORT', expectedAtt: 'LAB_RESULT' },
        { category: 'CLINICAL_NOTE', recordType: 'Consultation', expectedCat: 'CLINICAL_NOTE', expectedAtt: 'CLINICAL_NOTE' },
        { category: 'PET', recordType: 'Vaccination', petId: 'pet-owned-1', expectedCat: 'PET', expectedAtt: 'PET_VACCINATION_RECORD' },
        { category: 'DENTAL', recordType: 'Dental X-Ray', expectedCat: 'DENTAL', expectedAtt: 'DENTAL_XRAY' },
        { category: 'VISION', recordType: 'Glasses Rx', expectedCat: 'VISION', expectedAtt: 'OPTICAL_PRESCRIPTION' },
      ];

      for (const tc of cases) {
        const res = await hardenedService.uploadRecordWithFile(
          mockUserId,
          {
            category: tc.category,
            recordType: tc.recordType,
            title: `${tc.category} Upload`,
            ...(tc.petId ? { petId: tc.petId } : {}),
          },
          ['PATIENT'],
          {
            originalname: `${tc.category.toLowerCase()}.pdf`,
            mimetype: 'application/pdf',
            size: pdfBuffer.length,
            buffer: pdfBuffer,
          },
        );
        expect(res.category).toBe(tc.expectedCat);
        expect(res.attachments?.[0]?.category).toBe(tc.expectedAtt);
      }
    });

    it('should preserve IMAGING_RECORD and CLINICAL_REPORT categories and enforce PET destination ownership', async () => {
      const pdfBuffer = Buffer.from('%PDF-1.4\n1 0 obj\n<<>>\nendobj\ntrailer\n<<>>\n%%EOF');
      const createdRecords = new Map<string, any>();
      let seq = 0;

      (mockRepo as any).findPetById = jest.fn().mockImplementation(async (petId: string) => {
        if (petId === 'pet-owned-1') return { id: 'pet-owned-1', ownerUserId: mockUserId, name: 'Barnaby', species: 'Dog' };
        if (petId === 'pet-other-1') return { id: 'pet-other-1', ownerUserId: 'other-user-999', name: 'Rex', species: 'Cat' };
        return null;
      });
      mockRepo.createRecord.mockImplementation(async (profileId: string, data: any) => {
        seq += 1;
        const id = `rec-ext-${seq}`;
        const rec = {
          id,
          patientProfileId: profileId,
          familyMemberId: data.familyMemberId ?? null,
          petId: data.petId ?? null,
          title: data.title,
          status: data.status || 'FINAL',
          isDeleted: false,
          encounters: data.encounter ? [data.encounter] : [],
          diagnoses: [],
          vitalSigns: [],
          procedures: [],
          attachments: [],
          createdAt: new Date(),
          updatedAt: new Date(),
        };
        createdRecords.set(id, rec);
        return rec;
      });
      mockRepo.findRecordById.mockImplementation(async (id: string) => createdRecords.get(id) || null);
      mockRepo.createAttachment.mockImplementation(async (data: any) => {
        const att = {
          id: `att-ext-${seq}`,
          ...data,
          version: 1,
          isDeleted: false,
          virusScanStatus: 'PENDING',
          createdAt: new Date(),
          updatedAt: new Date(),
        };
        const rec = createdRecords.get(data.medicalRecordId);
        if (rec) rec.attachments.push(att);
        return att;
      });

      const imagingRes = await service.uploadRecordWithFile(
        mockUserId,
        { category: 'IMAGING_RECORD', title: 'Chest X-Ray', recipientType: 'PET', petId: 'pet-owned-1' },
        ['PATIENT'],
        { originalname: 'xray.pdf', mimetype: 'application/pdf', size: pdfBuffer.length, buffer: pdfBuffer },
      );
      expect(imagingRes.category).toBe('IMAGING_RECORD');
      expect(imagingRes.recipientType).toBe('PET');
      expect(imagingRes.petId).toBe('pet-owned-1');
      expect(imagingRes.familyMemberId).toBeNull();
      expect(imagingRes.attachments?.[0]?.category).toBe('RADIOLOGY');

      const clinicalRes = await service.uploadRecordWithFile(
        mockUserId,
        { category: 'CLINICAL_REPORT', title: 'Discharge Summary', recipientType: 'SELF' },
        ['PATIENT'],
        { originalname: 'discharge.pdf', mimetype: 'application/pdf', size: pdfBuffer.length, buffer: pdfBuffer },
      );
      expect(clinicalRes.category).toBe('CLINICAL_REPORT');
      expect(clinicalRes.recipientType).toBe('SELF');
      expect(clinicalRes.attachments?.[0]?.category).toBe('GENERAL_MEDICAL_REPORT');

      await expect(
        service.createRecord(mockUserId, {
          title: 'Mixed Subject',
          recipientType: 'PET',
          petId: 'pet-owned-1',
          familyMemberId: 'fam-1',
        } as any),
      ).rejects.toThrow(BadRequestException);

      await expect(
        service.createRecord(mockUserId, {
          title: 'Foreign Pet',
          recipientType: 'PET',
          petId: 'pet-other-1',
        } as any),
      ).rejects.toThrow(ForbiddenException);

      await expect(
        service.createRecord(mockUserId, {
          title: 'Missing Pet',
          recipientType: 'PET',
        } as any),
      ).rejects.toThrow(BadRequestException);
    });

    it('refuses a legacy scanned attachment without a recorded checksum', async () => {
      const filename = `att-${mockProfileId}-synthetic.pdf`;
      const historical = { id: 'synthetic-att', patientProfileId: mockProfileId, fileName: filename, category: 'SCANNED_DOC', virusScanStatus: 'CLEAN' };
      mockRepo.findAttachmentByFileName.mockResolvedValue(historical);
      mockRepo.findAttachmentById.mockResolvedValue(historical);
      await expect(hardenedService.serveAttachmentFile(filename, 'synthetic-admin', ['ADMIN'])).rejects.toThrow(ForbiddenException);
      await expect(hardenedService.getPresignedAttachmentUrl(historical.id, 'synthetic-admin', ['ADMIN'])).rejects.toThrow(ForbiddenException);
    });

    it('serveAttachmentFile should block vets, enforce DoctorPatientAccessService for STAFF and DOCTOR, and pass attachmentId/fileName', async () => {
      const filename = `att-${mockProfileId}-1700000000-lab.pdf`;
      mockRepo.findAttachmentByFileName.mockResolvedValue({
        id: 'att-db-1',
        patientProfileId: mockProfileId,
        fileName: filename,
        virusScanStatus: 'CLEAN',
      });

      await expect(
        hardenedService.serveAttachmentFile(filename, 'vet-1', ['VETERINARIAN']),
      ).rejects.toThrow(ForbiddenException);

      mockDoctorAccessService.verifyAccess.mockRejectedValueOnce(new ForbiddenException('No facility access'));
      await expect(
        hardenedService.serveAttachmentFile(filename, 'staff-1', ['STAFF']),
      ).rejects.toThrow(ForbiddenException);
      expect(mockDoctorAccessService.verifyAccess).toHaveBeenCalledWith(
        'staff-1',
        mockProfileId,
        ['STAFF'],
        { attachmentId: 'att-db-1', fileName: filename, familyMemberId: null },
      );

      mockDoctorAccessService.verifyAccess.mockRejectedValueOnce(new ForbiddenException('Outside referral scope'));
      await expect(
        hardenedService.serveAttachmentFile(filename, 'doc-1', ['DOCTOR']),
      ).rejects.toThrow(ForbiddenException);
      expect(mockDoctorAccessService.verifyAccess).toHaveBeenCalledWith(
        'doc-1',
        mockProfileId,
        ['DOCTOR'],
        { attachmentId: 'att-db-1', fileName: filename, familyMemberId: null },
      );
    });

    it('getPresignedAttachmentUrl should enforce vet block, DoctorPatientAccessService, and throw 404 when local file is missing', async () => {
      mockRepo.findAttachmentById.mockResolvedValue({
        id: 'att-1',
        patientProfileId: mockProfileId,
        fileName: `att-${mockProfileId}-missing.pdf`,
        storageKey: `attachments/att-${mockProfileId}-missing.pdf`,
        virusScanStatus: 'CLEAN',
      });

      await expect(
        hardenedService.getPresignedAttachmentUrl('att-1', 'vet-1', ['VET']),
      ).rejects.toThrow(ForbiddenException);

      mockDoctorAccessService.verifyAccess.mockRejectedValueOnce(new ForbiddenException('Unauthorized'));
      await expect(
        hardenedService.getPresignedAttachmentUrl('att-1', 'doc-unauth', ['DOCTOR']),
      ).rejects.toThrow(ForbiddenException);

      mockDoctorAccessService.verifyAccess.mockResolvedValueOnce({ isAuthorized: true, authSource: 'APPOINTMENT' });
      jest.spyOn(fs, 'existsSync').mockReturnValue(false);
      await expect(
        hardenedService.getPresignedAttachmentUrl('att-1', 'doc-auth', ['DOCTOR']),
      ).rejects.toThrow(NotFoundException);

      mockDoctorAccessService.verifyAccess.mockResolvedValueOnce({ isAuthorized: true, authSource: 'APPOINTMENT' });
      jest.spyOn(fs, 'existsSync').mockReturnValue(true);
      const urlRes = await hardenedService.getPresignedAttachmentUrl('att-1', 'doc-auth', ['DOCTOR']);
      expect(urlRes.downloadUrl).toBe(`/api/v1/attachments/file/att-${mockProfileId}-missing.pdf`);
    });

    it('getRecordAttachments and getAttachmentById should enforce vet block and doctor access while allowing owning patient', async () => {
      mockRepo.findRecordById.mockResolvedValue({ id: mockRecordId, patientProfileId: mockProfileId });
      mockRepo.findAttachmentsByRecord.mockResolvedValue([]);
      mockRepo.findAttachmentById.mockResolvedValue({
        id: mockAttachmentId,
        patientProfileId: mockProfileId,
        fileName: 'lab.pdf',
        originalName: 'lab.pdf',
        fileSize: 100,
        mimeType: 'application/pdf',
        category: 'LAB_RESULT',
        storageKey: 'attachments/lab.pdf',
        storageUrl: '/api/v1/attachments/file/lab.pdf',
        version: 1,
        isDeleted: false,
        virusScanStatus: 'CLEAN',
        createdAt: new Date(),
        updatedAt: new Date(),
      });

      await expect(hardenedService.getRecordAttachments('vet-1', mockRecordId, ['VETERINARIAN'])).rejects.toThrow(ForbiddenException);
      await expect(hardenedService.getAttachmentById('vet-1', mockAttachmentId, ['VETERINARIAN'])).rejects.toThrow(ForbiddenException);

      mockDoctorAccessService.verifyAccess.mockRejectedValueOnce(new ForbiddenException('Denied'));
      await expect(hardenedService.getRecordAttachments('doc-unauth', mockRecordId, ['DOCTOR'])).rejects.toThrow(ForbiddenException);

      mockDoctorAccessService.verifyAccess.mockResolvedValueOnce({ isAuthorized: true, authSource: 'CONSENT' });
      const docAtt = await hardenedService.getAttachmentById('doc-auth', mockAttachmentId, ['DOCTOR']);
      expect(docAtt.id).toBe(mockAttachmentId);

      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      const patAtts = await hardenedService.getRecordAttachments(mockUserId, mockRecordId, ['PATIENT']);
      expect(patAtts).toEqual([]);
    });

    it('createAddendum and getAddenda should enforce vet block, DoctorPatientAccessService, and prefer doctor.fullName', async () => {
      mockRepo.findRecordById.mockResolvedValue({ id: mockRecordId, patientProfileId: mockProfileId });
      mockRepo.createAuditLog.mockResolvedValue({});

      await expect(
        hardenedService.createAddendum('vet-1', mockRecordId, { addendumNotes: 'Note' }, ['VETERINARIAN']),
      ).rejects.toThrow(ForbiddenException);

      mockDoctorAccessService.verifyAccess.mockRejectedValueOnce(new ForbiddenException('Denied'));
      await expect(
        hardenedService.createAddendum('doc-unauth', mockRecordId, { addendumNotes: 'Note' }, ['DOCTOR']),
      ).rejects.toThrow(ForbiddenException);

      mockDoctorAccessService.verifyAccess.mockResolvedValueOnce({
        isAuthorized: true,
        authSource: 'APPOINTMENT',
        doctor: { id: 'doc-prof-1', fullName: 'Dr. Gregory House' },
      });
      mockRepo.createAddendum.mockResolvedValue({
        id: 'add-1',
        medicalRecordId: mockRecordId,
        authorDoctorId: 'doc-auth',
        authorName: 'Dr. Gregory House',
        addendumNotes: 'Updated assessment',
        reason: 'Lab review',
        createdAt: new Date(),
      });

      const created = await hardenedService.createAddendum(
        'doc-auth',
        mockRecordId,
        { addendumNotes: 'Updated assessment', reason: 'Lab review' },
        ['DOCTOR'],
      );
      expect(created.authorName).toBe('Dr. Gregory House');
      expect(mockRepo.createAddendum).toHaveBeenCalledWith(
        expect.objectContaining({ authorName: 'Dr. Gregory House' }),
      );

      mockDoctorAccessService.verifyAccess.mockRejectedValueOnce(new ForbiddenException('Denied'));
      await expect(hardenedService.getAddenda('doc-unauth', mockRecordId, ['DOCTOR'])).rejects.toThrow(ForbiddenException);
    });

    it('createShareGrant, getShareGrants, and revokeShareGrant should enforce vet block, DoctorPatientAccessService, and patient ownership (T2-F8-04)', async () => {
      mockRepo.findRecordById.mockResolvedValue({ id: mockRecordId, patientProfileId: mockProfileId });
      mockRepo.createAuditLog.mockResolvedValue({});

      const shareDto = {
        recipientType: 'DOCTOR',
        recipientTarget: 'specialist@clinic.test',
        purpose: 'Second opinion',
        expiryHours: 24,
      };

      // Veterinarians are strictly blocked
      await expect(
        hardenedService.createShareGrant('vet-1', mockRecordId, shareDto, ['VETERINARIAN']),
      ).rejects.toThrow(ForbiddenException);
      await expect(
        hardenedService.createShareGrant('vet-doc-1', mockRecordId, shareDto, ['DOCTOR', 'VET']),
      ).rejects.toThrow(ForbiddenException);
      await expect(
        hardenedService.getShareGrants('vet-1', mockRecordId, ['VETERINARIAN']),
      ).rejects.toThrow(ForbiddenException);
      await expect(
        hardenedService.revokeShareGrant('vet-1', mockRecordId, 'grant-1', ['VETERINARIAN']),
      ).rejects.toThrow(ForbiddenException);

      // Unauthorized doctor cannot create/view/revoke shares
      mockDoctorAccessService.verifyAccess.mockRejectedValueOnce(new ForbiddenException('No patient access'));
      await expect(
        hardenedService.createShareGrant('doc-unauth', mockRecordId, shareDto, ['DOCTOR'], '127.0.0.1'),
      ).rejects.toThrow(ForbiddenException);
      expect(mockDoctorAccessService.verifyAccess).toHaveBeenCalledWith(
        'doc-unauth',
        mockProfileId,
        ['DOCTOR'],
        { recordId: mockRecordId, ipAddress: '127.0.0.1', familyMemberId: null },
      );

      mockDoctorAccessService.verifyAccess.mockRejectedValueOnce(new ForbiddenException('No patient access'));
      await expect(
        hardenedService.getShareGrants('doc-unauth', mockRecordId, ['DOCTOR']),
      ).rejects.toThrow(ForbiddenException);

      mockDoctorAccessService.verifyAccess.mockRejectedValueOnce(new ForbiddenException('No patient access'));
      await expect(
        hardenedService.revokeShareGrant('doc-unauth', mockRecordId, 'grant-1', ['DOCTOR']),
      ).rejects.toThrow(ForbiddenException);

      // Unrelated patient cannot create shares
      mockRepo.findProfileByUserId.mockResolvedValueOnce({ id: 'other-patient-profile' });
      await expect(
        hardenedService.createShareGrant('other-patient-user', mockRecordId, shareDto, ['PATIENT']),
      ).rejects.toThrow(ForbiddenException);

      // Authorized doctor succeeds
      mockDoctorAccessService.verifyAccess.mockResolvedValueOnce({ isAuthorized: true, authSource: 'APPOINTMENT' });
      mockRepo.createShareGrant.mockResolvedValueOnce({
        id: 'grant-1',
        medicalRecordId: mockRecordId,
        grantedByDoctorId: 'doc-auth',
        recipientType: 'DOCTOR',
        recipientTarget: 'specialist@clinic.test',
        purpose: 'Second opinion',
        shareToken: 'csg_test_token',
        expiresAt: new Date(Date.now() + 24 * 3600 * 1000),
        isRevoked: false,
        revokedAt: null,
        accessCount: 0,
        createdAt: new Date(),
      });
      const docGrant = await hardenedService.createShareGrant('doc-auth', mockRecordId, shareDto, ['DOCTOR']);
      expect(docGrant.id).toBe('grant-1');

      // Owning patient succeeds
      mockRepo.findProfileByUserId.mockResolvedValueOnce({ id: mockProfileId });
      mockRepo.createShareGrant.mockResolvedValueOnce({
        id: 'grant-2',
        medicalRecordId: mockRecordId,
        grantedByDoctorId: mockUserId,
        recipientType: 'DOCTOR',
        recipientTarget: 'specialist@clinic.test',
        purpose: 'Second opinion',
        shareToken: 'csg_test_token_2',
        expiresAt: new Date(Date.now() + 24 * 3600 * 1000),
        isRevoked: false,
        revokedAt: null,
        accessCount: 0,
        createdAt: new Date(),
      });
      const patGrant = await hardenedService.createShareGrant(mockUserId, mockRecordId, shareDto, ['PATIENT']);
      expect(patGrant.id).toBe('grant-2');

      // Authorized doctor can list and revoke
      mockDoctorAccessService.verifyAccess.mockResolvedValueOnce({ isAuthorized: true, authSource: 'APPOINTMENT' });
      mockRepo.findShareGrantsByRecordId.mockResolvedValueOnce([]);
      expect(await hardenedService.getShareGrants('doc-auth', mockRecordId, ['DOCTOR'])).toEqual([]);

      mockDoctorAccessService.verifyAccess.mockResolvedValueOnce({ isAuthorized: true, authSource: 'APPOINTMENT' });
      mockRepo.revokeShareGrant.mockResolvedValueOnce({ id: 'grant-1', isRevoked: true });
      const revoked = await hardenedService.revokeShareGrant('doc-auth', mockRecordId, 'grant-1', ['DOCTOR']);
      expect(revoked.message).toContain('revoked');

      // Fallback when DoctorPatientAccessService is not injected
      mockRepo.verifyDoctorAccessToPatient.mockResolvedValueOnce(false);
      await expect(
        service.createShareGrant('doc-unauth-fallback', mockRecordId, shareDto, ['DOCTOR']),
      ).rejects.toThrow(ForbiddenException);
    });

    it('uploadRecordWithFile rejects invalid MIME (text/html) and corrupted PNG BEFORE creating medical_records (zero orphan rows)', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.createRecord.mockClear();

      const htmlFile = {
        originalname: 'evil.html',
        mimetype: 'text/html',
        size: 32,
        buffer: Buffer.from('<html><script>alert(1)</script></html>'),
      };
      await expect(
        hardenedService.uploadRecordWithFile(
          mockUserId,
          { title: 'Bad HTML', category: 'OTHER' as any },
          ['PATIENT'],
          htmlFile,
        ),
      ).rejects.toThrow(BadRequestException);
      expect(mockRepo.createRecord).not.toHaveBeenCalled();

      const corruptedPng = {
        originalname: 'fake.png',
        mimetype: 'image/png',
        size: 16,
        buffer: Buffer.from('NOT_A_REAL_PNG_BYTES'),
      };
      await expect(
        hardenedService.uploadRecordWithFile(
          mockUserId,
          { title: 'Corrupt PNG', category: 'IMAGING' as any },
          ['PATIENT'],
          corruptedPng,
        ),
      ).rejects.toThrow(BadRequestException);
      expect(mockRepo.createRecord).not.toHaveBeenCalled();
    });
  });

  describe('softDeleteRecord', () => {
    it('should soft-delete an authorized patient-uploaded record and write audit log', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findRecordById.mockResolvedValue({
        id: mockRecordId,
        patientProfileId: mockProfileId,
        createdById: mockUserId,
        status: 'DRAFT',
        isVerified: false,
        sourceType: 'Uploaded by Patient',
      });
      mockRepo.softDeleteRecord.mockResolvedValue({ id: mockRecordId, isDeleted: true });
      mockRepo.createAuditLog.mockResolvedValue({});

      const result = await service.softDeleteRecord(mockUserId, mockRecordId);

      expect(result).toEqual({ message: 'Medical record soft-deleted successfully' });
      expect(mockRepo.softDeleteRecord).toHaveBeenCalledWith(mockRecordId);
      expect(mockRepo.createAuditLog).toHaveBeenCalledWith({
        medicalRecordId: mockRecordId,
        action: 'SOFT_DELETED',
        performedBy: mockUserId,
      });
    });

    it('should reject deletion when record does not exist', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findRecordById.mockResolvedValue(null);

      await expect(service.softDeleteRecord(mockUserId, 'missing-id')).rejects.toThrow(
        NotFoundException,
      );
      expect(mockRepo.softDeleteRecord).not.toHaveBeenCalled();
    });

    it('should reject cross-patient deletion', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findRecordById.mockResolvedValue({
        id: mockRecordId,
        patientProfileId: 'other-profile-id',
        createdById: 'other-user-id',
        status: 'DRAFT',
        isVerified: false,
        sourceType: 'Uploaded by Patient',
      });

      await expect(service.softDeleteRecord(mockUserId, mockRecordId)).rejects.toThrow(
        ForbiddenException,
      );
      expect(mockRepo.softDeleteRecord).not.toHaveBeenCalled();
    });

    it('should reject deletion of doctor-authored or clinically verified records', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findRecordById.mockResolvedValue({
        id: mockRecordId,
        patientProfileId: mockProfileId,
        createdById: 'doctor-user-1',
        doctorId: 'doctor-profile-1',
        status: 'FINALIZED',
        isVerified: true,
        sourceType: 'Prescribed by Doctor',
      });

      await expect(service.softDeleteRecord(mockUserId, mockRecordId)).rejects.toThrow(
        ForbiddenException,
      );
      expect(mockRepo.softDeleteRecord).not.toHaveBeenCalled();
    });

    it('should reject deletion of archived clinical records', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findRecordById.mockResolvedValue({
        id: mockRecordId,
        patientProfileId: mockProfileId,
        createdById: mockUserId,
        status: 'ARCHIVED',
        isVerified: false,
        sourceType: 'Uploaded by Patient',
      });

      await expect(service.softDeleteRecord(mockUserId, mockRecordId)).rejects.toThrow(
        ForbiddenException,
      );
      expect(mockRepo.softDeleteRecord).not.toHaveBeenCalled();
    });
  });
});
