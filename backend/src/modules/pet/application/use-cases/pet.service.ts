import * as fs from 'fs';
import * as path from 'path';
import { PaginationQueryDto } from '@common/dto/pagination.dto';
import { BadRequestException, Injectable, NotFoundException, ForbiddenException, ConflictException, Inject, Optional, Logger } from '@nestjs/common';
import { AppointmentStatus, Prisma } from '@prisma/client';
import { IPetRepository } from '../../domain/repositories/pet.repository.interface';
import { DatabaseService } from '../../../../database/database.service';
import {
  CreatePetDto, UpdatePetDto, AddPetVaccinationDto, PetResponseDto, PetVaccinationResponseDto,
  CreatePetClinicalRecordDto, PetClinicalRecordResponseDto, PetTimelineItemDto, VeterinaryAppointmentQueryDto,
} from '../../presentation/dto/pet.dto';
import { CreateSpeciesDto, PetSpeciesResponseDto } from '../../presentation/dto/species.dto';
import { PetRecord, PetVaccination, PetClinicalRecord } from '../../domain/entities/pet.entity';

interface VeterinaryAppointmentRow {
  id: string;
  petId: string;
  petName: string;
  species: string;
  guardianName: string | null;
  appointmentDate: string;
  startTime: string;
  endTime: string;
  timezone: string | null;
  reason: string | null;
  status: AppointmentStatus;
  total: number;
  remaining: number;
}

@Injectable()
export class PetService {
  private readonly logger = new Logger(PetService.name);

  constructor(
    @Inject('IPetRepository')
    private readonly petRepo: IPetRepository,
    @Optional()
    private readonly db?: DatabaseService,
  ) {}

  async getAssignedAppointments(userId: string | undefined, query: VeterinaryAppointmentQueryDto) {
    if (!this.db || !userId) {
      throw new ForbiddenException('Veterinary appointment authorization unavailable');
    }
    const doctor = await this.db.doctorProfile.findFirst({
      where: {
        userId,
        isDeleted: false,
        verificationStatus: 'VERIFIED',
        clinicalPracticeType: 'VETERINARY_MEDICINE',
        user: { status: 'ACTIVE' },
        OR: [{ registrationExpiryDate: null }, { registrationExpiryDate: { gte: new Date() } }],
      },
      select: { id: true },
    });
    if (!doctor) {
      throw new ForbiddenException('An active, verified veterinary profile is required');
    }

    const page = query.page ?? 1;
    const limit = query.limit ?? 20;
    const dateFilter = query.date
      ? Prisma.sql`AND a.appointment_date >= ${query.date}::date
          AND a.appointment_date < ${query.date}::date + INTERVAL '1 day'`
      : Prisma.empty;
    // Compare the persisted booking account and pet owner before projecting guardian data.
    const rows = await this.db.$queryRaw<VeterinaryAppointmentRow[]>(Prisma.sql`
      SELECT a.id, p.id AS "petId", p.name AS "petName", p.species,
        NULLIF(TRIM(CONCAT_WS(' ', pp.first_name, pp.last_name)), '') AS "guardianName",
        TO_CHAR(a.appointment_date, 'YYYY-MM-DD') AS "appointmentDate",
        a.start_time AS "startTime", a.end_time AS "endTime", a.timezone, a.reason, a.status,
        COUNT(*) OVER ()::int AS total,
        (COUNT(*) FILTER (WHERE a.status IN ('SCHEDULED', 'CONFIRMED', 'IN_PROGRESS', 'RESCHEDULED')) OVER ())::int AS remaining
      FROM appointments a
      JOIN pets p ON p.id = a.pet_id
      JOIN patient_profiles pp ON pp.id = a.patient_profile_id AND pp.user_id = p.owner_user_id
      WHERE a.doctor_profile_id = ${doctor.id} AND NOT a.is_deleted
        AND a.family_member_id IS NULL AND a.recipient_type IN ('SELF', 'PET')
        ${dateFilter}
      ORDER BY a.appointment_date DESC, a.start_time ASC, a.id ASC
      LIMIT ${limit + 1} OFFSET ${(page - 1) * limit}
    `);
    return {
      items: rows.slice(0, limit).map(({ total: _total, remaining: _remaining, ...item }) => item),
      hasMore: rows.length > limit,
      total: rows[0]?.total ?? 0,
      remaining: rows[0]?.remaining ?? 0,
    };
  }

