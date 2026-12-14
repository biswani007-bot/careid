import { BadRequestException, ConflictException, NotFoundException } from '@nestjs/common';
import { PatientService } from '../application/use-cases/patient.service';
import { IPatientRepository } from '../domain/repositories/patient.repository.interface';

describe('PatientService — Emergency Contacts CRUD', () => {
  let service: PatientService;
  let repo: jest.Mocked<IPatientRepository>;

  const now = new Date('2026-12-14T10:00:00.000Z');
  const profileA = {
    id: 'profile-a',
    userId: 'user-a',
    patientNumber: 'PT-1',
    firstName: 'Synthetic',
    lastName: 'Patient',
    dateOfBirth: null,
    gender: null,
    bloodGroup: null,
    address: null,
    onboardingStep: 5,
    status: 'ACTIVE',
    createdAt: now,
    updatedAt: now,
  };

  beforeEach(() => {
    repo = {
      findProfileByUserId: jest.fn(),
      findProfileById: jest.fn(),
      createProfile: jest.fn(),
      updateProfile: jest.fn(),
      createEmergencyContact: jest.fn(),
      updateEmergencyContact: jest.fn(),
      findEmergencyContactByProfileId: jest.fn(),
      listEmergencyContacts: jest.fn(),
      findEmergencyContactById: jest.fn(),
      updateEmergencyContactById: jest.fn(),
      deleteEmergencyContactById: jest.fn(),
      createInsurancePolicy: jest.fn(),
      updateInsurancePolicy: jest.fn(),
      findInsurancePolicyByProfileId: jest.fn(),
      createHealthCard: jest.fn(),
      findHealthCardByProfileId: jest.fn(),
      createFamilyConsent: jest.fn(),
      findConsentById: jest.fn(),
      updateConsentStatus: jest.fn(),
      createFamilyMember: jest.fn(),
      createProfileAuditLog: jest.fn().mockResolvedValue(undefined),
      findProfileAuditLogs: jest.fn(),
      getDashboardAggregates: jest.fn(),
      deletePatientAccount: jest.fn(),
    } as unknown as jest.Mocked<IPatientRepository>;

    service = new PatientService(repo);
    repo.findProfileByUserId.mockResolvedValue(profileA);
  });

  it('lists emergency contacts for authenticated patient', async () => {
    repo.listEmergencyContacts.mockResolvedValue([
      {
        id: 'ec-1',
        patientProfileId: 'profile-a',
        name: 'Primary Contact',
        relationship: 'Spouse',
        phone: '+16505550101',
        isPrimary: true,
        createdAt: now,
        updatedAt: now,
      },
      {
        id: 'ec-2',
        patientProfileId: 'profile-a',
        name: 'Backup Contact',
        relationship: 'Parent',
        phone: '+919876543210',
        isPrimary: false,
        createdAt: now,
        updatedAt: now,
      },
    ]);

    const result = await service.listEmergencyContacts('user-a');
    expect(repo.findProfileByUserId).toHaveBeenCalledWith('user-a');
    expect(repo.listEmergencyContacts).toHaveBeenCalledWith('profile-a');
    expect(result).toHaveLength(2);
    expect(result[0]).toMatchObject({
      id: 'ec-1',
      name: 'Primary Contact',
      phone: '+16505550101',
      relationship: 'Spouse',
      isPrimary: true,
    });
    expect(result[1].isPrimary).toBe(false);
  });

  it('normalizes international phone numbers and creates contact', async () => {
    repo.listEmergencyContacts.mockResolvedValue([]);
    repo.createEmergencyContact.mockResolvedValue({
      id: 'ec-new',
      patientProfileId: 'profile-a',
      name: 'Ravi Test',
      relationship: 'Sibling',
      phone: '+919876543210',
      isPrimary: true,
      createdAt: now,
      updatedAt: now,
    });

    const created = await service.createEmergencyContact('user-a', {
      name: '  Ravi Test  ',
      relationship: '  Sibling ',
      phone: '+91 (987) 654-3210',
      isPrimary: true,
    });

    expect(repo.createEmergencyContact).toHaveBeenCalledWith('profile-a', {
      name: 'Ravi Test',
      relationship: 'Sibling',
      phone: '+919876543210',
      isPrimary: true,
    });
    expect(created.id).toBe('ec-new');
    expect(created.phone).toBe('+919876543210');
    expect(created.isPrimary).toBe(true);
    expect(repo.createProfileAuditLog).toHaveBeenCalledWith(
      'profile-a',
      'EMERGENCY_CONTACT_CREATED',
      'emergencyContacts',
      undefined,
      'Ravi Test (Sibling)',
      'user-a',
    );
  });

  it('rejects invalid phone numbers with 400 BadRequest', async () => {
    await expect(
      service.createEmergencyContact('user-a', {
        name: 'Short Phone',
        relationship: 'Friend',
        phone: '123',
      }),
    ).rejects.toThrow(BadRequestException);
    expect(repo.createEmergencyContact).not.toHaveBeenCalled();
  });

  it('rejects duplicate phone numbers per user with 409 Conflict', async () => {
    repo.listEmergencyContacts.mockResolvedValue([
      {
        id: 'ec-1',
        patientProfileId: 'profile-a',
        name: 'Existing Contact',
        relationship: 'Spouse',
        phone: '+16505550101',
        isPrimary: true,
        createdAt: now,
        updatedAt: now,
      },
    ]);

    await expect(
      service.createEmergencyContact('user-a', {
        name: 'Duplicate',
        relationship: 'Friend',
        phone: '+1 (650) 555-0101',
      }),
    ).rejects.toThrow(ConflictException);
    expect(repo.createEmergencyContact).not.toHaveBeenCalled();
  });

  it('maps database P2002 unique violation to 409 Conflict', async () => {
    repo.listEmergencyContacts.mockResolvedValue([]);
    repo.createEmergencyContact.mockRejectedValue({ code: 'P2002' });

    await expect(
      service.createEmergencyContact('user-a', {
        name: 'Race Duplicate',
        relationship: 'Friend',
        phone: '+16505550199',
      }),
    ).rejects.toThrow(ConflictException);
  });

  it('prevents updating a contact belonging to another user (404)', async () => {
    repo.findEmergencyContactById.mockResolvedValue(null);

    await expect(
      service.updateEmergencyContact('user-a', 'ec-other-user', { name: 'Hacked' }),
    ).rejects.toThrow(NotFoundException);
    expect(repo.updateEmergencyContactById).not.toHaveBeenCalled();
  });

  it('rejects updating to a phone already used by another contact of the same user (409)', async () => {
    repo.findEmergencyContactById.mockResolvedValue({
      id: 'ec-2',
      patientProfileId: 'profile-a',
      name: 'Second',
      relationship: 'Parent',
      phone: '+16505550202',
      isPrimary: false,
      createdAt: now,
      updatedAt: now,
    });
    repo.listEmergencyContacts.mockResolvedValue([
      {
        id: 'ec-1',
        patientProfileId: 'profile-a',
        name: 'First',
        relationship: 'Spouse',
        phone: '+16505550101',
        isPrimary: true,
        createdAt: now,
        updatedAt: now,
      },
      {
        id: 'ec-2',
        patientProfileId: 'profile-a',
        name: 'Second',
        relationship: 'Parent',
        phone: '+16505550202',
        isPrimary: false,
        createdAt: now,
        updatedAt: now,
      },
    ]);

    await expect(
      service.updateEmergencyContact('user-a', 'ec-2', { phone: '+1 650-555-0101' }),
    ).rejects.toThrow(ConflictException);
  });

  it('updates contact and promotes primary when requested', async () => {
    repo.findEmergencyContactById.mockResolvedValue({
      id: 'ec-2',
      patientProfileId: 'profile-a',
      name: 'Second',
      relationship: 'Parent',
      phone: '+16505550202',
      isPrimary: false,
      createdAt: now,
      updatedAt: now,
    });
    repo.updateEmergencyContactById.mockResolvedValue({
      id: 'ec-2',
      patientProfileId: 'profile-a',
      name: 'Second Updated',
      relationship: 'Guardian',
      phone: '+16505550202',
      isPrimary: true,
      createdAt: now,
      updatedAt: now,
    });

    const updated = await service.updateEmergencyContact('user-a', 'ec-2', {
      name: 'Second Updated',
      relationship: 'Guardian',
      isPrimary: true,
    });

    expect(repo.updateEmergencyContactById).toHaveBeenCalledWith('ec-2', 'profile-a', {
      name: 'Second Updated',
      relationship: 'Guardian',
      isPrimary: true,
    });
    expect(updated.isPrimary).toBe(true);
    expect(updated.name).toBe('Second Updated');
  });

  it('prevents deleting another user contact (404)', async () => {
    repo.findEmergencyContactById.mockResolvedValue(null);

    await expect(service.deleteEmergencyContact('user-a', 'ec-other')).rejects.toThrow(
      NotFoundException,
    );
    expect(repo.deleteEmergencyContactById).not.toHaveBeenCalled();
  });

  it('deletes owned contact and records audit log', async () => {
    repo.findEmergencyContactById.mockResolvedValue({
      id: 'ec-1',
      patientProfileId: 'profile-a',
      name: 'Primary Contact',
      relationship: 'Spouse',
      phone: '+16505550101',
      isPrimary: true,
      createdAt: now,
      updatedAt: now,
    });
    repo.deleteEmergencyContactById.mockResolvedValue(undefined);

    const res = await service.deleteEmergencyContact('user-a', 'ec-1');
    expect(res).toEqual({ success: true, deletedId: 'ec-1' });
    expect(repo.deleteEmergencyContactById).toHaveBeenCalledWith('ec-1', 'profile-a');
    expect(repo.createProfileAuditLog).toHaveBeenCalledWith(
      'profile-a',
      'EMERGENCY_CONTACT_DELETED',
      'emergencyContacts',
      'Primary Contact (Spouse)',
      undefined,
      'user-a',
    );
  });
});
