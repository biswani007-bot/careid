import { Test, TestingModule } from '@nestjs/testing';
import { NotFoundException, ForbiddenException } from '@nestjs/common';
import { PetService } from '../application/use-cases/pet.service';
import { IPetRepository } from '../domain/repositories/pet.repository.interface';
import { PetRecord, PetVaccination } from '../domain/entities/pet.entity';
import { DatabaseService } from '@database/database.service';

describe('PetService', () => {
  let service: PetService;
  let mockRepo: jest.Mocked<IPetRepository>;

  const mockPet: PetRecord = {
    id: 'pet-1',
    ownerUserId: 'user-1',
    name: 'Max',
    species: 'DOG',
    breed: 'Golden Retriever',
    age: 3,
    dob: '2023-01-01',
    gender: 'MALE',
    weight: 25.5,
    microchipId: '985141002341592',
    notes: 'Friendly',
    vaccinations: [],
    createdAt: new Date(),
    updatedAt: new Date(),
  };

  const mockVaccination: PetVaccination = {
    id: 'vac-1',
    petId: 'pet-1',
    vaccineName: 'Rabies Booster',
    administeredDate: '2026-02-15',
    dueDate: '2027-02-15',
    batchNumber: 'RB-102',
    veterinarian: 'Dr. Smith',
    clinicName: 'Pet Clinic',
    notes: 'No reaction',
    createdAt: new Date(),
  };

  beforeEach(async () => {
    mockRepo = {
      createPet: jest.fn().mockResolvedValue(mockPet),
      findPets: jest.fn().mockResolvedValue({
        data: [mockPet],
        total: 1,
        page: 1,
        limit: 20,
      }),
      findVeterinaryPetOwners: jest.fn().mockResolvedValue({ items: [], hasMore: false }),
      hasVeterinaryPetAccess: jest.fn().mockResolvedValue(false),
      findPetsForVeterinarian: jest.fn().mockResolvedValue({
        data: [mockPet],
        total: 1,
        page: 1,
        limit: 20,
      }),
      findPetById: jest.fn().mockResolvedValue(mockPet),
      updatePet: jest.fn().mockImplementation(async (id, updates) => ({
        ...mockPet,
        ...updates,
      })),
      deletePet: jest.fn().mockResolvedValue(true),
      addVaccination: jest.fn().mockResolvedValue(mockVaccination),
      getVaccinations: jest.fn().mockResolvedValue([mockVaccination]),
      addClinicalRecord: jest.fn().mockResolvedValue({
        id: 'clin-1',
        petId: 'pet-1',
        doctorId: 'doc-1',
        doctorName: 'Dr. Clinician',
        diagnosis: 'Healthy Checkup',
        treatmentPlan: 'None',
        notes: 'Routine',
        weightKg: 12.5,
        temperatureC: 38.5,
        createdAt: new Date(),
      }),
      getClinicalRecords: jest.fn().mockResolvedValue([]),
      findSpecies: jest.fn().mockResolvedValue([]),
      findSpeciesByName: jest.fn().mockResolvedValue(null),
      createSpecies: jest.fn().mockImplementation(async (d) => ({
        id: 'species-1',
        name: d.name,
        label: d.label,
        isActive: d.isActive ?? true,
        createdAt: new Date(),
        updatedAt: new Date(),
      })),
      updateSpecies: jest.fn().mockImplementation(async (id, u) => ({
        id,
        name: 'DOG',
        label: u.label ?? 'Canine (Dog)',
        isActive: u.isActive ?? true,
        createdAt: new Date(),
        updatedAt: new Date(),
      })),
    };

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        PetService,
        {
          provide: 'IPetRepository',
          useValue: mockRepo,
        },
      ],
    }).compile();

    service = module.get<PetService>(PetService);
  });

  it('should create a pet record', async () => {
    const res = await service.createPet('user-1', {
      name: 'Max',
      species: 'DOG',
      breed: 'Golden Retriever',
      age: 3,
    });

    expect(res).toBeDefined();
    expect(res.id).toBe('pet-1');
    expect(res.name).toBe('Max');
    expect(mockRepo.createPet).toHaveBeenCalled();
  });

  it('should list pets for owner', async () => {
    const res = await service.getPets('user-1', ['PATIENT'], {});
    expect(res.data.length).toBe(1);
    expect(mockRepo.findPets).toHaveBeenCalledWith(expect.objectContaining({ ownerUserId: 'user-1' }));
  });

  it('should list all pets for admin without user scope restriction', async () => {
    const res = await service.getPets('admin-1', ['ADMIN'], {});
    expect(res.data.length).toBe(1);
    expect(mockRepo.findPets).toHaveBeenCalledWith(expect.objectContaining({ ownerUserId: undefined }));
  });

  it('should get pet by ID for owner', async () => {
    const res = await service.getPetById('pet-1', 'user-1', ['PATIENT']);
    expect(res.id).toBe('pet-1');
  });

  it('should throw ForbiddenException if other user attempts to get pet', async () => {
    await expect(service.getPetById('pet-1', 'user-other', ['PATIENT'])).rejects.toThrow(ForbiddenException);
  });

  it('should update pet for owner', async () => {
    const res = await service.updatePet('pet-1', 'user-1', ['PATIENT'], { weight: 26.0 });
    expect(res.weight).toBe(26.0);
  });

  it('should delete pet for owner', async () => {
    const res = await service.deletePet('pet-1', 'user-1', ['PATIENT']);
    expect(res.success).toBe(true);
    expect(mockRepo.deletePet).toHaveBeenCalledWith('pet-1');
  });

  it('should add vaccination to pet', async () => {
    const res = await service.addVaccination('pet-1', 'user-1', ['PATIENT'], {
      vaccineName: 'Rabies Booster',
      administeredDate: '2026-02-15',
    });
    expect(res.id).toBe('vac-1');
    expect(mockRepo.addVaccination).toHaveBeenCalled();
  });

  it('should get vaccinations for pet', async () => {
    const list = await service.getVaccinations('pet-1', 'user-1', ['PATIENT']);
    expect(list.length).toBe(1);
    expect(list[0].vaccineName).toBe('Rabies Booster');
  });

  describe('Veterinary Clinical Authorization & Access Control (B2-01 & User Condition 4)', () => {
    it('should strictly deny ordinary human-health doctor (DOCTOR role) without veterinary accreditation from accessing pet records', async () => {
      mockRepo.findPetById.mockResolvedValueOnce(mockPet);

      await expect(
        service.getPetById('pet-1', 'human-cardiologist-1', ['DOCTOR']),
      ).rejects.toThrow(
        /active, verified veterinary profile/,
      );
    });

    it('should strictly deny ordinary human-health doctor from adding clinical records to a pet', async () => {
      mockRepo.findPetById.mockResolvedValueOnce(mockPet);

      await expect(
        service.addClinicalRecord('pet-1', 'human-cardiologist-1', ['DOCTOR'], {
          diagnosis: 'Suspected Arrhythmia',
        }),
      ).rejects.toThrow(
        /active, verified veterinary profile/,
      );
    });

    function withVerifiedProfile(fullName = 'Fictional Veterinarian') {
      return new PetService(mockRepo, {
        doctorProfile: { findFirst: jest.fn().mockResolvedValue({ fullName }) },
        patientProfile: { findUnique: jest.fn().mockResolvedValue({ userId: mockPet.ownerUserId }) },
      } as unknown as DatabaseService);
    }

    it('checks an exact animal grant and denies another animal with the same guardian', async () => {
      const scopedService = withVerifiedProfile();
      mockRepo.hasVeterinaryPetAccess.mockImplementation(async (_id: string, petId: string) => petId === mockPet.id);
      await expect(scopedService.getPetById(mockPet.id, 'vet-user', ['VETERINARIAN']))
        .resolves.toMatchObject({ id: mockPet.id });
      mockRepo.findPetById.mockResolvedValueOnce({ ...mockPet, id: 'sibling-pet' });
      await expect(scopedService.getPetById('sibling-pet', 'vet-user', ['VETERINARIAN']))
        .rejects.toThrow(ForbiddenException);
      expect(mockRepo.hasVeterinaryPetAccess).toHaveBeenCalledWith('vet-user', 'sibling-pet');
    });

    it('queries the guardian directory only as a verified veterinarian using the authenticated identity', async () => {
      await expect(service.getVeterinaryPetOwners(undefined, {})).rejects.toThrow(ForbiddenException);
      await expect(service.getVeterinaryPetOwners('unverified-user', {})).rejects.toThrow(ForbiddenException);
      expect(mockRepo.findVeterinaryPetOwners).not.toHaveBeenCalled();
      await expect(withVerifiedProfile().getVeterinaryPetOwners('vet-user', { page: 2, limit: 5 }))
        .resolves.toEqual({ items: [], hasMore: false });
      expect(mockRepo.findVeterinaryPetOwners).toHaveBeenCalledWith('vet-user', 2, 5);
    });

    it('does not authorize care using only vaccination display text', async () => {
      mockRepo.findPetById.mockResolvedValueOnce({
        ...mockPet,
        vaccinations: [{ ...mockVaccination, veterinarian: 'vet-user' }],
      });
      await expect(withVerifiedProfile().getVaccinations(mockPet.id, 'vet-user', ['VETERINARIAN']))
        .rejects.toThrow(ForbiddenException);
    });

    it('uses scoped listing even when a veterinarian requests an owner profile', async () => {
      await withVerifiedProfile().getPetsByPatientProfile('patient-profile', 'vet-user', ['VETERINARIAN']);
      expect(mockRepo.findPetsForVeterinarian).toHaveBeenCalledWith('vet-user', { ownerUserId: mockPet.ownerUserId, limit: 100 });
      expect(mockRepo.findPets).not.toHaveBeenCalled();
    });

    it('should strictly deny unauthorized veterinarian with no prior record, vaccination, or appointment relationship', async () => {
      // Pet has no clinical records or vaccinations authored by this stranger vet
      const unassignedPet: PetRecord = {
        ...mockPet,
        clinicalRecords: [],
        vaccinations: [],
      };
      mockRepo.findPetById.mockResolvedValueOnce(unassignedPet);

      await expect(
        service.getPetById('pet-1', 'stranger-vet-999', ['VETERINARIAN']),
      ).rejects.toThrow(ForbiddenException);
    });

    it('should strictly deny unauthorized clinical record addition from unassigned veterinarian', async () => {
      const unassignedPet: PetRecord = {
        ...mockPet,
        clinicalRecords: [],
        vaccinations: [],
      };
      mockRepo.findPetById.mockResolvedValueOnce(unassignedPet);

      await expect(
        service.addClinicalRecord('pet-1', 'stranger-vet-999', ['VETERINARIAN'], {
          diagnosis: 'Suspected Fracture',
          treatmentPlan: 'X-ray',
        }),
      ).rejects.toThrow(ForbiddenException);
    });

    it('does not treat ownership as authority to document a veterinary encounter', async () => {
      await expect(service.addClinicalRecord(mockPet.id, mockPet.ownerUserId, ['DOCTOR'], {
        diagnosis: 'Fictional exam',
      })).rejects.toThrow(ForbiddenException);
      expect(mockRepo.addClinicalRecord).not.toHaveBeenCalled();
    });

    it('rejects a whitespace-only diagnosis and preserves supplied numeric values', async () => {
      const scoped = withVerifiedProfile();
      mockRepo.hasVeterinaryPetAccess.mockResolvedValue(true);
      await expect(scoped.addClinicalRecord(mockPet.id, 'vet-user', ['VETERINARIAN'], {
        diagnosis: '   ',
      })).rejects.toThrow('Clinical diagnosis is required');
      expect(mockRepo.addClinicalRecord).not.toHaveBeenCalled();
      await scoped.addClinicalRecord(mockPet.id, 'vet-user', ['VETERINARIAN'], {
        diagnosis: ' Fictional exam ', weightKg: 0, temperatureC: 0,
      });
      expect(mockRepo.addClinicalRecord).toHaveBeenCalledWith(mockPet.id, expect.objectContaining({
        diagnosis: 'Fictional exam', weightKg: 0, temperatureC: 0, doctorId: 'vet-user',
      }));
    });

    it('persists and returns the verified veterinarian identity from the authenticated profile', async () => {
      mockRepo.hasVeterinaryPetAccess.mockResolvedValueOnce(true);
      mockRepo.addClinicalRecord.mockImplementationOnce(async (_petId, input) => ({
        ...input, id: 'clin-new', createdAt: new Date(),
      }));
      const clientPayload = {
        diagnosis: 'Fictional exam',
        doctorId: 'different-user',
        doctorName: 'Untrusted name',
      };
      const record = await withVerifiedProfile(' Fictional Veterinarian ').addClinicalRecord(
        mockPet.id, 'vet-user', ['VETERINARIAN'], clientPayload,
      );
      const identity = { doctorId: 'vet-user', doctorName: 'Fictional Veterinarian' };
      expect(mockRepo.addClinicalRecord).toHaveBeenCalledWith(mockPet.id, expect.objectContaining(identity));
      expect(record).toMatchObject(identity);
    });

    it('leaves the display name absent when the verified profile name is blank', async () => {
      mockRepo.hasVeterinaryPetAccess.mockResolvedValueOnce(true);
      mockRepo.addClinicalRecord.mockImplementationOnce(async (_petId, input) => ({
        ...input, id: 'clin-new', createdAt: new Date(),
      }));
      const record = await withVerifiedProfile('   ').addClinicalRecord(
        mockPet.id, 'vet-user', ['VETERINARIAN'], { diagnosis: 'Fictional exam' },
      );
      expect(record.doctorId).toBe('vet-user');
      expect(record.doctorName).toBeUndefined();
      expect(mockRepo.addClinicalRecord).toHaveBeenCalledWith(
        mockPet.id, expect.objectContaining({ doctorId: 'vet-user', doctorName: undefined }),
      );
    });

    it('should reject non-veterinary human doctor from calling getPets with 403 Forbidden', async () => {
      await expect(
        service.getPets('human-cardiologist-1', ['DOCTOR'], {}),
      ).rejects.toThrow(
        /Veterinary clinical access denied: Ordinary human healthcare providers are not authorized for veterinary records/,
      );
    });

    it('should allow accredited veterinarian to list practice companion animals via getPetsForVeterinarian', async () => {
      const res = await withVerifiedProfile().getPetsForVeterinarian('vet-1', ['VETERINARIAN'], { species: 'DOG' });
      expect(res.data).toHaveLength(1);
      expect(res.data[0].id).toBe('pet-1');
      expect(mockRepo.findPetsForVeterinarian).toHaveBeenCalled();
    });

    it('does not fall back from a missing profile to an owner identifier', async () => {
      await expect(service.getPetsByPatientProfile('patient-prof-1', 'human-doc-1', ['DOCTOR']))
        .rejects.toThrow('Patient profile not found');
      expect(mockRepo.findPets).not.toHaveBeenCalled();
    });
  });
});

