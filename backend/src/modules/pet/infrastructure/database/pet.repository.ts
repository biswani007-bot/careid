import { Injectable, Logger, Optional } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import * as fs from 'fs';
import * as path from 'path';
import { randomUUID } from 'crypto';
import {
  IPetRepository,
  PetFilterOptions,
  PetSpeciesRecord,
  VeterinaryPetOwner,
  VeterinaryPetOwnerPage,
  PetDocumentRecord,
  PetDocumentAttachmentFileRecord,
} from '../../domain/repositories/pet.repository.interface';
import { PetRecord, PetVaccination, PetClinicalRecord } from '../../domain/entities/pet.entity';
import { DatabaseService } from '@database/database.service';

@Injectable()
export class PetRepository implements IPetRepository {
  private readonly logger = new Logger(PetRepository.name);
  private readonly filePath = path.resolve(process.cwd(), 'data', 'pets.json');
  private pets: Map<string, PetRecord> = new Map();

  constructor(@Optional() private readonly db?: DatabaseService) {
    if (this.isStrictDatabasePersistence()) {
      if (!this.db) {
        throw new Error('DatabaseService is required in staging and production environments. In-memory and file fallback are strictly disabled.');
      }
    } else {
      this.loadPets();
    }
  }

  private isStrictDatabasePersistence(): boolean {
    const nodeEnv = (process.env.NODE_ENV || '').trim().toLowerCase();
    const appEnv = (process.env.APP_ENV || '').trim().toLowerCase();
    const depEnv = (process.env.DEPLOYMENT_ENV || '').trim().toLowerCase();
    const strictFlag = (process.env.STRICT_PET_PERSISTENCE || '').trim().toLowerCase() === 'true';

    const isProduction = nodeEnv === 'production' || appEnv === 'production' || depEnv === 'production';
    const isStaging = nodeEnv === 'staging' || appEnv === 'staging' || depEnv === 'staging';

    return isProduction || isStaging || strictFlag;
  }

  private mapPrismaPet(p: any): PetRecord {
    let ownerName: string | null = p.ownerName ?? null;
    let ownerPhone: string | null = p.ownerPhone ?? null;
    let ownerEmail: string | null = p.ownerEmail ?? null;

    if (p.owner) {
      if (p.owner.patientProfile) {
        const parts = [p.owner.patientProfile.firstName, p.owner.patientProfile.lastName].filter(Boolean);
        if (parts.length > 0) {
          ownerName = parts.join(' ');
        }
      }
      if (p.owner.phone) {
        ownerPhone = p.owner.phone;
      }
      if (p.owner.email) {
        ownerEmail = p.owner.email;
      }
    }

    return {
      id: p.id,
      ownerUserId: p.ownerUserId,
      name: p.name,
      species: p.species,
      breed: p.breed ?? null,
      age: p.age ?? null,
      dob: p.dob ?? null,
      gender: p.gender ?? null,
      weight: p.weight ?? null,
      microchipId: p.microchipId ?? null,
      notes: p.notes ?? null,
      photoKey: p.photoKey ?? null,
      photoUrl: p.photoKey
        ? `/api/v1/pets/${encodeURIComponent(p.id)}/photo?v=${encodeURIComponent(p.photoKey)}`
        : null,
      ownerName,
      ownerPhone,
      ownerEmail,
      createdAt: p.createdAt instanceof Date ? p.createdAt : new Date(p.createdAt),
      updatedAt: p.updatedAt instanceof Date ? p.updatedAt : new Date(p.updatedAt),
      vaccinations: (p.vaccinations || []).map((v: any) => ({
        id: v.id,
        petId: v.petId,
        vaccineName: v.vaccineName,
        administeredDate: v.administeredDate,
        dueDate: v.dueDate ?? null,
        dose: v.dose ?? null,
        batchNumber: v.batchNumber ?? null,
        veterinarian: v.veterinarian ?? null,
        clinicName: v.clinicName ?? null,
        notes: v.notes ?? null,
        doctorId: v.doctorId ?? null,
        appointmentId: v.appointmentId ?? null,
        clinicalRecordId: v.clinicalRecordId ?? null,
        source: v.source ?? 'LEGACY_UNKNOWN',
        createdAt: v.createdAt instanceof Date ? v.createdAt : new Date(v.createdAt),
        updatedAt: v.updatedAt instanceof Date ? v.updatedAt : (v.updatedAt ? new Date(v.updatedAt) : undefined),
      })),
      clinicalRecords: (p.clinicalRecords || []).map((c: any) => ({
        id: c.id,
        petId: c.petId,
        doctorId: c.doctorId,
        doctorName: c.doctorName ?? undefined,
        appointmentId: c.appointmentId ?? null,
        diagnosis: c.diagnosis,
        treatmentPlan: c.treatmentPlan ?? null,
        notes: c.notes ?? null,
        weightKg: c.weightKg ?? null,
        temperatureC: c.temperatureC ?? null,
        createdAt: c.createdAt instanceof Date ? c.createdAt : new Date(c.createdAt),
        updatedAt: c.updatedAt instanceof Date ? c.updatedAt : (c.updatedAt ? new Date(c.updatedAt) : undefined),
      })),
    };
  }

