import { ForbiddenException, NotFoundException } from '@nestjs/common';
import { PetRepository } from '../infrastructure/database/pet.repository';
import { PetService } from '../application/use-cases/pet.service';
import { PetPhotoService } from '../application/use-cases/pet-photo.service';

describe('Safe Pet Soft Delete & Clinical Data Preservation', () => {
  it('PetRepository.deletePet soft-deletes via updateMany and never calls pet.delete', async () => {
    const updateManyPet = jest.fn().mockResolvedValue({ count: 1 });
    const deletePetHard = jest.fn();
    const updateManyQr = jest.fn().mockResolvedValue({ count: 1 });
    const tx = {
      pet: { updateMany: updateManyPet, delete: deletePetHard },
      qrCode: { updateMany: updateManyQr },
    };
    const db = {
      $transaction: jest.fn(async (fn: any) => fn(tx)),
      pet: { delete: deletePetHard },
    } as any;

    const repo = new PetRepository(db);
    const result = await repo.deletePet('pet-1');

    expect(result).toBe(true);
    expect(deletePetHard).not.toHaveBeenCalled();
    expect(updateManyPet).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { id: 'pet-1', isDeleted: false },
        data: expect.objectContaining({ isDeleted: true }),
      }),
    );
    expect(updateManyQr).toHaveBeenCalledWith({
      where: { petId: 'pet-1', status: 'ACTIVE' },
      data: { status: 'REVOKED' },
    });
  });

  it('PetRepository.findPetById returns null for soft-deleted pets', async () => {
    const db = {
      pet: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'pet-1',
          ownerUserId: 'owner-1',
          name: 'Roxy',
          species: 'DOG',
          isDeleted: true,
        }),
      },
    } as any;

    const repo = new PetRepository(db);
    const found = await repo.findPetById('pet-1');
    expect(found).toBeNull();
  });

  it('PetService.deletePet rejects non-owners and handles repeated deletes safely', async () => {
    const repo = {
      findPetById: jest
        .fn()
        .mockResolvedValueOnce({ id: 'pet-1', ownerUserId: 'owner-1' })
        .mockResolvedValueOnce({ id: 'pet-1', ownerUserId: 'owner-1' })
        .mockResolvedValueOnce(null),
      deletePet: jest.fn().mockResolvedValue(true),
    } as any;

    const service = new PetService(repo);

    await expect(service.deletePet('pet-1', 'other-user', ['PATIENT'])).rejects.toThrow(
      ForbiddenException,
    );
    expect(repo.deletePet).not.toHaveBeenCalled();

    const first = await service.deletePet('pet-1', 'owner-1', ['PATIENT']);
    expect(first).toEqual({ success: true });
    expect(repo.deletePet).toHaveBeenCalledTimes(1);

    await expect(service.deletePet('pet-1', 'owner-1', ['PATIENT'])).rejects.toThrow(
      NotFoundException,
    );
  });

  it('allows re-registering same name (Meow) with distinct ID, excludes deleted pet, and preserves clinical records', async () => {
    const store: any[] = [];
    const clinicalRecords: any[] = [];
    let seq = 0;

    const db = {
      pet: {
        create: jest.fn(async ({ data }: any) => {
          seq += 1;
          const row = {
            id: `pet-meow-${seq}`,
            ...data,
            isDeleted: false,
            deletedAt: null,
            createdAt: new Date(),
            updatedAt: new Date(),
            vaccinations: [],
            clinicalRecords: [],
            owner: { patientProfile: null },
          };
          store.push(row);
          return row;
        }),
        findMany: jest.fn(async ({ where }: any) => {
          return store.filter(
            (p) =>
              (where.isDeleted === undefined || p.isDeleted === where.isDeleted) &&
              (!where.ownerUserId || p.ownerUserId === where.ownerUserId) &&
              (!where.id?.in || where.id.in.includes(p.id)),
          );
        }),
        count: jest.fn(async ({ where }: any) => {
          return store.filter(
            (p) =>
              (where.isDeleted === undefined || p.isDeleted === where.isDeleted) &&
              (!where.ownerUserId || p.ownerUserId === where.ownerUserId) &&
              (!where.id?.in || where.id.in.includes(p.id)),
          ).length;
        }),
        findUnique: jest.fn(async ({ where }: any) => {
          return store.find((p) => p.id === where.id) ?? null;
        }),
        updateMany: jest.fn(async ({ where, data }: any) => {
          let count = 0;
          for (const p of store) {
            if (p.id === where.id && p.isDeleted === where.isDeleted) {
              Object.assign(p, data);
              count += 1;
            }
          }
          return { count };
        }),
      },
      qrCode: { updateMany: jest.fn().mockResolvedValue({ count: 0 }) },
      appointment: { findMany: jest.fn(async () => [{ petId: 'pet-meow-1' }, { petId: 'pet-meow-2' }]) },
      petClinicalRecord: {
        findMany: jest.fn(async ({ where }: any) =>
          clinicalRecords.filter((r) => r.petId === where?.petId),
        ),
      },
      petVaccination: { findMany: jest.fn(async () => []) },
      $queryRaw: jest.fn(async () => store.map((p) => ({ id: p.id }))),
      $transaction: jest.fn(async (fn: any) => fn(db)),
    } as any;

    const repo = new PetRepository(db);
    const service = new PetService(repo);

    // 1. Register first "Meow" and attach historical clinical record
    const firstMeow = await service.createPet('owner-1', { name: 'Meow', species: 'CAT' } as any);
    clinicalRecords.push({ id: 'rec-1', petId: firstMeow.id, diagnosis: 'Annual wellness' });

    // 2. Soft-delete first "Meow"
    await service.deletePet(firstMeow.id, 'owner-1', ['PATIENT']);

    // 3. Re-register another pet named "Meow"
    const secondMeow = await service.createPet('owner-1', { name: 'Meow', species: 'CAT' } as any);

    expect(secondMeow.id).not.toBe(firstMeow.id);

    // 4. Only new active Meow appears in owner and vet active lists
    const activeList = await service.getPets('owner-1', ['PATIENT'], {});
    expect(activeList.data.map((p: any) => p.id)).toEqual([secondMeow.id]);
    expect(activeList.total).toBe(1);

    const vetList = await repo.findPetsForVeterinarian('vet-1', { ownerUserId: 'owner-1' });
    expect(vetList.data.map((p: any) => p.id)).toEqual([secondMeow.id]);

    // 5. Historical clinical record remains linked to original pet in DB
    expect(clinicalRecords.find((r) => r.petId === firstMeow.id)).toBeDefined();

    // 6. Deleted pet cannot be updated or assigned new clinical records
    await expect(
      service.updatePet(firstMeow.id, 'owner-1', ['PATIENT'], { weight: 5 } as any),
    ).rejects.toThrow(NotFoundException);
    await expect(
      service.addClinicalRecord(firstMeow.id, 'vet-1', ['DOCTOR'], { title: 'Test' } as any),
    ).rejects.toThrow(NotFoundException);
  });

  it('PetPhotoService excludes soft-deleted pets while preserving active pet photo lookup', async () => {
    const db = {
      pet: {
        findUnique: jest
          .fn()
          .mockResolvedValueOnce({ id: 'pet-del', ownerUserId: 'owner-1', photoKey: 'k.jpg', isDeleted: true })
          .mockResolvedValueOnce({ id: 'pet-act', ownerUserId: 'owner-1', photoKey: null, isDeleted: false }),
      },
    } as any;

    const photoService = new PetPhotoService(db);
    await expect(photoService.retrieve('owner-1', 'pet-del')).rejects.toThrow(NotFoundException);
    await expect(photoService.retrieve('owner-1', 'pet-act')).rejects.toThrow('Photo unavailable');
  });

  it('PetService preserves photoUrl with cache-busting query in getPets and getPetById DTOs', async () => {
    const repo = {
      findPets: jest.fn().mockResolvedValue({
        data: [
          {
            id: 'pet-1',
            ownerUserId: 'owner-1',
            name: 'Test',
            species: 'CAT',
            photoKey: 'pet-1-key1.png',
            photoUrl: '/api/v1/pets/pet-1/photo?v=pet-1-key1.png',
            createdAt: new Date(),
            updatedAt: new Date(),
          },
          {
            id: 'pet-2',
            ownerUserId: 'owner-1',
            name: 'Meow',
            species: 'CAT',
            photoKey: null,
            photoUrl: null,
            createdAt: new Date(),
            updatedAt: new Date(),
          },
        ],
        total: 2,
        page: 1,
        limit: 20,
      }),
      findPetById: jest.fn().mockResolvedValue({
        id: 'pet-1',
        ownerUserId: 'owner-1',
        name: 'Test',
        species: 'CAT',
        photoKey: 'pet-1-key1.png',
        photoUrl: '/api/v1/pets/pet-1/photo?v=pet-1-key1.png',
        createdAt: new Date(),
        updatedAt: new Date(),
      }),
    } as any;

    const service = new PetService(repo);
    const list = await service.getPets('owner-1', ['PATIENT'], {});
    expect(list.data[0].photoUrl).toBe('/api/v1/pets/pet-1/photo?v=pet-1-key1.png');
    expect(list.data[1].photoUrl).toBeNull();

    const detail = await service.getPetById('pet-1', 'owner-1', ['PATIENT']);
    expect(detail.photoUrl).toBe('/api/v1/pets/pet-1/photo?v=pet-1-key1.png');
  });
});