  private isAdmin(roles: string[]): boolean {
    return (roles || []).some((r) => ['ADMIN', 'SUPER_ADMIN'].includes(r.toUpperCase()));
  }

  private isExplicitVeterinaryRole(roles: string[]): boolean {
    return (roles || []).some((r) => ['VET', 'VETERINARIAN', 'DOCTOR_VET'].includes(r.toUpperCase()));
  }

  private isVeterinarySpecialization(profile: any): boolean {
    if (!profile) return false;
    const terms: string[] = [
      profile.primarySpecialization,
      profile.department,
      ...(profile.secondarySpecializations || []),
      ...(profile.subSpecializations || []),
    ].filter(Boolean).map((s: string) => String(s).toUpperCase());

    return terms.some((t: string) =>
      t.includes('VET') || t.includes('VETERINAR') || t.includes('ANIMAL') || t.includes('ZOOLOGICAL')
    );
  }

  async isVeterinarian(userId: string, roles: string[]): Promise<boolean> {
    if (this.isExplicitVeterinaryRole(roles)) {
      return true;
    }
    if (!this.db) {
      return false;
    }
    try {
      const doctorProfile = await (this.db as any).doctorProfile.findFirst({
        where: { userId },
        select: {
          id: true,
          primarySpecialization: true,
          department: true,
          secondarySpecializations: true,
          subSpecializations: true,
        },
      });
      return this.isVeterinarySpecialization(doctorProfile);
    } catch {
      return false;
    }
  }

  private async findAccreditedVeterinaryProfile(userId: string) {
    return this.db?.doctorProfile.findFirst({
      where: {
        userId,
        isDeleted: false,
        verificationStatus: 'VERIFIED',
        clinicalPracticeType: 'VETERINARY_MEDICINE',
        user: { status: 'ACTIVE' },
        OR: [{ registrationExpiryDate: null }, { registrationExpiryDate: { gte: new Date() } }],
      },
      select: { id: true, fullName: true },
    });
  }

  async assertVeterinaryAccreditation(userId: string, roles: string[]) {
    if (this.isAdmin(roles)) return;
    const profile = await this.findAccreditedVeterinaryProfile(userId);
    if (!profile) throw new ForbiddenException('An active, verified veterinary profile is required');
    return profile;
  }

  async getVeterinaryPetOwners(userId: string | undefined, query: PaginationQueryDto) {
    if (!userId) throw new ForbiddenException('Veterinary owner directory authorization unavailable');
    // Existing administrative pet access does not confer access to this clinician directory.
    await this.assertVeterinaryAccreditation(userId, []);
    return this.petRepo.findVeterinaryPetOwners(userId, query.page ?? 1, query.limit ?? 20);
  }

  async verifyPetAccess(pet: PetRecord, userId: string, roles: string[]) {
    if (this.isAdmin(roles) || pet.ownerUserId === userId) return;
    const profile = await this.assertVeterinaryAccreditation(userId, roles);
    if (!(await this.petRepo.hasVeterinaryPetAccess(userId, pet.id))) {
      throw new ForbiddenException('No authorized veterinary care relationship with this animal');
    }
    return profile;
  }

