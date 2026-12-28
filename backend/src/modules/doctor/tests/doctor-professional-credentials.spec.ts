import { BadRequestException, ForbiddenException } from '@nestjs/common';
import { DoctorService, getDoctorDocumentLabel } from '../application/use-cases/doctor.service';

function makeDoctorFixture(overrides: Record<string, any> = {}) {
  return {
    id: 'doc-1',
    userId: 'user-doc-1',
    fullName: 'Dr. Test One',
    yearsOfExperience: 5,
    primarySpecialization: 'Internal Medicine',
    secondarySpecializations: [],
    clinicalPracticeType: 'HUMAN_HEALTHCARE',
    medicalCouncil: 'State Medical Board',
    registrationNumber: 'REG-001',
    licenseNumber: 'LIC-001',
    providerIdentifier: 'DOC-360-000001',
    verificationStatus: 'PENDING',
    subSpecializations: [],
    clinicalInterests: [],
    servicesOffered: [],
    languagesSpoken: [],
    deaLicense: 'AB1234567',
    educationCredit: '50 CME',
    certificationsText: 'ABIM',
    npdbLetters: 'Cleared 2026',
    personalNpi: '1234567890',
    groupNpi: '0987654321',
    einNumber: '12-3456789',
    isDeleted: false,
    createdAt: new Date('2026-12-28T00:00:00.000Z'),
    updatedAt: new Date('2026-12-28T00:00:00.000Z'),
    ...overrides,
  };
}