  private loadPets(): void {
    try {
      const dir = path.dirname(this.filePath);
      if (!fs.existsSync(dir)) {
        fs.mkdirSync(dir, { recursive: true });
      }
      if (fs.existsSync(this.filePath)) {
        const raw = fs.readFileSync(this.filePath, 'utf-8');
        const parsed: PetRecord[] = JSON.parse(raw);
        for (const item of parsed) {
          this.pets.set(item.id, {
            ...item,
            createdAt: new Date(item.createdAt),
            updatedAt: new Date(item.updatedAt),
            vaccinations: (item.vaccinations || []).map((v) => ({
              ...v,
              createdAt: new Date(v.createdAt),
            })),
            clinicalRecords: (item.clinicalRecords || []).map((c) => ({
              ...c,
              createdAt: new Date(c.createdAt),
            })),
          });
        }
      }
    } catch (err: any) {
      this.logger.warn(`Failed to read pets file, initialized in-memory: ${err.message}`);
    }
  }

  private persist(): void {
    if (this.isStrictDatabasePersistence()) return;
    try {
      const dir = path.dirname(this.filePath);
      if (!fs.existsSync(dir)) {
        fs.mkdirSync(dir, { recursive: true });
      }
      const array = Array.from(this.pets.values());
      fs.writeFileSync(this.filePath, JSON.stringify(array, null, 2), 'utf-8');
    } catch (err: any) {
      this.logger.error(`Failed to persist pets: ${err.message}`);
    }
  }

  async createPet(
    data: Omit<PetRecord, 'id' | 'createdAt' | 'updatedAt' | 'vaccinations'>,
  ): Promise<PetRecord> {
    if (this.db) {
      try {
        const created = await (this.db as any).pet.create({
          data: {
            ownerUserId: data.ownerUserId,
            name: data.name,
            species: data.species,
            breed: data.breed,
            age: data.age,
            dob: data.dob,
            gender: data.gender,
            weight: data.weight,
            microchipId: data.microchipId,
            notes: data.notes,
          },
          include: {
            vaccinations: true,
            clinicalRecords: true,
            owner: { include: { patientProfile: true } },
          },
        });
        const mapped = this.mapPrismaPet(created);
        this.pets.set(mapped.id, mapped);
        return mapped;
      } catch (err: any) {
        if (this.isStrictDatabasePersistence()) {
          this.logger.error(`Postgres createPet failed in production: ${err.message}`, err.stack);
          throw err;
        }
        this.logger.warn(`Postgres createPet failed, falling back to local store: ${err.message}`);
      }
    }

    if (this.isStrictDatabasePersistence()) {
      throw new Error('DatabaseService unavailable: Pet creation failed in production environment');
    }

    const id = randomUUID();
    const now = new Date();

    const pet: PetRecord = {
      ...data,
      id,
      vaccinations: [],
      createdAt: now,
      updatedAt: now,
    };

    this.pets.set(id, pet);
    this.persist();
    return pet;
  }

  async findPets(filters: PetFilterOptions): Promise<{ data: PetRecord[]; total: number; page: number; limit: number }> {
    const page = filters.page && filters.page > 0 ? filters.page : 1;
    const limit = filters.limit && filters.limit > 0 ? filters.limit : 20;

    if (this.db) {
      try {
        const where: any = { isDeleted: false };
        if (filters.ownerUserId) where.ownerUserId = filters.ownerUserId;
        if (filters.species) where.species = { equals: filters.species, mode: 'insensitive' };
        if (filters.search) {
          where.OR = [
            { name: { contains: filters.search, mode: 'insensitive' } },
            { breed: { contains: filters.search, mode: 'insensitive' } },
            { microchipId: { contains: filters.search, mode: 'insensitive' } },
          ];
        }

        const [items, total] = await Promise.all([
          (this.db as any).pet.findMany({
            where,
            skip: (page - 1) * limit,
            take: limit,
            orderBy: { createdAt: 'desc' },
            include: {
              vaccinations: true,
              clinicalRecords: true,
              owner: { include: { patientProfile: true } },
            },
          }),
          (this.db as any).pet.count({ where }),
        ]);

        return {
          data: items.map((p: any) => this.mapPrismaPet(p)),
          total,
          page,
          limit,
        };
      } catch (err: any) {
        if (this.isStrictDatabasePersistence()) {
          this.logger.error(`Postgres findPets failed in production: ${err.message}`, err.stack);
          throw err;
        }
        this.logger.warn(`Postgres findPets failed, falling back to local store: ${err.message}`);
      }
    }

    if (this.isStrictDatabasePersistence()) {
      throw new Error('DatabaseService unavailable: Querying pets failed in production environment');
    }

    let items = Array.from(this.pets.values()).filter((p) => !p.isDeleted);

    if (filters.ownerUserId) {
      items = items.filter((p) => p.ownerUserId === filters.ownerUserId);
    }

    if (filters.species) {
      const s = filters.species.toUpperCase();
      items = items.filter((p) => p.species.toUpperCase() === s);
    }

    if (filters.search) {
      const q = filters.search.toLowerCase();
      items = items.filter(
        (p) =>
          p.name.toLowerCase().includes(q) ||
          (p.breed && p.breed.toLowerCase().includes(q)) ||
          (p.microchipId && p.microchipId.toLowerCase().includes(q)),
      );
    }

    items.sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime());