  private mapVaccinationToDto(v: PetVaccination): PetVaccinationResponseDto {
    return {
      id: v.id,
      petId: v.petId,
      vaccineName: v.vaccineName,
      administeredDate: v.administeredDate,
      dueDate: v.dueDate || undefined,
      dose: v.dose || undefined,
      batchNumber: v.batchNumber || undefined,
      veterinarian: v.veterinarian || undefined,
      clinicName: v.clinicName || undefined,
      notes: v.notes || undefined,
      doctorId: v.doctorId || undefined,
      appointmentId: v.appointmentId || undefined,
      clinicalRecordId: v.clinicalRecordId || undefined,
      source: v.source || 'LEGACY_UNKNOWN',
      createdAt: v.createdAt.toISOString(),
      updatedAt: v.updatedAt ? v.updatedAt.toISOString() : undefined,
    };
  }

  private mapPetToDto(p: PetRecord): PetResponseDto {
    return {
      id: p.id,
      ownerUserId: p.ownerUserId,
      name: p.name,
      species: p.species,
      breed: p.breed || undefined,
      age: p.age !== null ? p.age : undefined,
      dob: p.dob || undefined,
      gender: p.gender || undefined,
      weight: p.weight !== null ? p.weight : undefined,
      microchipId: p.microchipId || undefined,
      notes: p.notes || undefined,
      photoUrl: p.photoUrl ?? null,
      ownerName: p.ownerName || undefined,
      ownerPhone: p.ownerPhone || undefined,
      ownerEmail: p.ownerEmail || undefined,
      vaccinations: (p.vaccinations || []).map((v) => this.mapVaccinationToDto(v)),
      clinicalRecords: (p.clinicalRecords || []).map((c) => ({
        id: c.id,
        petId: c.petId,
        doctorId: c.doctorId,
        doctorName: c.doctorName,
        appointmentId: c.appointmentId || undefined,
        diagnosis: c.diagnosis,
        treatmentPlan: c.treatmentPlan || undefined,
        notes: c.notes || undefined,
        weightKg: c.weightKg !== null ? c.weightKg : undefined,
        temperatureC: c.temperatureC !== null ? c.temperatureC : undefined,
        createdAt: c.createdAt.toISOString(),
        updatedAt: c.updatedAt ? c.updatedAt.toISOString() : undefined,
      })),
      createdAt: p.createdAt.toISOString(),
      updatedAt: p.updatedAt.toISOString(),
      isDemonstrationStorage: false,
      storageNotice: 'Operating on production-grade PostgreSQL persistence.',
    };
  }

  async createPet(userId: string, dto: CreatePetDto): Promise<PetResponseDto> {
    const created = await this.petRepo.createPet({
      ownerUserId: userId,
      name: dto.name,
      species: dto.species.toUpperCase(),
      breed: dto.breed,
      age: dto.age,
      dob: dto.dob,
      gender: dto.gender ? dto.gender.toUpperCase() : undefined,
      weight: dto.weight,
      microchipId: dto.microchipId,
      notes: dto.notes,
    });

    return this.mapPetToDto(created);
  }

  async getPets(
    userId: string,
    roles: string[],
    query: { species?: string; search?: string; page?: number; limit?: number },
  ): Promise<{ data: PetResponseDto[]; total: number; page: number; limit: number }> {
    if ((roles || []).includes('DOCTOR') && !this.isAdmin(roles)) {
      const isVet = await this.isVeterinarian(userId, roles);
      if (!isVet) {
        throw new ForbiddenException(
          'Veterinary clinical access denied: Ordinary human healthcare providers are not authorized for veterinary records',
        );
      }
      return this.getPetsForVeterinarian(userId, roles, query);
    }

    if (this.isExplicitVeterinaryRole(roles) && !this.isAdmin(roles)) {
      return this.getPetsForVeterinarian(userId, roles, query);
    }

    const isAdmin = this.isAdmin(roles);
    const filterUserId = isAdmin ? undefined : userId;

    const res = await this.petRepo.findPets({
      ownerUserId: filterUserId,
      species: query.species,
      search: query.search,
      page: query.page,
      limit: query.limit,
    });

    return {
      data: res.data.map((p) => this.mapPetToDto(p)),
      total: res.total,
      page: res.page,
      limit: res.limit,
    };
  }