describe('Doctor Professional Credentials (USA) — Ownership & Security', () => {
  it('returns all credentials including groupNpi and keeps DEA separate from License in getMyProfile()', async () => {
    const repo: any = {
      findProfileByUserId: jest.fn().mockResolvedValue(makeDoctorFixture()),
    };
    const svc = new DoctorService(repo, {} as any, {} as any);
    const res = await svc.getMyProfile('user-doc-1');

    expect(res.deaLicense).toBe('AB1234567');
    expect(res.licenseNumber).toBe('LIC-001');
    expect(res.deaLicense).not.toBe(res.licenseNumber);
    expect(res.educationCredit).toBe('50 CME');
    expect(res.certificationsText).toBe('ABIM');
    expect(res.npdbLetters).toBe('Cleared 2026');
    expect(res.personalNpi).toBe('1234567890');
    expect(res.groupNpi).toBe('0987654321');
    expect(res.einNumber).toBe('12-3456789');
  });

  it('allows authenticated doctor to update one credential including groupNpi without clearing others and hides sensitive values from history', async () => {
    const stored = makeDoctorFixture();
    const repo: any = {
      findProfileByUserId: jest.fn().mockResolvedValue(stored),
      updateProfessionalCredentials: jest.fn().mockImplementation(async (_id, patch) => ({
        ...stored,
        ...patch,
      })),
      createHistory: jest.fn().mockResolvedValue({}),
    };
    const svc = new DoctorService(repo, {} as any, {} as any);

    const updated = await svc.updateMyProfessionalCredentials('user-doc-1', {
      educationCredit: '75 CME',
      groupNpi: '1122334455',
    });

    expect(repo.updateProfessionalCredentials).toHaveBeenCalledWith('doc-1', {
      educationCredit: '75 CME',
      groupNpi: '1122334455',
    });
    expect(updated.educationCredit).toBe('75 CME');
    expect(updated.groupNpi).toBe('1122334455');
    expect(updated.deaLicense).toBe('AB1234567');
    expect(updated.personalNpi).toBe('1234567890');
    expect(repo.createHistory).toHaveBeenCalledWith(
      'doc-1',
      expect.objectContaining({
        action: 'PROFESSIONAL_CREDENTIALS_UPDATED',
        reason: 'Updated fields: Group NPI, Education Credit',
        performedBy: 'user-doc-1',
      }),
    );
    const reason = repo.createHistory.mock.calls[0][1].reason;
    expect(reason).not.toContain('AB1234567');
    expect(reason).not.toContain('1234567890');
    expect(reason).not.toContain('1122334455');
  });

  it('allows doctor to clear optional credentials (groupNpi, einNumber, educationCredit) with empty string', async () => {
    const stored = makeDoctorFixture();
    const repo: any = {
      findProfileByUserId: jest.fn().mockResolvedValue(stored),
      updateProfessionalCredentials: jest.fn().mockImplementation(async (_id, patch) => ({
        ...stored,
        ...patch,
      })),
      createHistory: jest.fn().mockResolvedValue({}),
    };
    const svc = new DoctorService(repo, {} as any, {} as any);

    const updated = await svc.updateMyProfessionalCredentials('user-doc-1', {
      groupNpi: '',
      educationCredit: '',
      npdbLetters: '',
      einNumber: '123456789',
    });

    expect(repo.updateProfessionalCredentials).toHaveBeenCalledWith('doc-1', {
      groupNpi: null,
      educationCredit: null,
      npdbLetters: null,
      einNumber: '12-3456789',
    });
    expect(updated.groupNpi).toBeUndefined();
    expect(updated.educationCredit).toBeUndefined();
    expect(updated.npdbLetters).toBeUndefined();
    expect(updated.einNumber).toBe('12-3456789');
  });

  it('rejects clearing mandatory DEA or Personal NPI on credential update', async () => {
    const repo: any = {
      findProfileByUserId: jest.fn().mockResolvedValue(makeDoctorFixture()),
      updateProfessionalCredentials: jest.fn(),
      createHistory: jest.fn(),
    };
    const svc = new DoctorService(repo, {} as any, {} as any);

    await expect(
      svc.updateMyProfessionalCredentials('user-doc-1', { deaLicense: '   ' }),
    ).rejects.toThrow(BadRequestException);

    await expect(
      svc.updateMyProfessionalCredentials('user-doc-1', { personalNpi: '' }),
    ).rejects.toThrow(BadRequestException);

    expect(repo.updateProfessionalCredentials).not.toHaveBeenCalled();
  });

  it('rejects invalid Personal NPI, Group NPI, and EIN Number formats', async () => {
    const repo: any = {
      findProfileByUserId: jest.fn().mockResolvedValue(makeDoctorFixture()),
      updateProfessionalCredentials: jest.fn(),
      createHistory: jest.fn(),
    };
    const svc = new DoctorService(repo, {} as any, {} as any);

    await expect(
      svc.updateMyProfessionalCredentials('user-doc-1', { personalNpi: '12345' }),
    ).rejects.toThrow(BadRequestException);

    await expect(
      svc.updateMyProfessionalCredentials('user-doc-1', { groupNpi: 'ABC1234567' }),
    ).rejects.toThrow(BadRequestException);

    await expect(
      svc.updateMyProfessionalCredentials('user-doc-1', { einNumber: 'bad-ein' }),
    ).rejects.toThrow(BadRequestException);

    expect(repo.updateProfessionalCredentials).not.toHaveBeenCalled();
  });

  it('enforces mandatory DEA and Personal NPI on new doctor registration', async () => {
    const repo: any = {
      findProfileByUserId: jest.fn().mockResolvedValue(null),
      findDoctorByRegistrationNumber: jest.fn().mockResolvedValue(null),
      findDoctorByLicenseNumber: jest.fn().mockResolvedValue(null),
      createDoctor: jest.fn(),
    };
    const svc = new DoctorService(repo, {} as any, {} as any);

    await expect(
      svc.registerDoctor('user-new-1', {
        fullName: 'Dr. New One',
        primarySpecialization: 'Cardiology',
        medicalCouncil: 'State Medical Board',
        registrationNumber: 'REG-NEW-1',
        licenseNumber: 'LIC-NEW-1',
        deaLicense: '',
        personalNpi: '1234567890',
      } as any),
    ).rejects.toThrow('DEA is required');

    await expect(
      svc.registerDoctor('user-new-1', {
        fullName: 'Dr. New One',
        primarySpecialization: 'Cardiology',
        medicalCouncil: 'State Medical Board',
        registrationNumber: 'REG-NEW-1',
        licenseNumber: 'LIC-NEW-1',
        deaLicense: 'AB1234567',
        personalNpi: '',
      } as any),
    ).rejects.toThrow('Personal NPI is required');

    expect(repo.createDoctor).not.toHaveBeenCalled();
  });

  it('blocks ADMIN, SUPER_ADMIN, and other doctors from modifying credentials including groupNpi via PUT /doctors/:id', async () => {
    const repo: any = {
      findDoctorById: jest.fn().mockResolvedValue(makeDoctorFixture()),
      updateDoctor: jest.fn(),
      createAuditLog: jest.fn(),
    };
    const svc = new DoctorService(repo, {} as any, {} as any);

    for (const caller of [
      { userId: 'admin-1', roles: ['ADMIN'] },
      { userId: 'super-1', roles: ['SUPER_ADMIN'] },
      { userId: 'other-doc', roles: ['DOCTOR'] },
    ]) {
      await expect(
        svc.updateDoctor('doc-1', { deaLicense: 'NEW999999' }, caller),
      ).rejects.toThrow(ForbiddenException);

      await expect(
        svc.updateDoctor('doc-1', { groupNpi: '1234567890' }, caller),
      ).rejects.toThrow(ForbiddenException);
    }

    expect(repo.updateDoctor).not.toHaveBeenCalled();
  });

  it('maps all 6 legacy and new Professional Documents types to the exact updated display labels', () => {
    expect(getDoctorDocumentLabel('CERTIFICATION_UPLOAD')).toBe('Certification Upload');
    expect(getDoctorDocumentLabel('NPDB_LETTERS_UPLOAD')).toBe('NPDB Letters Upload');
    expect(getDoctorDocumentLabel('LICENSE_UPLOAD')).toBe('License Upload');
    expect(getDoctorDocumentLabel('MEDICAL_LICENSE')).toBe('Certification Upload');
    expect(getDoctorDocumentLabel('GOVERNMENT_ID')).toBe('NPDB Letters Upload');
    expect(getDoctorDocumentLabel('AFFILIATION_LETTER')).toBe('License Upload');
    expect(getDoctorDocumentLabel('DEGREE_CERTIFICATE')).toBe('Degree Certificate');
    expect(getDoctorDocumentLabel('BOARD_CERTIFICATE')).toBe('Board Certificate');
  });

  it('persists officeAddress and licenseExpiryDate alias in updateDoctor without overwriting omitted fields', async () => {
    const stored = makeDoctorFixture({
      officeAddress: '100 Old Ave, Suite 1',
      registrationExpiryDate: new Date('2028-05-01T00:00:00.000Z'),
    });
    const repo: any = {
      findDoctorById: jest.fn().mockResolvedValue(stored),
      updateDoctor: jest.fn().mockImplementation(async (_id, patch) => ({
        ...stored,
        ...patch,
      })),
      createAuditLog: jest.fn().mockResolvedValue({}),
    };
    const svc = new DoctorService(repo, {} as any, {} as any);

    const updated = await svc.updateDoctor(
      'doc-1',
      {
        officeAddress: '  200 New Blvd, Suite 4B  ',
        licenseExpiryDate: '2030-09-15',
      },
      { userId: 'admin-1', roles: ['ADMIN'] },
    );

    expect(repo.updateDoctor).toHaveBeenCalledWith(
      'doc-1',
      expect.objectContaining({
        officeAddress: '200 New Blvd, Suite 4B',
        registrationExpiryDate: '2030-09-15',
      }),
    );
    expect(updated.officeAddress).toBe('200 New Blvd, Suite 4B');
    expect(updated.primarySpecialization).toBe('Internal Medicine');
    expect(updated.licenseNumber).toBe('LIC-001');
  });
});
