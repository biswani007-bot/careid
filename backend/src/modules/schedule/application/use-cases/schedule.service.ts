import { Injectable, NotFoundException, ForbiddenException, BadRequestException, ConflictException, Inject, Optional } from '@nestjs/common';
import { DatabaseService } from '@database/database.service';
import { IScheduleRepository } from '../../domain/repositories/schedule.repository.interface';
import { SlotEngineService } from './slot-engine.service';
import { Logger } from 'nestjs-pino';
import {
  CreateScheduleDto, UpsertWorkingHoursDto, BlockScheduleDto, CreateLeaveBlockDto,
  GenerateSlotsDto, CreateShiftDto, AssignStaffToShiftDto, CreateHolidayDto,
  CreateManualSlotDto, UpdateManualSlotDto,
} from '../../presentation/dto/create-schedule.dto';
import {
  ScheduleFullResponseDto, GeneratedSlotResponseDto, ShiftResponseDto,
  HolidayResponseDto, ScheduleAuditLogResponseDto, ScheduleStatsResponseDto,
} from '../../presentation/dto/schedule-response.dto';

@Injectable()
export class ScheduleService {
  constructor(
    @Inject('IScheduleRepository')
    private readonly repository: IScheduleRepository,
    private readonly slotEngine: SlotEngineService,
    private readonly logger: Logger,
    @Optional()
    private readonly db?: DatabaseService,
  ) {}

  private mapSchedule(s: any): ScheduleFullResponseDto {
    return {
      id: s.id,
      ownerType: s.ownerType,
      doctorProfileId: s.doctorProfileId || undefined,
      staffId: s.staffId || undefined,
      facilityId: s.facilityId || undefined,
      departmentId: s.departmentId || undefined,
      title: s.title,
      timezone: s.timezone,
      slotDurationMinutes: s.slotDurationMinutes,
      bufferMinutes: s.bufferMinutes,
      maxPatientsPerSlot: s.maxPatientsPerSlot,
      effectiveFrom: s.effectiveFrom.toISOString().split('T')[0],
      effectiveTo: s.effectiveTo ? s.effectiveTo.toISOString().split('T')[0] : undefined,
      isActive: s.isActive,
      notes: s.notes || undefined,
      isDeleted: s.isDeleted,
      workingHours: s.workingHours?.map((wh: any) => ({
        id: wh.id,
        dayOfWeek: wh.dayOfWeek,
        sessionType: wh.sessionType,
        startTime: wh.startTime,
        endTime: wh.endTime,
        breakStart: wh.breakStart || undefined,
        breakEnd: wh.breakEnd || undefined,
        isEnabled: wh.isEnabled,
        createdAt: wh.createdAt.toISOString(),
      })) || [],
      exceptions: s.exceptions?.map((ex: any) => ({
        id: ex.id,
        exceptionType: ex.exceptionType,
        startDatetime: ex.startDatetime.toISOString(),
        endDatetime: ex.endDatetime.toISOString(),
        reason: ex.reason || undefined,
        addedBy: ex.addedBy || undefined,
        createdAt: ex.createdAt.toISOString(),
      })) || [],
      leaveBlocks: s.leaveBlocks?.map((lb: any) => ({
        id: lb.id,
        leaveType: lb.leaveType,
        startDate: lb.startDate.toISOString().split('T')[0],
        endDate: lb.endDate.toISOString().split('T')[0],
        reason: lb.reason || undefined,
        status: lb.status,
        createdAt: lb.createdAt.toISOString(),
      })) || [],
      createdAt: s.createdAt.toISOString(),
      updatedAt: s.updatedAt.toISOString(),
    };
  }