  async getPetsForVeterinarian(
    doctorId: string,
    roles: string[],
    query: { species?: string; search?: string; page?: number; limit?: number } = {},
  ): Promise<{ data: PetResponseDto[]; total: number; page: number; limit: number }> {
    await this.assertVeterinaryAccreditation(doctorId, roles);

    if (this.isAdmin(roles)) {
      const res = await this.petRepo.findPets({
        species: query.species,
        search: query.search,
        page: query.page,
        limit: query.limit,
      });
      return {
        data: res.data.map((p) => this.mapPetToDto(p)),
        total: res.total,
        page: res.page,
        limit: res.limit,
      };
    }

    const res = await this.petRepo.findPetsForVeterinarian(doctorId, query);
    return {
      data: res.data.map((p) => this.mapPetToDto(p)),
      total: res.total,
      page: res.page,
      limit: res.limit,
    };
  }

  async getPetById(id: string, userId: string, roles: string[]): Promise<PetResponseDto> {
    const pet = await this.petRepo.findPetById(id);
    if (!pet) {
      throw new NotFoundException(`Pet with ID ${id} not found`);
    }

    await this.verifyPetAccess(pet, userId, roles);

    return this.mapPetToDto(pet);
  }

  async updatePet(id: string, userId: string, roles: string[], dto: UpdatePetDto): Promise<PetResponseDto> {
    const pet = await this.petRepo.findPetById(id);
    if (!pet) {
      throw new NotFoundException(`Pet with ID ${id} not found`);
    }

    if (!this.isAdmin(roles) && pet.ownerUserId !== userId) {
      throw new ForbiddenException('You do not have permission to update this pet record');
    }

    const updates: Partial<PetRecord> = {};
    if (dto.name !== undefined) updates.name = dto.name;
    if (dto.species !== undefined) updates.species = dto.species.toUpperCase();
    if (dto.breed !== undefined) updates.breed = dto.breed;
    if (dto.age !== undefined) updates.age = dto.age;
    if (dto.dob !== undefined) updates.dob = dto.dob;
    if (dto.gender !== undefined) updates.gender = dto.gender.toUpperCase();
    if (dto.weight !== undefined) updates.weight = dto.weight;
    if (dto.microchipId !== undefined) updates.microchipId = dto.microchipId;
    if (dto.notes !== undefined) updates.notes = dto.notes;

    const updated = await this.petRepo.updatePet(id, updates);
    if (!updated) {
      throw new NotFoundException(`Pet with ID ${id} not found`);
    }

    return this.mapPetToDto(updated);
  }

  async deletePet(id: string, userId: string, roles: string[]): Promise<{ success: boolean }> {
    const pet = await this.petRepo.findPetById(id);
    if (!pet) {
      throw new NotFoundException(`Pet with ID ${id} not found`);
    }

    if (!this.isAdmin(roles) && pet.ownerUserId !== userId) {
      throw new ForbiddenException('You do not have permission to delete this pet record');
    }

    await this.petRepo.deletePet(id);
    return { success: true };
  }

