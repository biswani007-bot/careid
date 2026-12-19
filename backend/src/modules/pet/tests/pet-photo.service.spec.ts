import {
  BadRequestException,
  ForbiddenException,
  NotFoundException,
  PayloadTooLargeException,
} from '@nestjs/common';
import { PetPhotoService, PET_PHOTO_LIMIT } from '../application/use-cases/pet-photo.service';

describe('PetPhotoService', () => {
  const validPng = Buffer.from(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
    'base64',
  );

  it('rejects unauthenticated or non-owner pet photo upload', async () => {
    const db = {
      pet: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'pet-1',
          ownerUserId: 'owner-1',
          photoKey: null,
        }),
      },
    } as any;
    const svc = new PetPhotoService(db);

    await expect(
      svc.upload('other-user', 'pet-1', { buffer: validPng, mimetype: 'image/png' }),
    ).rejects.toThrow(ForbiddenException);
  });

  it('rejects oversized or malformed images', async () => {
    const db = {
      pet: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'pet-1',
          ownerUserId: 'owner-1',
          photoKey: null,
        }),
      },
    } as any;
    const svc = new PetPhotoService(db);

    await expect(
      svc.upload('owner-1', 'pet-1', {
        buffer: Buffer.alloc(PET_PHOTO_LIMIT + 1),
        mimetype: 'image/png',
      }),
    ).rejects.toThrow(PayloadTooLargeException);

    await expect(
      svc.upload('owner-1', 'pet-1', {
        buffer: Buffer.from('not-an-image'),
        mimetype: 'image/png',
      }),
    ).rejects.toThrow(BadRequestException);
  });

  it('throws NotFoundException when pet does not exist', async () => {
    const db = {
      pet: {
        findUnique: jest.fn().mockResolvedValue(null),
      },
    } as any;
    const svc = new PetPhotoService(db);

    await expect(svc.retrieve('owner-1', 'missing-pet')).rejects.toThrow(
      NotFoundException,
    );
  });
});
