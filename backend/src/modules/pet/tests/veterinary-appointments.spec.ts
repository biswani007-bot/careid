import { ForbiddenException } from '@nestjs/common';
import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { DatabaseService } from '../../../database/database.service';
import { PetService } from '../application/use-cases/pet.service';
import { IPetRepository } from '../domain/repositories/pet.repository.interface';
import { VeterinaryAppointmentQueryDto } from '../presentation/dto/pet.dto';

describe('Assigned veterinary appointments', () => {
  const profile = jest.fn();
  const queryRaw = jest.fn();
  const db = { doctorProfile: { findFirst: profile }, $queryRaw: queryRaw } as unknown as DatabaseService;
  const service = new PetService({} as IPetRepository, db);

  beforeEach(() => jest.resetAllMocks());

  it('requires an authenticated user and active, verified veterinary accreditation', async () => {
    await expect(service.getAssignedAppointments(undefined, {})).rejects.toBeInstanceOf(ForbiddenException);
    profile.mockResolvedValue(null);
    await expect(service.getAssignedAppointments('vet-user', {})).rejects.toBeInstanceOf(ForbiddenException);
    expect(profile).toHaveBeenCalledWith({
      where: expect.objectContaining({
        userId: 'vet-user',
        isDeleted: false,
        verificationStatus: 'VERIFIED',
        clinicalPracticeType: 'VETERINARY_MEDICINE',
        user: { status: 'ACTIVE' },
      }),
      select: { id: true },
    });
    expect(queryRaw).not.toHaveBeenCalled();
  });

  it('binds the verified doctor and date, and paginates without returning count fields on appointment rows', async () => {
    profile.mockResolvedValue({ id: 'vetted-doctor' });
    queryRaw.mockResolvedValue([
      { id: 'appointment-a', petId: 'pet-a', total: 2, remaining: 1 },
      { id: 'appointment-b', petId: 'pet-b', total: 2, remaining: 1 },
    ]);
    await expect(service.getAssignedAppointments('vet-user', { date: '2026-12-12', limit: 1 }))
      .resolves.toEqual({ items: [{ id: 'appointment-a', petId: 'pet-a' }], total: 2, remaining: 1, hasMore: true });
    expect(queryRaw.mock.calls[0][0].values).toEqual(['vetted-doctor', '2026-12-12', '2026-12-12', 2, 0]);
  });

  it('rejects invalid dates and oversized pages', async () => {
    const invalid = plainToInstance(VeterinaryAppointmentQueryDto, { date: '2026-02-30', limit: 101 });
    expect((await validate(invalid)).map((error) => error.property).sort()).toEqual(['date', 'limit']);
  });
});