  async addVaccination(
    petId: string,
    userId: string,
    roles: string[],
    dto: AddPetVaccinationDto,
    isDoctorEndpoint = false,
  ): Promise<PetVaccinationResponseDto> {
    const pet = await this.petRepo.findPetById(petId);
    if (!pet) {
      throw new NotFoundException(`Pet with ID ${petId} not found`);
    }

    const vaccineName = dto.vaccineName.trim();
    const administeredDate = dto.administeredDate.trim();
    if (!vaccineName || !administeredDate) {
      throw new BadRequestException('Vaccine name and administration date are required');
    }

    let doctorId: string | null = null;
    let veterinarianName: string | null = null;
    let source: 'DOCTOR_RECORDED' | 'OWNER_REPORTED' = 'OWNER_REPORTED';
    let verifiedDoctorProfile: any = null;

    if (isDoctorEndpoint) {
      const isClinicalOrAdmin =
        this.isExplicitVeterinaryRole(roles) ||
        this.isAdmin(roles) ||
        (roles || []).includes('DOCTOR');
      if (!isClinicalOrAdmin) {
        throw new ForbiddenException('Only licensed veterinarians may record doctor-administered vaccinations');
      }
      verifiedDoctorProfile = this.isAdmin(roles)
        ? await this.findAccreditedVeterinaryProfile(userId)
        : pet.ownerUserId === userId
          ? await this.assertVeterinaryAccreditation(userId, roles)
          : await this.verifyPetAccess(pet, userId, roles);
      doctorId = userId;
      veterinarianName = verifiedDoctorProfile?.fullName?.trim() || null;
      source = 'DOCTOR_RECORDED';
    } else {
      await this.verifyPetAccess(pet, userId, roles);
      // Owner-reported records must never impersonate a verified veterinarian.
      doctorId = null;
      veterinarianName = null;
      source = 'OWNER_REPORTED';
    }

    const appointmentId = dto.appointmentId?.trim() || null;
    if (appointmentId && this.db) {
      const appt = await this.db.appointment.findFirst({
        where: { id: appointmentId, isDeleted: false },
        select: { id: true, petId: true, doctorProfileId: true, status: true },
      });
      if (!appt) {
        throw new NotFoundException(`Appointment '${appointmentId}' not found`);
      }
      if (!appt.petId || appt.petId !== petId) {
        throw new BadRequestException('Appointment does not belong to this pet');
      }
      if (isDoctorEndpoint && !this.isAdmin(roles) && verifiedDoctorProfile?.id && appt.doctorProfileId !== verifiedDoctorProfile.id) {
        throw new ForbiddenException('Only the assigned veterinarian may link a vaccination to this appointment');
      }
      if (appt.status === AppointmentStatus.CANCELLED || appt.status === AppointmentStatus.NO_SHOW) {
        throw new BadRequestException(`Cannot record vaccination against appointment in status '${appt.status}'`);
      }
    }

    const clinicalRecordId = dto.clinicalRecordId?.trim() || null;
    if (clinicalRecordId && this.db) {
      const encounter = await (this.db as any).petClinicalRecord.findUnique({
        where: { id: clinicalRecordId },
        select: { id: true, petId: true, appointmentId: true },
      });
      if (!encounter) {
        throw new NotFoundException(`Clinical encounter '${clinicalRecordId}' not found`);
      }
      if (encounter.petId !== petId) {
        throw new BadRequestException('Clinical encounter does not belong to this pet');
      }
      if (appointmentId && encounter.appointmentId && encounter.appointmentId !== appointmentId) {
        throw new BadRequestException('Clinical encounter does not belong to the specified appointment');
      }
    }

    // Prevent exact duplicate submissions while allowing legitimate repeat vaccines on other dates.
    const batchNumber = dto.batchNumber?.trim() || null;
    if (this.db) {
      const existingDup = await (this.db as any).petVaccination.findFirst({
        where: {
          petId,
          vaccineName: { equals: vaccineName, mode: 'insensitive' },
          administeredDate,
          batchNumber: batchNumber ? { equals: batchNumber, mode: 'insensitive' } : null,
        },
        select: { id: true },
      });
      if (existingDup) {
        throw new ConflictException('This exact vaccination record has already been recorded for this pet');
      }
    }

    const added = await this.petRepo.addVaccination(petId, {
      petId,
      vaccineName,
      administeredDate,
      dueDate: dto.dueDate?.trim() || null,
      dose: dto.dose?.trim() || null,
      batchNumber,
      veterinarian: veterinarianName,
      clinicName: dto.clinicName?.trim() || null,
      notes: dto.notes?.trim() || null,
      doctorId,
      appointmentId,
      clinicalRecordId,
      source,
    });

    if (!added) {
      throw new NotFoundException(`Failed to add vaccination to pet ${petId}`);
    }

    return this.mapVaccinationToDto(added);
  }