  private async validateScheduleOwnership(schedule: any, user: any): Promise<void> {
    if (!user) return;
    const roles: string[] = typeof user === 'object' ? (user.roles || []) : [];
    const isAdmin = roles.some((r) => ['ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r));
    if (isAdmin) return;

    const userId = typeof user === 'object' ? user.userId : user;
    if (!userId) return;
    if (this.db) {
      const dbUser = await this.db.user.findUnique({
        where: { id: userId },
        select: { id: true, status: true },
      });
      if (!dbUser || dbUser.status !== 'ACTIVE') {
        throw new ForbiddenException('Account must be ACTIVE to manage schedule');
      }
    }
    const doctorProfile = await this.repository.findDoctorProfileByUserId(userId);
    if (!doctorProfile || doctorProfile.isDeleted) {
      throw new ForbiddenException('Doctor profile not found for user');
    }
    if (doctorProfile.verificationStatus !== 'VERIFIED') {
      throw new ForbiddenException('Only VERIFIED doctors can manage schedules');
    }
    if (schedule.doctorProfileId && schedule.doctorProfileId !== doctorProfile.id) {
      throw new ForbiddenException('Forbidden: You do not own this schedule');
    }
  }

  // ─── Schedule CRUD ───────────────────────────────────────────────────────

  async createSchedule(userOrUserId: any, dto: CreateScheduleDto): Promise<ScheduleFullResponseDto> {
    const userId = typeof userOrUserId === 'object' ? userOrUserId.userId : userOrUserId;
    const roles: string[] = typeof userOrUserId === 'object' ? (userOrUserId.roles || []) : [];
    const isAdmin = roles.some((r) => ['ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r));

    if (!isAdmin && userId) {
      if (this.db) {
        const dbUser = await this.db.user.findUnique({
          where: { id: userId },
          select: { id: true, status: true },
        });
        if (!dbUser || dbUser.status !== 'ACTIVE') {
          throw new ForbiddenException('Account must be ACTIVE to manage schedule');
        }
      }
      const doctorProfile = await this.repository.findDoctorProfileByUserId(userId);
      if (!doctorProfile || doctorProfile.isDeleted) {
        throw new ForbiddenException('Doctor profile not found for user');
      }
      if (doctorProfile.verificationStatus !== 'VERIFIED') {
        throw new ForbiddenException('Only VERIFIED doctors can manage schedules');
      }
      dto.doctorProfileId = doctorProfile.id;
      dto.ownerType = 'DOCTOR';

      const existingSchedules = await this.repository.findSchedules();
      const existingActive = existingSchedules.find(
        (s: any) => s.doctorProfileId === doctorProfile.id && s.isActive && !s.isDeleted,
      );
      if (existingActive) {
        return this.updateSchedule(existingActive.id, dto, userOrUserId);
      }
    }

    const schedule = await this.repository.createSchedule({ ...dto, createdBy: userId });

    if (dto.workingHours && dto.workingHours.length > 0) {
      await this.repository.upsertWorkingHours(schedule.id, dto.workingHours);
    }

    await this.repository.createAuditLog({
      scheduleId: schedule.id,
      action: 'CREATED',
      performedBy: userId,
      details: `Schedule created for ${dto.ownerType}`,
    });

    const fresh = await this.repository.findScheduleById(schedule.id);
    return this.mapSchedule(fresh!);
  }

  async getSchedules(doctorProfileId?: string, isActive?: boolean): Promise<ScheduleFullResponseDto[]> {
    const schedules = await this.repository.findSchedules();
    return schedules
      .filter((s: any) => {
        if (doctorProfileId && s.doctorProfileId !== doctorProfileId) return false;
        if (isActive !== undefined && s.isActive !== isActive) return false;
        return true;
      })
      .map((s) => this.mapSchedule(s));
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

  private parseTimeToMinutes(time: string): number {
    const [h, m] = time.split(':').map((v) => parseInt(v, 10));
    return (h || 0) * 60 + (m || 0);
  }

  async getDoctorAvailability(
    doctorProfileId: string,
    fromDateStr: string,
    toDateStr: string,
    serviceId?: string,
    facilityId?: string,
  ): Promise<{
    doctorProfileId: string;
    timezone: string;
    serviceId: string | null;
    requiredDurationMinutes: number | null;
    availableDates: string[];
    slots: Array<GeneratedSlotResponseDto & { timezone: string; facilityId?: string }>;
  }> {
    if (!fromDateStr || !toDateStr) {
      throw new BadRequestException('fromDate and toDate query parameters are required (YYYY-MM-DD)');
    }
    const fromDate = new Date(fromDateStr);
    const toDate = new Date(toDateStr);
    if (isNaN(fromDate.getTime()) || isNaN(toDate.getTime()) || fromDate > toDate) {
      throw new BadRequestException('Invalid fromDate/toDate range');
    }

    let requiredDuration: number | null = null;
    let effectiveFacilityId = facilityId;

    if (serviceId && this.db) {
      const svc = await (this.db as any).doctorConsultationService.findFirst({
        where: { id: serviceId, isDeleted: false },
      });
      if (!svc || !svc.isActive) {
        throw new NotFoundException(`Active consultation service '${serviceId}' not found`);
      }
      if (svc.doctorProfileId !== doctorProfileId) {
        throw new BadRequestException('Consultation service does not belong to the selected doctor');
      }
      requiredDuration = Number(svc.durationMinutes);
      if (!effectiveFacilityId && svc.facilityId) {
        effectiveFacilityId = svc.facilityId;
      }
    }

    const allSchedules = await this.repository.findSchedules();
    const doctorSchedules = allSchedules.filter((s: any) => {
      if (s.doctorProfileId !== doctorProfileId) return false;
      if (!s.isActive || s.isDeleted) return false;
      if (effectiveFacilityId && s.facilityId && s.facilityId !== effectiveFacilityId) return false;
      return true;
    });

    if (doctorSchedules.length === 0) {
      return {
        doctorProfileId,
        timezone: 'UTC',
        serviceId: serviceId || null,
        requiredDurationMinutes: requiredDuration,
        availableDates: [],
        slots: [],
      };
    }

    const primaryTimezone = doctorSchedules[0].timezone || 'UTC';
    const now = new Date();

    const toDateEnd = new Date(toDate);
    toDateEnd.setUTCHours(23, 59, 59, 999);

    // Load existing non-cancelled appointments for this doctor in range
    const existingAppointments = this.db
      ? await this.db.appointment.findMany({
          where: {
            doctorProfileId,
            isDeleted: false,
            appointmentDate: { gte: fromDate, lte: toDateEnd },
            status: { notIn: ['CANCELLED', 'NO_SHOW'] },
          },
          select: { appointmentDate: true, startTime: true, endTime: true, slotId: true },
        })
      : [];

    const collectedSlots: Array<GeneratedSlotResponseDto & { timezone: string; facilityId?: string }> = [];

    for (const sched of doctorSchedules) {
      const tz = sched.timezone || 'UTC';
      const slots = await this.repository.findSlotsByScheduleAndDate(sched.id, fromDate, toDate);
      const leaveBlocks = sched.leaveBlocks || [];
      const exceptions = sched.exceptions || [];

      for (const slot of slots) {
        const slotMode = (slot as any).slotMode || 'FIXED_SLOT';
        const maxCapacity = Math.max(1, Number((slot as any).maxCapacity ?? 1));
        const activeCountForSlot =
          slotMode === 'CONSULTATION_WINDOW'
            ? existingAppointments.filter((apt: any) => apt.slotId === slot.id).length
            : Number((slot as any).bookedCount ?? 0);

        if (slotMode === 'CONSULTATION_WINDOW') {
          if (slot.status === 'CANCELLED' || slot.status === 'BLOCKED') continue;
          if (activeCountForSlot >= maxCapacity) continue;
        } else {
          if (slot.status !== 'AVAILABLE') continue;
        }
        if (requiredDuration && slot.durationMinutes < requiredDuration) continue;
        if (serviceId && (slot as any).consultationServiceId && (slot as any).consultationServiceId !== serviceId) {
          continue;
        }

        const slotDateStr = new Date(slot.slotDate).toISOString().split('T')[0];
        const slotUtcStart = this.zonedDateTimeToUtc(slotDateStr, slot.startTime, tz);
        if (slotUtcStart <= now) continue; // Exclude expired / past slots

        const slotUtcEnd = this.zonedDateTimeToUtc(slotDateStr, slot.endTime, tz);

        // Exclude leave blocks
        const onLeave = leaveBlocks.some((lb: any) => {
          const lbStart = new Date(lb.startDate).toISOString().split('T')[0];
          const lbEnd = new Date(lb.endDate).toISOString().split('T')[0];
          return slotDateStr >= lbStart && slotDateStr <= lbEnd;
        });
        if (onLeave) continue;

        // Exclude schedule exceptions
        const inException = exceptions.some((ex: any) => {
          const exStart = new Date(ex.startDatetime);
          const exEnd = new Date(ex.endDatetime);
          return slotUtcStart < exEnd && slotUtcEnd > exStart;
        });
        if (inException) continue;

        // Exclude overlapping existing appointments (for FIXED_SLOT only; CONSULTATION_WINDOW checks capacity)
        const bookedCount = activeCountForSlot;
        const sStartMin = this.parseTimeToMinutes(slot.startTime);
        const sEndMin = this.parseTimeToMinutes(slot.endTime);

        if (slotMode !== 'CONSULTATION_WINDOW') {
          const hasApptConflict = existingAppointments.some((apt: any) => {
            const aptDateStr = new Date(apt.appointmentDate).toISOString().split('T')[0];
            if (aptDateStr !== slotDateStr) return false;
            const aStartMin = this.parseTimeToMinutes(apt.startTime);
            const aEndMin = this.parseTimeToMinutes(apt.endTime);
            return sStartMin < aEndMin && sEndMin > aStartMin;
          });
          if (hasApptConflict) continue;
        }

        collectedSlots.push({
          id: slot.id,
          scheduleId: slot.scheduleId,
          slotDate: slotDateStr,
          startTime: slot.startTime,
          endTime: slot.endTime,
          durationMinutes: slot.durationMinutes,
          status: slotMode === 'CONSULTATION_WINDOW' && bookedCount < maxCapacity && slot.status === 'BOOKED' ? 'AVAILABLE' : slot.status,
          statusReason: slot.statusReason || undefined,
          source: (slot as any).source || 'GENERATED',
          consultationServiceId: (slot as any).consultationServiceId ?? null,
          consultationService: (slot as any).consultationService
            ? {
                id: (slot as any).consultationService.id,
                name: (slot as any).consultationService.name,
                consultationType: (slot as any).consultationService.consultationType,
                durationMinutes: Number((slot as any).consultationService.durationMinutes),
                price: Number((slot as any).consultationService.price),
                currency: (slot as any).consultationService.currency || 'USD',
              }
            : null,
          notes: (slot as any).notes ?? null,
          slotMode,
          maxCapacity,
          bookedCount,
          remainingCapacity: Math.max(0, maxCapacity - bookedCount),
          delayMinutes: Number((slot as any).delayMinutes ?? 0),
          queueStatus: (slot as any).queueStatus || 'NOT_STARTED',
          createdAt: slot.createdAt instanceof Date ? slot.createdAt.toISOString() : String(slot.createdAt),
          updatedAt: (slot as any).updatedAt instanceof Date ? (slot as any).updatedAt.toISOString() : undefined,
          timezone: tz,
          facilityId: sched.facilityId || undefined,
        });
      }
    }

    collectedSlots.sort((a, b) => {
      const cmp = a.slotDate.localeCompare(b.slotDate);
      return cmp !== 0 ? cmp : a.startTime.localeCompare(b.startTime);
    });

    const availableDates = Array.from(new Set(collectedSlots.map((s) => s.slotDate)));

    return {
      doctorProfileId,
      timezone: primaryTimezone,
      serviceId: serviceId || null,
      requiredDurationMinutes: requiredDuration,
      availableDates,
      slots: collectedSlots,
    };
  }

  async getScheduleById(id: string): Promise<ScheduleFullResponseDto> {
    const schedule = await this.repository.findScheduleById(id);
    if (!schedule) throw new NotFoundException('Schedule not found');
    return this.mapSchedule(schedule);
  }

  async updateSchedule(id: string, dto: Partial<CreateScheduleDto>, user?: any): Promise<ScheduleFullResponseDto> {
    const schedule = await this.repository.findScheduleById(id);
    if (!schedule) throw new NotFoundException('Schedule not found');

    if (user) {
      await this.validateScheduleOwnership(schedule, user);
    }

    const updated = await this.repository.updateSchedule(id, dto);

    if (dto.workingHours && dto.workingHours.length > 0) {
      await this.repository.upsertWorkingHours(id, dto.workingHours);
    }

    await this.repository.createAuditLog({ scheduleId: id, action: 'UPDATED', details: 'Schedule updated' });
    const fresh = await this.repository.findScheduleById(id);
    return this.mapSchedule(fresh!);
  }

  async softDeleteSchedule(id: string): Promise<{ message: string }> {
    const schedule = await this.repository.findScheduleById(id);
    if (!schedule) throw new NotFoundException('Schedule not found');
    await this.repository.softDeleteSchedule(id);
    return { message: 'Schedule soft-deleted successfully' };
  }

  async searchSchedules(query: string): Promise<ScheduleFullResponseDto[]> {
    if (!query?.trim()) return [];
    const results = await this.repository.searchSchedules(query.trim());
    return results.map((s) => this.mapSchedule(s));
  }

  async getStatistics(): Promise<ScheduleStatsResponseDto> {
    return this.repository.getStatistics();
  }

  private mapSlotDto(slot: any, fallbackTimezone?: string): GeneratedSlotResponseDto {
    const tz = slot.schedule?.timezone || fallbackTimezone;
    const slotMode = slot.slotMode || 'FIXED_SLOT';
    const maxCapacity = Math.max(1, Number(slot.maxCapacity ?? 1));
    const bookedCount = Number(slot.bookedCount ?? 0);
    return {
      id: slot.id,
      scheduleId: slot.scheduleId,
      slotDate: new Date(slot.slotDate).toISOString().split('T')[0],
      startTime: slot.startTime,
      endTime: slot.endTime,
      durationMinutes: slot.durationMinutes,
      status: slot.status,
      statusReason: slot.statusReason || undefined,
      source: slot.source || 'GENERATED',
      consultationServiceId: slot.consultationServiceId ?? null,
      consultationService: slot.consultationService
        ? {
            id: slot.consultationService.id,
            name: slot.consultationService.name,
            consultationType: slot.consultationService.consultationType,
            durationMinutes: Number(slot.consultationService.durationMinutes),
            price: Number(slot.consultationService.price),
            currency: slot.consultationService.currency || 'USD',
          }
        : null,
      notes: slot.notes ?? null,
      timezone: tz,
      slotMode,
      maxCapacity,
      bookedCount,
      remainingCapacity: Math.max(0, maxCapacity - bookedCount),
      delayMinutes: Number(slot.delayMinutes ?? 0),
      queueStatus: slot.queueStatus || 'NOT_STARTED',
      createdAt: slot.createdAt instanceof Date ? slot.createdAt.toISOString() : String(slot.createdAt),
      updatedAt: slot.updatedAt instanceof Date ? slot.updatedAt.toISOString() : undefined,
    };
  }

  private minutesToTimeStr(minutes: number): string {
    const h = Math.floor(minutes / 60);
    const m = minutes % 60;
    return `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}`;
  }

  private async resolveVerifiedDoctor(user: any): Promise<{ userId: string; doctorProfile: any }> {
    const userId = typeof user === 'object' ? user.userId : user;
    if (!userId) {
      throw new ForbiddenException('Authenticated doctor identity required');
    }
    if (this.db) {
      const dbUser = await this.db.user.findUnique({
        where: { id: userId },
        select: { id: true, status: true },
      });
      if (!dbUser || dbUser.status !== 'ACTIVE') {
        throw new ForbiddenException('Account must be ACTIVE to manage schedule slots');
      }
    }
    const doctorProfile = await this.repository.findDoctorProfileByUserId(userId);
    if (!doctorProfile || doctorProfile.isDeleted) {
      throw new ForbiddenException('Verified doctor profile not found');
    }
    if (doctorProfile.verificationStatus !== 'VERIFIED') {
      throw new ForbiddenException('Only VERIFIED doctors can manage schedule slots');
    }
    return { userId, doctorProfile };
  }

  private async resolveDoctorSchedule(doctorProfileId: string, scheduleId?: string): Promise<any> {
    const allSchedules = await this.repository.findSchedules();
    const doctorSchedules = allSchedules.filter(
      (s: any) => s.doctorProfileId === doctorProfileId && !s.isDeleted,
    );
    if (scheduleId) {
      const found = doctorSchedules.find((s: any) => s.id === scheduleId);
      if (!found) {
        const other = await this.repository.findScheduleById(scheduleId);
        if (other) {
          throw new ForbiddenException('Forbidden: You do not own this schedule');
        }
        throw new NotFoundException('Schedule not found');
      }
      if (!found.isActive) {
        throw new BadRequestException('Selected schedule is inactive');
      }
      return found;
    }
    const active = doctorSchedules.find((s: any) => s.isActive);
    if (!active) {
      throw new BadRequestException('No active schedule configured for this doctor. Please configure a schedule first.');
    }
    return active;
  }

  private async validateConsultationServiceForDoctor(
    doctorProfile: any,
    consultationServiceId: string,
  ): Promise<any> {
    if (!this.db) {
      throw new BadRequestException('Database connection required for consultation service validation');
    }
    const svc = await (this.db as any).doctorConsultationService.findFirst({
      where: { id: consultationServiceId, isDeleted: false },
    });
    if (!svc) {
      throw new NotFoundException(`Consultation service '${consultationServiceId}' not found`);
    }
    if (svc.doctorProfileId !== doctorProfile.id) {
      throw new ForbiddenException('Consultation service does not belong to the authenticated doctor');
    }
    if (!svc.isActive) {
      throw new BadRequestException('Selected consultation service is inactive');
    }
    const doctorPractice = doctorProfile.clinicalPracticeType || 'HUMAN_HEALTHCARE';
    if (svc.practiceType && svc.practiceType !== doctorPractice) {
      throw new BadRequestException('Consultation service practice type does not match doctor profile');
    }
    return svc;
  }

  private async validateManualSlotWindow(params: {
    schedule: any;
    slotDateStr: string;
    startTime: string;
    endTime?: string;
    durationMinutes?: number;
    serviceDurationMinutes: number;
  }): Promise<{ slotDateObj: Date; startTime: string; endTime: string; durationMinutes: number }> {
    const { schedule, slotDateStr, startTime, endTime, durationMinutes, serviceDurationMinutes } = params;
    const tz = schedule.timezone || 'UTC';
    const startMin = this.parseTimeToMinutes(startTime);
    let resolvedEndTime = endTime;
    let resolvedDuration = durationMinutes;

    if (!resolvedEndTime) {
      const dur = resolvedDuration ?? serviceDurationMinutes;
      const endMin = startMin + dur;
      if (endMin > 24 * 60 || endMin >= 24 * 60) {
        throw new BadRequestException('Manual slot cannot cross midnight');
      }
      resolvedEndTime = this.minutesToTimeStr(endMin);
      resolvedDuration = dur;
    } else {
      const endMin = this.parseTimeToMinutes(resolvedEndTime);
      if (endMin <= startMin) {
        throw new BadRequestException('endTime must be after startTime on the same date');
      }
      resolvedDuration = endMin - startMin;
    }

    if (resolvedDuration < serviceDurationMinutes) {
      throw new BadRequestException(
        `Slot duration (${resolvedDuration} min) cannot be shorter than the consultation service duration (${serviceDurationMinutes} min)`,
      );
    }

    const slotUtcStart = this.zonedDateTimeToUtc(slotDateStr, startTime, tz);
    const slotUtcEnd = this.zonedDateTimeToUtc(slotDateStr, resolvedEndTime, tz);
    if (slotUtcStart <= new Date()) {
      throw new BadRequestException('Cannot create or move a slot into the past');
    }

    const slotDateObj = new Date(`${slotDateStr}T00:00:00.000Z`);
    if (isNaN(slotDateObj.getTime())) {
      throw new BadRequestException('Invalid slotDate');
    }

    // Check holidays
    const holidays = await this.repository.findHolidaysInRange(
      slotDateObj,
      slotDateObj,
      schedule.facilityId || undefined,
    );
    if (holidays.some((h) => new Date(h.holidayDate).toISOString().split('T')[0] === slotDateStr)) {
      throw new ConflictException(`Cannot create slot on holiday (${slotDateStr})`);
    }

    // Check leave blocks
    const leaveBlocks = schedule.leaveBlocks || [];
    const onLeave = leaveBlocks.some((lb: any) => {
      const lbStart = new Date(lb.startDate).toISOString().split('T')[0];
      const lbEnd = new Date(lb.endDate).toISOString().split('T')[0];
      return slotDateStr >= lbStart && slotDateStr <= lbEnd;
    });
    if (onLeave) {
      throw new ConflictException(`Cannot create slot during an approved leave block (${slotDateStr})`);
    }

    // Check schedule exceptions
    const exceptions = schedule.exceptions || [];
    const inException = exceptions.some((ex: any) => {
      const exStart = new Date(ex.startDatetime);
      const exEnd = new Date(ex.endDatetime);
      return slotUtcStart < exEnd && slotUtcEnd > exStart;
    });
    if (inException) {
      throw new ConflictException('Slot overlaps a blocked schedule exception');
    }

    // Validate working hours and breaks if configured for this weekday
    const dayOfWeek = slotDateObj.getUTCDay();
    const workingHours = schedule.workingHours || [];
    const dayHours = workingHours.filter((wh: any) => wh.dayOfWeek === dayOfWeek);
    if (dayHours.length > 0) {
      const enabledDayHours = dayHours.filter((wh: any) => wh.isEnabled);
      if (enabledDayHours.length === 0) {
        throw new BadRequestException('Selected day is disabled in your working hours policy');
      }
      const endMin = this.parseTimeToMinutes(resolvedEndTime);
      const fitsAnySession = enabledDayHours.some((wh: any) => {
        const whStart = this.parseTimeToMinutes(wh.startTime);
        const whEnd = this.parseTimeToMinutes(wh.endTime);
        if (startMin < whStart || endMin > whEnd) return false;
        if (wh.breakStart && wh.breakEnd) {
          const bStart = this.parseTimeToMinutes(wh.breakStart);
          const bEnd = this.parseTimeToMinutes(wh.breakEnd);
          if (startMin < bEnd && endMin > bStart) return false;
        }
        return true;
      });
      if (!fitsAnySession) {
        throw new BadRequestException(
          'Slot must fall within configured working hours and outside scheduled breaks',
        );
      }
    }

    return {
      slotDateObj,
      startTime,
      endTime: resolvedEndTime,
      durationMinutes: resolvedDuration,
    };
  }

  // ─── Manual Slot CRUD (/schedules/me/slots) ──────────────────────────────

  async createManualSlot(user: any, dto: CreateManualSlotDto): Promise<GeneratedSlotResponseDto> {
    if (!this.db) throw new BadRequestException('Database connection required');
    const { userId, doctorProfile } = await this.resolveVerifiedDoctor(user);
    const schedule = await this.resolveDoctorSchedule(doctorProfile.id, dto.scheduleId);
    const svc = await this.validateConsultationServiceForDoctor(doctorProfile, dto.consultationServiceId);

    const validated = await this.validateManualSlotWindow({
      schedule,
      slotDateStr: dto.slotDate,
      startTime: dto.startTime,
      endTime: dto.endTime,
      durationMinutes: dto.durationMinutes,
      serviceDurationMinutes: Number(svc.durationMinutes),
    });

    const created = await this.db.$transaction(async (tx: any) => {
      await tx.$executeRaw`SELECT id FROM schedules WHERE id = ${schedule.id} FOR UPDATE`;

      const existingSlots = await tx.generatedSlot.findMany({
        where: {
          scheduleId: schedule.id,
          slotDate: validated.slotDateObj,
          status: { not: 'CANCELLED' },
        },
      });

      const sStart = this.parseTimeToMinutes(validated.startTime);
      const sEnd = this.parseTimeToMinutes(validated.endTime);
      const overlappingSlot = existingSlots.find((ex: any) => {
        const eStart = this.parseTimeToMinutes(ex.startTime);
        const eEnd = this.parseTimeToMinutes(ex.endTime);
        return sStart < eEnd && sEnd > eStart;
      });
      if (overlappingSlot) {
        throw new ConflictException(
          `Slot overlaps existing ${overlappingSlot.source || 'GENERATED'} slot (${overlappingSlot.startTime}-${overlappingSlot.endTime})`,
        );
      }

      const activeAppointments = await tx.appointment.findMany({
        where: {
          doctorProfileId: doctorProfile.id,
          isDeleted: false,
          appointmentDate: validated.slotDateObj,
          status: { notIn: ['CANCELLED', 'NO_SHOW'] },
        },
        select: { id: true, startTime: true, endTime: true },
      });
      const overlappingAppt = activeAppointments.find((apt: any) => {
        const aStart = this.parseTimeToMinutes(apt.startTime);
        const aEnd = this.parseTimeToMinutes(apt.endTime);
        return sStart < aEnd && sEnd > aStart;
      });
      if (overlappingAppt) {
        throw new ConflictException(
          `Slot overlaps an active appointment (${overlappingAppt.startTime}-${overlappingAppt.endTime})`,
        );
      }

      const slotMode = dto.slotMode || 'FIXED_SLOT';
      const maxCapacity =
        slotMode === 'CONSULTATION_WINDOW'
          ? Math.max(1, Number(dto.maxCapacity ?? 1))
          : 1;
      if (slotMode === 'CONSULTATION_WINDOW' && (!dto.maxCapacity || dto.maxCapacity < 1)) {
        throw new BadRequestException('maxCapacity (>= 1) is required for CONSULTATION_WINDOW slots');
      }
      if (maxCapacity > 100) {
        throw new BadRequestException('maxCapacity cannot exceed 100 patients per consultation window');
      }

      const slot = await tx.generatedSlot.create({
        data: {
          scheduleId: schedule.id,
          slotDate: validated.slotDateObj,
          startTime: validated.startTime,
          endTime: validated.endTime,
          durationMinutes: validated.durationMinutes,
          status: (dto.status || 'AVAILABLE') as any,
          source: 'MANUAL' as any,
          consultationServiceId: svc.id,
          notes: dto.notes?.trim() || null,
          slotMode,
          maxCapacity,
          bookedCount: 0,
          delayMinutes: 0,
          queueStatus: 'NOT_STARTED',
          createdBy: userId,
        },
        include: {
          consultationService: {
            select: {
              id: true,
              name: true,
              consultationType: true,
              durationMinutes: true,
              price: true,
              currency: true,
            },
          },
          schedule: { select: { timezone: true } },
        },
      });

      await tx.scheduleAuditLog.create({
        data: {
          scheduleId: schedule.id,
          action: 'MANUAL_SLOT_CREATED',
          performedBy: userId,
          details: `Manual slot ${dto.slotDate} ${validated.startTime}-${validated.endTime} created for service ${svc.name}`,
        },
      });

      return slot;
    });

    return this.mapSlotDto(created, schedule.timezone);
  }

  async listMySlots(
    user: any,
    filters: { fromDate?: string; toDate?: string; status?: string; source?: string; scheduleId?: string },
  ): Promise<{
    scheduleId: string | null;
    hasActiveSchedule: boolean;
    timezone: string;
    workingHours: any[];
    slots: GeneratedSlotResponseDto[];
  }> {
    if (!this.db) throw new BadRequestException('Database connection required');
    const { doctorProfile } = await this.resolveVerifiedDoctor(user);
    const allSchedules = await this.repository.findSchedules();
    const doctorSchedules = allSchedules.filter(
      (s: any) => s.doctorProfileId === doctorProfile.id && !s.isDeleted && s.isActive,
    );

    const schedule = filters.scheduleId
      ? doctorSchedules.find((s: any) => s.id === filters.scheduleId)
      : doctorSchedules[0];

    if (!schedule) {
      return {
        scheduleId: null,
        hasActiveSchedule: false,
        timezone: 'UTC',
        workingHours: [],
        slots: [],
      };
    }

    const from = filters.fromDate
      ? new Date(`${filters.fromDate}T00:00:00.000Z`)
      : new Date(`${new Date().toISOString().split('T')[0]}T00:00:00.000Z`);
    const defaultTo = new Date(from.getTime() + 30 * 24 * 60 * 60 * 1000);
    const to = filters.toDate ? new Date(`${filters.toDate}T23:59:59.999Z`) : defaultTo;

    const where: any = {
      scheduleId: schedule.id,
      slotDate: { gte: from, lte: to },
    };
    if (filters.status) {
      where.status = filters.status.toUpperCase();
    } else {
      where.status = { not: 'CANCELLED' };
    }
    if (filters.source) {
      where.source = filters.source.toUpperCase();
    }

    const slots = await (this.db as any).generatedSlot.findMany({
      where,
      include: {
        consultationService: {
          select: {
            id: true,
            name: true,
            consultationType: true,
            durationMinutes: true,
            price: true,
            currency: true,
          },
        },
        schedule: { select: { timezone: true } },
      },
      orderBy: [{ slotDate: 'asc' }, { startTime: 'asc' }],
    });

    const windowSlotIds = slots
      .filter((s: any) => (s.slotMode || 'FIXED_SLOT') === 'CONSULTATION_WINDOW')
      .map((s: any) => s.id);
    const activeCountBySlot = new Map<string, number>();
    if (windowSlotIds.length > 0) {
      const grouped = await this.db.appointment.groupBy({
        by: ['slotId'],
        where: {
          slotId: { in: windowSlotIds },
          isDeleted: false,
          status: { notIn: ['CANCELLED', 'NO_SHOW'] },
        },
        _count: { _all: true },
      });
      for (const g of grouped) {
        if (g.slotId) activeCountBySlot.set(g.slotId, g._count._all);
      }
    }

    return {
      scheduleId: schedule.id,
      hasActiveSchedule: true,
      timezone: schedule.timezone || 'UTC',
      workingHours: schedule.workingHours || [],
      slots: slots.map((s: any) => {
        const dto = this.mapSlotDto(s, schedule.timezone);
        if (dto.slotMode === 'CONSULTATION_WINDOW') {
          const authCount = activeCountBySlot.get(s.id) ?? 0;
          const cap = Math.max(1, Number(dto.maxCapacity ?? 1));
          dto.bookedCount = authCount;
          dto.remainingCapacity = Math.max(0, cap - authCount);
          if (dto.status === 'BOOKED' && authCount < cap) {
            dto.status = 'AVAILABLE';
          }
        }
        return dto;
      }),
    };
  }

  async updateManualSlot(user: any, slotId: string, dto: UpdateManualSlotDto): Promise<GeneratedSlotResponseDto> {
    if (!this.db) throw new BadRequestException('Database connection required');
    const { userId, doctorProfile } = await this.resolveVerifiedDoctor(user);

    const existing = await (this.db as any).generatedSlot.findUnique({
      where: { id: slotId },
      include: { schedule: { include: { workingHours: true, exceptions: true, leaveBlocks: true } } },
    });
    if (!existing) {
      throw new NotFoundException('Slot not found');
    }
    if (existing.schedule?.doctorProfileId !== doctorProfile.id) {
      throw new ForbiddenException('Forbidden: You do not own this slot');
    }
    if (existing.status === 'BOOKED' || existing.status === 'CANCELLED') {
      throw new ConflictException(`Cannot edit slot with status '${existing.status}'`);
    }
    if (existing.statusReason && String(existing.statusReason).startsWith('HELD_JSON:')) {
      throw new ConflictException('Cannot edit a slot that is currently held for booking');
    }

    const activeApptRef = await this.db.appointment.findFirst({
      where: {
        slotId,
        isDeleted: false,
        status: { notIn: ['CANCELLED', 'NO_SHOW'] },
      },
      select: { id: true },
    });
    if (activeApptRef) {
      throw new ConflictException('Cannot edit a slot linked to an active appointment');
    }

    const targetServiceId = dto.consultationServiceId || existing.consultationServiceId;
    let serviceDurationMinutes = existing.durationMinutes;
    if (targetServiceId) {
      const svc = await this.validateConsultationServiceForDoctor(doctorProfile, targetServiceId);
      serviceDurationMinutes = Number(svc.durationMinutes);
    }

    const targetDateStr = dto.slotDate || new Date(existing.slotDate).toISOString().split('T')[0];
    const targetStart = dto.startTime || existing.startTime;
    const targetEnd = dto.endTime ?? (dto.startTime || dto.durationMinutes ? undefined : existing.endTime);

    const validated = await this.validateManualSlotWindow({
      schedule: existing.schedule,
      slotDateStr: targetDateStr,
      startTime: targetStart,
      endTime: targetEnd,
      durationMinutes: dto.durationMinutes ?? (!dto.endTime && dto.consultationServiceId ? serviceDurationMinutes : undefined),
      serviceDurationMinutes,
    });

    const updated = await this.db.$transaction(async (tx: any) => {
      await tx.$executeRaw`SELECT id FROM schedules WHERE id = ${existing.scheduleId} FOR UPDATE`;

      const otherSlots = await tx.generatedSlot.findMany({
        where: {
          scheduleId: existing.scheduleId,
          slotDate: validated.slotDateObj,
          id: { not: slotId },
          status: { not: 'CANCELLED' },
        },
      });
      const sStart = this.parseTimeToMinutes(validated.startTime);
      const sEnd = this.parseTimeToMinutes(validated.endTime);
      const overlappingSlot = otherSlots.find((ex: any) => {
        const eStart = this.parseTimeToMinutes(ex.startTime);
        const eEnd = this.parseTimeToMinutes(ex.endTime);
        return sStart < eEnd && sEnd > eStart;
      });
      if (overlappingSlot) {
        throw new ConflictException(
          `Updated slot overlaps existing ${overlappingSlot.source || 'GENERATED'} slot (${overlappingSlot.startTime}-${overlappingSlot.endTime})`,
        );
      }

      const activeAppointments = await tx.appointment.findMany({
        where: {
          doctorProfileId: doctorProfile.id,
          isDeleted: false,
          appointmentDate: validated.slotDateObj,
          status: { notIn: ['CANCELLED', 'NO_SHOW'] },
        },
        select: { id: true, startTime: true, endTime: true },
      });
      const overlappingAppt = activeAppointments.find((apt: any) => {
        const aStart = this.parseTimeToMinutes(apt.startTime);
        const aEnd = this.parseTimeToMinutes(apt.endTime);
        return sStart < aEnd && sEnd > aStart;
      });
      if (overlappingAppt) {
        throw new ConflictException(
          `Updated slot overlaps an active appointment (${overlappingAppt.startTime}-${overlappingAppt.endTime})`,
        );
      }

      const nextSlotMode = dto.slotMode || existing.slotMode || 'FIXED_SLOT';
      const nextMaxCapacity =
        nextSlotMode === 'CONSULTATION_WINDOW'
          ? Math.max(1, Number(dto.maxCapacity ?? existing.maxCapacity ?? 1))
          : 1;
      if (nextMaxCapacity < Number(existing.bookedCount ?? 0)) {
        throw new BadRequestException(
          `maxCapacity (${nextMaxCapacity}) cannot be less than already booked count (${existing.bookedCount})`,
        );
      }
      if (nextMaxCapacity > 100) {
        throw new BadRequestException('maxCapacity cannot exceed 100 patients per consultation window');
      }

      const slot = await tx.generatedSlot.update({
        where: { id: slotId },
        data: {
          slotDate: validated.slotDateObj,
          startTime: validated.startTime,
          endTime: validated.endTime,
          durationMinutes: validated.durationMinutes,
          consultationServiceId: targetServiceId || null,
          status: (dto.status || existing.status) as any,
          notes: dto.notes !== undefined ? (dto.notes?.trim() || null) : existing.notes,
          slotMode: nextSlotMode,
          maxCapacity: nextMaxCapacity,
        },
        include: {
          consultationService: {
            select: {
              id: true,
              name: true,
              consultationType: true,
              durationMinutes: true,
              price: true,
              currency: true,
            },
          },
          schedule: { select: { timezone: true } },
        },
      });

      await tx.scheduleAuditLog.create({
        data: {
          scheduleId: existing.scheduleId,
          action: 'MANUAL_SLOT_UPDATED',
          performedBy: userId,
          details: `Slot ${slotId} updated to ${targetDateStr} ${validated.startTime}-${validated.endTime}`,
        },
      });

      return slot;
    });

    return this.mapSlotDto(updated, existing.schedule?.timezone);
  }

  async cancelManualSlot(
    user: any,
    slotId: string,
    reason?: string,
  ): Promise<{ id: string; status: string; cancelledAt: string; message: string }> {
    if (!this.db) throw new BadRequestException('Database connection required');
    const { userId, doctorProfile } = await this.resolveVerifiedDoctor(user);

    const existing = await (this.db as any).generatedSlot.findUnique({
      where: { id: slotId },
      include: { schedule: { select: { id: true, doctorProfileId: true } } },
    });
    if (!existing) {
      throw new NotFoundException('Slot not found');
    }
    if (existing.schedule?.doctorProfileId !== doctorProfile.id) {
      throw new ForbiddenException('Forbidden: You do not own this slot');
    }
    if (existing.status === 'BOOKED') {
      throw new ConflictException(
        'Cannot cancel a booked slot directly. Use the appointment cancellation or rescheduling workflow.',
      );
    }
    if (existing.status === 'CANCELLED') {
      return {
        id: existing.id,
        status: 'CANCELLED',
        cancelledAt: (existing.cancelledAt || new Date()).toISOString(),
        message: 'Slot already cancelled',
      };
    }
    if (existing.statusReason && String(existing.statusReason).startsWith('HELD_JSON:')) {
      throw new ConflictException('Cannot cancel a slot that is currently held for booking');
    }

    const activeApptRef = await this.db.appointment.findFirst({
      where: {
        slotId,
        isDeleted: false,
        status: { notIn: ['CANCELLED', 'NO_SHOW'] },
      },
      select: { id: true },
    });
    if (activeApptRef) {
      throw new ConflictException(
        'Cannot cancel a slot linked to an active appointment. Use the appointment cancellation workflow.',
      );
    }

    const now = new Date();
    await this.db.$transaction(async (tx: any) => {
      await tx.generatedSlot.update({
        where: { id: slotId },
        data: {
          status: 'CANCELLED' as any,
          statusReason: reason?.trim() || 'Cancelled by doctor',
          cancelledAt: now,
          cancelledBy: userId,
        },
      });
      await tx.scheduleAuditLog.create({
        data: {
          scheduleId: existing.scheduleId,
          action: 'SLOT_CANCELLED',
          performedBy: userId,
          details: `Slot ${slotId} soft-cancelled: ${reason?.trim() || 'Cancelled by doctor'}`,
        },
      });
    });

    return {
      id: slotId,
      status: 'CANCELLED',
      cancelledAt: now.toISOString(),
      message: 'Slot cancelled successfully',
    };
  }

  // ─── Slot Generation Engine ──────────────────────────────────────────────

  async generateSlots(
    id: string,
    dto: GenerateSlotsDto,
    userOrUserId: any,
  ): Promise<{ generated: number; skipped: number; conflicts: number; slots: GeneratedSlotResponseDto[] }> {
    const userId = typeof userOrUserId === 'object' ? userOrUserId.userId : userOrUserId;
    const roles: string[] = typeof userOrUserId === 'object' ? (userOrUserId.roles || []) : [];
    const isAdmin = roles.some((r) => ['ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r));

    const schedule = await this.repository.findScheduleById(id);
    if (!schedule) throw new NotFoundException('Schedule not found');

    if (!isAdmin && typeof userOrUserId === 'object') {
      await this.resolveVerifiedDoctor(userOrUserId);
    }
    await this.validateScheduleOwnership(schedule, userOrUserId);

    const fromDate = new Date(dto.fromDate);
    const toDate = new Date(dto.toDate);
    const toDateEnd = new Date(toDate);
    toDateEnd.setUTCHours(23, 59, 59, 999);

    // Resolve holidays and leave blocks for the date range
    const holidays = await this.repository.findHolidaysInRange(fromDate, toDate, schedule.facilityId || undefined);
    const holidayDates = holidays.map((h) => new Date(h.holidayDate));

    const leaveBlocks = schedule.leaveBlocks || [];
    const leaveDates: Date[] = [];
    for (const lb of leaveBlocks) {
      const lbStart = new Date(lb.startDate);
      const lbEnd = new Date(lb.endDate);
      const cur = new Date(lbStart);
      while (cur <= lbEnd) {
        leaveDates.push(new Date(cur));
        cur.setUTCDate(cur.getUTCDate() + 1);
      }
    }

    const workingHours = await this.repository.findWorkingHours(id);
    const exceptions = await this.repository.findExceptions(id);

    // Delete ONLY previously generated AVAILABLE slots (preserves MANUAL, BOOKED, BLOCKED, etc.)
    await this.repository.deleteSlotsByScheduleAndDate(id, fromDate, toDate);

    const rawSlots = this.slotEngine.generateSlots({
      scheduleId: id,
      fromDate,
      toDate,
      workingHours,
      exceptions,
      holidayDates,
      leaveDates,
      slotDurationMinutes: schedule.slotDurationMinutes,
      bufferMinutes: schedule.bufferMinutes,
    });

    // Check remaining non-CANCELLED slots (MANUAL, BOOKED, BLOCKED, etc.) and active appointments
    const preservedSlots = await this.repository.findSlotsByScheduleAndDate(id, fromDate, toDate);
    const activeAppointments =
      this.db && schedule.doctorProfileId
        ? await this.db.appointment.findMany({
            where: {
              doctorProfileId: schedule.doctorProfileId,
              isDeleted: false,
              appointmentDate: { gte: fromDate, lte: toDateEnd },
              status: { notIn: ['CANCELLED', 'NO_SHOW'] },
            },
            select: { appointmentDate: true, startTime: true, endTime: true },
          })
        : [];

    let skipped = 0;
    let conflicts = 0;
    const nonOverlappingSlots: any[] = [];

    for (const candidate of rawSlots) {
      const cDateStr = new Date(candidate.slotDate).toISOString().split('T')[0];
      const cStart = this.parseTimeToMinutes(candidate.startTime);
      const cEnd = this.parseTimeToMinutes(candidate.endTime);

      const overlapsSlot = preservedSlots.some((existing: any) => {
        const eDateStr = new Date(existing.slotDate).toISOString().split('T')[0];
        if (eDateStr !== cDateStr) return false;
        const eStart = this.parseTimeToMinutes(existing.startTime);
        const eEnd = this.parseTimeToMinutes(existing.endTime);
        return cStart < eEnd && cEnd > eStart;
      });

      const overlapsAppt = activeAppointments.some((apt: any) => {
        const aDateStr = new Date(apt.appointmentDate).toISOString().split('T')[0];
        if (aDateStr !== cDateStr) return false;
        const aStart = this.parseTimeToMinutes(apt.startTime);
        const aEnd = this.parseTimeToMinutes(apt.endTime);
        return cStart < aEnd && cEnd > aStart;
      });

      if (overlapsSlot || overlapsAppt) {
        skipped++;
        conflicts++;
      } else {
        nonOverlappingSlots.push({ ...candidate, source: 'GENERATED' });
      }
    }

    const generated = await this.repository.bulkUpsertSlots(nonOverlappingSlots);

    await this.repository.createAuditLog({
      scheduleId: id,
      action: 'SLOTS_GENERATED',
      performedBy: userId,
      details: `Generated ${generated} slots (skipped ${skipped} conflicting/manual) from ${dto.fromDate} to ${dto.toDate}`,
    });

    const persistedSlots = await this.repository.findSlotsByScheduleAndDate(id, fromDate, toDate);
    return {
      generated,
      skipped,
      conflicts,
      slots: persistedSlots.map((slot) => this.mapSlotDto(slot, schedule.timezone)),
    };
  }

  async getSlots(id: string, fromDate: string, toDate: string, user?: any): Promise<GeneratedSlotResponseDto[]> {
    const schedule = await this.repository.findScheduleById(id);
    if (!schedule) throw new NotFoundException('Schedule not found');

    if (user) {
      await this.validateScheduleOwnership(schedule, user);
    }

    const slots = await this.repository.findSlotsByScheduleAndDate(id, new Date(fromDate), new Date(toDate));
    return slots.map((slot) => this.mapSlotDto(slot, schedule.timezone));
  }

  // ─── Blocking ───────────────────────────────────────────────────────────

  async blockSchedule(id: string, dto: BlockScheduleDto, userOrUserId: any): Promise<ScheduleFullResponseDto> {
    const userId = typeof userOrUserId === 'object' ? userOrUserId.userId : userOrUserId;
    const schedule = await this.repository.findScheduleById(id);
    if (!schedule) throw new NotFoundException('Schedule not found');

    await this.validateScheduleOwnership(schedule, userOrUserId);

    await this.repository.createException(id, { ...dto, addedBy: userId });
    await this.repository.createAuditLog({
      scheduleId: id,
      action: 'BLOCKED',
      performedBy: userId,
      details: `Exception: ${dto.exceptionType} from ${dto.startDatetime} to ${dto.endDatetime}`,
    });

    const fresh = await this.repository.findScheduleById(id);
    return this.mapSchedule(fresh!);
  }

  async unblockSchedule(id: string, exceptionId: string, userOrUserId: any): Promise<ScheduleFullResponseDto> {
    const userId = typeof userOrUserId === 'object' ? userOrUserId.userId : userOrUserId;
    const schedule = await this.repository.findScheduleById(id);
    if (!schedule) throw new NotFoundException('Schedule not found');

    await this.validateScheduleOwnership(schedule, userOrUserId);

    await this.repository.deleteException(exceptionId);
    await this.repository.createAuditLog({
      scheduleId: id,
      action: 'UNBLOCKED',
      performedBy: userId,
      details: `Exception ${exceptionId} removed`,
    });

    const fresh = await this.repository.findScheduleById(id);
    return this.mapSchedule(fresh!);
  }

  async addLeaveBlock(id: string, dto: CreateLeaveBlockDto, userOrUserId: any): Promise<ScheduleFullResponseDto> {
    const userId = typeof userOrUserId === 'object' ? userOrUserId.userId : userOrUserId;
    const schedule = await this.repository.findScheduleById(id);
    if (!schedule) throw new NotFoundException('Schedule not found');

    await this.validateScheduleOwnership(schedule, userOrUserId);

    await this.repository.createLeaveBlock(id, { ...dto, approvedBy: userId });
    await this.repository.createAuditLog({
      scheduleId: id,
      action: 'LEAVE_ADDED',
      performedBy: userId,
      details: `Leave ${dto.leaveType} from ${dto.startDate} to ${dto.endDate}`,
    });

    const fresh = await this.repository.findScheduleById(id);
    return this.mapSchedule(fresh!);
  }

  async getHistory(id: string): Promise<ScheduleAuditLogResponseDto[]> {
    const schedule = await this.repository.findScheduleById(id, true);
    if (!schedule) throw new NotFoundException('Schedule not found');
    const logs = await this.repository.findAuditLogs(id);
    return logs.map((l) => ({
      id: l.id,
      scheduleId: l.scheduleId,
      action: l.action,
      performedBy: l.performedBy || undefined,
      details: l.details || undefined,
      createdAt: l.createdAt.toISOString(),
    }));
  }

  // ─── Shifts ──────────────────────────────────────────────────────────────

  async createShift(dto: CreateShiftDto): Promise<ShiftResponseDto> {
    const shift = await this.repository.createShift(dto);
    return this.mapShift(shift);
  }

  async getShifts(facilityId?: string): Promise<ShiftResponseDto[]> {
    const shifts = await this.repository.findShifts(facilityId);
    return shifts.map((s) => this.mapShift(s));
  }

  async assignStaffToShift(shiftId: string, dto: AssignStaffToShiftDto): Promise<ShiftResponseDto> {
    const shift = await this.repository.findShiftById(shiftId);
    if (!shift) throw new NotFoundException('Shift not found');
    await this.repository.assignStaffToShift(shiftId, dto);
    const fresh = await this.repository.findShiftById(shiftId);
    return this.mapShift(fresh!);
  }

  async getShiftAssignments(shiftId: string): Promise<any[]> {
    const shift = await this.repository.findShiftById(shiftId);
    if (!shift) throw new NotFoundException('Shift not found');
    const assignments = await this.repository.findShiftAssignments(shiftId);
    return assignments.map((a) => ({
      id: a.id,
      shiftId: a.shiftId,
      staffId: a.staffId,
      assignedDate: new Date(a.assignedDate).toISOString().split('T')[0],
      status: a.status,
      notes: a.notes || undefined,
      createdAt: a.createdAt.toISOString(),
    }));
  }

  private mapShift(s: any): ShiftResponseDto {
    return {
      id: s.id,
      facilityId: s.facilityId,
      departmentId: s.departmentId || undefined,
      name: s.name,
      shiftType: s.shiftType,
      startTime: s.startTime,
      endTime: s.endTime,
      breakDurationMinutes: s.breakDurationMinutes,
      isActive: s.isActive,
      assignments: s.assignments?.map((a: any) => ({
        id: a.id,
        staffId: a.staffId,
        assignedDate: new Date(a.assignedDate).toISOString().split('T')[0],
        status: a.status,
        notes: a.notes || undefined,
        createdAt: a.createdAt.toISOString(),
      })) || [],
      createdAt: s.createdAt.toISOString(),
      updatedAt: s.updatedAt.toISOString(),
    };
  }

  // ─── Holidays ────────────────────────────────────────────────────────────

  async createHoliday(dto: CreateHolidayDto): Promise<HolidayResponseDto> {
    const holiday = await this.repository.createHoliday(dto);
    return this.mapHoliday(holiday);
  }

  async getHolidays(facilityId?: string): Promise<HolidayResponseDto[]> {
    const holidays = await this.repository.findHolidays(facilityId);
    return holidays.map((h) => this.mapHoliday(h));
  }

  private mapHoliday(h: any): HolidayResponseDto {
    return {
      id: h.id,
      facilityId: h.facilityId || undefined,
      name: h.name,
      holidayDate: new Date(h.holidayDate).toISOString().split('T')[0],
      isRecurring: h.isRecurring,
      description: h.description || undefined,
      createdAt: h.createdAt.toISOString(),
    };
  }
}
