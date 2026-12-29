import * as crypto from 'crypto';
import {
  Injectable,
  NotFoundException,
  BadRequestException,
  ForbiddenException,
  ConflictException,
  Inject,
  Optional,
} from '@nestjs/common';
import { DatabaseService } from '@database/database.service';
import { ClearanceService } from '@modules/clearance/clearance.service';
import { NotificationService } from '@modules/notifications/application/use-cases/notification.service';
import { DoctorPatientAccessService } from '@modules/doctor/application/services/doctor-patient-access.service';
import { ClinicalSubjectScopeService } from '@common/services/clinical-subject-scope.service';
import { ClinicalDataSanitizer } from '@modules/treatment-offer/domain/clinical-data-sanitizer';
import {
  IAppointmentRepository,
  AppointmentFilterOptions,
} from '../../domain/repositories/appointment.repository.interface';
import {
  CreateAppointmentDto,
  RescheduleAppointmentDto,
  CancelAppointmentDto,
  CancelAppointmentResponseDto,
  CancelDayAppointmentsDto,
  CancelDayAppointmentsResponseDto,
  UpdateAppointmentStatusDto,
  AppointmentQueryDto,
  AppointmentResponseDto,
  CreateSlotHoldDto,
  SlotHoldResponseDto,
  UpdateReadinessDto,
  AppointmentCheckInDto,
  UpdateCathLabChecklistDto,
  AppointmentQrPassDto,
  VerifyAppointmentQrDto,
  CheckInAppointmentQrDto,
  PublicAppointmentVerificationDto,
} from '../../presentation/dto/appointment.dto';
import { AppointmentEntity, AppointmentStatus, AppointmentType } from '../../domain/entities/appointment.entity';
import { AppointmentMapper } from '../../infrastructure/mappers/appointment.mapper';
import { PaginatedResponseDto, buildPaginationMeta } from '@common/dto/pagination.dto';
import { Logger } from 'nestjs-pino';

const VALID_STATUS_TRANSITIONS: Record<AppointmentStatus, AppointmentStatus[]> = {
  [AppointmentStatus.SCHEDULED]: [
    AppointmentStatus.CONFIRMED,
    AppointmentStatus.IN_PROGRESS,
    AppointmentStatus.COMPLETED,
    AppointmentStatus.CANCELLED,
    AppointmentStatus.RESCHEDULED,
    AppointmentStatus.NO_SHOW,
  ],
  [AppointmentStatus.CONFIRMED]: [
    AppointmentStatus.IN_PROGRESS,
    AppointmentStatus.COMPLETED,
    AppointmentStatus.CANCELLED,
    AppointmentStatus.RESCHEDULED,
    AppointmentStatus.NO_SHOW,
  ],
  [AppointmentStatus.IN_PROGRESS]: [
    AppointmentStatus.COMPLETED,
    AppointmentStatus.CANCELLED,
  ],
  [AppointmentStatus.COMPLETED]: [],
  [AppointmentStatus.CANCELLED]: [],
  [AppointmentStatus.RESCHEDULED]: [
    AppointmentStatus.CONFIRMED,
    AppointmentStatus.IN_PROGRESS,
    AppointmentStatus.COMPLETED,
    AppointmentStatus.CANCELLED,
    AppointmentStatus.RESCHEDULED,
    AppointmentStatus.NO_SHOW,
  ],
  [AppointmentStatus.NO_SHOW]: [
    AppointmentStatus.CANCELLED,
  ],
};

@Injectable()
export class AppointmentService {
  constructor(
    @Inject('IAppointmentRepository')
    private readonly repository: IAppointmentRepository,
    private readonly logger: Logger,
    @Optional()
    private readonly db?: DatabaseService,
    @Optional()
    private readonly clearanceService?: ClearanceService,
    @Optional()
    private readonly notificationService?: NotificationService,
    @Optional()
    private readonly doctorAccessService?: DoctorPatientAccessService,
    @Optional()
    private readonly scopeService?: ClinicalSubjectScopeService,
  ) {}

  async getAppointmentPolicy(facilityId?: string | null): Promise<any> {
    if (this.db) {
      try {
        if (facilityId) {
          const facPolicy = await (this.db as any).appointmentPolicy.findFirst({
            where: { facilityId, isActive: true },
          });
          if (facPolicy) return facPolicy;
        }
        const globalPolicy = await (this.db as any).appointmentPolicy.findFirst({
          where: { facilityId: null, isActive: true },
        });
        if (globalPolicy) return globalPolicy;
      } catch (err: any) {
        this.logger.warn(`Could not load appointment policy from DB: ${err.message}`);
      }
    }
    return {
      minNoticeHoursCancel: 24,
      minNoticeHoursReschedule: 12,
      maxReschedulesAllowed: 3,
      slotHoldMinutes: 45,
      maxAdvanceBookingDays: 60,
      slotGenerationDays: 14,
      defaultSlotDuration: 30,
      defaultBufferMinutes: 5,
      isActive: true,
    };
  }

  async updateAppointmentPolicy(dto: any): Promise<any> {
    if (!this.db) throw new BadRequestException('Database connection not available');
    const facilityId = dto.facilityId || null;

    return (this.db as any).appointmentPolicy.upsert({
      where: { facilityId },
      update: {
        minNoticeHoursCancel: dto.minNoticeHoursCancel !== undefined ? Number(dto.minNoticeHoursCancel) : undefined,
        minNoticeHoursReschedule: dto.minNoticeHoursReschedule !== undefined ? Number(dto.minNoticeHoursReschedule) : undefined,
        maxReschedulesAllowed: dto.maxReschedulesAllowed !== undefined ? Number(dto.maxReschedulesAllowed) : undefined,
        slotHoldMinutes: dto.slotHoldMinutes !== undefined ? Number(dto.slotHoldMinutes) : undefined,
        maxAdvanceBookingDays: dto.maxAdvanceBookingDays !== undefined ? Number(dto.maxAdvanceBookingDays) : undefined,
        slotGenerationDays: dto.slotGenerationDays !== undefined ? Number(dto.slotGenerationDays) : undefined,
        defaultSlotDuration:
          dto.defaultSlotDuration !== undefined
            ? Number(dto.defaultSlotDuration)
            : dto.defaultSlotDurationMinutes !== undefined
            ? Number(dto.defaultSlotDurationMinutes)
            : undefined,
        defaultBufferMinutes: dto.defaultBufferMinutes !== undefined ? Number(dto.defaultBufferMinutes) : undefined,
        isActive: dto.isActive !== undefined ? Boolean(dto.isActive) : undefined,
      },
      create: {
        facilityId,
        minNoticeHoursCancel: Number(dto.minNoticeHoursCancel ?? 24),
        minNoticeHoursReschedule: Number(dto.minNoticeHoursReschedule ?? 12),
        maxReschedulesAllowed: Number(dto.maxReschedulesAllowed ?? 3),
        slotHoldMinutes: Number(dto.slotHoldMinutes ?? 45),
        maxAdvanceBookingDays: Number(dto.maxAdvanceBookingDays ?? 60),
        slotGenerationDays: Number(dto.slotGenerationDays ?? 14),
        defaultSlotDuration: Number(dto.defaultSlotDuration ?? dto.defaultSlotDurationMinutes ?? 30),
        defaultBufferMinutes: Number(dto.defaultBufferMinutes ?? 5),
        isActive: true,
      },
    });
  }

  private parseTimeToMinutes(time: string): number {
    const [h, m] = time.split(':').map((v) => parseInt(v, 10));
    return h * 60 + m;
  }

  private minutesToTime(minutes: number): string {
    const h = Math.floor(minutes / 60) % 24;
    const m = minutes % 60;
    return `${h.toString().padStart(2, '0')}:${m.toString().padStart(2, '0')}`;
  }

  private calculateEndTime(startTime: string, durationMinutes: number): string {
    const startMins = this.parseTimeToMinutes(startTime);
    return this.minutesToTime(startMins + durationMinutes);
  }

  private zonedDateTimeToUtc(dateStr: string, timeStr: string, timeZone: string): Date {
    const [y, m, d] = dateStr.split('-').map(Number);
    const [hh, mm] = timeStr.split(':').map(Number);
    const utcGuess = Date.UTC(y, m - 1, d, hh, mm, 0);
    try {
      const dtf = new Intl.DateTimeFormat('en-US', {
        timeZone: timeZone || 'UTC',
        year: 'numeric',
        month: '2-digit',
        day: '2-digit',
        hour: '2-digit',
        minute: '2-digit',
        second: '2-digit',
        hour12: false,
      });
      const getOffsetMs = (ts: number) => {
        const parts = dtf.formatToParts(new Date(ts));
        const map: Record<string, number> = {};
        for (const p of parts) {
          if (p.type !== 'literal') map[p.type] = Number(p.value);
        }
        const h = map.hour === 24 ? 0 : map.hour;
        const asUtc = Date.UTC(map.year, map.month - 1, map.day, h, map.minute, map.second);
        return asUtc - ts;
      };
      const offset1 = getOffsetMs(utcGuess);
      const pass1 = utcGuess - offset1;
      const offset2 = getOffsetMs(pass1);
      return new Date(utcGuess - offset2);
    } catch {
      return new Date(utcGuess);
    }
  }

  private normalizeRoles(roles: any[] = []): string[] {
    return (roles || [])
      .map((r) => (typeof r === 'string' ? r : r?.name))
      .filter(Boolean)
      .map((r) => String(r).toUpperCase());
  }

  private async getStaffFacilityIds(userId: string): Promise<string[]> {
    if (!this.db || !(this.db as any).staffProfile?.findUnique) return [];
    const staff = await (this.db as any).staffProfile.findUnique({
      where: { userId },
      select: { primaryFacilityId: true, secondaryFacilityId: true },
    });
    if (!staff) return [];
    return [staff.primaryFacilityId, staff.secondaryFacilityId].filter(Boolean);
  }

  private async assertAppointmentAccess(
    appt: any,
    callerUserId: string | undefined,
    callerRoles: any[] = [],
    allowPatient = true,
    actionDescription = 'access this appointment',
  ): Promise<{ isAdmin: boolean; isStaff: boolean; isDoctor: boolean; isPatient: boolean }> {
    const upperRoles = this.normalizeRoles(callerRoles);
    const isAdmin = upperRoles.includes('ADMIN') || upperRoles.includes('SUPER_ADMIN');
    const isStaff =
      upperRoles.includes('STAFF') ||
      upperRoles.includes('FACILITY_ADMIN') ||
      upperRoles.includes('NURSE') ||
      upperRoles.includes('RECEPTIONIST');
    const isDoctor =
      upperRoles.includes('DOCTOR') ||
      upperRoles.includes('VETERINARIAN') ||
      upperRoles.includes('DOCTOR_VET') ||
      upperRoles.includes('PRACTITIONER');
    const isPatient = upperRoles.includes('PATIENT') || upperRoles.includes('USER');

    if (!callerUserId) {
      throw new ForbiddenException(`You do not have permission to ${actionDescription}`);
    }

    if (appt.petId) {
      if (appt.isDeleted || appt.familyMemberId || !['SELF', 'PET'].includes(appt.recipientType)) {
        throw new ForbiddenException('Veterinary appointment subject cannot be verified');
      }
      const [pet, booking] = await Promise.all([
        this.db?.pet?.findUnique({ where: { id: appt.petId }, select: { ownerUserId: true } }),
        this.repository.findPatientProfileById(appt.patientProfileId),
      ]);
      if (!pet || !booking || pet.ownerUserId !== booking.userId) {
        throw new ForbiddenException('Veterinary appointment guardian cannot be verified');
      }
      if (isDoctor && !isAdmin && !isStaff) {
        const clinician = await this.db?.doctorProfile.findFirst({
          where: {
            id: appt.doctorProfileId,
            userId: callerUserId,
            isDeleted: false,
            verificationStatus: 'VERIFIED',
            clinicalPracticeType: 'VETERINARY_MEDICINE',
            user: { status: 'ACTIVE' },
            OR: [{ registrationExpiryDate: null }, { registrationExpiryDate: { gte: new Date() } }],
          },
          select: { id: true },
        });
        if (!clinician) throw new ForbiddenException('Only the assigned verified veterinarian may access this appointment');
      }
    }

    if (isAdmin) {
      return { isAdmin, isStaff, isDoctor, isPatient };
    }

    if (isStaff) {
      if (appt.facilityId && this.db && (this.db as any).staffProfile?.findUnique) {
        const facilityIds = await this.getStaffFacilityIds(callerUserId);
        if (!facilityIds.includes(appt.facilityId)) {
          throw new ForbiddenException(`You do not have permission to ${actionDescription}`);
        }
      }
      return { isAdmin, isStaff, isDoctor, isPatient };
    }

    if (isPatient) {
      if (!allowPatient) {
        throw new ForbiddenException(`You do not have permission to ${actionDescription}`);
      }
      const patient = await this.repository.findPatientProfileByUserId(callerUserId);
      if (!patient || patient.id !== appt.patientProfileId) {
        throw new ForbiddenException(`You do not have permission to ${actionDescription}`);
      }
      return { isAdmin, isStaff, isDoctor, isPatient };
    }

    if (isDoctor) {
      const doctor = await this.repository.findDoctorProfileByUserId(callerUserId);
      if (!doctor || doctor.id !== appt.doctorProfileId) {
        throw new ForbiddenException(`You do not have permission to ${actionDescription}`);
      }
      return { isAdmin, isStaff, isDoctor, isPatient };
    }

    throw new ForbiddenException(`You do not have permission to ${actionDescription}`);
  }