  async getVaccinations(petId: string, userId: string, roles: string[]): Promise<PetVaccinationResponseDto[]> {
    const pet = await this.petRepo.findPetById(petId);
    if (!pet) {
      throw new NotFoundException(`Pet with ID ${petId} not found`);
    }

    await this.verifyPetAccess(pet, userId, roles);

    const list = await this.petRepo.getVaccinations(petId);
    return list.map((v) => this.mapVaccinationToDto(v));
  }

  async addClinicalRecord(
    petId: string,
    userId: string,
    roles: string[],
    dto: CreatePetClinicalRecordDto,
  ): Promise<PetClinicalRecordResponseDto> {
    const pet = await this.petRepo.findPetById(petId);
    if (!pet) {
      throw new NotFoundException(`Pet with ID ${petId} not found`);
    }

    const isClinicalOrAdmin = this.isExplicitVeterinaryRole(roles) || this.isAdmin(roles) || (roles || []).includes('DOCTOR');
    if (!isClinicalOrAdmin) {
      throw new ForbiddenException('Only licensed veterinarians may add veterinary clinical records');
    }

    // Ownership allows managing a pet profile, but does not confer clinical authoring privileges.
    const profile = this.isAdmin(roles)
      ? await this.findAccreditedVeterinaryProfile(userId)
      : pet.ownerUserId === userId
        ? await this.assertVeterinaryAccreditation(userId, roles)
        : await this.verifyPetAccess(pet, userId, roles);

    const diagnosis = dto.diagnosis.trim();
    if (!diagnosis) throw new BadRequestException('Clinical diagnosis is required');

    const appointmentId = dto.appointmentId?.trim() || null;
    if (appointmentId && this.db) {
      const appt = await this.db.appointment.findFirst({
        where: { id: appointmentId, isDeleted: false },
        select: { id: true, petId: true, doctorProfileId: true, status: true },
      });
      if (!appt) {
        throw new NotFoundException(`Appointment '${appointmentId}' not found`);
      }
      if (!appt.petId) {
        throw new BadRequestException('Cannot link a veterinary encounter to a human appointment');
      }
      if (appt.petId !== petId) {
        throw new BadRequestException('Appointment does not belong to this pet');
      }
      if (!this.isAdmin(roles) && (!profile || appt.doctorProfileId !== profile.id)) {
        throw new ForbiddenException('Only the assigned veterinarian may document an encounter for this appointment');
      }
      if (
        appt.status === AppointmentStatus.CANCELLED ||
        appt.status === AppointmentStatus.COMPLETED ||
        appt.status === AppointmentStatus.NO_SHOW
      ) {
        throw new BadRequestException(`Cannot document encounter for appointment in status '${appt.status}'`);
      }
      const existing = await (this.db as any).petClinicalRecord.findUnique({
        where: { appointmentId },
        select: { id: true },
      });
      if (existing) {
        throw new ConflictException('A clinical encounter has already been recorded for this appointment');
      }
    }

    const created = await this.petRepo.addClinicalRecord(petId, {
      petId,
      doctorId: userId,
      doctorName: profile?.fullName?.trim() || undefined,
      appointmentId,
      diagnosis,
      treatmentPlan: dto.treatmentPlan || null,
      notes: dto.notes || null,
      weightKg: dto.weightKg ?? null,
      temperatureC: dto.temperatureC ?? null,
    });

    if (!created) {
      throw new NotFoundException(`Failed to add clinical record to pet ${petId}`);
    }

    return {
      id: created.id,
      petId: created.petId,
      doctorId: created.doctorId,
      doctorName: created.doctorName,
      appointmentId: created.appointmentId || undefined,
      diagnosis: created.diagnosis,
      treatmentPlan: created.treatmentPlan || undefined,
      notes: created.notes || undefined,
      weightKg: created.weightKg !== null ? created.weightKg : undefined,
      temperatureC: created.temperatureC !== null ? created.temperatureC : undefined,
      createdAt: created.createdAt.toISOString(),
      updatedAt: created.updatedAt ? created.updatedAt.toISOString() : undefined,
    };
  }