    const total = items.length;
    const startIndex = (page - 1) * limit;
    const data = items.slice(startIndex, startIndex + limit);

    return { data, total, page, limit };
  }

  private veterinaryPetIdsQuery(
    doctorUserId: string,
    scope: { petId?: string; ownerUserId?: string } = {},
  ): Prisma.Sql {
    const pet = scope.petId ? Prisma.sql`AND p.id = ${scope.petId}` : Prisma.empty;
    const owner = scope.ownerUserId ? Prisma.sql`AND p.owner_user_id = ${scope.ownerUserId}` : Prisma.empty;
    return Prisma.sql`
      SELECT p.id
      FROM pets p
      JOIN doctor_profiles d ON d.user_id = ${doctorUserId}
      JOIN users clinician ON clinician.id = d.user_id
      WHERE NOT d.is_deleted AND d.verification_status = 'VERIFIED'
        AND d.clinical_practice_type = 'VETERINARY_MEDICINE' AND clinician.status = 'ACTIVE'
        AND (d.registration_expiry_date IS NULL OR d.registration_expiry_date >= NOW())
        ${pet} ${owner}
        AND (
          EXISTS (
            SELECT 1 FROM pet_clinical_records r
            WHERE r.pet_id = p.id AND r.doctor_id = d.user_id
          )
          OR EXISTS (
            SELECT 1 FROM appointments a
            JOIN patient_profiles booking ON booking.id = a.patient_profile_id
            WHERE a.pet_id = p.id AND booking.user_id = p.owner_user_id
              AND a.family_member_id IS NULL AND a.recipient_type IN ('SELF', 'PET')
              AND NOT a.is_deleted AND a.status NOT IN ('CANCELLED', 'NO_SHOW')
              AND (a.doctor_profile_id = d.id OR EXISTS (
                SELECT 1 FROM doctor_facilities f
                WHERE f.doctor_id = d.id AND f.facility_id = a.facility_id AND f.is_active
                  AND (f.start_date IS NULL OR f.start_date <= NOW())
                  AND (f.end_date IS NULL OR f.end_date >= NOW())
              ))
          )
        )
    `;
  }

  private async findVeterinaryPetIds(
    doctorUserId: string,
    scope?: { petId?: string; ownerUserId?: string },
  ): Promise<string[]> {
    if (!this.db) return [];
    const rows = await this.db.$queryRaw<{ id: string }[]>(this.veterinaryPetIdsQuery(doctorUserId, scope));
    return rows.map(({ id }) => id);
  }

  async findVeterinaryPetOwners(doctorUserId: string, page: number, limit: number): Promise<VeterinaryPetOwnerPage> {
    if (!this.db) return { items: [], hasMore: false };
    // Build both groups and animal projections from the same authorized rows.
    const owners = await this.db.$queryRaw<VeterinaryPetOwner[]>`
      WITH authorized_pets AS (${this.veterinaryPetIdsQuery(doctorUserId)}),
      owner_page AS (
        SELECT DISTINCT pet.owner_user_id
        FROM authorized_pets authorized
        JOIN pets pet ON pet.id = authorized.id
        ORDER BY pet.owner_user_id
        LIMIT ${limit + 1} OFFSET ${(page - 1) * limit}
      )
      SELECT guardian.id,
        NULLIF(TRIM(CONCAT_WS(' ', profile.first_name, profile.last_name)), '') AS name,
        guardian.phone,
        guardian.email,
        JSON_AGG(JSON_BUILD_OBJECT('id', pet.id, 'name', pet.name, 'species', pet.species)
          ORDER BY pet.name, pet.id) AS animals
      FROM owner_page
      JOIN users guardian ON guardian.id = owner_page.owner_user_id
      LEFT JOIN patient_profiles profile ON profile.user_id = guardian.id
      JOIN pets pet ON pet.owner_user_id = guardian.id
      JOIN authorized_pets authorized ON authorized.id = pet.id
      GROUP BY guardian.id, profile.first_name, profile.last_name
      ORDER BY guardian.id
    `;
    return { items: owners.slice(0, limit), hasMore: owners.length > limit };
  }

  async hasVeterinaryPetAccess(doctorUserId: string, petId: string): Promise<boolean> {
    return (await this.findVeterinaryPetIds(doctorUserId, { petId })).length > 0;
  }

  async findPetsForVeterinarian(
    doctorUserId: string,
    filters: Omit<PetFilterOptions, 'veterinarianId' | 'facilityIds'> = {},
  ): Promise<{ data: PetRecord[]; total: number; page: number; limit: number }> {
    const page = Number.isSafeInteger(filters.page) && filters.page! > 0 ? filters.page! : 1;
    const limit = Number.isSafeInteger(filters.limit) && filters.limit! > 0 ? Math.min(filters.limit!, 100) : 20;
    const ids = await this.findVeterinaryPetIds(doctorUserId, { ownerUserId: filters.ownerUserId });
    if (!this.db || !ids.length) return { data: [], total: 0, page, limit };
    const where: Prisma.PetWhereInput = {
      id: { in: ids },
      isDeleted: false,
      ownerUserId: filters.ownerUserId,
      species: filters.species ? { equals: filters.species, mode: 'insensitive' } : undefined,
      OR: filters.search ? [
        { name: { contains: filters.search, mode: 'insensitive' } },
        { breed: { contains: filters.search, mode: 'insensitive' } },
        { microchipId: { contains: filters.search, mode: 'insensitive' } },
      ] : undefined,
    };
    const [items, total] = await Promise.all([
      this.db.pet.findMany({
        where,
        skip: (page - 1) * limit,
        take: limit,
        orderBy: [{ createdAt: 'desc' }, { id: 'asc' }],
        include: {
          vaccinations: true,
          clinicalRecords: true,
          owner: { include: { patientProfile: true } },
        },
      }),
      this.db.pet.count({ where }),
    ]);
    return { data: items.map((item) => this.mapPrismaPet(item)), total, page, limit };
  }

  async findPetById(id: string): Promise<PetRecord | null> {
    if (this.db) {
      try {
        const pet = await (this.db as any).pet.findUnique({
          where: { id },
          include: {
            vaccinations: true,
            clinicalRecords: true,
            owner: { include: { patientProfile: true } },
          },
        });
        if (pet && !pet.isDeleted) return this.mapPrismaPet(pet);
        return null;
      } catch (err: any) {
        if (this.isStrictDatabasePersistence()) {
          this.logger.error(`Postgres findPetById failed in production: ${err.message}`, err.stack);
          throw err;
        }
        this.logger.warn(`Postgres findPetById failed, falling back to local store: ${err.message}`);
      }
    }

    if (this.isStrictDatabasePersistence()) {
      throw new Error('DatabaseService unavailable: Pet lookup failed in production environment');
    }

    const pet = this.pets.get(id);
    if (!pet || pet.isDeleted) return null;
    return pet;
  }

  async updatePet(id: string, updates: Partial<PetRecord>): Promise<PetRecord | null> {
    if (this.db) {
      try {
        const updated = await (this.db as any).pet.update({
          where: { id },
          data: {
            ...(updates.name !== undefined ? { name: updates.name } : {}),
            ...(updates.species !== undefined ? { species: updates.species } : {}),
            ...(updates.breed !== undefined ? { breed: updates.breed } : {}),
            ...(updates.age !== undefined ? { age: updates.age } : {}),
            ...(updates.dob !== undefined ? { dob: updates.dob } : {}),
            ...(updates.gender !== undefined ? { gender: updates.gender } : {}),
            ...(updates.weight !== undefined ? { weight: updates.weight } : {}),
            ...(updates.microchipId !== undefined ? { microchipId: updates.microchipId } : {}),
            ...(updates.notes !== undefined ? { notes: updates.notes } : {}),
          },
          include: {
            vaccinations: true,
            clinicalRecords: true,
            owner: { include: { patientProfile: true } },
          },
        });
        const mapped = this.mapPrismaPet(updated);
        this.pets.set(id, mapped);
        return mapped;
      } catch (err: any) {
        if (this.isStrictDatabasePersistence()) {
          this.logger.error(`Postgres updatePet failed in production: ${err.message}`, err.stack);
          throw err;
        }
        this.logger.warn(`Postgres updatePet failed, falling back to local store: ${err.message}`);
      }
    }

    if (this.isStrictDatabasePersistence()) {
      throw new Error('DatabaseService unavailable: Pet update failed in production environment');
    }

    const pet = this.pets.get(id);
    if (!pet) return null;

    const updated: PetRecord = {
      ...pet,
      ...updates,
      updatedAt: new Date(),
    };

    this.pets.set(id, updated);
    this.persist();
    return updated;
  }

  async deletePet(id: string): Promise<boolean> {
    if (this.db) {
      try {
        const now = new Date();
        await (this.db as any).$transaction(async (tx: any) => {
          // Soft-delete / archive pet so linked medical records, attachments,
          // vaccinations, clinical records, and appointments are never cascade-deleted.
          await tx.pet.updateMany({
            where: { id, isDeleted: false },
            data: { isDeleted: true, deletedAt: now },
          });
          if (tx.qrCode?.updateMany) {
            await tx.qrCode.updateMany({
              where: { petId: id, status: 'ACTIVE' },
              data: { status: 'REVOKED' },
            });
          }
        });
        this.pets.delete(id);
        return true;
      } catch (err: any) {
        if (this.isStrictDatabasePersistence()) {
          this.logger.error(`Postgres deletePet failed in production: ${err.message}`, err.stack);
          throw err;
        }
        this.logger.warn(`Postgres deletePet failed, falling back to local store: ${err.message}`);
      }
    }

    if (this.isStrictDatabasePersistence()) {
      throw new Error('DatabaseService unavailable: Pet deletion failed in production environment');
    }

    const pet = this.pets.get(id);
    if (!pet || pet.isDeleted) {
      return false;
    }
    this.pets.set(id, { ...pet, isDeleted: true, deletedAt: new Date() });
    this.persist();
    return true;
  }

  async addVaccination(petId: string, data: Omit<PetVaccination, 'id' | 'createdAt'>): Promise<PetVaccination | null> {
    if (this.db) {
      try {
        const v = await (this.db as any).petVaccination.create({
          data: {
            petId,
            vaccineName: data.vaccineName,
            administeredDate: data.administeredDate,
            dueDate: data.dueDate,
            dose: data.dose ?? null,
            batchNumber: data.batchNumber,
            veterinarian: data.veterinarian,
            clinicName: data.clinicName,
            notes: data.notes,
            doctorId: data.doctorId ?? null,
            appointmentId: data.appointmentId ?? null,
            clinicalRecordId: data.clinicalRecordId ?? null,
            source: data.source ?? 'LEGACY_UNKNOWN',
          },
        });
        const vaccination: PetVaccination = {
          id: v.id,
          petId: v.petId,
          vaccineName: v.vaccineName,
          administeredDate: v.administeredDate,
          dueDate: v.dueDate ?? null,
          dose: v.dose ?? null,
          batchNumber: v.batchNumber ?? null,
          veterinarian: v.veterinarian ?? null,
          clinicName: v.clinicName ?? null,
          notes: v.notes ?? null,
          doctorId: v.doctorId ?? null,
          appointmentId: v.appointmentId ?? null,
          clinicalRecordId: v.clinicalRecordId ?? null,
          source: v.source ?? 'LEGACY_UNKNOWN',
          createdAt: v.createdAt instanceof Date ? v.createdAt : new Date(v.createdAt),
          updatedAt: v.updatedAt instanceof Date ? v.updatedAt : (v.updatedAt ? new Date(v.updatedAt) : undefined),
        };
        const cached = this.pets.get(petId);
        if (cached) cached.vaccinations.push(vaccination);
        return vaccination;
      } catch (err: any) {
        if (this.isStrictDatabasePersistence()) {
          this.logger.error(`Postgres addVaccination failed in production: ${err.message}`, err.stack);
          throw err;
        }
        this.logger.warn(`Postgres addVaccination failed, falling back to local store: ${err.message}`);
      }
    }

    if (this.isStrictDatabasePersistence()) {
      throw new Error('DatabaseService unavailable: Vaccination recording failed in production environment');
    }

    const pet = this.pets.get(petId);
    if (!pet) return null;

    const vaccination: PetVaccination = {
      ...data,
      id: randomUUID(),
      petId,
      createdAt: new Date(),
    };

    pet.vaccinations.push(vaccination);
    pet.updatedAt = new Date();
    this.pets.set(petId, pet);
    this.persist();
    return vaccination;
  }

  async getVaccinations(petId: string): Promise<PetVaccination[]> {
    if (this.db) {
      try {
        const list = await (this.db as any).petVaccination.findMany({
          where: { petId },
          orderBy: { createdAt: 'desc' },
        });
        return list.map((v: any) => ({
          id: v.id,
          petId: v.petId,
          vaccineName: v.vaccineName,
          administeredDate: v.administeredDate,
          dueDate: v.dueDate ?? null,
          dose: v.dose ?? null,
          batchNumber: v.batchNumber ?? null,
          veterinarian: v.veterinarian ?? null,
          clinicName: v.clinicName ?? null,
          notes: v.notes ?? null,
          doctorId: v.doctorId ?? null,
          appointmentId: v.appointmentId ?? null,
          clinicalRecordId: v.clinicalRecordId ?? null,
          source: v.source ?? 'LEGACY_UNKNOWN',
          createdAt: v.createdAt instanceof Date ? v.createdAt : new Date(v.createdAt),
          updatedAt: v.updatedAt instanceof Date ? v.updatedAt : (v.updatedAt ? new Date(v.updatedAt) : undefined),
        }));
      } catch (err: any) {
        if (this.isStrictDatabasePersistence()) {
          this.logger.error(`Postgres getVaccinations failed in production: ${err.message}`, err.stack);
          throw err;
        }
        this.logger.warn(`Postgres getVaccinations failed, falling back to local store: ${err.message}`);
      }
    }

    if (this.isStrictDatabasePersistence()) {
      throw new Error('DatabaseService unavailable: Querying vaccinations failed in production environment');
    }

    const pet = this.pets.get(petId);
    return pet ? pet.vaccinations : [];
  }

  async addClinicalRecord(petId: string, data: Omit<PetClinicalRecord, 'id' | 'createdAt'>): Promise<PetClinicalRecord | null> {
    if (this.db) {
      try {
        const c = await (this.db as any).petClinicalRecord.create({
          data: {
            petId,
            doctorId: data.doctorId,
            doctorName: data.doctorName,
            appointmentId: data.appointmentId ?? null,
            diagnosis: data.diagnosis,
            treatmentPlan: data.treatmentPlan,
            notes: data.notes,
            weightKg: data.weightKg,
            temperatureC: data.temperatureC,
          },
        });
        const record: PetClinicalRecord = {
          id: c.id,
          petId: c.petId,
          doctorId: c.doctorId,
          doctorName: c.doctorName ?? undefined,
          appointmentId: c.appointmentId ?? null,
          diagnosis: c.diagnosis,
          treatmentPlan: c.treatmentPlan ?? null,
          notes: c.notes ?? null,
          weightKg: c.weightKg ?? null,
          temperatureC: c.temperatureC ?? null,
          createdAt: c.createdAt instanceof Date ? c.createdAt : new Date(c.createdAt),
          updatedAt: c.updatedAt instanceof Date ? c.updatedAt : (c.updatedAt ? new Date(c.updatedAt) : undefined),
        };
        const cached = this.pets.get(petId);
        if (cached) {
          if (!cached.clinicalRecords) cached.clinicalRecords = [];
          cached.clinicalRecords.push(record);
        }
        return record;
      } catch (err: any) {
        if (this.isStrictDatabasePersistence()) {
          this.logger.error(`Postgres addClinicalRecord failed in production: ${err.message}`, err.stack);
          throw err;
        }
        this.logger.warn(`Postgres addClinicalRecord failed, falling back to local store: ${err.message}`);
      }
    }

    if (this.isStrictDatabasePersistence()) {
      throw new Error('DatabaseService unavailable: Clinical record addition failed in production environment');
    }

    const pet = this.pets.get(petId);
    if (!pet) return null;

    if (!pet.clinicalRecords) pet.clinicalRecords = [];

    const record: PetClinicalRecord = {
      ...data,
      id: randomUUID(),
      petId,
      createdAt: new Date(),
    };

    pet.clinicalRecords.push(record);
    pet.updatedAt = new Date();
    this.pets.set(petId, pet);
    this.persist();
    return record;
  }

  async getClinicalRecords(petId: string): Promise<PetClinicalRecord[]> {
    if (this.db) {
      try {
        const list = await (this.db as any).petClinicalRecord.findMany({
          where: { petId },
          orderBy: { createdAt: 'desc' },
        });
        return list.map((c: any) => ({
          id: c.id,
          petId: c.petId,
          doctorId: c.doctorId,
          doctorName: c.doctorName ?? undefined,
          appointmentId: c.appointmentId ?? null,
          diagnosis: c.diagnosis,
          treatmentPlan: c.treatmentPlan ?? null,
          notes: c.notes ?? null,
          weightKg: c.weightKg ?? null,
          temperatureC: c.temperatureC ?? null,
          createdAt: c.createdAt instanceof Date ? c.createdAt : new Date(c.createdAt),
          updatedAt: c.updatedAt instanceof Date ? c.updatedAt : (c.updatedAt ? new Date(c.updatedAt) : undefined),
        }));
      } catch (err: any) {
        if (this.isStrictDatabasePersistence()) {
          this.logger.error(`Postgres getClinicalRecords failed in production: ${err.message}`, err.stack);
          throw err;
        }
        this.logger.warn(`Postgres getClinicalRecords failed, falling back to local store: ${err.message}`);
      }
    }

    if (this.isStrictDatabasePersistence()) {
      throw new Error('DatabaseService unavailable: Querying clinical records failed in production environment');
    }

    const pet = this.pets.get(petId);
    return pet && pet.clinicalRecords ? pet.clinicalRecords : [];
  }

  // ─── Dynamic Species Methods ──────────────────────────────────────────────

  async findSpecies(activeOnly = false): Promise<PetSpeciesRecord[]> {
    if (this.db) {
      try {
        const where = activeOnly ? { isActive: true } : {};
        const rows = await (this.db as any).petSpecies.findMany({
          where,
          orderBy: { name: 'asc' },
        });
        return rows.map((r: any) => ({
          id: r.id,
          name: r.name,
          label: r.label,
          isActive: r.isActive,
          createdAt: r.createdAt instanceof Date ? r.createdAt : new Date(r.createdAt),
          updatedAt: r.updatedAt instanceof Date ? r.updatedAt : new Date(r.updatedAt),
        }));
      } catch (err: any) {
        this.logger.error(`findSpecies failed: ${err.message}`, err.stack);
        throw err;
      }
    }
    return [];
  }

  async findSpeciesByName(name: string): Promise<PetSpeciesRecord | null> {
    if (this.db) {
      try {
        const row = await (this.db as any).petSpecies.findFirst({
          where: {
            name: {
              equals: name.trim().toUpperCase(),
              mode: 'insensitive',
            },
          },
        });
        if (!row) return null;
        return {
          id: row.id,
          name: row.name,
          label: row.label,
          isActive: row.isActive,
          createdAt: row.createdAt instanceof Date ? row.createdAt : new Date(row.createdAt),
          updatedAt: row.updatedAt instanceof Date ? row.updatedAt : new Date(row.updatedAt),
        };
      } catch (err: any) {
        this.logger.error(`findSpeciesByName failed: ${err.message}`, err.stack);
        throw err;
      }
    }
    return null;
  }

  async createSpecies(data: { name: string; label: string; isActive?: boolean }): Promise<PetSpeciesRecord> {
    if (this.db) {
      try {
        const row = await (this.db as any).petSpecies.create({
          data: {
            name: data.name.trim().toUpperCase(),
            label: data.label.trim(),
            isActive: data.isActive ?? true,
          },
        });
        return {
          id: row.id,
          name: row.name,
          label: row.label,
          isActive: row.isActive,
          createdAt: row.createdAt instanceof Date ? row.createdAt : new Date(row.createdAt),
          updatedAt: row.updatedAt instanceof Date ? row.updatedAt : new Date(row.updatedAt),
        };
      } catch (err: any) {
        this.logger.error(`createSpecies failed: ${err.message}`, err.stack);
        throw err;
      }
    }
    throw new Error('DatabaseService unavailable for createSpecies');
  }

  async getPetDocuments(petId: string, category?: string): Promise<PetDocumentRecord[]> {
    if (!this.db) return [];
    const normalizedFilter = category ? category.trim().toUpperCase() : '';
    const rows = await (this.db as any).medicalRecord.findMany({
      where: {
        petId,
        isDeleted: false,
      },
      include: {
        attachments: {
          where: { isDeleted: false },
          select: {
            id: true,
            fileName: true,
            originalName: true,
            mimeType: true,
            fileSize: true,
            category: true,
            virusScanStatus: true,
          },
        },
        encounters: {
          select: {
            providerName: true,
            facilityName: true,
            encounterType: true,
            encounterDate: true,
          },
          orderBy: { encounterDate: 'desc' },
          take: 1,
        },
      },
      orderBy: { createdAt: 'desc' },
    });

    const parseOcrPayload = (raw?: string | null): Record<string, any> | null => {
      if (!raw || typeof raw !== 'string') return null;
      const trimmed = raw.trim();
      if (!trimmed.startsWith('{')) return null;
      try {
        const parsed = JSON.parse(trimmed);
        return parsed && typeof parsed === 'object' ? parsed : null;
      } catch {
        return null;
      }
    };

    const matchExplicitCategory = (
      raw: unknown,
    ): 'CLINICAL_RECORD' | 'MEDICAL_RECORD' | 'VACCINATION' | null => {
      if (typeof raw !== 'string') return null;
      const value = raw.trim().toUpperCase();
      if (!value || value === 'PET' || value === 'GENERAL_MEDICAL') return null;
      if (value === 'VACCINATION' || value.includes('VACCIN') || value.includes('IMMUNIZ')) {
        return 'VACCINATION';
      }
      if (value === 'CLINICAL_RECORD' || value === 'CLINICAL RECORD') {
        return 'CLINICAL_RECORD';
      }
      if (value === 'MEDICAL_RECORD' || value === 'MEDICAL RECORD') {
        return 'MEDICAL_RECORD';
      }
      return null;
    };

    const classifyCategory = (
      row: any,
      ocr: Record<string, any> | null,
    ): 'CLINICAL_RECORD' | 'MEDICAL_RECORD' | 'VACCINATION' => {
      // 1. Honor explicit user-selected category persisted at upload time.
      // Never allow OCR documentType or free-text title to override it.
      for (const candidate of [
        ocr?.petCategory,
        ocr?.recordCategory,
        ocr?.documentCategory,
        ocr?.category,
      ]) {
        const matched = matchExplicitCategory(candidate);
        if (matched) return matched;
      }

      // 2. Fallback for legacy records without explicit persisted category.
      const legacyCandidates = [
        ocr?.documentType,
        ...(row.attachments || []).map((a: any) => a?.category),
        row.title,
      ]
        .filter((v): v is string => typeof v === 'string' && v.trim().length > 0)
        .map((v) => v.toUpperCase());

      for (const value of legacyCandidates) {
        if (value.includes('VACCIN') || value.includes('IMMUNIZ')) {
          return 'VACCINATION';
        }
      }
      for (const value of legacyCandidates) {
        if (
          value.includes('CLINICAL_RECORD') ||
          value.includes('CLINICAL RECORD') ||
          value.includes('CONSULTATION') ||
          value.includes('ENCOUNTER') ||
          value.includes('VET_VISIT') ||
          value.includes('VET VISIT') ||
          value.includes('EXAMINATION')
        ) {
          return 'CLINICAL_RECORD';
        }
      }
      return 'MEDICAL_RECORD';
    };

    const mapped: PetDocumentRecord[] = (rows || []).map((row: any) => {
      const ocr = parseOcrPayload(row.clinicalNotes);
      const encounter = Array.isArray(row.encounters) && row.encounters.length > 0
        ? row.encounters[0]
        : null;
      const categoryValue = classifyCategory(row, ocr);
      const docType =
        (typeof ocr?.documentType === 'string' && ocr.documentType.trim()) ||
        (typeof encounter?.encounterType === 'string' && encounter.encounterType.trim()) ||
        row.sourceType ||
        categoryValue;
      const docDate =
        (typeof ocr?.documentDate === 'string' && ocr.documentDate.trim()) ||
        (encounter?.encounterDate instanceof Date
          ? encounter.encounterDate.toISOString()
          : null) ||
        (row.createdAt instanceof Date ? row.createdAt.toISOString() : null);

      return {
        id: row.id,
        petId: row.petId,
        title: row.title || (typeof ocr?.title === 'string' ? ocr.title : null) || 'Pet Document',
        category: categoryValue,
        recordType: docType,
        documentType: docType,
        documentDate: docDate,
        sourceType: row.sourceType ?? null,
        status: row.status ?? null,
        isVerified: row.isVerified ?? false,
        description:
          (typeof ocr?.clinicalNotes === 'string' && ocr.clinicalNotes.trim()) ||
          row.chiefComplaint ||
          null,
        notes:
          typeof ocr?.clinicalNotes === 'string'
            ? ocr.clinicalNotes
            : ocr
              ? null
              : (row.clinicalNotes ?? null),
        clinicalNotes: row.clinicalNotes ?? null,
        chiefComplaint: row.chiefComplaint ?? null,
        treatmentPlan: row.treatmentPlan ?? null,
        followUpInstructions: row.followUpInstructions ?? null,
        recordDate: docDate,
        facilityName:
          (typeof ocr?.facilityName === 'string' && ocr.facilityName.trim()) ||
          encounter?.facilityName ||
          null,
        doctorName:
          (typeof ocr?.attendingDoctor === 'string' && ocr.attendingDoctor.trim()) ||
          encounter?.providerName ||
          null,
        extractedData: ocr,
        createdAt: row.createdAt instanceof Date ? row.createdAt : new Date(row.createdAt),
        attachments: (row.attachments || []).map((att: any) => ({
          id: att.id,
          fileName: att.fileName || 'Attachment',
          originalName: att.originalName || att.fileName || 'Attachment',
          mimeType: att.mimeType || 'application/octet-stream',
          fileSize: att.fileSize ?? null,
          category: att.category ?? null,
          virusScanStatus: att.virusScanStatus ?? null,
        })),
      };
    });

    if (!normalizedFilter || normalizedFilter === 'ALL' || normalizedFilter === 'ALL_RECORDS') {
      return mapped;
    }
    const targetCategory =
      normalizedFilter === 'MEDICAL' || normalizedFilter === 'GENERAL_MEDICAL' || normalizedFilter === 'PET'
        ? 'MEDICAL_RECORD'
        : normalizedFilter === 'CLINICAL'
          ? 'CLINICAL_RECORD'
          : normalizedFilter;
    return mapped.filter((doc) => doc.category === targetCategory);
  }

  async findPetDocumentAttachment(
    petId: string,
    documentId: string,
    attachmentId: string,
  ): Promise<PetDocumentAttachmentFileRecord | null> {
    if (!this.db) return null;
    const attachment = await (this.db as any).medicalAttachment.findFirst({
      where: {
        id: attachmentId,
        medicalRecordId: documentId,
        isDeleted: false,
        medicalRecord: {
          id: documentId,
          petId,
          isDeleted: false,
        },
      },
      select: {
        id: true,
        medicalRecordId: true,
        fileName: true,
        originalName: true,
        mimeType: true,
        fileSize: true,
        storageKey: true,
        medicalRecord: {
          select: {
            petId: true,
          },
        },
      },
    });
    if (!attachment || !attachment.medicalRecord?.petId) return null;
    return {
      id: attachment.id,
      medicalRecordId: attachment.medicalRecordId,
      petId: attachment.medicalRecord.petId,
      fileName: attachment.fileName,
      originalName: attachment.originalName || attachment.fileName,
      mimeType: attachment.mimeType || 'application/octet-stream',
      fileSize: attachment.fileSize || 0,
      storageKey: attachment.storageKey || '',
    };
  }

  async updateSpecies(id: string, updates: { label?: string; isActive?: boolean }): Promise<PetSpeciesRecord | null> {
    if (this.db) {
      try {
        const row = await (this.db as any).petSpecies.update({
          where: { id },
          data: updates,
        });
        return {
          id: row.id,
          name: row.name,
          label: row.label,
          isActive: row.isActive,
          createdAt: row.createdAt instanceof Date ? row.createdAt : new Date(row.createdAt),
          updatedAt: row.updatedAt instanceof Date ? row.updatedAt : new Date(row.updatedAt),
        };
      } catch (err: any) {
        this.logger.error(`updateSpecies failed: ${err.message}`, err.stack);
        throw err;
      }
    }
    return null;
  }
}
