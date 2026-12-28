import { BadRequestException, ForbiddenException, NotFoundException } from '@nestjs/common';
import { DoctorService } from '../application/use-cases/doctor.service';

describe('Doctor Profile, Facilities, Documents & Credentials Sync', () => {
  const makeRepo = (overrides: Record<string, any> = {}): Record<string, any> => ({
    findProfileByUserId: jest.fn(),
    findDoctorById: jest.fn(),
    updateDoctor: jest.fn(),
    createDoctor: jest.fn(),
    findDoctorByRegistrationNumber: jest.fn().mockResolvedValue(null),
    findDoctorByLicenseNumber: jest.fn().mockResolvedValue(null),
    findDocumentsByDoctorId: jest.fn().mockResolvedValue([]),
    attachDocument: jest.fn(),
    createHistory: jest.fn().mockResolvedValue({}),
    createAuditLog: jest.fn().mockResolvedValue({}),
    assignPrimaryFacility: jest.fn().mockResolvedValue(undefined),
    ...overrides,
  });

  const makeQrService = () => ({
    generateQr: jest.fn().mockResolvedValue({ token: 'qr-tok-1' }),
  });

  const makeLogger = () => ({
    warn: jest.fn(),
    log: jest.fn(),
    error: jest.fn(),
  });

  it('maps assignmentType=PRIMARY to isPrimary=true in getMyProfile()', async () => {
    const repo = makeRepo({
      findProfileByUserId: jest.fn().mockResolvedValue({
        id: 'doc-1',
        userId: 'user-1',
        fullName: 'Dr. Victor Van Doom',
        primarySpecialization: 'Orthopedics',
        secondarySpecializations: [],
        medicalCouncil: 'State Board',
        registrationNumber: 'MD - 2586',
        licenseNumber: 'MD - 2586',
        providerIdentifier: 'DOC-360-629522',
        verificationStatus: 'VERIFIED',
        isDeleted: false,
        qualifications: [],
        certifications: [],
        experiences: [],
        documents: [],
        facilities: [
          {
            id: 'df-1',
            facilityId: 'fac-1',
            assignmentType: 'PRIMARY',
            isActive: true,
            facility: { id: 'fac-1', name: 'Metro General Hospital', facilityType: 'HOSPITAL' },
          },
        ],
        createdAt: new Date('2026-12-17T00:00:00Z'),
        updatedAt: new Date('2026-12-18T00:00:00Z'),
      }),
    });

    const service = new DoctorService(repo as any, makeQrService() as any, makeLogger() as any);
    const profile = await service.getMyProfile('user-1');

    expect(profile.facilities).toHaveLength(1);
    expect(profile.facilities![0]).toMatchObject({
      facilityId: 'fac-1',
      facilityName: 'Metro General Hospital',
      assignmentType: 'PRIMARY',
      isPrimary: true,
    });
  });

  it('preserves verified credentials and logs history on requestCredentialUpdate()', async () => {
    const repo = makeRepo({
      findDoctorById: jest.fn().mockResolvedValue({
        id: 'doc-1',
        userId: 'user-1',
        fullName: 'Dr. Victor Van Doom',
        primarySpecialization: 'Orthopedics',
        medicalCouncil: 'State Board',
        registrationNumber: 'MD - 2586',
        licenseNumber: 'MD - 2586',
        providerIdentifier: 'DOC-360-629522',
        verificationStatus: 'VERIFIED',
        isDeleted: false,
        createdAt: new Date(),
        updatedAt: new Date(),
      }),
      updateDoctor: jest.fn().mockImplementation(async (_id, data) => ({
        id: 'doc-1',
        userId: 'user-1',
        fullName: 'Dr. Victor Van Doom',
        primarySpecialization: 'Orthopedics',
        medicalCouncil: 'State Board',
        registrationNumber: 'MD - 2586',
        licenseNumber: 'MD - 2586',
        providerIdentifier: 'DOC-360-629522',
        verificationStatus: 'VERIFIED',
        verificationNotes: data.verificationNotes,
        isDeleted: false,
        createdAt: new Date(),
        updatedAt: new Date(),
      })),
    });

    const service = new DoctorService(repo as any, makeQrService() as any, makeLogger() as any);
    const result = await service.requestCredentialUpdate('doc-1', 'user-1', {
      registrationNumber: 'MD - 9999',
      medicalCouncil: 'National Board',
    });

    expect(result.status).toBe('PENDING_REVIEW');
    expect(result.doctor.registrationNumber).toBe('MD - 2586');
    expect(result.doctor.medicalCouncil).toBe('State Board');
    expect(repo.createHistory).toHaveBeenCalledWith(
      'doc-1',
      expect.objectContaining({
        action: 'CREDENTIAL_UPDATE_REQUESTED',
        newStatus: 'PENDING_REVIEW',
        performedBy: 'user-1',
      }),
    );
  });

  it('rejects credential update request from another user', async () => {
    const repo = makeRepo({
      findDoctorById: jest.fn().mockResolvedValue({
        id: 'doc-1',
        userId: 'user-1',
        verificationStatus: 'VERIFIED',
      }),
    });
    const service = new DoctorService(repo as any, makeQrService() as any, makeLogger() as any);

    await expect(
      service.requestCredentialUpdate('doc-1', 'other-user', { registrationNumber: 'MD-1' }),
    ).rejects.toThrow(ForbiddenException);
  });

  it('issues scoped registrationUploadToken on self-register and rejects mismatched doctorId', async () => {
    const createdDoc = {
      id: 'doc-new',
      userId: 'user-new',
      fullName: 'Dr. Test',
      primarySpecialization: 'Orthopedics',
      medicalCouncil: 'State Board',
      registrationNumber: 'MD-100',
      licenseNumber: 'MD-100',
      providerIdentifier: 'DOC-360-100',
      verificationStatus: 'PENDING',
      isDeleted: false,
      facilities: [],
      createdAt: new Date(),
      updatedAt: new Date(),
    };
    const repo = makeRepo({
      createDoctor: jest.fn().mockResolvedValue(createdDoc),
      findDoctorById: jest.fn().mockResolvedValue(createdDoc),
    });
    const service = new DoctorService(repo as any, makeQrService() as any, makeLogger() as any);
    const res: any = await service.registerDoctor('user-new', {
      fullName: 'Dr. Test',
      primarySpecialization: 'Orthopedics',
      medicalCouncil: 'State Board',
      registrationNumber: 'MD-100',
      licenseNumber: 'MD-100',
      primaryFacilityId: 'fac-1',
    } as any);

    expect(res.registrationUploadToken).toBeTruthy();
    expect(repo.assignPrimaryFacility).toHaveBeenCalledWith('doc-new', 'fac-1');

    const verified = await service.verifyRegistrationUploadToken('doc-new', res.registrationUploadToken);
    expect(verified.doctorId).toBe('doc-new');

    await expect(
      service.verifyRegistrationUploadToken('other-doc', res.registrationUploadToken),
    ).rejects.toThrow(ForbiddenException);
  });

  it('rejects empty uploadDocument calls with BadRequestException', async () => {
    const repo = makeRepo({
      findDoctorById: jest.fn().mockResolvedValue({ id: 'doc-1', userId: 'user-1' }),
    });
    const service = new DoctorService(repo as any, makeQrService() as any, makeLogger() as any);

    await expect(
      service.uploadDocument('user-1', ['DOCTOR'], 'doc-1', 'AFFILIATION_LETTER', null),
    ).rejects.toThrow(BadRequestException);
  });

  describe('uploadDoctorPhoto format validation & canonical sync', () => {
    const jpegBuf = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01, 0x01, 0x00, 0x00, 0x01]);
    const pngBuf = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d, 0x49, 0x48, 0x44, 0x52]);
    const badBuf = Buffer.from('not-an-image-at-all');

    const makeDoctor = () => ({
      id: 'doc-photo-1',
      userId: 'user-photo-1',
      fullName: 'Dr. Photo Test',
      primarySpecialization: 'Orthopedics',
      medicalCouncil: 'State Board',
      registrationNumber: 'MD-55',
      licenseNumber: 'MD-55',
      providerIdentifier: 'DOC-360-55',
      verificationStatus: 'VERIFIED',
      isDeleted: false,
      createdAt: new Date(),
      updatedAt: new Date(),
    });

    it('accepts .jpeg with image/jpeg or application/octet-stream and syncs users.avatarUrl', async () => {
      const userUpdate = jest.fn().mockResolvedValue({});
      const doc = makeDoctor();
      const repo = makeRepo({
        db: { user: { update: userUpdate } },
        findDoctorById: jest.fn().mockResolvedValue(doc),
        updateDoctor: jest.fn().mockImplementation(async (_id, data) => ({
          ...doc,
          profilePhotoUrl: data.profilePhotoUrl,
        })),
      });
      const service = new DoctorService(repo as any, makeQrService() as any, makeLogger() as any);

      const res = await service.uploadDoctorPhoto('doc-photo-1', 'user-photo-1', ['DOCTOR'], {
        originalname: 'avatar.jpeg',
        mimetype: 'application/octet-stream',
        size: jpegBuf.length,
        buffer: jpegBuf,
      });

      expect(res.success).toBe(true);
      expect(res.photoUrl).toMatch(/^\/api\/v1\/doctors\/photo\/file\/doctor-doc-photo-1-\d+\.jpg$/);
      expect(res.doctor.profilePhotoUrl).toBe(res.photoUrl);
      expect(userUpdate).toHaveBeenCalledWith({
        where: { id: 'user-photo-1' },
        data: { avatarUrl: res.photoUrl },
      });
    });

    it('accepts .png with image/png', async () => {
      const doc = makeDoctor();
      const repo = makeRepo({
        findDoctorById: jest.fn().mockResolvedValue(doc),
        updateDoctor: jest.fn().mockImplementation(async (_id, data) => ({
          ...doc,
          profilePhotoUrl: data.profilePhotoUrl,
        })),
      });
      const service = new DoctorService(repo as any, makeQrService() as any, makeLogger() as any);

      const res = await service.uploadDoctorPhoto('doc-photo-1', 'user-photo-1', ['DOCTOR'], {
        originalname: 'avatar.png',
        mimetype: 'image/png',
        size: pngBuf.length,
        buffer: pngBuf,
      });

      expect(res.photoUrl).toMatch(/\.png$/);
    });

    it('rejects unsupported MIME or non-image buffer with clear message', async () => {
      const repo = makeRepo({ findDoctorById: jest.fn().mockResolvedValue(makeDoctor()) });
      const service = new DoctorService(repo as any, makeQrService() as any, makeLogger() as any);

      await expect(
        service.uploadDoctorPhoto('doc-photo-1', 'user-photo-1', ['DOCTOR'], {
          originalname: 'bad.webp',
          mimetype: 'image/webp',
          size: badBuf.length,
          buffer: badBuf,
        }),
      ).rejects.toThrow('Only JPG, JPEG and PNG image files are supported.');

      await expect(
        service.uploadDoctorPhoto('doc-photo-1', 'user-photo-1', ['DOCTOR'], {
          originalname: 'fake.jpeg',
          mimetype: 'image/jpeg',
          size: badBuf.length,
          buffer: badBuf,
        }),
      ).rejects.toThrow('Only JPG, JPEG and PNG image files are supported.');
    });

    it('rejects files over 2MB and unauthorized callers', async () => {
      const repo = makeRepo({ findDoctorById: jest.fn().mockResolvedValue(makeDoctor()) });
      const service = new DoctorService(repo as any, makeQrService() as any, makeLogger() as any);

      await expect(
        service.uploadDoctorPhoto('doc-photo-1', 'other-user', ['DOCTOR'], {
          originalname: 'avatar.jpg',
          mimetype: 'image/jpeg',
          size: jpegBuf.length,
          buffer: jpegBuf,
        }),
      ).rejects.toThrow(ForbiddenException);

      await expect(
        service.uploadDoctorPhoto('doc-photo-1', 'user-photo-1', ['DOCTOR'], {
          originalname: 'big.jpg',
          mimetype: 'image/jpeg',
          size: 2 * 1024 * 1024 + 1,
          buffer: jpegBuf,
        }),
      ).rejects.toThrow(BadRequestException);
    });
  });

  describe('deleteDocument authorization, verified protection, and storage safety', () => {
    const baseDoctor = {
      id: 'doc-del-1',
      userId: 'user-doc-1',
      verificationStatus: 'PENDING',
    };

    it('allows owning doctor to delete a PENDING document and writes audit log', async () => {
      const repo = makeRepo({
        findDoctorById: jest.fn().mockResolvedValue(baseDoctor),
        findDocumentById: jest.fn().mockResolvedValue({
          id: 'docrec-1',
          doctorProfileId: 'doc-del-1',
          documentType: 'MEDICAL_LICENSE',
          verificationStatus: 'PENDING',
          medicalAttachmentId: null,
        }),
        deleteDocument: jest.fn().mockResolvedValue(undefined),
      });
      const service = new DoctorService(repo as any, makeQrService() as any, makeLogger() as any);

      const res = await service.deleteDocument('user-doc-1', ['DOCTOR'], 'doc-del-1', 'docrec-1');
      expect(res.success).toBe(true);
      expect(res.id).toBe('docrec-1');
      expect(res.sharedAttachmentPreserved).toBe(false);
      expect(repo.createAuditLog).toHaveBeenCalledWith(
        expect.objectContaining({
          doctorProfileId: 'doc-del-1',
          action: 'DOCUMENT_DELETED',
          performedBy: 'user-doc-1',
        }),
      );
      expect(repo.deleteDocument).toHaveBeenCalledWith('docrec-1');
    });

    it('rejects cross-doctor unauthorized deletion with ForbiddenException', async () => {
      const repo = makeRepo({
        findDoctorById: jest.fn().mockResolvedValue(baseDoctor),
        findDocumentById: jest.fn().mockResolvedValue({
          id: 'docrec-1',
          doctorProfileId: 'doc-del-1',
          documentType: 'GOVERNMENT_ID',
          verificationStatus: 'PENDING',
        }),
        deleteDocument: jest.fn(),
      });
      const service = new DoctorService(repo as any, makeQrService() as any, makeLogger() as any);

      await expect(
        service.deleteDocument('other-doctor-user', ['DOCTOR'], 'doc-del-1', 'docrec-1'),
      ).rejects.toThrow(ForbiddenException);
      expect(repo.deleteDocument).not.toHaveBeenCalled();
    });

    it('rejects mismatched doctorId/docId combination with NotFoundException', async () => {
      const repo = makeRepo({
        findDoctorById: jest.fn().mockResolvedValue(baseDoctor),
        findDocumentById: jest.fn().mockResolvedValue({
          id: 'docrec-other',
          doctorProfileId: 'different-doctor-id',
          documentType: 'AFFILIATION_LETTER',
          verificationStatus: 'PENDING',
        }),
        deleteDocument: jest.fn(),
      });
      const service = new DoctorService(repo as any, makeQrService() as any, makeLogger() as any);

      await expect(
        service.deleteDocument('user-doc-1', ['DOCTOR'], 'doc-del-1', 'docrec-other'),
      ).rejects.toThrow(NotFoundException);
      expect(repo.deleteDocument).not.toHaveBeenCalled();
    });

    it('protects VERIFIED documents: blocks doctors, requires reason for admins, and logs history', async () => {
      const repo = makeRepo({
        findDoctorById: jest.fn().mockResolvedValue({ ...baseDoctor, verificationStatus: 'VERIFIED' }),
        findDocumentById: jest.fn().mockResolvedValue({
          id: 'docrec-ver-1',
          doctorProfileId: 'doc-del-1',
          documentType: 'MEDICAL_LICENSE',
          verificationStatus: 'VERIFIED',
          medicalAttachmentId: 'shared-att-1',
        }),
        deleteDocument: jest.fn().mockResolvedValue(undefined),
        createHistory: jest.fn().mockResolvedValue({}),
      });
      const service = new DoctorService(repo as any, makeQrService() as any, makeLogger() as any);

      await expect(
        service.deleteDocument('user-doc-1', ['DOCTOR'], 'doc-del-1', 'docrec-ver-1', 'replacing'),
      ).rejects.toThrow(ForbiddenException);

      await expect(
        service.deleteDocument('admin-1', ['ADMIN'], 'doc-del-1', 'docrec-ver-1'),
      ).rejects.toThrow(BadRequestException);

      const res = await service.deleteDocument(
        'admin-1',
        ['ADMIN'],
        'doc-del-1',
        'docrec-ver-1',
        'Expired license replaced',
      );
      expect(res.success).toBe(true);
      expect(res.sharedAttachmentPreserved).toBe(true);
      expect(repo.createAuditLog).toHaveBeenCalledWith(
        expect.objectContaining({
          action: 'VERIFIED_DOCUMENT_DELETED',
          performedBy: 'admin-1',
        }),
      );
      expect(repo.createHistory).toHaveBeenCalledWith(
        'doc-del-1',
        expect.objectContaining({ action: 'DOCUMENT_DELETED', performedBy: 'admin-1' }),
      );
    });

    it('rejects oversized (>10MB) and invalid-format uploads in uploadDocument', async () => {
      const repo = makeRepo({ findDoctorById: jest.fn().mockResolvedValue(baseDoctor) });
      const service = new DoctorService(repo as any, makeQrService() as any, makeLogger() as any);

      await expect(
        service.uploadDocument('user-doc-1', ['DOCTOR'], 'doc-del-1', 'MEDICAL_LICENSE', {
          originalname: 'huge.pdf',
          size: 10 * 1024 * 1024 + 1,
          buffer: Buffer.from('%PDF-1.4 test'),
        }),
      ).rejects.toThrow(BadRequestException);

      await expect(
        service.uploadDocument('user-doc-1', ['DOCTOR'], 'doc-del-1', 'MEDICAL_LICENSE', {
          originalname: 'script.exe',
          size: 128,
          buffer: Buffer.from('not-a-pdf-or-image'),
        }),
      ).rejects.toThrow(BadRequestException);
    });
  });
});