  async getClinicalRecords(petId: string, userId: string, roles: string[]): Promise<PetClinicalRecordResponseDto[]> {
    const pet = await this.petRepo.findPetById(petId);
    if (!pet) {
      throw new NotFoundException(`Pet with ID ${petId} not found`);
    }

    await this.verifyPetAccess(pet, userId, roles);

    const list = await this.petRepo.getClinicalRecords(petId);
    return list.map((c) => ({
      id: c.id,
      petId: c.petId,
      doctorId: c.doctorId,
      doctorName: c.doctorName,
      appointmentId: c.appointmentId || undefined,
      diagnosis: c.diagnosis,
      treatmentPlan: c.treatmentPlan || undefined,
      notes: c.notes || undefined,
      weightKg: c.weightKg !== null ? c.weightKg : undefined,
      temperatureC: c.temperatureC !== null ? c.temperatureC : undefined,
      createdAt: c.createdAt.toISOString(),
      updatedAt: c.updatedAt ? c.updatedAt.toISOString() : undefined,
    }));
  }

  async getPetDocuments(petId: string, userId: string, roles: string[], category?: string) {
    const pet = await this.petRepo.findPetById(petId);
    if (!pet) {
      throw new NotFoundException(`Pet with ID ${petId} not found`);
    }
    await this.verifyPetAccess(pet, userId, roles);
    if (!this.petRepo.getPetDocuments) {
      return [];
    }
    const docs = await this.petRepo.getPetDocuments(petId, category);
    return docs.map((d) => ({
      ...d,
      createdAt: d.createdAt.toISOString(),
    }));
  }

  async servePetDocumentAttachment(
    petId: string,
    documentId: string,
    attachmentId: string,
    userId: string,
    roles: string[],
    res: any,
  ): Promise<void> {
    const pet = await this.petRepo.findPetById(petId);
    if (!pet) {
      throw new NotFoundException(`Pet with ID ${petId} not found`);
    }
    await this.verifyPetAccess(pet, userId, roles);

    if (!this.petRepo.findPetDocumentAttachment) {
      throw new NotFoundException('Attachment retrieval is unavailable');
    }
    const attachment = await this.petRepo.findPetDocumentAttachment(petId, documentId, attachmentId);
    if (!attachment || attachment.petId !== petId) {
      throw new NotFoundException('Document attachment not found for this pet');
    }

    const safeName = path.basename(attachment.fileName);
    if (!safeName || safeName.includes('..') || !/^att-[a-zA-Z0-9_.-]+$/i.test(safeName)) {
      throw new BadRequestException('Invalid attachment file reference');
    }
    const uploadDir = path.resolve(process.cwd(), 'data', 'uploads', 'attachments');
    const filePath = path.resolve(uploadDir, safeName);
    if (!filePath.startsWith(uploadDir)) {
      throw new BadRequestException('Invalid attachment file path');
    }
    if (!fs.existsSync(filePath)) {
      throw new NotFoundException('Attachment file not found in storage');
    }

    res.setHeader('Content-Type', attachment.mimeType || 'application/octet-stream');
    res.setHeader('Content-Disposition', `inline; filename="${safeName.replace(/"/g, '')}"`);
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('Cache-Control', 'private, no-store');
    fs.createReadStream(filePath).pipe(res);
  }

