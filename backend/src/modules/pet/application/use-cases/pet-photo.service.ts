import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
  PayloadTooLargeException,
} from '@nestjs/common';
import { DatabaseService } from '@database/database.service';
import { validateImageBuffer } from '@common/utils/file-security.util';
import { randomUUID } from 'node:crypto';
import * as fs from 'node:fs/promises';
import * as path from 'node:path';

export const PET_PHOTO_LIMIT = 5 * 1024 * 1024;
const MIME = { jpg: 'image/jpeg', png: 'image/png', webp: 'image/webp' } as const;

function photoFormat(bytes: Buffer) {
  const ext = validateImageBuffer(bytes);
  const complete =
    ext === 'jpg'
      ? bytes.length >= 20 && bytes.subarray(-2).equals(Buffer.from([0xff, 0xd9]))
      : ext === 'png'
        ? bytes.length >= 45 &&
          bytes.toString('ascii', 12, 16) === 'IHDR' &&
          bytes.toString('ascii', bytes.length - 8, bytes.length - 4) === 'IEND'
        : bytes.length >= 20 &&
          bytes.readUInt32LE(4) + 8 === bytes.length &&
          ['VP8 ', 'VP8L', 'VP8X'].includes(bytes.toString('ascii', 12, 16));
  if (!complete) {
    throw new BadRequestException('Image file is incomplete or malformed');
  }
  return ext;
}

@Injectable()
export class PetPhotoService {
  constructor(private readonly db: DatabaseService) {}

  private async pet(userId: string, id: string) {
    if (!userId) throw new ForbiddenException('Authentication required');
    const pet = await this.db.pet.findUnique({
      where: { id },
      select: { id: true, ownerUserId: true, photoKey: true, isDeleted: true },
    });
    if (!pet || pet.isDeleted) throw new NotFoundException('Pet not found');
    if (pet.ownerUserId !== userId) throw new ForbiddenException('Access denied');
    return pet;
  }

  private root() {
    return path.resolve(process.cwd(), 'data', 'uploads', 'pet-photos');
  }

  private filePath(id: string, key: string) {
    if (
      !/^[a-zA-Z0-9-]+$/.test(id) ||
      !key.startsWith(`${id}-`) ||
      !/^[a-zA-Z0-9-]+\.(jpg|png|webp)$/.test(key)
    ) {
      throw new NotFoundException('Photo unavailable');
    }
    return path.join(this.root(), key);
  }

  private async cleanup(id: string, key: string | null) {
    if (!key) return;
    try {
      await fs.unlink(this.filePath(id, key));
    } catch {
      // A committed photo reference is not rolled back by cleanup failure.
    }
  }

  private async replaceKey(
    pet: Awaited<ReturnType<PetPhotoService['pet']>>,
    key: string | null,
  ) {
    const changed = await this.db.pet.updateMany({
      where: { id: pet.id, ownerUserId: pet.ownerUserId, photoKey: pet.photoKey },
      data: { photoKey: key },
    });
    if (changed.count !== 1) {
      throw new ConflictException('Pet photo changed. Refresh and retry.');
    }
  }

  private response(id: string, key: string | null) {
    return {
      id,
      photoUrl: key
        ? `/api/v1/pets/${encodeURIComponent(id)}/photo?v=${encodeURIComponent(key)}`
        : null,
    };
  }

  async upload(
    userId: string,
    id: string,
    file?: { buffer: Buffer; mimetype: string },
  ) {
    const pet = await this.pet(userId, id);
    if (!file || !Buffer.isBuffer(file.buffer)) {
      throw new BadRequestException('Image file is required');
    }
    if (file.buffer.length > PET_PHOTO_LIMIT) {
      throw new PayloadTooLargeException('Pet photo maximum size is 5 MiB');
    }
    const ext = photoFormat(file.buffer);
    if (MIME[ext] !== file.mimetype?.toLowerCase()) {
      throw new BadRequestException('Image MIME does not match file contents');
    }
    const key = `${pet.id}-${randomUUID()}.${ext}`;
    const target = this.filePath(pet.id, key);
    await fs.mkdir(this.root(), { recursive: true });
    await fs.writeFile(target, file.buffer, { flag: 'wx' });
    try {
      await this.replaceKey(pet, key);
    } catch (error) {
      await this.cleanup(pet.id, key);
      throw error;
    }
    await this.cleanup(pet.id, pet.photoKey);
    return this.response(pet.id, key);
  }

  async retrieve(userId: string, id: string) {
    const pet = await this.pet(userId, id);
    if (!pet.photoKey) throw new NotFoundException('Photo unavailable');
    let bytes: Buffer;
    try {
      bytes = await fs.readFile(this.filePath(pet.id, pet.photoKey));
    } catch {
      throw new NotFoundException('Photo unavailable');
    }
    return { bytes, mime: MIME[photoFormat(bytes)] };
  }

  async remove(userId: string, id: string) {
    const pet = await this.pet(userId, id);
    if (pet.photoKey) {
      await this.replaceKey(pet, null);
      await this.cleanup(pet.id, pet.photoKey);
    }
    return this.response(pet.id, null);
  }
}