  private async enrichAppointmentResponses(
    entities: AppointmentEntity[],
    callerUserId?: string,
    callerRoles: any[] = [],
  ): Promise<AppointmentResponseDto[]> {
    if (!entities || entities.length === 0) return [];
    const dtos = entities.map(AppointmentMapper.toResponseDto);

    const referringDoctorIds = new Set<string>();
    const attachmentIds = new Set<string>();

    for (let i = 0; i < entities.length; i++) {
      const raw = entities[i] as any;
      const dto = dtos[i];
      if (dto.bookingSource === 'REFERRAL' && raw.referral && !raw.referral.isDeleted) {
        if (raw.referral.referringDoctorId) {
          referringDoctorIds.add(raw.referral.referringDoctorId);
        }
        if (Array.isArray(raw.referral.attachments)) {
          for (const link of raw.referral.attachments) {
            if (link?.attachmentId) {
              attachmentIds.add(link.attachmentId);
            }
          }
        }
      }
    }

    const doctorByIdentifier = new Map<string, { id: string; fullName: string; primarySpecialization?: string | null }>();
    const attachmentById = new Map<string, any>();

    if (this.db) {
      if (referringDoctorIds.size > 0 && (this.db as any).doctorProfile?.findMany) {
        const refDocIds = Array.from(referringDoctorIds);
        const refDocs = await (this.db as any).doctorProfile.findMany({
          where: {
            OR: [{ id: { in: refDocIds } }, { userId: { in: refDocIds } }],
            isDeleted: false,
          },
          select: {
            id: true,
            userId: true,
            fullName: true,
            primarySpecialization: true,
          },
        });
        for (const d of refDocs || []) {
          const summary = {
            id: d.id,
            fullName: d.fullName,
            primarySpecialization: d.primarySpecialization ?? null,
          };
          if (d.id) doctorByIdentifier.set(d.id, summary);
          if (d.userId) doctorByIdentifier.set(d.userId, summary);
        }
      }

      if (attachmentIds.size > 0 && (this.db as any).medicalAttachment?.findMany) {
        const attIds = Array.from(attachmentIds);
        const atts = await (this.db as any).medicalAttachment.findMany({
          where: {
            id: { in: attIds },
            isDeleted: false,
          },
          select: {
            id: true,
            fileName: true,
            originalName: true,
            category: true,
            mimeType: true,
            fileSize: true,
            storageUrl: true,
          },
        });
        for (const a of atts || []) {
          attachmentById.set(a.id, {
            id: a.id,
            fileName: a.fileName,
            originalName: a.originalName ?? null,
            fileType: a.category ?? null,
            mimeType: a.mimeType ?? null,
            fileSize: a.fileSize ?? null,
            storageUrl: a.storageUrl ?? null,
          });
        }
      }
    }

    const upperRoles = this.normalizeRoles(callerRoles);
    const shouldCheckVault =
      Boolean(this.doctorAccessService && callerUserId) &&
      upperRoles.some((r) =>
        ['DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'PRACTITIONER', 'STAFF', 'FACILITY_ADMIN', 'ADMIN', 'SUPER_ADMIN'].includes(r),
      );

    const vaultRecordsCache = new Map<string, Promise<any>>();

    await Promise.all(
      entities.map(async (rawEntity, i) => {
        const raw = rawEntity as any;
        const dto = dtos[i];

        if (dto.bookingSource === 'REFERRAL' && dto.referral && raw.referral && !raw.referral.isDeleted) {
          if (raw.referral.referringDoctorId) {
            dto.referral.referringDoctor = doctorByIdentifier.get(raw.referral.referringDoctorId) ?? null;
          }
          if (Array.isArray(raw.referral.attachments)) {
            dto.referral.attachments = raw.referral.attachments
              .map((link: any) => attachmentById.get(link.attachmentId))
              .filter(Boolean);
          }
        } else {
          dto.referral = null;
        }

        if (dto.status === AppointmentStatus.CANCELLED || dto.status === AppointmentStatus.NO_SHOW) {
          dto.preAuthorizedVaultRecords = {
            authorized: false,
            sharedCount: 0,
            records: [],
          };
        } else if (shouldCheckVault && this.doctorAccessService && callerUserId) {
          const cacheKey = `${raw.patientProfileId}:${raw.familyMemberId ?? 'SELF'}:${dto.status}`;
          let promise = vaultRecordsCache.get(cacheKey);
          if (!promise) {
            promise = this.doctorAccessService.getAuthorizedVaultRecordsForAppointment(
              callerUserId,
              raw.patientProfileId,
              callerRoles,
              { appointmentStatus: dto.status, familyMemberId: raw.familyMemberId ?? null },
            );
            vaultRecordsCache.set(cacheKey, promise);
          }
          dto.preAuthorizedVaultRecords = await promise;
        } else {
          dto.preAuthorizedVaultRecords = {
            authorized: false,
            sharedCount: 0,
            records: [],
          };
        }
      }),
    );

    return dtos;
  }

  private async enrichAppointmentResponse(
    entity: AppointmentEntity,
    callerUserId?: string,
    callerRoles: any[] = [],
  ): Promise<AppointmentResponseDto> {
    const [enriched] = await this.enrichAppointmentResponses([entity], callerUserId, callerRoles);
    return enriched;
  }

  // ─── Booking ──────────────────────────────────────────────────────────────

  async bookAppointment(
    callerUserId: string,
    callerRoles: string[] = [],
    dto: CreateAppointmentDto,
  ): Promise<AppointmentResponseDto> {
    const isPatient = callerRoles.includes('PATIENT');
    const isDoctor = callerRoles.includes('DOCTOR');
    const isStaffOrAdmin =
      callerRoles.includes('STAFF') ||
      callerRoles.includes('FACILITY_ADMIN') ||
      callerRoles.includes('ADMIN') ||
      callerRoles.includes('SUPER_ADMIN');

    if (dto.recipientType === 'SELF' && dto.familyMemberId) {
      throw new BadRequestException('familyMemberId must not be provided when recipientType is SELF');
    }
    if (dto.recipientType === 'FAMILY_MEMBER' && !dto.familyMemberId) {
      throw new BadRequestException('familyMemberId is required when recipientType is FAMILY_MEMBER');
    }

    let resolvedPatientProfileId = dto.patientProfileId;

    if (isPatient && !isStaffOrAdmin) {
      const patientProfile = await this.repository.findPatientProfileByUserId(callerUserId);
      if (!patientProfile) {
        throw new NotFoundException('Patient profile not found for authenticated user');
      }
      if (dto.recipientType === 'FAMILY_MEMBER' || dto.familyMemberId) {
        if (!dto.familyMemberId) {
          throw new BadRequestException('familyMemberId is required when recipientType is FAMILY_MEMBER');
        }
        const dbClient = this.db || (this.repository as any).db;
        if ((dbClient as any)?.familyMember?.findFirst) {
          const member = await (dbClient as any).familyMember.findFirst({
            where: {
              id: dto.familyMemberId,
              patientProfileId: patientProfile.id,
              status: { not: 'ARCHIVED' },
              archivedAt: null,
            },
          });
          if (!member) {
            throw new ForbiddenException('Unauthorized or archived family member for appointment booking');
          }
        }
        resolvedPatientProfileId = patientProfile.id;
      } else if (dto.patientProfileId && dto.patientProfileId !== patientProfile.id) {
        throw new ForbiddenException('Cannot book appointment on behalf of another patient profile');
      } else {
        resolvedPatientProfileId = patientProfile.id;
      }
    } else if (!resolvedPatientProfileId) {
      // If doctor is booking or staff is booking, patientProfileId must be supplied
      if (isDoctor) {
        throw new BadRequestException('patientProfileId is required when a doctor schedules an appointment');
      }
      throw new BadRequestException('patientProfileId is required');
    } else if (dto.familyMemberId) {
      const dbClient = this.db || (this.repository as any).db;
      if ((dbClient as any)?.familyMember?.findFirst) {
        const member = await (dbClient as any).familyMember.findFirst({
          where: {
            id: dto.familyMemberId,
            patientProfileId: resolvedPatientProfileId,
            status: { not: 'ARCHIVED' },
            archivedAt: null,
          },
        });
        if (!member) {
          throw new ForbiddenException('Unauthorized or archived family member for appointment booking');
        }
      }
    }

    if (!resolvedPatientProfileId) {
      throw new BadRequestException('patientProfileId is required');
    }

    const patient = await this.repository.findPatientProfileById(resolvedPatientProfileId);
    if (!patient) {
      throw new NotFoundException(`Patient profile '${resolvedPatientProfileId}' not found`);
    }

    const doctor = await this.repository.findDoctorProfileById(dto.doctorProfileId);
    if (!doctor || (doctor as any).isDeleted) {
      throw new NotFoundException(`Doctor profile '${dto.doctorProfileId}' not found`);
    }
    if (
      (doctor as any).verificationStatus !== undefined &&
      (doctor as any).verificationStatus !== 'VERIFIED'
    ) {
      throw new BadRequestException('Selected provider is not verified for appointment booking');
    }

    const isVeterinarian =
      (doctor as any).clinicalPracticeType === 'VETERINARY_MEDICINE' ||
      /veterin/i.test(`${(doctor as any).primarySpecialization || ''} ${(doctor as any).medicalCouncil || ''}`);
    if (isVeterinarian) {
      if (dto.familyMemberId || dto.recipientType === 'FAMILY_MEMBER') {
        throw new BadRequestException('A veterinary booking requires an animal subject without human family context');
      }
      if (!dto.petId) {
        throw new BadRequestException(
          'Veterinary appointments require a registered pet patient context and supported veterinary booking workflow',
        );
      }
      if (
        doctor.verificationStatus !== 'VERIFIED' ||
        doctor.user?.status !== 'ACTIVE' ||
        (doctor.registrationExpiryDate && doctor.registrationExpiryDate < new Date())
      ) {
        throw new BadRequestException('An active, verified veterinarian with a current registration is required');
      }
      if (!this.db) {
        throw new BadRequestException('Pet validation requires database connection');
      }
      const pet = await (this.db as any).pet.findUnique({
        where: { id: dto.petId },
      });
      if (!pet) {
        throw new NotFoundException(`Pet '${dto.petId}' not found`);
      }
      if (pet.ownerUserId !== patient.userId) {
        throw new ForbiddenException('The animal must belong to the selected booking account');
      }
      if (pet.ownerUserId !== callerUserId && !isStaffOrAdmin) {
        throw new ForbiddenException('Cannot book appointment for a pet not owned by the authenticated user');
      }
    } else {
      if (dto.petId) {
        throw new BadRequestException('Human healthcare providers cannot be booked for veterinary appointments');
      }
    }

    let resolvedFacilityId = dto.facilityId;
    let resolvedFacility: any = null;
    if (resolvedFacilityId) {
      resolvedFacility = await this.repository.findFacilityById(resolvedFacilityId);
      if (!resolvedFacility) {
        throw new NotFoundException(`Facility '${resolvedFacilityId}' not found`);
      }
    }

    // F1: Booking Source & Referral validation
    let bookingSource: 'DIRECT' | 'REFERRAL' = 'DIRECT';
    let resolvedReferralId: string | null = null;
    if (dto.referralId) {
      if (!this.db || !(this.db as any).patientReferral?.findFirst) {
        throw new BadRequestException('Referral validation requires database connection');
      }
      const referral = await (this.db as any).patientReferral.findFirst({
        where: { id: dto.referralId, isDeleted: false },
      });
      if (!referral) {
        throw new NotFoundException(`Referral '${dto.referralId}' not found`);
      }
      if (['CANCELLED', 'REJECTED', 'EXPIRED', 'RETURNED'].includes(String(referral.status).toUpperCase())) {
        throw new BadRequestException(`Cannot book appointment using a referral in '${referral.status}' status`);
      }
      const validPatientIds = [resolvedPatientProfileId, (patient as any).userId].filter(Boolean);
      if (!validPatientIds.includes(referral.patientId)) {
        throw new ForbiddenException('Referral does not belong to the selected patient');
      }
      const validDoctorIds = [dto.doctorProfileId, (doctor as any).userId].filter(Boolean);
      if (referral.receivingDoctorId && !validDoctorIds.includes(referral.receivingDoctorId)) {
        throw new BadRequestException('Referral is assigned to a different receiving doctor');
      }
      bookingSource = 'REFERRAL';
      resolvedReferralId = referral.id;
    }

    // F1: Facility Room validation
    let resolvedFacilityRoomId: string | null = null;
    if (dto.facilityRoomId) {
      if (!this.db || !(this.db as any).facilityRoom?.findUnique) {
        throw new BadRequestException('Facility room validation requires database connection');
      }
      const room = await (this.db as any).facilityRoom.findUnique({
        where: { id: dto.facilityRoomId },
      });
      if (!room) {
        throw new NotFoundException(`Facility room '${dto.facilityRoomId}' not found`);
      }
      if (resolvedFacilityId && room.facilityId !== resolvedFacilityId) {
        throw new BadRequestException('Selected facility room does not belong to the selected facility');
      }
      if (!resolvedFacilityId && room.facilityId) {
        resolvedFacilityId = room.facilityId;
        resolvedFacility = await this.repository.findFacilityById(room.facilityId);
      }
      resolvedFacilityRoomId = room.id;
    }

    // Patient Acceptance & Clearance Gatekeeper Check for Treatment Offers
    let linkedTreatmentOffer: any = null;
    if (dto.treatmentOfferId) {
      if (this.db && (this.db as any).treatmentOffer?.findUnique) {
        linkedTreatmentOffer = await (this.db as any).treatmentOffer.findUnique({
          where: { id: dto.treatmentOfferId },
          include: { procedures: true },
        });
        if (!linkedTreatmentOffer) {
          throw new NotFoundException(`Treatment offer '${dto.treatmentOfferId}' not found`);
        }
        if (!['RATIFIED_ACCEPTED', 'ACCEPTED'].includes(linkedTreatmentOffer.status as string)) {
          throw new BadRequestException(
            `Cannot book procedure: Treatment offer is currently ${linkedTreatmentOffer.status}. Patient acceptance is required.`,
          );
        }
        if (linkedTreatmentOffer.validUntil && new Date(linkedTreatmentOffer.validUntil) < new Date()) {
          throw new BadRequestException('Cannot book procedure: Treatment offer has expired.');
        }
        if (linkedTreatmentOffer.patientProfileId !== resolvedPatientProfileId) {
          throw new ForbiddenException('Treatment offer does not belong to the selected patient.');
        }
        if (linkedTreatmentOffer.doctorProfileId !== dto.doctorProfileId) {
          throw new BadRequestException('Treatment offer must be booked with the issuing doctor.');
        }
        if (!resolvedFacilityId && linkedTreatmentOffer.facilityId) {
          resolvedFacilityId = linkedTreatmentOffer.facilityId;
          resolvedFacility = await this.repository.findFacilityById(linkedTreatmentOffer.facilityId);
        }
      }
      if (this.clearanceService) {
        await this.clearanceService.validateOfferReadinessForBooking(dto.treatmentOfferId);
      }
    }

    let duration = dto.durationMinutes || 15;
    let resolvedType = dto.type || AppointmentType.IN_PERSON;
    let bookedPrice: number | undefined;
    let bookedCurrency: string | undefined;
    let bookedServiceName: string | undefined;
    let bookedServiceDescription: string | undefined;

    if (linkedTreatmentOffer && !dto.consultationServiceId) {
      bookedServiceName =
        linkedTreatmentOffer.procedures?.[0]?.procedureName ||
        linkedTreatmentOffer.offerTitle ||
        dto.reason ||
        undefined;
      bookedServiceDescription = linkedTreatmentOffer.clinicalNotes || undefined;
    }

    if (dto.consultationServiceId) {
      if (!this.db) {
        throw new BadRequestException('Consultation service lookup requires database connection');
      }
      const svc = await (this.db as any).doctorConsultationService.findFirst({
        where: { id: dto.consultationServiceId, isDeleted: false },
      });
      if (!svc) {
        throw new NotFoundException(`Consultation service '${dto.consultationServiceId}' not found`);
      }
      if (!svc.isActive) {
        throw new BadRequestException('Selected consultation service is currently inactive');
      }
      if (svc.doctorProfileId !== dto.doctorProfileId) {
        throw new BadRequestException('Consultation service does not belong to the selected doctor');
      }
      const doctorPractice = (doctor as any).clinicalPracticeType || 'HUMAN_HEALTHCARE';
      if (svc.practiceType && svc.practiceType !== doctorPractice) {
        throw new BadRequestException('Consultation service practice type mismatch');
      }
      duration = Number(svc.durationMinutes);
      resolvedType = svc.consultationType as AppointmentType;
      if (!resolvedFacilityId && svc.facilityId) {
        resolvedFacilityId = svc.facilityId;
        resolvedFacility = await this.repository.findFacilityById(svc.facilityId);
      }
      bookedPrice = Number(svc.price);
      bookedCurrency = (svc.currency || 'USD').toUpperCase();
      bookedServiceName = svc.name;
      bookedServiceDescription = svc.description || undefined;
    }

    let appointmentDate = new Date(dto.appointmentDate);
    let startTime = dto.startTime;
    let endTime = dto.endTime || this.calculateEndTime(startTime, duration);
    let resolvedTimezone: string | undefined;

    let slotReserved = false;
    let convertedFromHold = false;
    let targetSlotId = dto.slotId;

    if (dto.holdId) {
      let activeHold = AppointmentService.activeHolds.get(dto.holdId);
      if (!activeHold) {
        const slot = await this.repository.findSlotByHoldId(dto.holdId);
        if (slot && slot.statusReason) {
          const persistedHold = this.parseHoldFromReason(slot.statusReason);
          if (persistedHold && persistedHold.holdId === dto.holdId) {
            activeHold = persistedHold;
            AppointmentService.activeHolds.set(dto.holdId, activeHold);
          }
        }
      }

      if (!activeHold) {
        throw new ConflictException(`Slot hold '${dto.holdId}' not found or expired`);
      }
      const remaining = new Date(activeHold.expiresAt).getTime() - Date.now();
      if (remaining <= 0) {
        AppointmentService.activeHolds.delete(dto.holdId);
        try {
          await this.repository.updateSlotStatus(activeHold.slotId, 'AVAILABLE', null);
        } catch {}
        throw new ConflictException(`Slot hold '${dto.holdId}' has expired`);
      }

      if (activeHold.heldBy && activeHold.heldBy !== callerUserId && !isStaffOrAdmin) {
        throw new ForbiddenException('Cannot book an appointment using a hold created by another user');
      }

      if (dto.slotId && activeHold.slotId !== dto.slotId) {
        throw new BadRequestException(`Hold '${dto.holdId}' belongs to slot '${activeHold.slotId}', not '${dto.slotId}'`);
      }
      targetSlotId = activeHold.slotId;
      dto.slotId = targetSlotId;
      convertedFromHold = true;
    }

    let resolvedScheduleId = dto.scheduleId || null;

    if (targetSlotId) {
      const slot = await this.repository.findSlotById(targetSlotId);
      if (!slot) {
        throw new NotFoundException(`Slot '${targetSlotId}' not found`);
      }

      if ((slot as any).consultationServiceId && dto.consultationServiceId && (slot as any).consultationServiceId !== dto.consultationServiceId) {
        throw new BadRequestException('Selected slot is reserved for a different consultation service');
      }

      if (slot.durationMinutes !== undefined && dto.consultationServiceId && slot.durationMinutes < duration) {
        throw new BadRequestException(
          `Selected slot duration (${slot.durationMinutes} min) is shorter than the consultation service duration (${duration} min)`,
        );
      }

      if (!resolvedScheduleId && slot.scheduleId) {
        resolvedScheduleId = slot.scheduleId;
      }

      appointmentDate = new Date(slot.slotDate);
      startTime = slot.startTime;
      endTime = slot.endTime;

      if (this.db && slot.scheduleId) {
        const sched = await this.db.schedule.findUnique({
          where: { id: slot.scheduleId },
          select: { doctorProfileId: true, timezone: true, facilityId: true },
        });
        if (sched?.doctorProfileId && sched.doctorProfileId !== dto.doctorProfileId) {
          throw new BadRequestException('Selected slot does not belong to the chosen doctor');
        }
        if (sched?.timezone) {
          resolvedTimezone = sched.timezone;
        }
        if (!resolvedFacilityId && sched?.facilityId) {
          resolvedFacilityId = sched.facilityId;
        }
        const slotDateStr = appointmentDate.toISOString().split('T')[0];
        const slotUtcStart = this.zonedDateTimeToUtc(slotDateStr, startTime, resolvedTimezone || 'UTC');
        if (slotUtcStart <= new Date()) {
          throw new BadRequestException('Cannot book an expired or past slot');
        }
      }

      if (convertedFromHold) {
        if (slot.status !== 'BLOCKED' && slot.status !== 'AVAILABLE') {
          throw new ConflictException(`Selected held slot is no longer available (current status: ${slot.status})`);
        }
        let converted = false;
        if (typeof this.repository.convertHoldToBookedAtomic === 'function') {
          converted = await this.repository.convertHoldToBookedAtomic(targetSlotId, dto.holdId!);
        } else {
          await this.repository.updateSlotStatus(targetSlotId, 'BOOKED', null);
          converted = true;
        }
        if (!converted) {
          throw new ConflictException('Selected held slot is no longer available or hold already converted');
        }
        AppointmentService.activeHolds.delete(dto.holdId!);
        slotReserved = true;
      } else {
        if (slot.status !== 'AVAILABLE') {
          throw new ConflictException(`Selected slot is not available (current status: ${slot.status})`);
        }
        const reserved = await this.repository.reserveSlotAtomic(targetSlotId);
        if (!reserved) {
          throw new ConflictException('Selected slot is no longer available (already booked by another user)');
        }
        slotReserved = true;
      }
    }

    // Resolve timezone: schedule.timezone -> facility.timezone -> doctor primary facility/schedule -> 'UTC'
    if (!resolvedTimezone && resolvedScheduleId && this.db && (this.db as any).schedule?.findUnique) {
      const sched = await (this.db as any).schedule.findUnique({
        where: { id: resolvedScheduleId },
        select: { timezone: true, facilityId: true },
      });
      if (sched?.timezone) resolvedTimezone = sched.timezone;
      if (!resolvedFacilityId && sched?.facilityId) resolvedFacilityId = sched.facilityId;
    }
    if (!resolvedTimezone && resolvedFacilityId) {
      if (!resolvedFacility || resolvedFacility.id !== resolvedFacilityId) {
        resolvedFacility = await this.repository.findFacilityById(resolvedFacilityId);
      }
      if (resolvedFacility?.timezone) {
        resolvedTimezone = resolvedFacility.timezone;
      }
    }
    if (!resolvedTimezone && this.db) {
      if ((this.db as any).doctorFacility?.findFirst) {
        const docFac = await (this.db as any).doctorFacility.findFirst({
          where: { doctorId: dto.doctorProfileId, isActive: true },
          orderBy: [{ assignmentType: 'asc' }, { createdAt: 'asc' }],
          include: { facility: { select: { timezone: true } } },
        });
        if (docFac?.facility?.timezone) {
          resolvedTimezone = docFac.facility.timezone;
        }
      }
      if (!resolvedTimezone && (this.db as any).schedule?.findFirst) {
        const docSched = await (this.db as any).schedule.findFirst({
          where: { doctorProfileId: dto.doctorProfileId, isActive: true },
          orderBy: { createdAt: 'asc' },
          select: { timezone: true },
        });
        if (docSched?.timezone) {
          resolvedTimezone = docSched.timezone;
        }
      }
    }
    const finalTimezone = resolvedTimezone || 'UTC';

    if (!targetSlotId && this.db) {
      const dateStr = appointmentDate.toISOString().split('T')[0];
      const manualUtcStart = this.zonedDateTimeToUtc(dateStr, startTime, finalTimezone);
      if (manualUtcStart <= new Date()) {
        throw new BadRequestException('Cannot book an appointment in the past');
      }
    }

    // Inherit doctor's verified active PRIMARY facility if no facility was explicitly supplied
    // (from request DTO, room, treatment offer, or schedule). Never overwrites an explicit facilityId
    // and leaves independent doctors with null.
    if (!resolvedFacilityId && this.db && (this.db as any).doctorFacility?.findFirst) {
      const primaryFacilityMapping = await (this.db as any).doctorFacility.findFirst({
        where: {
          doctorId: dto.doctorProfileId,
          isActive: true,
          assignmentType: 'PRIMARY',
          facility: { isDeleted: false },
        },
        select: { facilityId: true },
      });
      if (primaryFacilityMapping?.facilityId) {
        resolvedFacilityId = primaryFacilityMapping.facilityId;
      }
    }

    try {
      const appointmentNumber = await this.repository.generateNextAppointmentNumber();

      let finalNotes = dto.notes || null;
      if (dto.treatmentOfferId) {
        finalNotes = finalNotes
          ? `${finalNotes} | [Treatment Offer: ${dto.treatmentOfferId}]`
          : `[Treatment Offer: ${dto.treatmentOfferId}]`;
      }

      const appointmentPayload = {
        appointmentNumber,
        patientProfileId: resolvedPatientProfileId,
        doctorProfileId: dto.doctorProfileId,
        facilityId: resolvedFacilityId || null,
        scheduleId: resolvedScheduleId,
        slotId: dto.slotId || null,
        consultationServiceId: dto.consultationServiceId || null,
        bookedPrice,
        bookedCurrency,
        bookedServiceName,
        bookedServiceDescription,
        timezone: finalTimezone,
        appointmentDate,
        startTime,
        endTime,
        durationMinutes: duration,
        type: resolvedType,
        status: AppointmentStatus.SCHEDULED,
        bookingSource,
        referralId: resolvedReferralId,
        facilityRoomId: resolvedFacilityRoomId,
        reason: dto.reason || null,
        notes: finalNotes,
        bookedBy: callerUserId,
        petId: dto.petId || null,
        recipientType: dto.recipientType || (dto.familyMemberId ? 'FAMILY_MEMBER' : 'SELF'),
        familyMemberId: dto.familyMemberId || null,
      };

      let created: any;
      if (this.db && typeof (this.db as any).$transaction === 'function') {
        const startOfDay = new Date(appointmentDate);
        startOfDay.setUTCHours(0, 0, 0, 0);
        const endOfDay = new Date(appointmentDate);
        endOfDay.setUTCHours(23, 59, 59, 999);

        created = await (this.db as any).$transaction(async (tx: any) => {
          // Serialize concurrent bookings for the same doctor to prevent double-booking races
          await tx.$executeRaw`SELECT id FROM doctor_profiles WHERE id = ${dto.doctorProfileId} FOR UPDATE`;

          let targetWindowSlot: any = null;
          let activeWindowBookings = 0;
          if (dto.slotId && tx.generatedSlot) {
            await tx.$executeRaw`SELECT id FROM generated_slots WHERE id = ${dto.slotId} FOR UPDATE`;
            const slotRow = await tx.generatedSlot.findUnique({ where: { id: dto.slotId } });
            if (slotRow && (slotRow as any).slotMode === 'CONSULTATION_WINDOW') {
              targetWindowSlot = slotRow;
              if (slotRow.status === 'CANCELLED' || slotRow.status === 'BLOCKED') {
                throw new ConflictException('Consultation window is not open for booking');
              }
              const maxCap = Math.max(1, Number((slotRow as any).maxCapacity ?? 1));
              activeWindowBookings = await tx.appointment.count({
                where: {
                  slotId: dto.slotId,
                  isDeleted: false,
                  status: { notIn: ['CANCELLED', 'NO_SHOW'] },
                },
              });
              if (activeWindowBookings >= maxCap) {
                throw new ConflictException('Consultation window is at full capacity');
              }
            }
          }

          if (!targetWindowSlot) {
            const doctorConflict = await tx.appointment.findFirst({
              where: {
                doctorProfileId: dto.doctorProfileId,
                appointmentDate: { gte: startOfDay, lte: endOfDay },
                status: { notIn: ['CANCELLED', 'NO_SHOW'] },
                isDeleted: false,
                startTime: { lt: endTime },
                endTime: { gt: startTime },
              },
            });
            if (doctorConflict) {
              throw new ConflictException('Doctor is already booked for this time window');
            }
          }

          const patientConflict = await tx.appointment.findFirst({
            where: {
              patientProfileId: resolvedPatientProfileId,
              appointmentDate: { gte: startOfDay, lte: endOfDay },
              status: { notIn: ['CANCELLED', 'NO_SHOW'] },
              isDeleted: false,
              startTime: { lt: endTime },
              endTime: { gt: startTime },
            },
          });
          if (patientConflict) {
            throw new ConflictException('Patient already has an active appointment in this time window');
          }

          if (linkedTreatmentOffer?.id && tx.appointmentProcedureLink) {
            const existingOfferBooking = await tx.appointmentProcedureLink.findFirst({
              where: {
                treatmentOfferId: linkedTreatmentOffer.id,
                appointment: {
                  status: { notIn: ['CANCELLED', 'NO_SHOW', 'COMPLETED'] },
                  isDeleted: false,
                },
              },
              select: { appointmentId: true },
            });
            if (existingOfferBooking) {
              throw new ConflictException(
                'A scheduled procedure appointment already exists for this treatment offer.',
              );
            }
          }

          let assignedQueueNumber: number | undefined;
          let assignedPosition: number | undefined;
          if (targetWindowSlot) {
            const maxQRows: Array<{ max_q: number | null }> = await tx.$queryRaw`
              SELECT MAX(queue_number)::int AS max_q FROM appointments WHERE slot_id = ${dto.slotId}
            `;
            assignedQueueNumber = Number(maxQRows?.[0]?.max_q ?? 0) + 1;
            assignedPosition = activeWindowBookings + 1;
          }

          const appt = await tx.appointment.create({
            data: targetWindowSlot
              ? {
                  ...appointmentPayload,
                  queueNumber: assignedQueueNumber,
                  currentPosition: assignedPosition,
                }
              : appointmentPayload,
            include: {
              patientProfile: { include: { user: true } },
              doctorProfile: { include: { user: true } },
              facility: true,
              facilityRoom: true,
              consultationService: true,
            },
          });

          if (dto.slotId) {
            if (targetWindowSlot) {
              const newBookedCount = activeWindowBookings + 1;
              const maxCap = Math.max(1, Number((targetWindowSlot as any).maxCapacity ?? 1));
              await tx.generatedSlot.update({
                where: { id: dto.slotId },
                data: {
                  bookedCount: newBookedCount,
                  status: newBookedCount >= maxCap ? 'BOOKED' : 'AVAILABLE',
                  statusReason: null,
                },
              });
            } else {
              await tx.generatedSlot.updateMany({
                where: { id: dto.slotId },
                data: { status: 'BOOKED', statusReason: null },
              });
            }
          }

          if (linkedTreatmentOffer?.procedures?.length && tx.appointmentProcedureLink) {
            for (const proc of linkedTreatmentOffer.procedures) {
              await tx.appointmentProcedureLink.create({
                data: {
                  appointmentId: appt.id,
                  treatmentOfferId: linkedTreatmentOffer.id,
                  treatmentOfferProcedureId: proc.id,
                  treatmentOfferVersion: linkedTreatmentOffer.version || 1,
                  patientProfileId: resolvedPatientProfileId,
                  familyMemberId: dto.familyMemberId || linkedTreatmentOffer.familyMemberId || null,
                  linkedByUserId: callerUserId,
                },
              });
            }
          }

          return appt;
        });
      } else {
        // Fallback path for isolated unit-test mocks without $transaction
        const doctorConflict = await this.repository.checkDoctorConflict(
          dto.doctorProfileId,
          appointmentDate,
          startTime,
          endTime,
        );
        if (doctorConflict) {
          throw new ConflictException('Doctor is already booked for this time window');
        }

        const patientConflict = await this.repository.checkPatientConflict(
          resolvedPatientProfileId,
          appointmentDate,
          startTime,
          endTime,
        );
        if (patientConflict) {
          throw new ConflictException('Patient already has an active appointment in this time window');
        }

        created = await this.repository.create(appointmentPayload as any);

        if (dto.slotId) {
          await this.repository.updateSlotStatus(dto.slotId, 'BOOKED');
        }
      }

      this.logger.log(`[Appointment] Booked ${appointmentNumber} for patient ${resolvedPatientProfileId} with doctor ${dto.doctorProfileId}`);

      const recipientUserId = (created as any)?.patientProfile?.userId || (patient as any)?.userId;
      if (this.notificationService && recipientUserId) {
        try {
          const doctorDisplayName =
            (created as any)?.doctorProfile?.fullName ||
            (doctor as any)?.fullName ||
            'Your Attending Physician';
          const facilityDisplayName =
            (created as any)?.facility?.name ||
            resolvedFacility?.name ||
            'CareID Partner Facility';
          const formattedDate = this.formatLongNotificationDate(appointmentDate);
          const formattedTime = this.formatTime12h(startTime);
          const isProcedureOfferBooking = Boolean(linkedTreatmentOffer || dto.treatmentOfferId);
          const notifTitle = isProcedureOfferBooking
            ? 'Your Procedure Appointment Is Confirmed'
            : 'Your Appointment Is Confirmed';
          const notifBody = isProcedureOfferBooking
            ? `Your procedure appointment with ${doctorDisplayName} at ${facilityDisplayName} is scheduled for ${formattedDate} at ${formattedTime}. Tap to view your appointment details.`
            : `Your appointment with ${doctorDisplayName} at ${facilityDisplayName} is scheduled for ${formattedDate} at ${formattedTime}. Tap to view your appointment details.`;

          await this.notificationService.createNotification(callerUserId, {
            recipientUserId,
            title: notifTitle,
            message: notifBody,
            notificationType: 'PATIENT',
            priority: 'HIGH',
            channel: 'IN_APP',
            metadata: {
              eventType: 'APPOINTMENT_CONFIRMED',
              appointmentId: created.id,
              appointmentNumber: created.appointmentNumber,
              treatmentOfferId: dto.treatmentOfferId || null,
              doctorName: doctorDisplayName,
              facilityName: facilityDisplayName,
              appointmentDate: appointmentDate.toISOString().split('T')[0],
              startTime,
              endTime,
              nonPhiPushBody: `Your appointment at ${facilityDisplayName} on ${formattedDate} at ${formattedTime} is confirmed. Open CareID to view details.`,
            },
          });
        } catch (notifyErr: any) {
          this.logger.warn(
            `Failed to emit booking confirmation notification for ${created?.id}: ${notifyErr?.message}`,
          );
        }
      }

      return this.enrichAppointmentResponse(created, callerUserId, callerRoles);
    } catch (err) {
      if (slotReserved && dto.slotId) {
        try {
          await this.repository.updateSlotStatus(dto.slotId, 'AVAILABLE');
        } catch {}
      }
      throw err;
    }
  }

  // ─── Querying ─────────────────────────────────────────────────────────────

  async getAppointments(
    callerUserId: string,
    callerRoles: string[] = [],
    query: AppointmentQueryDto,
  ): Promise<PaginatedResponseDto<AppointmentResponseDto>> {
    const page = query.page && Number(query.page) > 0 ? Number(query.page) : 1;
    const limit = query.limit && Number(query.limit) > 0 ? Math.min(Number(query.limit), 100) : 20;

    const parseSafeDate = (d?: any): Date | undefined => {
      if (!d) return undefined;
      if (d instanceof Date) return isNaN(d.getTime()) ? undefined : d;
      if (typeof d !== 'string') return undefined;
      const trimmed = d.trim();
      if (!trimmed || trimmed.toLowerCase() === 'string' || trimmed.toLowerCase() === 'null' || trimmed.toLowerCase() === 'undefined') {
        return undefined;
      }
      const parsed = new Date(trimmed);
      return isNaN(parsed.getTime()) ? undefined : parsed;
    };

    const filter: any = {
      patientProfileId: query.patientProfileId,
      doctorProfileId: query.doctorProfileId,
      facilityId: query.facilityId,
      status: query.status,
      type: query.type,
      petId: (query as any).petId,
      practiceType: (query as any).practiceType,
      recipientType: (query as any).recipientType,
      familyMemberId: (query as any).familyMemberId,
      fromDate: parseSafeDate(query.fromDate),
      toDate: parseSafeDate(query.toDate),
    };

    const upperRoles = this.normalizeRoles(callerRoles);
    const isPatient = upperRoles.includes('PATIENT') || upperRoles.includes('USER');
    const isDoctor =
      upperRoles.includes('DOCTOR') ||
      upperRoles.includes('VETERINARIAN') ||
      upperRoles.includes('DOCTOR_VET') ||
      upperRoles.includes('PRACTITIONER');
    const isAdmin = upperRoles.includes('ADMIN') || upperRoles.includes('SUPER_ADMIN');
    const isStaff =
      upperRoles.includes('STAFF') ||
      upperRoles.includes('FACILITY_ADMIN') ||
      upperRoles.includes('NURSE') ||
      upperRoles.includes('RECEPTIONIST');

    if (isPatient && !isAdmin && !isStaff) {
      const patient = await this.repository.findPatientProfileByUserId(callerUserId);
      if (!patient) throw new NotFoundException('Patient profile not found for authenticated user');
      if (filter.patientProfileId && filter.patientProfileId !== patient.id) {
        throw new ForbiddenException('Cannot view appointments for another patient');
      }
      filter.patientProfileId = patient.id;
    } else if (isDoctor && !isAdmin && !isStaff) {
      const doctor = await this.repository.findDoctorProfileByUserId(callerUserId);
      if (!doctor) throw new NotFoundException('Doctor profile not found for authenticated user');
      if (filter.doctorProfileId && filter.doctorProfileId !== doctor.id) {
        throw new ForbiddenException('Cannot view appointments for another doctor');
      }
      filter.doctorProfileId = doctor.id;
    } else if (isStaff && !isAdmin) {
      if (this.db && (this.db as any).staffProfile?.findUnique) {
        const staffFacilities = await this.getStaffFacilityIds(callerUserId);
        if (filter.facilityId && !staffFacilities.includes(filter.facilityId)) {
          throw new ForbiddenException('Cannot view appointments for an unaffiliated facility');
        }
        if (!filter.facilityId && staffFacilities.length > 0) {
          filter.facilityId = staffFacilities[0];
        } else if (staffFacilities.length === 0) {
          throw new ForbiddenException('Staff member has no active facility affiliation');
        }
      }
    } else if (!isAdmin) {
      throw new ForbiddenException('Insufficient permissions to list appointments');
    }

    const rawRecipientInput = (query as any).recipientType;
    const rawFamilyMemberInput = (query as any).familyMemberId;
    if (rawRecipientInput !== undefined || rawFamilyMemberInput !== undefined) {
      const rawRecipient =
        rawRecipientInput !== undefined && rawRecipientInput !== null
          ? String(rawRecipientInput).trim().toUpperCase()
          : undefined;
      if (rawRecipient && rawRecipient !== 'SELF' && rawRecipient !== 'FAMILY_MEMBER') {
        throw new BadRequestException(
          `Invalid recipientType '${rawRecipientInput}'. Must be SELF or FAMILY_MEMBER.`,
        );
      }

      const rawFmId =
        rawFamilyMemberInput !== undefined && rawFamilyMemberInput !== null
          ? String(rawFamilyMemberInput).trim()
          : undefined;
      const isSelfSentinel =
        !rawFmId || rawFmId.toUpperCase() === 'SELF' || rawFmId.toLowerCase() === 'null';

      if (rawRecipient === 'FAMILY_MEMBER' && isSelfSentinel) {
        throw new BadRequestException('familyMemberId is required when recipientType is FAMILY_MEMBER');
      }
      if (rawRecipient === 'SELF' && !isSelfSentinel) {
        throw new BadRequestException('familyMemberId must not be provided when recipientType is SELF');
      }

      const dbClient = this.db || (this.repository as any).db;
      const scope =
        this.scopeService || (dbClient ? new ClinicalSubjectScopeService(dbClient) : undefined);

      if (filter.patientProfileId) {
        if (scope) {
          const resolved = await scope.resolveSubjectScope(
            filter.patientProfileId,
            { recipientType: rawRecipientInput, familyMemberId: rawFamilyMemberInput },
            { requireActiveMember: true },
          );
          if (resolved.familyMemberId !== null && (isDoctor || isStaff) && !isAdmin) {
            await scope.verifySubjectConsentForClinician(
              callerUserId,
              filter.patientProfileId,
              callerRoles,
              resolved.familyMemberId,
            );
          }
          filter.recipientType = resolved.recipientType;
          filter.familyMemberId = resolved.familyMemberId;
        } else {
          filter.recipientType = isSelfSentinel ? 'SELF' : 'FAMILY_MEMBER';
          filter.familyMemberId = isSelfSentinel ? null : rawFmId!;
        }
      } else if (isSelfSentinel) {
        filter.recipientType = 'SELF';
        filter.familyMemberId = null;
      } else if (dbClient?.familyMember?.findUnique) {
        const member = await dbClient.familyMember.findUnique({
          where: { id: rawFmId! },
        });
        if (!member) {
          throw new NotFoundException(`Family member '${rawFmId}' not found`);
        }
        if (member.status === 'ARCHIVED' || member.archivedAt !== null) {
          throw new NotFoundException(
            `Family member '${rawFmId}' is archived and unavailable for clinical access`,
          );
        }
        if (!isAdmin && (isDoctor || isStaff) && scope) {
          await scope.verifySubjectConsentForClinician(
            callerUserId,
            member.patientProfileId,
            callerRoles,
            member.id,
          );
        }
        filter.recipientType = 'FAMILY_MEMBER';
        filter.familyMemberId = member.id;
      } else {
        filter.recipientType = 'FAMILY_MEMBER';
        filter.familyMemberId = rawFmId!;
      }
    }

    const { items, total } = await this.repository.findMany(filter, page, limit);

    return {
      data: await this.enrichAppointmentResponses(items, callerUserId, callerRoles),
      meta: buildPaginationMeta(total, page, limit),
    };
  }

  async getAppointmentById(
    callerUserId: string,
    callerRoles: string[] = [],
    id: string,
  ): Promise<AppointmentResponseDto> {
    let appt = await this.repository.findById(id);
    if (!appt) {
      appt = await this.repository.findByAppointmentNumber(id);
    }
    if (!appt) {
      throw new NotFoundException(`Appointment '${id}' not found`);
    }

    await this.assertAppointmentAccess(appt, callerUserId, callerRoles, true, 'view this appointment');

    return this.enrichAppointmentResponse(appt, callerUserId, callerRoles);
  }

  // ─── Rescheduling ─────────────────────────────────────────────────────────

  async rescheduleAppointment(
    callerUserId: string,
    callerRoles: string[] = [],
    id: string,
    dto: RescheduleAppointmentDto,
  ): Promise<AppointmentResponseDto> {
    const appt = await this.repository.findById(id);
    if (!appt) {
      throw new NotFoundException(`Appointment '${id}' not found`);
    }

    if (
      appt.status === AppointmentStatus.CANCELLED ||
      appt.status === AppointmentStatus.COMPLETED ||
      appt.status === AppointmentStatus.NO_SHOW
    ) {
      throw new BadRequestException(`Cannot reschedule an appointment in '${appt.status}' status`);
    }

    if (appt.petId && !VALID_STATUS_TRANSITIONS[appt.status]?.includes(AppointmentStatus.RESCHEDULED)) {
      throw new BadRequestException('The veterinary appointment cannot be rescheduled in its current status');
    }

    const { isAdmin, isStaff, isDoctor, isPatient } = await this.assertAppointmentAccess(
      appt,
      callerUserId,
      callerRoles,
      true,
      'reschedule this appointment',
    );

    // Check reschedule notice hours (enforced for patients; doctors/staff/admin may override)
    if (isPatient && !isDoctor && !isStaff && !isAdmin) {
      const policy = await this.getAppointmentPolicy(appt.facilityId);
      const effectiveTz =
        (appt as any).timezone || (appt as any).schedule?.timezone || (appt as any).facility?.timezone || 'UTC';
      const apptDateStr =
        appt.appointmentDate instanceof Date
          ? appt.appointmentDate.toISOString().split('T')[0]
          : String(appt.appointmentDate).split('T')[0];
      const apptUtc = this.zonedDateTimeToUtc(apptDateStr, appt.startTime || '00:00', effectiveTz);
      const hoursUntilAppt = (apptUtc.getTime() - Date.now()) / (1000 * 60 * 60);
      if (hoursUntilAppt > 0 && hoursUntilAppt < policy.minNoticeHoursReschedule) {
        throw new BadRequestException(
          `Rescheduling policy violation: Rescheduling requires at least ${policy.minNoticeHoursReschedule} hours advance notice.`,
        );
      }
    }

    const effectiveDate = dto.appointmentDate || dto.newDate;
    const effectiveStart = dto.startTime || dto.newStartTime;
    const effectiveEnd = dto.endTime || dto.newEndTime;

    if (!dto.slotId && (!effectiveDate || !effectiveStart)) {
      throw new BadRequestException('New appointment date and start time (or slotId) are required');
    }

    let newDuration = dto.durationMinutes ?? appt.durationMinutes;
    let newDate = effectiveDate ? new Date(effectiveDate) : new Date(appt.appointmentDate);
    let newStartTime = effectiveStart || appt.startTime;
    let newEndTime = effectiveEnd || this.calculateEndTime(newStartTime, newDuration);

    if (dto.slotId) {
      const slot = await this.repository.findSlotById(dto.slotId);
      if (!slot) {
        throw new NotFoundException(`Target slot '${dto.slotId}' not found`);
      }
      if (slot.status !== 'AVAILABLE' && slot.id !== appt.slotId) {
        throw new ConflictException(`Target slot is not available (status: ${slot.status})`);
      }
      newDate = new Date(slot.slotDate);
      newStartTime = slot.startTime;
      newEndTime = slot.endTime;
      if (!dto.durationMinutes && slot.durationMinutes) {
        newDuration = Number(slot.durationMinutes);
      }
    }

    // Check doctor conflict (excluding this appointment)
    const doctorConflict = await this.repository.checkDoctorConflict(
      appt.doctorProfileId,
      newDate,
      newStartTime,
      newEndTime,
      appt.id,
    );
    if (doctorConflict) {
      throw new ConflictException('Doctor has a scheduling conflict in the new time window');
    }

    // Check patient conflict (excluding this appointment)
    const patientConflict = await this.repository.checkPatientConflict(
      appt.patientProfileId,
      newDate,
      newStartTime,
      newEndTime,
      appt.id,
    );
    if (patientConflict) {
      throw new ConflictException('Patient has an appointment conflict in the new time window');
    }

    const reschedule = {
      appointmentDate: newDate,
      startTime: newStartTime,
      endTime: newEndTime,
      durationMinutes: newDuration,
      status: AppointmentStatus.RESCHEDULED,
      notes: dto.reason ? `${appt.notes || ''} [Rescheduled: ${dto.reason}]`.trim() : appt.notes,
    };

    let updated: AppointmentEntity;
    if (appt.petId) {
      if (!this.db || !Number.isFinite(newDate.getTime()) || newStartTime >= newEndTime
        || this.zonedDateTimeToUtc(newDate.toISOString().slice(0, 10), newStartTime, appt.timezone || 'UTC').getTime() <= Date.now()) {
        throw new BadRequestException('A valid future veterinary appointment time is required');
      }
      const db = this.db;
      const startOfDay = new Date(newDate);
      startOfDay.setUTCHours(0, 0, 0, 0);
      const endOfDay = new Date(newDate);
      endOfDay.setUTCHours(23, 59, 59, 999);
      await db.$transaction(async (tx) => {
        await tx.$executeRaw`SELECT id FROM doctor_profiles WHERE id = ${appt.doctorProfileId} FOR UPDATE`;
        const overlap = await tx.appointment.findFirst({
          where: {
            id: { not: appt.id },
            OR: [{ doctorProfileId: appt.doctorProfileId }, { patientProfileId: appt.patientProfileId }, { petId: appt.petId }],
            appointmentDate: { gte: startOfDay, lte: endOfDay },
            status: { notIn: ['CANCELLED', 'NO_SHOW'] },
            isDeleted: false,
            startTime: { lt: newEndTime },
            endTime: { gt: newStartTime },
          },
          select: { id: true },
        });
        if (overlap) throw new ConflictException('The veterinarian, guardian, or animal already has an overlapping appointment');
        const slot = dto.slotId ? await tx.generatedSlot.findUnique({
          where: { id: dto.slotId }, include: { schedule: true },
        }) : null;
        if (dto.slotId && (!slot || slot.schedule.doctorProfileId !== appt.doctorProfileId
          || slot.schedule.facilityId !== (appt.facilityId ?? null)
          || slot.slotDate.getTime() !== newDate.getTime()
          || slot.startTime !== newStartTime || slot.endTime !== newEndTime)) {
          throw new BadRequestException('The slot is not available for the assigned veterinarian and facility');
        }
        const changed = await tx.appointment.updateMany({
          where: {
            id: appt.id, petId: appt.petId, patientProfileId: appt.patientProfileId,
            doctorProfileId: appt.doctorProfileId, status: appt.status, updatedAt: appt.updatedAt, isDeleted: false,
          },
          data: {
            ...reschedule,
            slotId: dto.slotId ?? null,
            scheduleId: slot?.scheduleId ?? null,
            timezone: slot?.schedule.timezone ?? appt.timezone,
          },
        });
        if (changed.count !== 1) throw new ConflictException('The appointment changed. Refresh before rescheduling.');
        if (dto.slotId && dto.slotId !== appt.slotId) {
          const claim = await tx.generatedSlot.updateMany({
            where: { id: dto.slotId, status: 'AVAILABLE' }, data: { status: 'BOOKED' },
          });
          if (claim.count !== 1) throw new ConflictException('The selected slot is no longer available');
        }
        if (appt.slotId && appt.slotId !== dto.slotId) {
          await tx.generatedSlot.update({ where: { id: appt.slotId }, data: { status: 'AVAILABLE' } });
        }
        await tx.auditLog.create({
          data: { userId: callerUserId, action: 'VETERINARY_APPOINTMENT_RESCHEDULED', details: appt.id },
        });
      });
      const current = await this.repository.findById(appt.id);
      if (!current) throw new NotFoundException('Appointment no longer available');
      updated = current;
    } else {
      if (appt.slotId && appt.slotId !== dto.slotId) {
        await this.repository.updateSlotStatus(appt.slotId, 'AVAILABLE');
      }
      if (dto.slotId && dto.slotId !== appt.slotId) {
        await this.repository.updateSlotStatus(dto.slotId, 'BOOKED');
      }
      updated = await this.repository.update(appt.id, {
        ...reschedule,
        slotId: dto.slotId !== undefined ? dto.slotId : appt.slotId,
      });
    }

    const recipientUserId = (appt as any).patientProfile?.userId;
    if (this.notificationService && recipientUserId) {
      try {
        const resDateStr = newDate.toISOString().split('T')[0];
        const formattedResDate = this.formatLongNotificationDate(newDate);
        const formattedResTime = this.formatTime12h(newStartTime);
        const facilityDisplayName = (appt as any).facility?.name || 'CareID Partner Facility';
        await this.notificationService.createNotification(callerUserId, {
          recipientUserId,
          title: 'Appointment Rescheduled',
          message: `Your appointment ${appt.appointmentNumber} at ${facilityDisplayName} has been rescheduled to ${formattedResDate} at ${formattedResTime}.`,
          notificationType: 'PATIENT',
          priority: 'HIGH',
          channel: 'IN_APP',
          metadata: {
            eventType: `APPOINTMENT_RESCHEDULED_${resDateStr}_${newStartTime}`,
            appointmentId: appt.id,
            appointmentNumber: appt.appointmentNumber,
            newDate: resDateStr,
            newStartTime,
            facilityName: facilityDisplayName,
            nonPhiPushBody: `Your CareID appointment has been rescheduled to ${formattedResDate} at ${formattedResTime}. Open CareID to view details.`,
          },
        });
      } catch (notifyErr: any) {
        this.logger.warn(`Failed to emit reschedule notification for ${appt.id}: ${notifyErr?.message}`);
      }
    }

    this.logger.log(`[Appointment] Rescheduled ${appt.appointmentNumber} to ${newDate.toISOString()} ${newStartTime}`);
    return this.enrichAppointmentResponse(updated, callerUserId, callerRoles);
  }

  // ─── Cancellation ─────────────────────────────────────────────────────────

  async cancelAppointment(
    callerUserId: string,
    callerRoles: string[] = [],
    id: string,
    dto: CancelAppointmentDto,
  ): Promise<CancelAppointmentResponseDto> {
    const reasonTrimmed = typeof dto?.cancellationReason === 'string' ? dto.cancellationReason.trim() : '';
    if (!reasonTrimmed) {
      throw new BadRequestException('Cancellation reason is required');
    }

    const appt = await this.repository.findById(id);
    if (!appt) {
      throw new NotFoundException(`Appointment '${id}' not found`);
    }

    if (appt.status === AppointmentStatus.CANCELLED) {
      throw new BadRequestException('Appointment is already cancelled');
    }
    if (appt.status === AppointmentStatus.COMPLETED) {
      throw new BadRequestException('Cannot cancel a completed appointment');
    }
    if (appt.status === AppointmentStatus.NO_SHOW) {
      throw new BadRequestException('Cannot cancel an appointment already marked as NO_SHOW');
    }

    const { isAdmin, isStaff, isDoctor, isPatient } = await this.assertAppointmentAccess(
      appt,
      callerUserId,
      callerRoles,
      true,
      'cancel this appointment',
    );

    // Enforce timezone-aware cancellation notice window for patients (doctors/staff/admin may override)
    if (isPatient && !isDoctor && !isStaff && !isAdmin) {
      const policy = await this.getAppointmentPolicy(appt.facilityId);
      const effectiveTz =
        (appt as any).timezone || (appt as any).schedule?.timezone || (appt as any).facility?.timezone || 'UTC';
      const apptDateStr =
        appt.appointmentDate instanceof Date
          ? appt.appointmentDate.toISOString().split('T')[0]
          : String(appt.appointmentDate).split('T')[0];
      const apptUtc = this.zonedDateTimeToUtc(apptDateStr, appt.startTime || '00:00', effectiveTz);
      const hoursUntilAppt = (apptUtc.getTime() - Date.now()) / (1000 * 60 * 60);
      if (hoursUntilAppt > 0 && hoursUntilAppt < policy.minNoticeHoursCancel) {
        throw new BadRequestException(
          `Cancellation policy violation: Cancellations require at least ${policy.minNoticeHoursCancel} hours advance notice prior to scheduled appointment. Currently only ${Math.round(hoursUntilAppt)} hour(s) remain. Please contact clinical administration.`,
        );
      }
    }

    // Validate returnReferral BEFORE mutating state
    let validatedReferral: any = null;
    let validatedReferringDoctor: any = null;
    if (dto.returnReferral === true) {
      const rawAppt = appt as any;
      if (rawAppt.bookingSource !== 'REFERRAL' || !rawAppt.referralId) {
        throw new BadRequestException('Cannot return referral: appointment is not linked to a referral');
      }
      if (!this.db || !(this.db as any).patientReferral?.findFirst) {
        throw new BadRequestException('Cannot return referral: database connection unavailable');
      }
      validatedReferral = await (this.db as any).patientReferral.findFirst({
        where: { id: rawAppt.referralId, isDeleted: false },
      });
      if (!validatedReferral) {
        throw new BadRequestException('Cannot return referral: linked referral record not found');
      }
      if (['RETURNED', 'CANCELLED', 'REJECTED', 'EXPIRED'].includes(String(validatedReferral.status).toUpperCase())) {
        throw new BadRequestException(`Cannot return referral in '${validatedReferral.status}' status`);
      }
      if (!validatedReferral.referringDoctorId || !(this.db as any).doctorProfile?.findFirst) {
        throw new BadRequestException('Cannot return referral: valid referring doctor is missing');
      }
      validatedReferringDoctor = await (this.db as any).doctorProfile.findFirst({
        where: {
          OR: [{ id: validatedReferral.referringDoctorId }, { userId: validatedReferral.referringDoctorId }],
          isDeleted: false,
        },
        select: { id: true, userId: true, fullName: true },
      });
      if (!validatedReferringDoctor || !validatedReferringDoctor.userId) {
        throw new BadRequestException('Cannot return referral: referring doctor user account not found');
      }
    }

    const trimmedRemarks = typeof dto?.remarks === 'string' ? dto.remarks.trim() : '';
    const updatedNotes = trimmedRemarks
      ? `${appt.notes ? appt.notes + ' | ' : ''}[Cancellation Remarks: ${trimmedRemarks}]`
      : appt.notes;

    const cancellation = {
      status: AppointmentStatus.CANCELLED,
      cancelledAt: new Date(),
      cancellationReason: reasonTrimmed,
      cancelledBy: callerUserId,
      notes: updatedNotes,
    };
    let slotReleased = false;
    let updated: AppointmentEntity;
    if (appt.petId) {
      if (!this.db || dto.returnReferral) {
        throw new BadRequestException('Veterinary cancellation is unavailable through the referral workflow');
      }
      await this.db.$transaction(async (tx) => {
        const changed = await tx.appointment.updateMany({
          where: {
            id: appt.id,
            petId: appt.petId,
            patientProfileId: appt.patientProfileId,
            doctorProfileId: appt.doctorProfileId,
            status: appt.status,
            updatedAt: appt.updatedAt,
            isDeleted: false,
          },
          data: cancellation,
        });
        if (changed.count !== 1) throw new ConflictException('The appointment changed. Refresh before cancelling.');
        if (appt.slotId) {
          await tx.generatedSlot.update({ where: { id: appt.slotId }, data: { status: 'AVAILABLE' } });
          slotReleased = true;
        }
        await tx.auditLog.create({
          data: { userId: callerUserId, action: 'VETERINARY_APPOINTMENT_CANCELLED', details: appt.id },
        });
      });
      const current = await this.repository.findById(appt.id);
      if (!current) throw new NotFoundException('Appointment no longer available');
      updated = current;
    } else {
      if (appt.slotId) {
        if (this.db && (this.db as any).generatedSlot?.findUnique) {
          const slotRow = await (this.db as any).generatedSlot.findUnique({
            where: { id: appt.slotId },
            select: { id: true, slotMode: true, bookedCount: true, maxCapacity: true, status: true },
          });
          if (slotRow && slotRow.slotMode === 'CONSULTATION_WINDOW') {
            const nextBooked = Math.max(0, Number(slotRow.bookedCount ?? 1) - 1);
            const maxCap = Math.max(1, Number(slotRow.maxCapacity ?? 1));
            const keepBlocked = ['CANCELLED', 'BLOCKED'].includes(String(slotRow.status).toUpperCase());
            await (this.db as any).generatedSlot.update({
              where: { id: appt.slotId },
              data: {
                bookedCount: nextBooked,
                ...(keepBlocked ? {} : { status: nextBooked < maxCap ? 'AVAILABLE' : 'BOOKED' }),
              },
            });
            slotReleased = !keepBlocked && nextBooked < maxCap;
          } else {
            await this.repository.updateSlotStatus(appt.slotId, 'AVAILABLE');
            slotReleased = true;
          }
        } else {
          await this.repository.updateSlotStatus(appt.slotId, 'AVAILABLE');
          slotReleased = true;
        }
      }
      updated = await this.repository.update(appt.id, cancellation);
    }

    const notificationsSent: string[] = [];
    let patientNotified = false;
    let referralReturned = false;
    let returnedReferralId: string | undefined;

    if (dto.returnReferral === true && validatedReferral && validatedReferringDoctor && this.db) {
      const returnReason = trimmedRemarks || reasonTrimmed;
      await (this.db as any).patientReferral.update({
        where: { id: validatedReferral.id },
        data: {
          status: 'RETURNED',
          returnedAt: new Date(),
          returnReason,
          returnedBy: callerUserId,
        },
      });
      if ((this.db as any).referralStatusHistory?.create) {
        await (this.db as any).referralStatusHistory.create({
          data: {
            referralId: validatedReferral.id,
            fromStatus: validatedReferral.status,
            toStatus: 'RETURNED',
            changedBy: callerUserId,
            reason: returnReason,
          },
        });
      }
      referralReturned = true;
      returnedReferralId = validatedReferral.id;

      if (this.notificationService) {
        try {
          const docNotif = await this.notificationService.createNotification(callerUserId, {
            recipientUserId: validatedReferringDoctor.userId,
            title: 'Referral Returned',
            message: `Referral ${validatedReferral.referralNumber} was returned following cancellation of appointment ${appt.appointmentNumber}. Reason: ${returnReason}`,
            notificationType: 'DOCTOR',
            priority: 'HIGH',
            channel: 'IN_APP',
            metadata: {
              referralId: validatedReferral.id,
              referralNumber: validatedReferral.referralNumber,
              appointmentId: appt.id,
              appointmentNumber: appt.appointmentNumber,
              returnReason,
            },
          });
          notificationsSent.push(docNotif?.id || 'REFERRING_DOCTOR_RETURN_ALERT');
        } catch (notifyErr: any) {
          this.logger.warn(`Failed to notify referring doctor for returned referral ${validatedReferral.id}: ${notifyErr?.message}`);
        }
      }
    }

    let patientUserId: string | undefined = (appt as any).patientProfile?.userId;
    if (!patientUserId && appt.patientProfileId) {
      const patProfile = await this.repository.findPatientProfileById(appt.patientProfileId);
      patientUserId = patProfile?.userId;
    }

    if (this.notificationService && patientUserId) {
      try {
        const apptDateStr =
          appt.appointmentDate instanceof Date
            ? appt.appointmentDate.toISOString().split('T')[0]
            : String(appt.appointmentDate || '').split('T')[0];
        const formattedTime = appt.startTime ? ` at ${appt.startTime}` : '';
        const doctorLabel = (appt as any).doctorProfile?.fullName
          ? `Dr. ${String((appt as any).doctorProfile.fullName).replace(/^Dr\.\s*/i, '').trim()}`
          : 'your doctor';
        const pushBody = isDoctor
          ? `Your appointment with ${doctorLabel} on ${apptDateStr}${formattedTime} has been cancelled due to doctor unavailability. Open CareID to view details or book another appointment.`
          : `Your appointment on ${apptDateStr}${formattedTime} has been cancelled. Open CareID to view details.`;
        const patNotif = await this.notificationService.createNotification(callerUserId, {
          recipientUserId: patientUserId,
          title: 'Appointment Cancelled',
          message: pushBody,
          notificationType: 'PATIENT',
          priority: 'HIGH',
          channel: 'IN_APP',
          metadata: {
            eventType: 'APPOINTMENT_CANCELLED',
            appointmentId: appt.id,
            appointmentNumber: appt.appointmentNumber,
            cancellationReason: reasonTrimmed,
            cancelledByRole: isDoctor ? 'DOCTOR' : isPatient ? 'PATIENT' : 'STAFF',
            nonPhiPushBody: pushBody,
          },
        });
        patientNotified = true;
        notificationsSent.push(patNotif?.id || 'PATIENT_CANCELLATION_ALERT');
      } catch (notifyErr: any) {
        this.logger.warn(`Failed to emit cancellation notification for ${appt.id}: ${notifyErr?.message}`);
      }
    }

    // Phase 2: When a patient cancels and a slot genuinely becomes bookable,
    // record an idempotent SLOT_RELEASED_AVAILABLE audit event. CareID has no
    // waitlist/slot-alert table in schema.prisma, so we never broadcast
    // unsolicited mass notifications to unrelated patients.
    if (isPatient && !isDoctor && slotReleased && appt.slotId && this.db && (this.db as any).auditLog?.create) {
      try {
        await (this.db as any).auditLog.create({
          data: {
            userId: callerUserId,
            action: 'SLOT_RELEASED_AVAILABLE',
            details: JSON.stringify({
              slotId: appt.slotId,
              appointmentId: appt.id,
              reason: 'PATIENT_CANCELLED',
              waitlistSupported: false,
            }),
          },
        });
      } catch {
        // Non-blocking audit log
      }
    }

    // Re-fetch or enrich updated appointment so returned referral state reflects RETURNED when applicable
    const finalEntity =
      referralReturned && this.repository.findById
        ? (await this.repository.findById(appt.id)) || updated
        : updated;
    const enrichedAppointment = await this.enrichAppointmentResponse(finalEntity, callerUserId, callerRoles);

    this.logger.log(`[Appointment] Cancelled ${appt.appointmentNumber} by ${callerUserId}: ${reasonTrimmed}`);
    return {
      appointment: enrichedAppointment,
      dispatchStatus: {
        appointmentCancelled: true,
        slotReleased,
        patientNotified,
        referralReturned,
        ...(returnedReferralId ? { returnedReferralId } : {}),
        notificationsSent,
      },
    };
  }

  /**
   * Doctor-owned atomic bulk cancellation for all eligible appointments on a
   * selected local calendar date (YYYY-MM-DD). Marks matching availability slots
   * as BLOCKED in the same transaction so no new bookings can slip in, protects
   * IN_PROGRESS consultations, excludes COMPLETED/CANCELLED/NO_SHOW, and emits
   * idempotent notifications strictly after commit.
   */
  async cancelDayAppointments(
    callerUserId: string,
    callerRoles: string[] = [],
    dto: CancelDayAppointmentsDto,
  ): Promise<CancelDayAppointmentsResponseDto> {
    const reasonTrimmed = typeof dto?.cancellationReason === 'string' ? dto.cancellationReason.trim() : '';
    if (!reasonTrimmed) {
      throw new BadRequestException('Cancellation reason is required');
    }
    const dateStr = typeof dto?.date === 'string' ? dto.date.trim() : '';
    if (!/^\d{4}-\d{2}-\d{2}$/.test(dateStr)) {
      throw new BadRequestException('date must be in YYYY-MM-DD format');
    }
    if (!this.db) {
      throw new BadRequestException('Database connection unavailable for bulk cancellation');
    }

    const db: any = this.db;
    const doctor = await db.doctorProfile.findFirst({
      where: { userId: callerUserId, isDeleted: false },
      select: { id: true, userId: true, fullName: true },
    });
    const normalizedRoles = (callerRoles || []).map((r) => String(r || '').toUpperCase());
    const isAdmin = normalizedRoles.some((r) => ['ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r));
    if (!doctor && !isAdmin) {
      throw new ForbiddenException('Only verified doctors or administrators can cancel day appointments');
    }
    if (!doctor) {
      throw new BadRequestException('Doctor profile not found for authenticated user');
    }

    const dayStart = new Date(`${dateStr}T00:00:00.000Z`);
    const dayEnd = new Date(`${dateStr}T23:59:59.999Z`);
    const facilityFilter = dto.facilityId ? { facilityId: dto.facilityId } : {};

    const appointments = await db.appointment.findMany({
      where: {
        doctorProfileId: doctor.id,
        isDeleted: false,
        appointmentDate: { gte: dayStart, lte: dayEnd },
        ...facilityFilter,
      },
      include: {
        patientProfile: { select: { id: true, userId: true } },
      },
      orderBy: [{ startTime: 'asc' }, { queueNumber: 'asc' }],
    });

    const eligibleStatuses = new Set<AppointmentStatus>([
      AppointmentStatus.SCHEDULED,
      AppointmentStatus.CONFIRMED,
      AppointmentStatus.RESCHEDULED,
    ]);
    const eligible = appointments.filter((a: any) =>
      eligibleStatuses.has(String(a.status).toUpperCase() as AppointmentStatus),
    );
    const protectedInProgress = appointments.filter((a: any) => String(a.status).toUpperCase() === 'IN_PROGRESS');
    const skippedCount = appointments.length - eligible.length - protectedInProgress.length;

    if (dto.dryRun === true) {
      return {
        date: dateStr,
        doctorProfileId: doctor.id,
        facilityId: dto.facilityId ?? null,
        dryRun: true,
        eligibleCount: eligible.length,
        cancelledCount: 0,
        skippedCount,
        protectedInProgressCount: protectedInProgress.length,
        slotsBlockedCount: 0,
        notificationsQueued: 0,
        failures: [],
      };
    }

    const trimmedRemarks = typeof dto?.remarks === 'string' ? dto.remarks.trim() : '';
    const now = new Date();
    let cancelledCount = 0;
    let slotsBlockedCount = 0;

    await db.$transaction(async (tx: any) => {
      for (const appt of eligible) {
        const updatedNotes = trimmedRemarks
          ? `${appt.notes ? appt.notes + ' | ' : ''}[Bulk Cancellation Remarks: ${trimmedRemarks}]`
          : appt.notes;
        const res = await tx.appointment.updateMany({
          where: {
            id: appt.id,
            doctorProfileId: doctor.id,
            isDeleted: false,
            status: { in: Array.from(eligibleStatuses) },
          },
          data: {
            status: AppointmentStatus.CANCELLED,
            cancelledAt: now,
            cancellationReason: reasonTrimmed,
            cancelledBy: callerUserId,
            notes: updatedNotes,
          },
        });
        cancelledCount += Number(res?.count ?? 0);
      }

      if (tx.generatedSlot?.updateMany) {
        const slotWhere: any = {
          slotDate: { gte: dayStart, lte: dayEnd },
          status: { notIn: ['CANCELLED', 'BLOCKED'] },
          schedule: {
            doctorProfileId: doctor.id,
            ...(dto.facilityId ? { facilityId: dto.facilityId } : {}),
          },
        };
        const slotRes = await tx.generatedSlot.updateMany({
          where: slotWhere,
          data: { status: 'BLOCKED' },
        });
        slotsBlockedCount = Number(slotRes?.count ?? 0);
      }

      if (tx.auditLog?.create) {
        await tx.auditLog.create({
          data: {
            userId: callerUserId,
            action: 'DOCTOR_DAY_CANCELLED',
            details: JSON.stringify({
              doctorProfileId: doctor.id,
              date: dateStr,
              facilityId: dto.facilityId ?? null,
              eligibleCount: eligible.length,
              cancelledCount,
              protectedInProgressCount: protectedInProgress.length,
              slotsBlockedCount,
              reason: reasonTrimmed,
            }),
          },
        });
      }
    });

    // Dispatch idempotent notifications strictly AFTER DB commit
    let notificationsQueued = 0;
    const failures: string[] = [];
    if (this.notificationService && eligible.length > 0) {
      const doctorLabel = doctor.fullName
        ? `Dr. ${String(doctor.fullName).replace(/^Dr\.\s*/i, '').trim()}`
        : 'your doctor';
      const pushBody = `Your appointment on ${dateStr} with ${doctorLabel} has been cancelled because your doctor is unavailable. Please open CareID to reschedule.`;

      for (const appt of eligible) {
        const recipientUserId = appt.patientProfile?.userId;
        if (!recipientUserId) continue;
        try {
          await this.notificationService.createNotification(callerUserId, {
            recipientUserId,
            title: 'Appointment Cancelled — Doctor Unavailable',
            message: pushBody,
            notificationType: 'PATIENT',
            priority: 'HIGH',
            channel: 'IN_APP',
            metadata: {
              eventType: 'APPOINTMENT_BULK_CANCELLED',
              appointmentId: appt.id,
              appointmentNumber: appt.appointmentNumber,
              doctorProfileId: doctor.id,
              date: dateStr,
              cancellationReason: reasonTrimmed,
              nonPhiPushBody: pushBody,
            },
          });
          notificationsQueued++;
        } catch (err: any) {
          failures.push(`${appt.id}: ${err?.message || 'Notification dispatch failed'}`);
        }
      }
    }

    return {
      date: dateStr,
      doctorProfileId: doctor.id,
      facilityId: dto.facilityId ?? null,
      dryRun: false,
      eligibleCount: eligible.length,
      cancelledCount,
      skippedCount,
      protectedInProgressCount: protectedInProgress.length,
      slotsBlockedCount,
      notificationsQueued,
      failures,
    };
  }

  // ─── Status Updates ───────────────────────────────────────────────────────

  async updateAppointmentStatus(
    callerUserId: string,
    callerRoles: string[] = [],
    id: string,
    dto: UpdateAppointmentStatusDto,
  ): Promise<AppointmentResponseDto> {
    const appt = await this.repository.findById(id);
    if (!appt) {
      throw new NotFoundException(`Appointment '${id}' not found`);
    }

    if (appt.petId) {
      await this.assertAppointmentAccess(appt, callerUserId, callerRoles, false, 'update this veterinary appointment');
      if ([AppointmentStatus.IN_PROGRESS, AppointmentStatus.COMPLETED].includes(dto.status)) {
        throw new BadRequestException('Veterinary consultation start and completion require animal-specific clinical documentation');
      }
      if (dto.status === AppointmentStatus.CANCELLED || dto.status === AppointmentStatus.RESCHEDULED) {
        throw new BadRequestException('Use the appointment cancellation or rescheduling endpoint');
      }
    }

    const isAdmin = callerRoles.includes('ADMIN') || callerRoles.includes('SUPER_ADMIN');
    const isDoctor =
      callerRoles.includes('DOCTOR') ||
      callerRoles.includes('VETERINARIAN') ||
      callerRoles.includes('DOCTOR_VET');
    const isStaff = callerRoles.includes('STAFF') || callerRoles.includes('FACILITY_ADMIN');

    if (!isAdmin && !isDoctor && !isStaff) {
      throw new ForbiddenException('Only clinical and administrative staff can update appointment status directly');
    }

    if (isDoctor && !isAdmin && !isStaff) {
      const doctor = await this.repository.findDoctorProfileByUserId(callerUserId);
      if (!doctor || doctor.id !== appt.doctorProfileId) {
        throw new ForbiddenException('Doctor can only update their own appointments');
      }
    }

    if (appt.status === dto.status) {
      if (dto.notes) {
        const updated = await this.repository.update(appt.id, {
          notes: `${appt.notes || ''} [Notes: ${dto.notes}]`.trim(),
        });
        return this.enrichAppointmentResponse(updated, callerUserId, callerRoles);
      }
      return this.enrichAppointmentResponse(appt, callerUserId, callerRoles);
    }

    const allowedTransitions = VALID_STATUS_TRANSITIONS[appt.status] || [];
    if (!allowedTransitions.includes(dto.status)) {
      throw new BadRequestException(`Cannot change status of an appointment from '${appt.status}' to '${dto.status}'`);
    }

    // Safety Hold Check: Prevent advancing appointment status while an emergency safety hold is active
    if (dto.status === AppointmentStatus.IN_PROGRESS || dto.status === AppointmentStatus.COMPLETED) {
      // 1. Check structured database table
      try {
        if (this.db) {
          const activeDbHold = await this.db.safetyHoldRecord.findFirst({
            where: { appointmentId: id, status: 'ACTIVE' },
          });
          if (activeDbHold) {
            throw new ConflictException(
              `Cannot transition appointment '${id}' to '${dto.status}' while an emergency safety hold (${activeDbHold.holdId}) is active. The hold must be formally resolved first.`,
            );
          }
        }
      } catch (err) {
        if (err instanceof ConflictException) throw err;
      }

      // 2. Legacy fallback check
      if (appt.notes && appt.notes.includes('--- ACTIVE_SAFETY_HOLD ---')) {
        try {
          const parts = appt.notes.split('--- ACTIVE_SAFETY_HOLD ---');
          const holdJson = parts[1].split(/\n--- [A-Z0-9_]+ ---/)[0].trim();
          const hold = JSON.parse(holdJson);
          if (hold && hold.status === 'ACTIVE') {
            throw new ConflictException(
              `Cannot transition appointment '${id}' to '${dto.status}' while an emergency safety hold (${hold.holdId}) is active. The hold must be formally resolved first.`,
            );
          }
        } catch (err) {
          if (err instanceof ConflictException) throw err;
        }
      }
    }

    if (dto.status === AppointmentStatus.CANCELLED && appt.slotId) {
      await this.repository.updateSlotStatus(appt.slotId, 'AVAILABLE');
    }

    const updated = await this.repository.update(appt.id, {
      status: dto.status,
      cancelledAt: dto.status === AppointmentStatus.CANCELLED ? new Date() : undefined,
      cancelledBy: dto.status === AppointmentStatus.CANCELLED ? callerUserId : undefined,
      notes: dto.notes ? `${appt.notes || ''} [Status: ${dto.notes}]`.trim() : appt.notes,
    });

    return this.enrichAppointmentResponse(updated, callerUserId, callerRoles);
  }

  // ─── Persona Specific Views ───────────────────────────────────────────────

  async getMyAppointmentsForDoctor(
    callerUserId: string,
    query: AppointmentQueryDto,
    callerRoles: string[] = ['DOCTOR'],
  ): Promise<PaginatedResponseDto<AppointmentResponseDto>> {
    const doctor = await this.repository.findDoctorProfileByUserId(callerUserId);
    if (!doctor) {
      throw new NotFoundException('Doctor profile not found for authenticated user');
    }
    const q: AppointmentQueryDto = { ...query, doctorProfileId: doctor.id };
    return this.getAppointments(callerUserId, callerRoles.length > 0 ? callerRoles : ['DOCTOR'], q);
  }

  async getMyAppointmentsForPatient(
    callerUserId: string,
    query: AppointmentQueryDto,
  ): Promise<PaginatedResponseDto<AppointmentResponseDto>> {
    const patient = await this.repository.findPatientProfileByUserId(callerUserId);
    if (!patient) {
      throw new NotFoundException('Patient profile not found for authenticated user');
    }
    const q: AppointmentQueryDto = { ...query, patientProfileId: patient.id };
    return this.getAppointments(callerUserId, ['PATIENT'], q);
  }

  // ─── Digital Care QR Pass & Verification ────────────────────────────────────

  private getQrSecret(): string {
    return process.env.QR_PEPPER || process.env.JWT_SECRET || 'careid_appointment_qr_secure_pepper_2026';
  }

  generateAppointmentQrToken(appointmentId: string, expiresAtMs: number): string {
    const secret = this.getQrSecret();
    const payload = `v1:${appointmentId}:${expiresAtMs}`;
    const sig = crypto.createHmac('sha256', secret).update(payload).digest('hex').substring(0, 32);
    return `appt_v1_${appointmentId}_${expiresAtMs}_${sig}`;
  }

  parseAndVerifyAppointmentToken(tokenOrPayload: string): { appointmentId: string; expiresAtMs: number } {
    let token = tokenOrPayload.trim();
    if (token.includes('/qr/public/appointment/')) {
      const parts = token.split('/qr/public/appointment/');
      token = parts[1].split(/[?#]/)[0].trim();
    }
    const match = token.match(/^appt_v1_([0-9a-fA-F-]{36})_(\d+)_([0-9a-fA-F]{32})$/);
    if (!match) {
      throw new BadRequestException('Invalid CareID appointment QR token format');
    }
    const [, appointmentId, expiresAtStr, receivedSig] = match;
    const expiresAtMs = Number(expiresAtStr);
    const secret = this.getQrSecret();
    const expectedSig = crypto
      .createHmac('sha256', secret)
      .update(`v1:${appointmentId}:${expiresAtMs}`)
      .digest('hex')
      .substring(0, 32);

    if (receivedSig !== expectedSig) {
      throw new BadRequestException('Tampered or invalid CareID appointment QR signature');
    }

    if (Date.now() > expiresAtMs) {
      throw new BadRequestException('CareID appointment QR pass has expired');
    }

    return { appointmentId, expiresAtMs };
  }

  async getAppointmentQrPass(
    appointmentId: string,
    callerUserId: string,
    callerRoles: string[] = [],
  ): Promise<AppointmentQrPassDto> {
    const appt = await this.repository.findById(appointmentId);
    if (!appt) {
      throw new NotFoundException(`Appointment '${appointmentId}' not found`);
    }

    const isAdmin = callerRoles.includes('ADMIN') || callerRoles.includes('SUPER_ADMIN');
    const isStaff = callerRoles.includes('STAFF') || callerRoles.includes('FACILITY_ADMIN');
    const isPatient = callerRoles.includes('PATIENT');
    const isDoctor =
      callerRoles.includes('DOCTOR') ||
      callerRoles.includes('VETERINARIAN') ||
      callerRoles.includes('DOCTOR_VET');

    if (!isAdmin && !isStaff) {
      if (isPatient) {
        const patient = await this.repository.findPatientProfileByUserId(callerUserId);
        if (!patient || patient.id !== appt.patientProfileId) {
          throw new ForbiddenException('You do not have access to this appointment QR pass');
        }
      } else if (isDoctor) {
        const doctor = await this.repository.findDoctorProfileByUserId(callerUserId);
        if (!doctor || doctor.id !== appt.doctorProfileId) {
          throw new ForbiddenException('You do not have access to this appointment QR pass');
        }
      } else {
        throw new ForbiddenException('Unauthorized to view appointment QR pass');
      }
    }

    // Pass valid until 24 hours after appointment date/time or 7 days from now
    const apptDateTime = new Date(appt.appointmentDate);
    if (appt.endTime) {
      const [h, m] = appt.endTime.split(':').map((x) => parseInt(x, 10));
      apptDateTime.setHours(h || 23, m || 59, 0, 0);
    }
    const endMs = apptDateTime.getTime() + 24 * 60 * 60 * 1000;
    const minExpiryMs = Date.now() + 7 * 24 * 60 * 60 * 1000;
    const expiresAtMs = Math.max(endMs, minExpiryMs);
    const expiresAtIso = new Date(expiresAtMs).toISOString();

    const token = this.generateAppointmentQrToken(appt.id, expiresAtMs);
    const baseUrl = process.env.PUBLIC_API_URL || process.env.API_BASE_URL || '';
    const verificationUrl = baseUrl
      ? `${baseUrl}/qr/public/appointment/${token}`
      : `/api/v1/qr/public/appointment/${token}`;

    const dateStr =
      appt.appointmentDate instanceof Date
        ? appt.appointmentDate.toISOString().split('T')[0]
        : String(appt.appointmentDate).split('T')[0];

    const bookingUserName = appt.patientProfile
      ? `${appt.patientProfile.firstName || ''} ${appt.patientProfile.lastName || ''}`.trim() ||
        (appt.patientProfile as any).fullName ||
        undefined
      : undefined;

    const patientName =
      (appt as any).recipientType === 'FAMILY_MEMBER' && (appt as any).familyMember?.fullName
        ? (bookingUserName
            ? `${(appt as any).familyMember.fullName} (${bookingUserName})`
            : (appt as any).familyMember.fullName)
        : bookingUserName;

    const doctorName = appt.doctorProfile
      ? (appt.doctorProfile as any).fullName ||
        `${appt.doctorProfile.firstName || ''} ${appt.doctorProfile.lastName || ''}`.trim()
      : undefined;

    return {
      appointmentId: appt.id,
      appointmentNumber: appt.appointmentNumber,
      qrPayload: verificationUrl,
      verificationUrl,
      token,
      expiresAt: expiresAtIso,
      appointmentDate: dateStr,
      startTime: appt.startTime,
      endTime: appt.endTime,
      status: appt.status,
      patientName,
      petName: appt.pet?.name,
      doctorName,
      facilityName: appt.facility?.name,
    };
  }

  async verifyAppointmentQr(
    tokenOrPayload: string,
    callerUserId: string,
    callerRoles: string[] = [],
  ): Promise<AppointmentResponseDto> {
    const { appointmentId } = this.parseAndVerifyAppointmentToken(tokenOrPayload);
    const appt = await this.repository.findById(appointmentId);
    if (!appt) {
      throw new NotFoundException(`Appointment not found for verified QR token`);
    }
    await this.assertAppointmentAccess(appt, callerUserId, callerRoles, false, 'verify this appointment QR pass');
    return this.enrichAppointmentResponse(appt, callerUserId, callerRoles);
  }

  async checkInViaQr(
    tokenOrPayload: string,
    callerUserId: string,
    callerRoles: string[] = [],
    kioskIdentifier?: string,
  ): Promise<AppointmentResponseDto> {
    const { appointmentId } = this.parseAndVerifyAppointmentToken(tokenOrPayload);
    const appt = await this.repository.findById(appointmentId);
    if (!appt) {
      throw new NotFoundException(`Appointment not found for verified QR token`);
    }

    await this.assertAppointmentAccess(appt, callerUserId, callerRoles, false, 'check in this appointment');

    if (appt.status === AppointmentStatus.CANCELLED) {
      throw new BadRequestException('Cannot check in a cancelled appointment');
    }
    if (appt.status === AppointmentStatus.COMPLETED) {
      throw new BadRequestException('Appointment is already completed');
    }

    const checkInNote = `[QR Check-in: ${new Date().toISOString()} by ${callerUserId}${
      kioskIdentifier ? ` at kiosk ${kioskIdentifier}` : ''
    }]`;
    const updatedNotes = `${appt.notes || ''} ${checkInNote}`.trim();

    const updated = await this.repository.update(appt.id, {
      status: appt.status === AppointmentStatus.SCHEDULED ? AppointmentStatus.CONFIRMED : appt.status,
      notes: updatedNotes,
    });

    this.logger.log(`[Appointment] Check-in confirmed via QR for ${appt.appointmentNumber}`);
    return this.enrichAppointmentResponse(updated, callerUserId, callerRoles);
  }

  async resolvePublicAppointmentQr(token: string): Promise<PublicAppointmentVerificationDto> {
    try {
      const { appointmentId } = this.parseAndVerifyAppointmentToken(token);
      const appt = await this.repository.findById(appointmentId);
      if (!appt || appt.isDeleted) {
        return {
          valid: false,
          message: 'Appointment not found or has been cancelled',
        };
      }

      const dateStr =
        appt.appointmentDate instanceof Date
          ? appt.appointmentDate.toISOString().split('T')[0]
          : String(appt.appointmentDate).split('T')[0];

      return {
        valid: true,
        appointmentNumber: appt.appointmentNumber,
        facilityName: appt.facility?.name,
        appointmentDate: dateStr,
        startTime: appt.startTime,
        endTime: appt.endTime,
        status: appt.status,
        message: 'CareID appointment verification pass confirmed',
      };
    } catch (err: any) {
      return {
        valid: false,
        message: err.message || 'Invalid or expired QR verification pass',
      };
    }
  }

  private static activeHolds = new Map<string, any>();

  private parseHoldFromReason(reason?: string | null): any {
    if (!reason) return null;
    if (reason.startsWith('HELD_JSON:')) {
      try {
        const parsed = JSON.parse(reason.substring(10));
        return typeof parsed === 'object' && parsed !== null ? parsed : null;
      } catch {
        return null;
      }
    }
    return null;
  }

  // ─── Stage 11: Procedure Suite Temporary Slot Hold ───────────────────────────

  async holdSlot(
    callerUserId: string,
    callerRoles: string[] = [],
    dto: CreateSlotHoldDto,
  ): Promise<SlotHoldResponseDto> {
    const slot = await this.repository.findSlotById(dto.slotId);
    if (!slot) {
      throw new NotFoundException(`Slot '${dto.slotId}' not found`);
    }

    if (slot.status === 'BOOKED') {
      throw new ConflictException('Slot is already booked');
    }

    if (slot.status === 'BLOCKED') {
      let isBlockedByActiveHold = false;
      for (const [existingHoldId, existingHold] of AppointmentService.activeHolds.entries()) {
        if (existingHold.slotId === dto.slotId) {
          const remaining = new Date(existingHold.expiresAt).getTime() - Date.now();
          if (remaining > 0) {
            isBlockedByActiveHold = true;
            throw new ConflictException('Slot is currently held by another booking session');
          } else {
            AppointmentService.activeHolds.delete(existingHoldId);
          }
        }
      }

      if (!isBlockedByActiveHold && slot.statusReason && slot.statusReason.includes('HELD')) {
        const persistedHold = this.parseHoldFromReason(slot.statusReason);
        if (persistedHold) {
          const remaining = new Date(persistedHold.expiresAt).getTime() - Date.now();
          if (remaining > 0) {
            throw new ConflictException('Slot is currently held by another booking session');
          } else {
            // Persisted hold is expired; clear it and unlock slot
            try {
              await this.repository.updateSlotStatus(dto.slotId, 'AVAILABLE', null);
            } catch {}
          }
        }
      }
    }

    const holdId = crypto.randomUUID();
    const durationMinutes = dto.holdDurationMinutes || 45;
    const now = new Date();
    const expiresAt = new Date(now.getTime() + durationMinutes * 60 * 1000);

    const hold: SlotHoldResponseDto = {
      holdId,
      slotId: dto.slotId,
      facilityId: dto.facilityId,
      procedureCategory: dto.procedureCategory || 'PROCEDURE_SUITE',
      status: 'HELD',
      heldAt: now.toISOString(),
      expiresAt: expiresAt.toISOString(),
      remainingSeconds: durationMinutes * 60,
      isExpired: false,
    };

    const fullHold = { ...hold, heldBy: callerUserId };
    const serializedHold = `HELD_JSON:${JSON.stringify(fullHold)}`;

    let acquired = false;
    try {
      if (typeof this.repository.holdSlotAtomic === 'function') {
        acquired = await this.repository.holdSlotAtomic(dto.slotId, serializedHold);
      } else {
        await this.repository.updateSlotStatus(dto.slotId, 'BLOCKED', serializedHold);
        acquired = true;
      }
    } catch (err) {
      this.logger.warn(`Could not hold slot atomically in DB: ${(err as Error)?.message}`);
      if (typeof this.repository.holdSlotAtomic !== 'function') {
        acquired = true;
      }
    }

    if (!acquired) {
      throw new ConflictException('Slot is currently held by another booking session');
    }

    AppointmentService.activeHolds.set(holdId, fullHold);
    return hold;
  }

  async getHold(
    holdId: string,
    callerUserId?: string,
    callerRoles?: any[],
  ): Promise<SlotHoldResponseDto> {
    let hold = AppointmentService.activeHolds.get(holdId);
    if (!hold) {
      const slot = await this.repository.findSlotByHoldId(holdId);
      if (slot && slot.statusReason) {
        const persistedHold = this.parseHoldFromReason(slot.statusReason);
        if (persistedHold && persistedHold.holdId === holdId) {
          hold = persistedHold;
          AppointmentService.activeHolds.set(holdId, hold);
        }
      }
    }

    if (!hold) {
      throw new NotFoundException(`Slot hold '${holdId}' not found or expired`);
    }

    if (callerUserId !== undefined || callerRoles !== undefined) {
      const upperRoles = this.normalizeRoles(callerRoles || []);
      const isAdmin = upperRoles.includes('ADMIN') || upperRoles.includes('SUPER_ADMIN');
      const isStaff = upperRoles.includes('STAFF') || upperRoles.includes('FACILITY_ADMIN');
      if (!callerUserId) {
        throw new ForbiddenException('You do not have permission to view this slot hold');
      }
      if (hold.heldBy && hold.heldBy !== callerUserId && !isAdmin && !isStaff) {
        throw new ForbiddenException('You do not have permission to view a hold created by another user');
      }
      if (!isAdmin && !isStaff && !upperRoles.includes('DOCTOR') && !upperRoles.includes('PRACTITIONER')) {
        throw new ForbiddenException('You do not have permission to view this slot hold');
      }
    }

    const diffMs = new Date(hold.expiresAt).getTime() - Date.now();
    const remainingSeconds = Math.max(0, Math.floor(diffMs / 1000));
    const isExpired = remainingSeconds <= 0;

    if (isExpired) {
      try {
        await this.repository.updateSlotStatus(hold.slotId, 'AVAILABLE', null);
      } catch (err) {
        this.logger.warn(`Could not reset expired slot status: ${(err as Error)?.message}`);
      }
      AppointmentService.activeHolds.delete(holdId);
    }

    return {
      holdId: hold.holdId,
      slotId: hold.slotId,
      facilityId: hold.facilityId,
      procedureCategory: hold.procedureCategory,
      status: isExpired ? 'EXPIRED' : hold.status,
      heldAt: hold.heldAt,
      expiresAt: hold.expiresAt,
      remainingSeconds,
      isExpired,
    };
  }

  async releaseHold(callerUserId: string, holdId: string, callerRoles: string[] = []): Promise<any> {
    let hold = AppointmentService.activeHolds.get(holdId);
    if (!hold) {
      const slot = await this.repository.findSlotByHoldId(holdId);
      if (slot && slot.statusReason) {
        const persistedHold = this.parseHoldFromReason(slot.statusReason);
        if (persistedHold && persistedHold.holdId === holdId) {
          hold = persistedHold;
        }
      }
    }

    if (hold) {
      const isAdmin = callerRoles.includes('ADMIN') || callerRoles.includes('SUPER_ADMIN');
      const isStaff = callerRoles.includes('STAFF');
      if (hold.heldBy && hold.heldBy !== callerUserId && !isAdmin && !isStaff) {
        throw new ForbiddenException('Cannot release a hold created by another user');
      }

      try {
        if (typeof this.repository.releaseHoldAtomic === 'function') {
          await this.repository.releaseHoldAtomic(hold.slotId, holdId);
        } else {
          await this.repository.updateSlotStatus(hold.slotId, 'AVAILABLE', null);
        }
      } catch (err) {
        this.logger.warn(`Could not reset slot status: ${(err as Error)?.message}`);
      }
      AppointmentService.activeHolds.delete(holdId);
    }

    return {
      holdId,
      status: 'RELEASED',
      releasedAt: new Date().toISOString(),
    };
  }

  // ─── Stage 14: Pre-Op Day -1 Readiness Checklist & Decision ──────────────────

  async getReadiness(
    appointmentId: string,
    callerUserId?: string,
    callerRoles?: any[],
  ): Promise<any> {
    const appointment = await this.repository.findById(appointmentId);
    if (!appointment) {
      throw new NotFoundException(`Appointment '${appointmentId}' not found`);
    }

    if (callerUserId !== undefined || callerRoles !== undefined) {
      await this.assertAppointmentAccess(
        appointment,
        callerUserId,
        callerRoles || [],
        false,
        'view readiness for this appointment',
      );
    }

    if (appointment.notes && appointment.notes.includes('--- READINESS ---')) {
      try {
        const parts = appointment.notes.split('--- READINESS ---');
        const rawSection = parts[1].split(/\n--- [A-Z0-9_]+ ---/)[0].trim();
        const firstBrace = rawSection.indexOf('{');
        const lastBrace = rawSection.lastIndexOf('}');
        if (firstBrace !== -1 && lastBrace > firstBrace) {
          return JSON.parse(rawSection.substring(firstBrace, lastBrace + 1));
        }
      } catch (err) {
        // Fallback to default
      }
    }

    return {
      appointmentId: appointment.id,
      appointmentNumber: appointment.appointmentNumber,
      fastingConfirmed: false,
      medicationHoldConfirmed: false,
      transportationArranged: false,
      consentVerified: false,
      vitalsWithinThreshold: false,
      decision: 'PENDING',
      notes: null,
      decidedBy: null,
      decidedAt: null,
    };
  }

  async updateReadiness(
    callerUserId: string,
    appointmentId: string,
    dto: UpdateReadinessDto,
    callerRoles?: any[],
  ): Promise<any> {
    const appointment = await this.repository.findById(appointmentId);
    if (!appointment) {
      throw new NotFoundException(`Appointment '${appointmentId}' not found`);
    }

    if (callerRoles !== undefined) {
      await this.assertAppointmentAccess(
        appointment,
        callerUserId,
        callerRoles,
        false,
        'update readiness for this appointment',
      );
    }

    const current = await this.getReadiness(appointmentId);
    const now = new Date().toISOString();

    const sanitizedNotes = dto.notes !== undefined ? dto.notes.replace(/--- [A-Z0-9_]+ ---/g, '').trim() : current.notes;

    const updated = {
      ...current,
      fastingConfirmed: dto.fastingConfirmed !== undefined ? dto.fastingConfirmed : current.fastingConfirmed,
      medicationHoldConfirmed: dto.medicationHoldConfirmed !== undefined ? dto.medicationHoldConfirmed : current.medicationHoldConfirmed,
      transportationArranged: dto.transportationArranged !== undefined ? dto.transportationArranged : current.transportationArranged,
      consentVerified: dto.consentVerified !== undefined ? dto.consentVerified : current.consentVerified,
      vitalsWithinThreshold: dto.vitalsWithinThreshold !== undefined ? dto.vitalsWithinThreshold : current.vitalsWithinThreshold,
      decision: dto.decision || current.decision,
      notes: sanitizedNotes,
      decidedBy: dto.decision ? callerUserId : current.decidedBy,
      decidedAt: dto.decision ? now : current.decidedAt,
    };

    if (updated.decision === 'GO') {
      const missingItems: string[] = [];
      if (!updated.consentVerified) missingItems.push('consentVerified');
      if (!updated.fastingConfirmed) missingItems.push('fastingConfirmed');
      if (!updated.medicationHoldConfirmed) missingItems.push('medicationHoldConfirmed');
      if (!updated.vitalsWithinThreshold) missingItems.push('vitalsWithinThreshold');
      if (!updated.transportationArranged) missingItems.push('transportationArranged');
      if (missingItems.length > 0) {
        throw new BadRequestException(
          `Cannot issue 'GO' readiness decision: all mandatory pre-operative checklist items must be confirmed true. Unconfirmed items: [${missingItems.join(', ')}]`,
        );
      }
    }

    const regex = /--- READINESS ---[\s\S]*?(?=(\n--- [A-Z0-9_]+ ---|$))/;
    let baseNotes = (appointment.notes || '').replace(regex, '').trim();
    const newNotes = `${baseNotes ? baseNotes + '\n\n' : ''}--- READINESS ---\n${JSON.stringify(updated, null, 2)}`.trim();

    await this.repository.update(appointment.id, { notes: newNotes });
    return updated;
  }

  // ─── Stage 15: Day of Procedure Patient Check-In ─────────────────────────────

  async checkIn(
    callerUserId: string,
    appointmentId: string,
    dto: AppointmentCheckInDto,
    callerRoles?: any[],
  ): Promise<any> {
    const appointment = await this.repository.findById(appointmentId);
    if (!appointment) {
      throw new NotFoundException(`Appointment '${appointmentId}' not found`);
    }

    if (callerRoles !== undefined) {
      await this.assertAppointmentAccess(
        appointment,
        callerUserId,
        callerRoles,
        false,
        'check in this appointment',
      );
    }

    if (appointment.status === AppointmentStatus.CANCELLED) {
      throw new BadRequestException('Cannot check in cancelled appointment');
    }

    if (dto.vitals) {
      const v = dto.vitals;
      if (v.heartRate !== undefined && (typeof v.heartRate !== 'number' || v.heartRate < 20 || v.heartRate > 300)) {
        throw new BadRequestException('Heart rate must be a valid number between 20 and 300 bpm');
      }
      if (v.oxygenSaturation !== undefined && (typeof v.oxygenSaturation !== 'number' || v.oxygenSaturation < 50 || v.oxygenSaturation > 100)) {
        throw new BadRequestException('Oxygen saturation (SpO2) must be between 50% and 100%');
      }
      if (v.temperature !== undefined && (typeof v.temperature !== 'number' || v.temperature < 30 || v.temperature > 45)) {
        throw new BadRequestException('Temperature must be between 30°C and 45°C');
      }
    }

    // Safety Hold Check: Prevent check-in and transition to IN_PROGRESS if appointment is on active hold
    try {
      if (this.db) {
        const activeDbHold = await this.db.safetyHoldRecord.findFirst({
          where: { appointmentId, status: 'ACTIVE' },
        });
        if (activeDbHold) {
          throw new ConflictException(
            `Cannot check in appointment '${appointmentId}' while an emergency safety hold (${activeDbHold.holdId}) is active. The hold must be formally resolved first.`,
          );
        }
      }
    } catch (err) {
      if (err instanceof ConflictException) throw err;
    }

    if (appointment.notes && appointment.notes.includes('--- ACTIVE_SAFETY_HOLD ---')) {
      try {
        const parts = appointment.notes.split('--- ACTIVE_SAFETY_HOLD ---');
        const holdJson = parts[1].split(/\n--- [A-Z0-9_]+ ---/)[0].trim();
        const hold = JSON.parse(holdJson);
        if (hold && hold.status === 'ACTIVE') {
          throw new ConflictException(
            `Cannot check in appointment '${appointmentId}' while an emergency safety hold (${hold.holdId}) is active. The hold must be formally resolved first.`,
          );
        }
      } catch (err) {
        if (err instanceof ConflictException) throw err;
      }
    }

    const sanitizedIntakeNotes = dto.notes
      ? dto.notes.replace(/--- [A-Z0-9_]+ ---/g, '').trim()
      : null;

    const checkInRecord = {
      appointmentId: appointment.id,
      appointmentNumber: appointment.appointmentNumber,
      status: AppointmentStatus.IN_PROGRESS,
      checkedInAt: dto.checkInTime || new Date().toISOString(),
      checkedInBy: callerUserId,
      facilityId: dto.facilityId || appointment.facilityId,
      bedOrBayNumber: dto.bedOrBayNumber || null,
      vitals: dto.vitals || null,
      intakeNotes: sanitizedIntakeNotes,
    };

    const regex = /--- CHECK_IN ---[\s\S]*?(?=(\n--- [A-Z0-9_]+ ---|$))/;
    let baseNotes = (appointment.notes || '').replace(regex, '').trim();
    const newNotes = `${baseNotes ? baseNotes + '\n\n' : ''}--- CHECK_IN ---\n${JSON.stringify(checkInRecord, null, 2)}`.trim();

    await this.repository.update(appointment.id, {
      status: AppointmentStatus.IN_PROGRESS,
      notes: newNotes,
    });

    return checkInRecord;
  }

  async getCheckInRecord(
    callerUserIdOrApptId: string,
    callerRolesOrApptId?: string[] | string,
    appointmentId?: string,
  ): Promise<any> {
    let resolvedAppointmentId: string;
    let callerUserId: string | undefined;
    let roles: string[] = [];

    if (!appointmentId) {
      resolvedAppointmentId = callerUserIdOrApptId;
    } else {
      callerUserId = callerUserIdOrApptId;
      roles = Array.isArray(callerRolesOrApptId) ? callerRolesOrApptId : [];
      resolvedAppointmentId = appointmentId;
    }

    const appointment = await this.repository.findById(resolvedAppointmentId);
    if (!appointment) {
      throw new NotFoundException(`Appointment '${resolvedAppointmentId}' not found`);
    }

    if (callerUserId) {
      await this.assertAppointmentAccess(
        appointment,
        callerUserId,
        roles,
        true,
        'view check-in records for this appointment',
      );
    }

    if (appointment.notes && appointment.notes.includes('--- CHECK_IN ---')) {
      try {
        const parts = appointment.notes.split('--- CHECK_IN ---');
        const rawSection = parts[1].split(/\n--- [A-Z0-9_]+ ---/)[0].trim();
        const firstBrace = rawSection.indexOf('{');
        const lastBrace = rawSection.lastIndexOf('}');
        if (firstBrace !== -1 && lastBrace > firstBrace) {
          return JSON.parse(rawSection.substring(firstBrace, lastBrace + 1));
        }
      } catch (err) {
        // Fallback to reconstructed check-in
      }
    }

    if (appointment.status === AppointmentStatus.IN_PROGRESS || appointment.status === AppointmentStatus.COMPLETED) {
      return {
        appointmentId: appointment.id,
        appointmentNumber: appointment.appointmentNumber,
        status: appointment.status,
        checkedInAt: appointment.updatedAt ? new Date(appointment.updatedAt).toISOString() : new Date().toISOString(),
        checkedInBy: appointment.doctorProfileId || null,
        facilityId: appointment.facilityId || null,
        bedOrBayNumber: null,
        vitals: null,
        intakeNotes: null,
      };
    }

    throw new NotFoundException(`No check-in record found for appointment '${appointmentId}'. Patient has not checked in yet.`);
  }

  // ─── Stage 16: Cath Lab / Intra-Op Safety Checklist ──────────────────────────

  async getCathLabChecklist(
    appointmentId: string,
    callerUserId?: string,
    callerRoles?: any[],
  ): Promise<any> {
    const appointment = await this.repository.findById(appointmentId);
    if (!appointment) {
      throw new NotFoundException(`Appointment '${appointmentId}' not found`);
    }

    if (callerUserId !== undefined || callerRoles !== undefined) {
      await this.assertAppointmentAccess(
        appointment,
        callerUserId,
        callerRoles || [],
        false,
        'view Cath Lab checklist for this appointment',
      );
    }

    if (appointment.notes && appointment.notes.includes('--- CATH_LAB_CHECKLIST ---')) {
      try {
        const parts = appointment.notes.split('--- CATH_LAB_CHECKLIST ---');
        const rawSection = parts[1].split(/\n--- [A-Z0-9_]+ ---/)[0].trim();
        const firstBrace = rawSection.indexOf('{');
        const lastBrace = rawSection.lastIndexOf('}');
        if (firstBrace !== -1 && lastBrace > firstBrace) {
          return JSON.parse(rawSection.substring(firstBrace, lastBrace + 1));
        }
      } catch (err) {
        // Fallback to default
      }
    }

    return {
      appointmentId: appointment.id,
      appointmentNumber: appointment.appointmentNumber,
      overallStatus: 'INCOMPLETE',
      signIn: {
        patientIdentityConfirmed: false,
        siteMarked: false,
        anesthesiaSafetyCheckCompleted: false,
        pulseOximeterOn: false,
        allergiesChecked: false,
        completedBy: null,
        completedAt: null,
      },
      timeOut: {
        allTeamMembersIntroduced: false,
        patientNameProcedureSiteConfirmed: false,
        anticipatedCriticalEventsReviewed: false,
        antibioticProphylaxisAdministered: false,
        imagingDisplayed: false,
        completedBy: null,
        completedAt: null,
      },
      signOut: {
        procedureNameRecorded: false,
        instrumentSpongeNeedleCountsCorrect: false,
        specimenLabeled: false,
        equipmentProblemsAddressed: false,
        keyPostOpConcernsReviewed: false,
        completedBy: null,
        completedAt: null,
      },
      notes: null,
      lastUpdatedBy: null,
      lastUpdatedAt: null,
    };
  }

  async updateCathLabChecklist(
    callerUserId: string,
    appointmentId: string,
    dto: UpdateCathLabChecklistDto,
    callerRoles?: any[],
  ): Promise<any> {
    const appointment = await this.repository.findById(appointmentId);
    if (!appointment) {
      throw new NotFoundException(`Appointment '${appointmentId}' not found`);
    }

    if (callerRoles !== undefined) {
      await this.assertAppointmentAccess(
        appointment,
        callerUserId,
        callerRoles,
        false,
        'update Cath Lab checklist for this appointment',
      );
    }

    const current = await this.getCathLabChecklist(appointmentId);
    const now = new Date().toISOString();

    const updatedSignIn = dto.signIn
      ? { ...current.signIn, ...dto.signIn, completedBy: callerUserId, completedAt: now }
      : current.signIn;
    const updatedTimeOut = dto.timeOut
      ? { ...current.timeOut, ...dto.timeOut, completedBy: callerUserId, completedAt: now }
      : current.timeOut;
    const updatedSignOut = dto.signOut
      ? { ...current.signOut, ...dto.signOut, completedBy: callerUserId, completedAt: now }
      : current.signOut;

    const allSignInChecked = Boolean(
      updatedSignIn.patientIdentityConfirmed &&
        updatedSignIn.siteMarked &&
        updatedSignIn.anesthesiaSafetyCheckCompleted &&
        updatedSignIn.pulseOximeterOn &&
        updatedSignIn.allergiesChecked,
    );
    const allTimeOutChecked = Boolean(
      updatedTimeOut.allTeamMembersIntroduced &&
        updatedTimeOut.patientNameProcedureSiteConfirmed &&
        updatedTimeOut.anticipatedCriticalEventsReviewed &&
        updatedTimeOut.antibioticProphylaxisAdministered &&
        updatedTimeOut.imagingDisplayed,
    );
    const allSignOutChecked = Boolean(
      updatedSignOut.procedureNameRecorded &&
        updatedSignOut.instrumentSpongeNeedleCountsCorrect &&
        updatedSignOut.specimenLabeled &&
        updatedSignOut.equipmentProblemsAddressed &&
        updatedSignOut.keyPostOpConcernsReviewed,
    );

    const overallStatus =
      dto.overallStatus ||
      (allSignInChecked && allTimeOutChecked && allSignOutChecked ? 'COMPLETED' : 'INCOMPLETE');

    const sanitizedNotes = dto.notes !== undefined ? dto.notes.replace(/--- [A-Z0-9_]+ ---/g, '').trim() : current.notes;

    const result = {
      appointmentId: appointment.id,
      appointmentNumber: appointment.appointmentNumber,
      overallStatus,
      signIn: updatedSignIn,
      timeOut: updatedTimeOut,
      signOut: updatedSignOut,
      notes: sanitizedNotes,
      lastUpdatedBy: callerUserId,
      lastUpdatedAt: now,
    };

    const regex = /--- CATH_LAB_CHECKLIST ---[\s\S]*?(?=(\n--- [A-Z0-9_]+ ---|$))/;
    let baseNotes = (appointment.notes || '').replace(regex, '').trim();
    const newNotes = `${baseNotes ? baseNotes + '\n\n' : ''}--- CATH_LAB_CHECKLIST ---\n${JSON.stringify(result, null, 2)}`.trim();

    await this.repository.update(appointment.id, { notes: newNotes });
    return result;
  }

  async completeDocumentedConsultation(callerUserId: string, appointmentId: string, roles: string[]): Promise<AppointmentResponseDto> {
    const appointment = await this.repository.findById(appointmentId);
    if (!appointment || !this.db) throw new BadRequestException('Consultation is unavailable');
    const doctor = await this.repository.findDoctorProfileByUserId(callerUserId);

    // Veterinary consultation completion branch: requires linked PetClinicalRecord, vaccination optional.
    if ((appointment as any).petId) {
      if (
        !doctor ||
        doctor.id !== appointment.doctorProfileId ||
        !(roles.includes('VETERINARIAN') || roles.includes('DOCTOR_VET') || roles.includes('DOCTOR'))
      ) {
        throw new ForbiddenException('Only the assigned veterinarian may complete this consultation');
      }
      if (doctor.clinicalPracticeType !== 'VETERINARY_MEDICINE' || doctor.verificationStatus !== 'VERIFIED') {
        throw new ForbiddenException('An active, verified veterinary profile is required');
      }
      if (appointment.status === AppointmentStatus.COMPLETED) {
        return this.enrichAppointmentResponse(appointment, callerUserId, roles);
      }
      if (appointment.status !== AppointmentStatus.IN_PROGRESS) {
        throw new BadRequestException(`Cannot complete veterinary consultation in status '${appointment.status}'`);
      }
      const linkedEncounter = await (this.db as any).petClinicalRecord.findFirst({
        where: { appointmentId, petId: (appointment as any).petId },
        select: { id: true },
      });
      if (!linkedEncounter) {
        throw new BadRequestException('A saved clinical encounter linked to this appointment is required before completing the consultation');
      }
      const updated = await this.db.appointment.update({
        where: { id: appointmentId },
        data: { status: AppointmentStatus.COMPLETED },
      });
      return this.enrichAppointmentResponse(updated as any, callerUserId, roles);
    }

    if (!doctor || doctor.id !== appointment.doctorProfileId || !roles.includes('DOCTOR')) throw new ForbiddenException('Only the assigned clinician may complete this consultation');
    const member = (appointment as any).familyMemberId ?? null;
    const type = member ? 'FAMILY_MEMBER' : 'SELF';
    if ((appointment as any).recipientType !== type || (appointment as any).petId) throw new BadRequestException('Consultation subject cannot be verified');
    if (!this.doctorAccessService) throw new ForbiddenException('Clinical authorization unavailable');
    await (this.scopeService || new ClinicalSubjectScopeService(this.db)).resolveSubjectScope(appointment.patientProfileId, { recipientType: type, familyMemberId: member ?? undefined }, { requireActiveMember: true });
    await this.doctorAccessService.verifyAccess(callerUserId, appointment.patientProfileId, roles, { familyMemberId: member, requireFullAccess: true });
    const procedure = await this.db.appointmentProcedureLink.findFirst({ where: { appointmentId } });
    if (procedure || /\[Treatment Offer:/i.test(appointment.notes ?? '')) throw new BadRequestException('Use the procedural completion workflow for this appointment');
    const encounter = await this.db.medicalEncounter.findUnique({ where: { appointmentId }, include: { medicalRecord: true } });
    if (!encounter || encounter.encounterType !== 'CONSULTATION' || encounter.doctorProfileId !== doctor.id || encounter.medicalRecord.isDeleted || encounter.medicalRecord.patientProfileId !== appointment.patientProfileId || encounter.medicalRecord.familyMemberId !== member || encounter.medicalRecord.status !== 'FINAL' || !encounter.medicalRecord.clinicalNotes?.trim()) {
      throw new BadRequestException('Finalize the clinical consultation documentation before completing this visit');
    }
    // No prescription is issued or modified by this independent appointment transition.
    return this.updateAppointmentStatus(callerUserId, roles, appointmentId, { status: AppointmentStatus.COMPLETED });
  }

  async startVisit(
    callerUserId: string,
    appointmentId: string,
    callerRoles?: any[],
  ): Promise<{
    appointmentId: string;
    encounterId: string;
    doctorId: string;
    bookingAccountId: string;
    clinicalSubjectType: 'SELF' | 'FAMILY_MEMBER';
    clinicalSubjectId: string;
    familyMemberId: string | null;
    status: AppointmentStatus;
  }> {
    const appointment = await this.repository.findById(appointmentId);
    if (!appointment) {
      throw new NotFoundException(`Appointment '${appointmentId}' not found`);
    }

    if (appointment.petId) {
      if (!this.db) {
        throw new BadRequestException('Database service is unavailable');
      }
      const doctor = await this.repository.findDoctorProfileByUserId(callerUserId);
      if (!doctor || doctor.id !== appointment.doctorProfileId) {
        throw new ForbiddenException('Only the assigned veterinarian may start this consultation');
      }
      if (doctor.clinicalPracticeType !== 'VETERINARY_MEDICINE' || doctor.verificationStatus !== 'VERIFIED') {
        throw new ForbiddenException('An active, verified veterinary profile is required');
      }
      const eligibleVetStatuses = new Set<AppointmentStatus>([
        AppointmentStatus.SCHEDULED,
        AppointmentStatus.CONFIRMED,
        AppointmentStatus.IN_PROGRESS,
      ]);
      if (!eligibleVetStatuses.has(appointment.status)) {
        throw new BadRequestException(
          `Cannot start veterinary consultation in status '${appointment.status}'`,
        );
      }
      const existingEncounter = await (this.db as any).petClinicalRecord.findUnique({
        where: { appointmentId },
        select: { id: true },
      });
      const updatedStatus =
        appointment.status === AppointmentStatus.IN_PROGRESS
          ? AppointmentStatus.IN_PROGRESS
          : (
              await this.db.appointment.update({
                where: { id: appointmentId },
                data: { status: AppointmentStatus.IN_PROGRESS },
              })
            ).status;
      return {
        appointmentId,
        encounterId: existingEncounter?.id || '',
        doctorId: doctor.id,
        bookingAccountId: appointment.patientProfileId,
        clinicalSubjectType: 'PET' as any,
        clinicalSubjectId: appointment.petId,
        petId: appointment.petId,
        familyMemberId: null,
        status: updatedStatus,
      } as any;
    }

    await this.assertAppointmentAccess(
      appointment,
      callerUserId,
      callerRoles ?? [],
      false,
      'start visit for this appointment',
    );

    const eligibleStatuses = new Set<AppointmentStatus>([
      AppointmentStatus.SCHEDULED,
      AppointmentStatus.CONFIRMED,
      AppointmentStatus.IN_PROGRESS,
    ]);
    if (!eligibleStatuses.has(appointment.status)) {
      throw new BadRequestException(
        `Cannot start visit for appointment in status '${appointment.status}'`,
      );
    }

    const familyMemberId: string | null = (appointment as any).familyMemberId ?? null;
    const clinicalSubjectType: 'SELF' | 'FAMILY_MEMBER' = familyMemberId
      ? 'FAMILY_MEMBER'
      : 'SELF';
    const clinicalSubjectId = familyMemberId ?? appointment.patientProfileId;
    if ((appointment as any).recipientType !== clinicalSubjectType || (appointment as any).petId) {
      throw new BadRequestException('Appointment has ambiguous clinical ownership');
    }

    if (!this.db) {
      throw new BadRequestException('Database service is unavailable');
    }

    const doctor = await this.repository.findDoctorProfileByUserId(callerUserId);
    if (!doctor || doctor.id !== appointment.doctorProfileId) {
      throw new ForbiddenException('Only the assigned clinician may start this consultation');
    }
    const scope = this.scopeService || new ClinicalSubjectScopeService(this.db);
    await scope.resolveSubjectScope(appointment.patientProfileId, { recipientType: clinicalSubjectType, familyMemberId: familyMemberId ?? undefined }, { requireActiveMember: true });
    if (!this.doctorAccessService) throw new ForbiddenException('Clinical authorization cannot be verified');
    await this.doctorAccessService.verifyAccess(callerUserId, appointment.patientProfileId, ['DOCTOR'], { familyMemberId, requireFullAccess: true });

    let encounter = await this.db.medicalEncounter.findUnique({
      where: { appointmentId: appointment.id },
      include: { medicalRecord: true },
    });

    if (!encounter) {
      encounter = await this.db.medicalEncounter.create({
        data: {
          medicalRecord: { create: {
            patientProfileId: appointment.patientProfileId,
            familyMemberId,
            title: 'Clinical Visit Record',
            sourceType: 'APPOINTMENT',
            status: 'DRAFT',
            createdById: callerUserId,
          } },
          appointment: { connect: { id: appointment.id } },
          doctorProfile: { connect: { id: appointment.doctorProfileId } },
          encounterType: 'CONSULTATION',
        },
        include: { medicalRecord: true },
      });
    }
    if (encounter.medicalRecord.isDeleted || encounter.medicalRecord.patientProfileId !== appointment.patientProfileId ||
        encounter.medicalRecord.familyMemberId !== familyMemberId || encounter.doctorProfileId !== appointment.doctorProfileId) {
      throw new BadRequestException('Existing encounter clinical ownership cannot be verified');
    }

    let status = appointment.status;
    if (status !== AppointmentStatus.IN_PROGRESS) {
      const updated = await this.repository.update(appointment.id, {
        status: AppointmentStatus.IN_PROGRESS,
      });
      status = updated?.status ?? AppointmentStatus.IN_PROGRESS;
    }

    return {
      appointmentId: appointment.id,
      encounterId: encounter.id,
      doctorId: appointment.doctorProfileId,
      bookingAccountId: appointment.patientProfileId,
      clinicalSubjectType,
      clinicalSubjectId,
      familyMemberId,
      status,
    };
  }

  private formatLongNotificationDate(date: Date): string {
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    const d = date instanceof Date ? date : new Date(date);
    if (isNaN(d.getTime())) return String(date);
    return `${d.getUTCDate()} ${months[d.getUTCMonth()]} ${d.getUTCFullYear()}`;
  }

  private formatTime12h(hhmm: string): string {
    const parts = String(hhmm || '').trim().split(':');
    const h = Number(parts[0]);
    const m = Number(parts[1] ?? 0);
    if (isNaN(h) || isNaN(m)) return hhmm;
    const period = h >= 12 ? 'PM' : 'AM';
    const h12 = h % 12 === 0 ? 12 : h % 12;
    return `${h12}:${String(m).padStart(2, '0')} ${period}`;
  }
}