  async getPetTimeline(petId: string, userId: string, roles: string[]): Promise<PetTimelineItemDto[]> {
    const pet = await this.petRepo.findPetById(petId);
    if (!pet) {
      throw new NotFoundException(`Pet with ID ${petId} not found`);
    }

    await this.verifyPetAccess(pet, userId, roles);

    const vaccinations = await this.petRepo.getVaccinations(petId);
    const clinicals = await this.petRepo.getClinicalRecords(petId);

    const items: PetTimelineItemDto[] = [];

    for (const v of vaccinations) {
      items.push({
        id: v.id,
        eventType: 'VACCINATION',
        title: `Vaccination: ${v.vaccineName}`,
        date: v.administeredDate,
        details: {
          dueDate: v.dueDate,
          clinicName: v.clinicName,
          veterinarian: v.veterinarian,
        },
      });
    }

    for (const c of clinicals) {
      items.push({
        id: c.id,
        eventType: 'CLINICAL_RECORD',
        title: `Diagnosis: ${c.diagnosis}`,
        date: c.createdAt.toISOString(),
        details: {
          treatmentPlan: c.treatmentPlan,
          doctorName: c.doctorName,
          notes: c.notes,
        },
      });
    }

    return items.sort((a, b) => new Date(b.date).getTime() - new Date(a.date).getTime());
  }

  async getPetsByPatientProfile(
    patientProfileId: string,
    doctorId: string,
    roles: string[],
  ): Promise<PetResponseDto[]> {
    const profile = await this.db?.patientProfile.findUnique({
      where: { id: patientProfileId },
      select: { userId: true },
    });
    if (!profile) throw new NotFoundException('Patient profile not found');
    if (this.isAdmin(roles) || profile.userId === doctorId) {
      const res = await this.petRepo.findPets({ ownerUserId: profile.userId, limit: 100 });
      return res.data.map((pet) => this.mapPetToDto(pet));
    }
    await this.assertVeterinaryAccreditation(doctorId, roles);
    const res = await this.petRepo.findPetsForVeterinarian(doctorId, { ownerUserId: profile.userId, limit: 100 });
    return res.data.map((pet) => this.mapPetToDto(pet));
  }

  // ─── Dynamic Species Methods ──────────────────────────────────────────────

  async getActiveSpecies(): Promise<PetSpeciesResponseDto[]> {
    const list = await this.petRepo.findSpecies(true);
    return list.map((s) => ({
      id: s.id,
      name: s.name,
      label: s.label,
      isActive: s.isActive,
      createdAt: s.createdAt.toISOString(),
      updatedAt: s.updatedAt.toISOString(),
    }));
  }

  async getAllSpecies(): Promise<PetSpeciesResponseDto[]> {
    const list = await this.petRepo.findSpecies(false);
    return list.map((s) => ({
      id: s.id,
      name: s.name,
      label: s.label,
      isActive: s.isActive,
      createdAt: s.createdAt.toISOString(),
      updatedAt: s.updatedAt.toISOString(),
    }));
  }

  async createSpecies(dto: CreateSpeciesDto): Promise<PetSpeciesResponseDto> {
    const normalizedName = dto.name.trim().toUpperCase();
    const existing = await this.petRepo.findSpeciesByName(normalizedName);
    if (existing) {
      throw new ConflictException(`Species '${normalizedName}' already exists`);
    }

    const created = await this.petRepo.createSpecies({
      name: normalizedName,
      label: dto.label.trim(),
      isActive: dto.isActive ?? true,
    });

    return {
      id: created.id,
      name: created.name,
      label: created.label,
      isActive: created.isActive,
      createdAt: created.createdAt.toISOString(),
      updatedAt: created.updatedAt.toISOString(),
    };
  }

  async toggleSpecies(id: string): Promise<PetSpeciesResponseDto> {
    const all = await this.petRepo.findSpecies(false);
    const target = all.find((s) => s.id === id);
    if (!target) {
      throw new NotFoundException(`Species with id ${id} not found`);
    }

    const updated = await this.petRepo.updateSpecies(id, {
      isActive: !target.isActive,
    });

    if (!updated) {
      throw new NotFoundException(`Species with id ${id} not found`);
    }

    return {
      id: updated.id,
      name: updated.name,
      label: updated.label,
      isActive: updated.isActive,
      createdAt: updated.createdAt.toISOString(),
      updatedAt: updated.updatedAt.toISOString(),
    };
  }
}

