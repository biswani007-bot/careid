import {
  Injectable,
  ForbiddenException,
  NotFoundException,
  BadRequestException,
} from '@nestjs/common';
import { DatabaseService } from '@database/database.service';
import { SupportService } from '@modules/support/application/use-cases/support.service';

@Injectable()
export class FacilityAdminService {
  constructor(
    private readonly prisma: DatabaseService,
    private readonly supportService?: SupportService,
  ) {}

  private patientDisplayName(p?: { firstName?: string | null; lastName?: string | null } | null): string {
    if (!p) return 'Patient';
    const full = `${p.firstName || ''} ${p.lastName || ''}`.trim();
    return full || 'Patient';
  }

  /**
   * Resolves the single facility assigned to the authenticated Facility Admin
   * purely from server-side identity (`User.email` == `Facility.adminLoginEmail`).
   * Never accepts a client-supplied facilityId override.
   */
  async resolveAuthenticatedFacility(userId: string) {
    if (!userId) {
      throw new ForbiddenException('Authenticated user identity is required');
    }
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      select: { id: true, email: true, phone: true, status: true },
    });
    if (!user || !user.email) {
      throw new ForbiddenException('No Facility Admin login email associated with this account');
    }
    const normalizedEmail = user.email.trim().toLowerCase();
    const facility = await this.prisma.facility.findFirst({
      where: {
        isDeleted: false,
        adminLoginEmail: { equals: normalizedEmail, mode: 'insensitive' },
      },
      include: {
        departments: { orderBy: { name: 'asc' } },
        licenses: true,
        accreditations: true,
        documents: { include: { medicalAttachment: true } },
      },
    });
    if (!facility) {
      throw new ForbiddenException('No active facility is assigned to this Facility Admin account');
    }
    return { user, facility };
  }

  private async assertDoctorMappedToFacility(facilityId: string, doctorId: string) {
    const mapping = await this.prisma.doctorFacility.findFirst({
      where: {
        facilityId,
        doctorId,
        isActive: true,
        doctor: { isDeleted: false },
      },
      include: {
        doctor: {
          include: {
            user: { select: { email: true, phone: true, status: true } },
            qualifications: true,
            certifications: true,
          },
        },
        department: { select: { id: true, name: true } },
      },
    });
    if (!mapping) {
      throw new NotFoundException('Doctor is not mapped to your assigned facility');
    }
    return mapping;
  }

  private todayUtcBounds() {
    const now = new Date();
    const start = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
    const end = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() + 1));
    return { start, end };
  }

  async getMe(userId: string) {
    const { user, facility } = await this.resolveAuthenticatedFacility(userId);
    return {
      user: {
        id: user.id,
        email: user.email,
        phone: user.phone,
        status: user.status,
        role: 'FACILITY_ADMIN',
      },
      facility: {
        id: facility.id,
        name: facility.name,
        legalName: facility.legalName,
        facilityCode: facility.facilityCode,
        facilityType: facility.facilityType,
        city: facility.city,
        state: facility.state,
        timezone: facility.timezone,
        billingCurrency: facility.billingCurrency,
        verificationStatus: facility.verificationStatus,
        profilePhotoUrl: facility.profilePhotoUrl,
        adminLoginEmail: facility.adminLoginEmail,
      },
    };
  }

  async getDashboard(userId: string) {
    const { facility } = await this.resolveAuthenticatedFacility(userId);
    const fid = facility.id;
    const { start: todayStart, end: todayEnd } = this.todayUtcBounds();

    const [
      mappedDoctorsCount,
      appointments,
      recentAppointments,
      doctorMappings,
    ] = await Promise.all([
      this.prisma.doctorFacility.count({
        where: { facilityId: fid, isActive: true, doctor: { isDeleted: false } },
      }),
      this.prisma.appointment.findMany({
        where: { facilityId: fid },
        select: {
          id: true,
          patientProfileId: true,
          doctorProfileId: true,
          appointmentDate: true,
          status: true,
        },
      }),
      this.prisma.appointment.findMany({
        where: { facilityId: fid },
        orderBy: [{ appointmentDate: 'desc' }, { startTime: 'desc' }],
        take: 10,
        include: {
          patientProfile: { select: { id: true, firstName: true, lastName: true } },
          doctorProfile: { select: { id: true, fullName: true, primarySpecialization: true } },
        },
      }),
      this.prisma.doctorFacility.findMany({
        where: { facilityId: fid, isActive: true, doctor: { isDeleted: false } },
        include: {
          doctor: {
            select: {
              id: true,
              fullName: true,
              providerIdentifier: true,
              primarySpecialization: true,
              profilePhotoUrl: true,
              verificationStatus: true,
            },
          },
        },
        take: 10,
      }),
    ]);

    const patientIds = new Set<string>();
    let todaysAppointments = 0;
    let completedAppointments = 0;
    let upcomingAppointments = 0;
    let cancelledAppointments = 0;
    let noShowAppointments = 0;
    const doctorApptCounts = new Map<string, { total: number; completed: number }>();

    const completedStatuses = new Set(['COMPLETED']);
    const cancelledStatuses = new Set(['CANCELLED', 'CANCELLED_BY_PATIENT', 'CANCELLED_BY_DOCTOR', 'REJECTED']);
    const noShowStatuses = new Set(['NO_SHOW']);
    const upcomingStatuses = new Set(['PENDING', 'CONFIRMED', 'SCHEDULED', 'CHECKED_IN', 'IN_PROGRESS']);

    for (const appt of appointments) {
      patientIds.add(appt.patientProfileId);
      const st = String(appt.status || '').toUpperCase();
      if (appt.appointmentDate >= todayStart && appt.appointmentDate < todayEnd) {
        todaysAppointments++;
      }
      if (completedStatuses.has(st)) completedAppointments++;
      else if (cancelledStatuses.has(st)) cancelledAppointments++;
      else if (noShowStatuses.has(st)) noShowAppointments++;
      else if (upcomingStatuses.has(st) && appt.appointmentDate >= todayStart) upcomingAppointments++;

      const cur = doctorApptCounts.get(appt.doctorProfileId) || { total: 0, completed: 0 };
      cur.total++;
      if (completedStatuses.has(st)) cur.completed++;
      doctorApptCounts.set(appt.doctorProfileId, cur);
    }

    return {
      facility: {
        id: facility.id,
        name: facility.name,
        facilityCode: facility.facilityCode,
        timezone: facility.timezone,
        verificationStatus: facility.verificationStatus,
      },
      stats: {
        totalMappedDoctors: mappedDoctorsCount,
        totalPatients: patientIds.size,
        todaysAppointments,
        totalAppointments: appointments.length,
        completedAppointments,
        upcomingAppointments,
        cancelledAppointments,
        noShowAppointments,
      },
      doctorActivity: doctorMappings.map((m) => {
        const counts = doctorApptCounts.get(m.doctor.id) || { total: 0, completed: 0 };
        return {
          doctorId: m.doctor.id,
          fullName: m.doctor.fullName,
          providerIdentifier: m.doctor.providerIdentifier,
          specialty: m.doctor.primarySpecialization,
          profilePhotoUrl: m.doctor.profilePhotoUrl,
          verificationStatus: m.doctor.verificationStatus,
          totalAppointments: counts.total,
          completedAppointments: counts.completed,
        };
      }),
      recentAppointments: recentAppointments.map((a) => ({
        id: a.id,
        appointmentNumber: a.appointmentNumber,
        patientName: this.patientDisplayName(a.patientProfile),
        doctorName: a.doctorProfile?.fullName || 'Doctor',
        doctorSpecialty: a.doctorProfile?.primarySpecialization || '',
        appointmentDate: a.appointmentDate.toISOString().split('T')[0],
        startTime: a.startTime,
        endTime: a.endTime,
        type: a.type,
        status: a.status,
      })),
    };
  }

  async getDoctors(userId: string, search?: string) {
    const { facility } = await this.resolveAuthenticatedFacility(userId);
    const fid = facility.id;

    const mappings = await this.prisma.doctorFacility.findMany({
      where: {
        facilityId: fid,
        isActive: true,
        doctor: {
          isDeleted: false,
          ...(search?.trim()
            ? {
                OR: [
                  { fullName: { contains: search.trim(), mode: 'insensitive' } },
                  { primarySpecialization: { contains: search.trim(), mode: 'insensitive' } },
                  { providerIdentifier: { contains: search.trim(), mode: 'insensitive' } },
                  { licenseNumber: { contains: search.trim(), mode: 'insensitive' } },
                ],
              }
            : {}),
        },
      },
      include: {
        doctor: {
          include: {
            user: { select: { email: true, phone: true, status: true } },
          },
        },
        department: { select: { id: true, name: true } },
      },
      orderBy: { createdAt: 'desc' },
    });

    const doctorIds = mappings.map((m) => m.doctor.id);
    const appts = doctorIds.length
      ? await this.prisma.appointment.findMany({
          where: { facilityId: fid, doctorProfileId: { in: doctorIds } },
          select: { doctorProfileId: true, patientProfileId: true, status: true },
        })
      : [];

    const statsMap = new Map<string, { patients: Set<string>; total: number; completed: number }>();
    for (const a of appts) {
      const s = statsMap.get(a.doctorProfileId) || { patients: new Set<string>(), total: 0, completed: 0 };
      s.patients.add(a.patientProfileId);
      s.total++;
      if (String(a.status).toUpperCase() === 'COMPLETED') s.completed++;
      statsMap.set(a.doctorProfileId, s);
    }

    return mappings.map((m) => {
      const d = m.doctor;
      const s = statsMap.get(d.id) || { patients: new Set<string>(), total: 0, completed: 0 };
      return {
        id: d.id,
        fullName: d.fullName,
        providerIdentifier: d.providerIdentifier,
        profilePhotoUrl: d.profilePhotoUrl,
        specialty: d.primarySpecialization,
        subSpecialty: d.subSpecializations?.[0] || null,
        department: m.department?.name || d.department || null,
        licenseNumber: d.licenseNumber,
        issuingBody: d.medicalCouncil,
        licenseExpiryDate: d.registrationExpiryDate ? d.registrationExpiryDate.toISOString().split('T')[0] : null,
        email: d.user?.email || null,
        phone: d.user?.phone || null,
        accountStatus: d.user?.status || 'ACTIVE',
        verificationStatus: d.verificationStatus,
        assignmentType: m.assignmentType,
        yearsOfExperience: d.yearsOfExperience,
        stats: {
          patientsAttended: s.patients.size,
          totalAppointments: s.total,
          completedConsultations: s.completed,
        },
      };
    });
  }

  async getDoctorDetail(userId: string, doctorId: string) {
    const { facility } = await this.resolveAuthenticatedFacility(userId);
    const mapping = await this.assertDoctorMappedToFacility(facility.id, doctorId);
    const d = mapping.doctor;
    const { start: todayStart } = this.todayUtcBounds();

    const appts = await this.prisma.appointment.findMany({
      where: { facilityId: facility.id, doctorProfileId: doctorId },
      orderBy: [{ appointmentDate: 'desc' }, { startTime: 'desc' }],
      include: {
        patientProfile: { select: { id: true, firstName: true, lastName: true } },
      },
    });

    const patients = new Set<string>();
    let completed = 0;
    let upcoming = 0;
    let cancelled = 0;
    for (const a of appts) {
      patients.add(a.patientProfileId);
      const st = String(a.status).toUpperCase();
      if (st === 'COMPLETED') completed++;
      else if (st.includes('CANCEL') || st === 'REJECTED') cancelled++;
      else if (a.appointmentDate >= todayStart && st !== 'NO_SHOW') upcoming++;
    }

    return {
      id: d.id,
      fullName: d.fullName,
      providerIdentifier: d.providerIdentifier,
      profilePhotoUrl: d.profilePhotoUrl,
      specialty: d.primarySpecialization,
      subSpecialty: d.subSpecializations?.[0] || null,
      department: mapping.department?.name || d.department || null,
      biography: d.biography || d.professionalSummary || null,
      yearsOfExperience: d.yearsOfExperience,
      licenseNumber: d.licenseNumber,
      issuingBody: d.medicalCouncil,
      licenseExpiryDate: d.registrationExpiryDate ? d.registrationExpiryDate.toISOString().split('T')[0] : null,
      officeAddress: (d as any).officeAddress || null,
      email: d.user?.email || null,
      phone: d.user?.phone || null,
      accountStatus: d.user?.status || 'ACTIVE',
      verificationStatus: d.verificationStatus,
      assignmentType: mapping.assignmentType,
      facility: {
        id: facility.id,
        name: facility.name,
        facilityCode: facility.facilityCode,
      },
      qualifications: d.qualifications,
      stats: {
        patientsAttended: patients.size,
        totalAppointments: appts.length,
        completedAppointments: completed,
        upcomingAppointments: upcoming,
        cancelledAppointments: cancelled,
      },
      consultationHistory: appts.slice(0, 50).map((a) => ({
        id: a.id,
        appointmentNumber: a.appointmentNumber,
        patientId: a.patientProfileId,
        patientName: this.patientDisplayName(a.patientProfile),
        appointmentDate: a.appointmentDate.toISOString().split('T')[0],
        startTime: a.startTime,
        endTime: a.endTime,
        type: a.type,
        status: a.status,
      })),
    };
  }

  async getDoctorSchedule(
    userId: string,
    doctorId: string,
    view: 'day' | 'week' | 'month' = 'week',
    dateStr?: string,
  ) {
    const { facility } = await this.resolveAuthenticatedFacility(userId);
    await this.assertDoctorMappedToFacility(facility.id, doctorId);

    const anchor = dateStr && /^\d{4}-\d{2}-\d{2}$/.test(dateStr)
      ? new Date(`${dateStr}T00:00:00.000Z`)
      : new Date();
    const y = anchor.getUTCFullYear();
    const m = anchor.getUTCMonth();
    const day = anchor.getUTCDate();

    let rangeStart: Date;
    let rangeEnd: Date;
    if (view === 'day') {
      rangeStart = new Date(Date.UTC(y, m, day));
      rangeEnd = new Date(Date.UTC(y, m, day + 1));
    } else if (view === 'month') {
      rangeStart = new Date(Date.UTC(y, m, 1));
      rangeEnd = new Date(Date.UTC(y, m + 1, 1));
    } else {
      const dow = anchor.getUTCDay();
      rangeStart = new Date(Date.UTC(y, m, day - dow));
      rangeEnd = new Date(Date.UTC(y, m, day - dow + 7));
    }

    const schedules = this.prisma.schedule?.findMany
      ? await this.prisma.schedule.findMany({
          where: {
            doctorProfileId: doctorId,
            isDeleted: false,
            OR: [{ facilityId: facility.id }, { facilityId: null }],
          },
          select: { id: true, title: true, timezone: true, slotDurationMinutes: true },
        })
      : [];
    const scheduleIds = schedules.map((s: any) => s.id);

    const [generatedSlots, leaveBlocks, exceptions, legacySlots, appointments] = await Promise.all([
      scheduleIds.length && this.prisma.generatedSlot?.findMany
        ? this.prisma.generatedSlot.findMany({
            where: {
              scheduleId: { in: scheduleIds },
              slotDate: { gte: rangeStart, lt: rangeEnd },
            },
            orderBy: [{ slotDate: 'asc' }, { startTime: 'asc' }],
          })
        : Promise.resolve([]),
      scheduleIds.length && this.prisma.leaveBlock?.findMany
        ? this.prisma.leaveBlock.findMany({
            where: {
              scheduleId: { in: scheduleIds },
              startDate: { lt: rangeEnd },
              endDate: { gte: rangeStart },
            },
            orderBy: { startDate: 'asc' },
          })
        : Promise.resolve([]),
      scheduleIds.length && this.prisma.scheduleException?.findMany
        ? this.prisma.scheduleException.findMany({
            where: {
              scheduleId: { in: scheduleIds },
              startDatetime: { lt: rangeEnd },
              endDatetime: { gte: rangeStart },
            },
            orderBy: { startDatetime: 'asc' },
          })
        : Promise.resolve([]),
      this.prisma.doctorScheduleSlot?.findMany
        ? this.prisma.doctorScheduleSlot.findMany({
            where: {
              doctorProfileId: doctorId,
              startTime: { gte: rangeStart, lt: rangeEnd },
            },
            orderBy: { startTime: 'asc' },
          })
        : Promise.resolve([]),
      this.prisma.appointment.findMany({
        where: {
          facilityId: facility.id,
          doctorProfileId: doctorId,
          appointmentDate: { gte: rangeStart, lt: rangeEnd },
        },
        include: {
          patientProfile: { select: { id: true, firstName: true, lastName: true } },
        },
        orderBy: [{ appointmentDate: 'asc' }, { startTime: 'asc' }],
      }),
    ]);

    const normalizedSlots = generatedSlots.length > 0
      ? generatedSlots.map((gs: any) => ({
          id: gs.id,
          slotDate: gs.slotDate.toISOString().split('T')[0],
          startTime: gs.startTime,
          endTime: gs.endTime,
          durationMinutes: gs.durationMinutes,
          slotMode: gs.slotMode || 'FIXED_SLOT',
          maxCapacity: gs.maxCapacity ?? 1,
          bookedCount: gs.bookedCount ?? 0,
          isBooked: (gs.bookedCount ?? 0) > 0 || String(gs.status).toUpperCase() === 'BOOKED',
          status: String(gs.status || 'AVAILABLE').toUpperCase(),
        }))
      : legacySlots.map((s: any) => ({
          id: s.id,
          slotDate: s.startTime.toISOString().split('T')[0],
          startTime: s.startTime.toISOString().slice(11, 16),
          endTime: s.endTime.toISOString().slice(11, 16),
          durationMinutes: Math.round((s.endTime.getTime() - s.startTime.getTime()) / 60000),
          slotMode: 'FIXED_SLOT',
          maxCapacity: 1,
          bookedCount: s.isBooked ? 1 : 0,
          isBooked: s.isBooked,
          status: s.isBooked ? 'BOOKED' : 'AVAILABLE',
        }));

    const unavailablePeriods = [
      ...leaveBlocks.map((lb: any) => ({
        id: lb.id,
        type: 'LEAVE',
        label: lb.leaveType || 'LEAVE',
        start: lb.startDate.toISOString(),
        end: lb.endDate.toISOString(),
        reason: lb.reason || null,
      })),
      ...exceptions.map((ex: any) => ({
        id: ex.id,
        type: ex.exceptionType || 'EXCEPTION',
        label: ex.exceptionType || 'UNAVAILABLE',
        start: ex.startDatetime.toISOString(),
        end: ex.endDatetime.toISOString(),
        reason: ex.reason || null,
      })),
    ];

    return {
      view,
      rangeStart: rangeStart.toISOString().split('T')[0],
      rangeEnd: rangeEnd.toISOString().split('T')[0],
      timezone: schedules[0]?.timezone || facility.timezone || 'UTC',
      readOnly: true,
      slots: normalizedSlots,
      unavailablePeriods,
      appointments: appointments.map((a) => ({
        id: a.id,
        appointmentNumber: a.appointmentNumber,
        patientId: a.patientProfileId,
        patientName: this.patientDisplayName(a.patientProfile),
        appointmentDate: a.appointmentDate.toISOString().split('T')[0],
        startTime: a.startTime,
        endTime: a.endTime,
        timezone: a.timezone || facility.timezone || 'UTC',
        type: a.type,
        status: a.status,
      })),
    };
  }

  async getAppointments(
    userId: string,
    query: {
      doctorId?: string;
      patientId?: string;
      startDate?: string;
      endDate?: string;
      status?: string;
      search?: string;
      page?: number;
      limit?: number;
    },
  ) {
    const { facility } = await this.resolveAuthenticatedFacility(userId);
    const fid = facility.id;
    const { start: todayStart, end: todayEnd } = this.todayUtcBounds();

    const page = Math.max(1, Number(query.page) || 1);
    const limit = Math.min(100, Math.max(1, Number(query.limit) || 20));
    const skip = (page - 1) * limit;

    const where: any = { facilityId: fid };
    if (query.doctorId) where.doctorProfileId = query.doctorId;
    if (query.patientId) where.patientProfileId = query.patientId;
    if (query.status && query.status.toUpperCase() !== 'ALL') {
      where.status = query.status.toUpperCase();
    }
    if (query.startDate || query.endDate) {
      where.appointmentDate = {};
      if (query.startDate && /^\d{4}-\d{2}-\d{2}$/.test(query.startDate)) {
        where.appointmentDate.gte = new Date(`${query.startDate}T00:00:00.000Z`);
      }
      if (query.endDate && /^\d{4}-\d{2}-\d{2}$/.test(query.endDate)) {
        const end = new Date(`${query.endDate}T00:00:00.000Z`);
        end.setUTCDate(end.getUTCDate() + 1);
        where.appointmentDate.lt = end;
      }
    }
    if (query.search?.trim()) {
      const q = query.search.trim();
      where.OR = [
        { appointmentNumber: { contains: q, mode: 'insensitive' } },
        { patientProfile: { fullName: { contains: q, mode: 'insensitive' } } },
        { doctorProfile: { fullName: { contains: q, mode: 'insensitive' } } },
      ];
    }

    const [allForStats, total, items] = await Promise.all([
      this.prisma.appointment.findMany({
        where: { facilityId: fid },
        select: { appointmentDate: true, status: true },
      }),
      this.prisma.appointment.count({ where }),
      this.prisma.appointment.findMany({
        where,
        skip,
        take: limit,
        orderBy: [{ appointmentDate: 'desc' }, { startTime: 'desc' }],
        include: {
          patientProfile: { select: { id: true, firstName: true, lastName: true } },
          doctorProfile: {
            select: {
              id: true,
              fullName: true,
              providerIdentifier: true,
              primarySpecialization: true,
            },
          },
        },
      }),
    ]);

    let today = 0;
    let upcoming = 0;
    let completed = 0;
    let cancelled = 0;
    let noShow = 0;
    for (const a of allForStats) {
      const st = String(a.status).toUpperCase();
      if (a.appointmentDate >= todayStart && a.appointmentDate < todayEnd) today++;
      if (st === 'COMPLETED') completed++;
      else if (st.includes('CANCEL') || st === 'REJECTED') cancelled++;
      else if (st === 'NO_SHOW') noShow++;
      else if (a.appointmentDate >= todayStart) upcoming++;
    }

    return {
      stats: {
        totalAppointments: allForStats.length,
        todaysAppointments: today,
        upcomingAppointments: upcoming,
        completedAppointments: completed,
        cancelledAppointments: cancelled,
        noShowAppointments: noShow,
      },
      pagination: { page, limit, total, totalPages: Math.max(1, Math.ceil(total / limit)) },
      items: items.map((a) => ({
        id: a.id,
        appointmentNumber: a.appointmentNumber,
        patientId: a.patientProfileId,
        patientName: this.patientDisplayName(a.patientProfile),
        doctorId: a.doctorProfileId,
        doctorName: a.doctorProfile?.fullName || 'Doctor',
        doctorIdentifier: a.doctorProfile?.providerIdentifier || '',
        doctorSpecialty: a.doctorProfile?.primarySpecialization || '',
        appointmentDate: a.appointmentDate.toISOString().split('T')[0],
        startTime: a.startTime,
        endTime: a.endTime,
        type: a.type,
        status: a.status,
      })),
    };
  }

  private async getScopedPatientIds(facilityId: string): Promise<string[]> {
    const rows = await this.prisma.appointment.findMany({
      where: { facilityId },
      select: { patientProfileId: true },
      distinct: ['patientProfileId'],
    });
    return rows.map((r) => r.patientProfileId);
  }

  async getPatients(userId: string, search?: string) {
    const { facility } = await this.resolveAuthenticatedFacility(userId);
    const patientIds = await this.getScopedPatientIds(facility.id);
    if (patientIds.length === 0) return [];

    const patients = await this.prisma.patientProfile.findMany({
      where: {
        id: { in: patientIds },
        ...(search?.trim()
          ? {
              OR: [
                { firstName: { contains: search.trim(), mode: 'insensitive' } },
                { lastName: { contains: search.trim(), mode: 'insensitive' } },
              ],
            }
          : {}),
      },
      select: {
        id: true,
        firstName: true,
        lastName: true,
        gender: true,
        dateOfBirth: true,
        bloodGroup: true,
        createdAt: true,
      },
      orderBy: [{ firstName: 'asc' }, { lastName: 'asc' }],
    });

    return patients.map((p) => ({
      id: p.id,
      fullName: this.patientDisplayName(p),
      gender: p.gender,
      dateOfBirth: p.dateOfBirth ? p.dateOfBirth.toISOString().split('T')[0] : null,
      bloodGroup: p.bloodGroup,
      createdAt: p.createdAt.toISOString(),
    }));
  }

  async getPatientDetail(userId: string, patientId: string) {
    const { facility } = await this.resolveAuthenticatedFacility(userId);
    const hasAppt = await this.prisma.appointment.findFirst({
      where: { facilityId: facility.id, patientProfileId: patientId },
      select: { id: true },
    });
    if (!hasAppt) {
      throw new NotFoundException('Patient is not associated with your assigned facility');
    }
    const patient = await this.prisma.patientProfile.findUnique({
      where: { id: patientId },
      select: {
        id: true,
        firstName: true,
        lastName: true,
        gender: true,
        dateOfBirth: true,
        bloodGroup: true,
        createdAt: true,
      },
    });
    if (!patient) throw new NotFoundException('Patient not found');
    const appointments = await this.prisma.appointment.findMany({
      where: { facilityId: facility.id, patientProfileId: patientId },
      orderBy: { appointmentDate: 'desc' },
      include: { doctorProfile: { select: { id: true, fullName: true, primarySpecialization: true } } },
    });
    return {
      id: patient.id,
      fullName: this.patientDisplayName(patient),
      gender: patient.gender,
      bloodGroup: patient.bloodGroup,
      createdAt: patient.createdAt,
      dateOfBirth: patient.dateOfBirth ? patient.dateOfBirth.toISOString().split('T')[0] : null,
      appointments: appointments.map((a) => ({
        id: a.id,
        appointmentNumber: a.appointmentNumber,
        doctorName: a.doctorProfile?.fullName || 'Doctor',
        doctorSpecialty: a.doctorProfile?.primarySpecialization || '',
        appointmentDate: a.appointmentDate.toISOString().split('T')[0],
        startTime: a.startTime,
        status: a.status,
      })),
    };
  }

  async getHealthRecords(userId: string) {
    const { facility } = await this.resolveAuthenticatedFacility(userId);
    const patientIds = await this.getScopedPatientIds(facility.id);
    if (patientIds.length === 0) return [];

    const records = await this.prisma.medicalRecord.findMany({
      where: {
        patientProfileId: { in: patientIds },
        isDeleted: false,
      },
      orderBy: { createdAt: 'desc' },
      take: 100,
      select: {
        id: true,
        title: true,
        sourceType: true,
        status: true,
        patientProfileId: true,
        patientProfile: { select: { firstName: true, lastName: true } },
        createdAt: true,
      },
    });

    return records.map((r) => ({
      id: r.id,
      title: r.title,
      recordType: r.sourceType || 'MEDICAL_RECORD',
      recordDate: r.createdAt.toISOString().split('T')[0],
      status: r.status,
      patientId: r.patientProfileId,
      patientName: this.patientDisplayName(r.patientProfile),
      createdAt: r.createdAt.toISOString(),
    }));
  }

  async getConsultations(userId: string) {
    const { facility } = await this.resolveAuthenticatedFacility(userId);
    const items = await this.prisma.appointment.findMany({
      where: { facilityId: facility.id },
      orderBy: [{ appointmentDate: 'desc' }, { startTime: 'desc' }],
      take: 100,
      include: {
        patientProfile: { select: { id: true, firstName: true, lastName: true } },
        doctorProfile: { select: { id: true, fullName: true, primarySpecialization: true } },
      },
    });
    return items.map((a) => ({
      id: a.id,
      appointmentNumber: a.appointmentNumber,
      patientId: a.patientProfileId,
      patientName: this.patientDisplayName(a.patientProfile),
      doctorId: a.doctorProfileId,
      doctorName: a.doctorProfile?.fullName || 'Doctor',
      specialty: a.doctorProfile?.primarySpecialization || '',
      date: a.appointmentDate.toISOString().split('T')[0],
      startTime: a.startTime,
      type: a.type,
      status: a.status,
    }));
  }

  async getPrescriptions(userId: string) {
    const { facility } = await this.resolveAuthenticatedFacility(userId);
    const mapped = await this.prisma.doctorFacility.findMany({
      where: { facilityId: facility.id, isActive: true },
      select: { doctorId: true },
    });
    const doctorIds = mapped.map((m) => m.doctorId);
    const patientIds = await this.getScopedPatientIds(facility.id);
    if (doctorIds.length === 0 || patientIds.length === 0) return [];

    const rxList = await this.prisma.prescription.findMany({
      where: {
        doctorId: { in: doctorIds },
        patientProfileId: { in: patientIds },
      },
      orderBy: { createdAt: 'desc' },
      take: 100,
      select: {
        id: true,
        title: true,
        diagnosis: true,
        status: true,
        prescribedAt: true,
        patientProfile: { select: { id: true, firstName: true, lastName: true } },
        doctorProfile: { select: { id: true, fullName: true, primarySpecialization: true } },
        createdAt: true,
      },
    });

    return rxList.map((rx) => ({
      id: rx.id,
      prescriptionNumber: rx.title || rx.id.slice(0, 8).toUpperCase(),
      diagnosis: rx.diagnosis,
      status: rx.status,
      issuedAt: rx.prescribedAt ? rx.prescribedAt.toISOString().split('T')[0] : rx.createdAt.toISOString().split('T')[0],
      patientName: this.patientDisplayName(rx.patientProfile),
      doctorName: rx.doctorProfile?.fullName || 'Doctor',
      specialty: rx.doctorProfile?.primarySpecialization || '',
    }));
  }

  async getOwnFacility(userId: string) {
    const { facility } = await this.resolveAuthenticatedFacility(userId);
    return facility;
  }

  async updateOwnFacility(userId: string, body: Record<string, any>) {
    const { facility } = await this.resolveAuthenticatedFacility(userId);

    const blockedFields = [
      'id',
      'facilityCode',
      'adminLoginEmail',
      'verificationStatus',
      'verificationNotes',
      'verifiedBy',
      'verifiedAt',
      'isDeleted',
      'deletedAt',
    ];
    for (const f of blockedFields) {
      if (body[f] !== undefined) {
        throw new ForbiddenException(`Facility Admin cannot modify Super Admin governance field: ${f}`);
      }
    }

    const allowed: Record<string, any> = {};
    const stringFields = [
      'name',
      'legalName',
      'facilityType',
      'ownershipType',
      'buildingName',
      'streetAddress',
      'city',
      'district',
      'state',
      'country',
      'pinCode',
      'timezone',
      'billingCurrency',
      'phone',
      'emergencyPhone',
      'email',
      'website',
      'profilePhotoUrl',
    ];
    for (const key of stringFields) {
      if (body[key] !== undefined) {
        const val = String(body[key] ?? '').trim();
        allowed[key] = val.length > 0 ? val : null;
      }
    }
    if (allowed.name === null) {
      throw new BadRequestException('Facility name cannot be empty');
    }

    const updated = await this.prisma.facility.update({
      where: { id: facility.id },
      data: allowed,
    });

    await this.prisma.facilityAuditLog.create({
      data: {
        facilityId: facility.id,
        action: 'FACILITY_ADMIN_UPDATED',
        performedBy: userId,
        details: `Updated fields: ${Object.keys(allowed).join(', ')}`,
      },
    });

    return updated;
  }

  // ─── Office Chat (reuses existing Conversation & DirectMessage tables) ───

  private async assertConversationInFacility(facilityId: string, conversationId: string) {
    const mappedDoctors = await this.prisma.doctorFacility.findMany({
      where: { facilityId, isActive: true },
      select: { doctorId: true },
    });
    const doctorIds = mappedDoctors.map((m) => m.doctorId);

    const conv = await this.prisma.conversation.findFirst({
      where: {
        id: conversationId,
        OR: [
          { facilityId },
          ...(doctorIds.length > 0 ? [{ doctorId: { in: doctorIds }, facilityId: null }] : []),
        ],
      },
      include: {
        patientProfile: { select: { id: true, firstName: true, lastName: true } },
        doctorProfile: { select: { id: true, fullName: true, primarySpecialization: true } },
      },
    });
    if (!conv) {
      throw new NotFoundException('Conversation not found in your assigned facility');
    }
    return conv;
  }

  async getChatConversations(userId: string) {
    const { facility } = await this.resolveAuthenticatedFacility(userId);
    const mappedDoctors = await this.prisma.doctorFacility.findMany({
      where: { facilityId: facility.id, isActive: true },
      select: { doctorId: true },
    });
    const doctorIds = mappedDoctors.map((m) => m.doctorId);

    const convs = await this.prisma.conversation.findMany({
      where: {
        OR: [
          { facilityId: facility.id },
          ...(doctorIds.length > 0 ? [{ doctorId: { in: doctorIds }, facilityId: null }] : []),
        ],
      },
      orderBy: { lastMessageAt: 'desc' },
      take: 50,
      include: {
        patientProfile: { select: { id: true, firstName: true, lastName: true } },
        doctorProfile: { select: { id: true, fullName: true, primarySpecialization: true } },
        messages: {
          orderBy: { createdAt: 'desc' },
          take: 1,
          select: { id: true, content: true, senderRole: true, isRead: true, createdAt: true },
        },
      },
    });

    const unreadCounts = await Promise.all(
      convs.map((c) =>
        this.prisma.directMessage.count({
          where: {
            conversationId: c.id,
            senderUserId: { not: userId },
            isRead: false,
          },
        }),
      ),
    );

    return convs.map((c, idx) => ({
      id: c.id,
      subject: c.subject || `${this.patientDisplayName(c.patientProfile)} — ${c.doctorProfile?.fullName || 'Doctor'}`,
      patientName: this.patientDisplayName(c.patientProfile),
      doctorName: c.doctorProfile?.fullName || 'Doctor',
      doctorSpecialty: c.doctorProfile?.primarySpecialization || '',
      lastMessageAt: c.lastMessageAt.toISOString(),
      lastMessage: c.messages[0]
        ? {
            content: c.messages[0].content,
            senderRole: c.messages[0].senderRole,
            createdAt: c.messages[0].createdAt.toISOString(),
          }
        : null,
      unreadCount: unreadCounts[idx] || 0,
    }));
  }

  async getChatMessages(userId: string, conversationId: string) {
    const { facility } = await this.resolveAuthenticatedFacility(userId);
    const conv = await this.assertConversationInFacility(facility.id, conversationId);

    // Mark incoming messages as read
    await this.prisma.directMessage.updateMany({
      where: {
        conversationId: conv.id,
        senderUserId: { not: userId },
        isRead: false,
      },
      data: { isRead: true, readAt: new Date() },
    });

    const messages = await this.prisma.directMessage.findMany({
      where: { conversationId: conv.id },
      orderBy: { createdAt: 'asc' },
      select: {
        id: true,
        senderUserId: true,
        senderRole: true,
        content: true,
        isRead: true,
        createdAt: true,
      },
    });

    return {
      conversation: {
        id: conv.id,
        subject: conv.subject,
        patientName: this.patientDisplayName(conv.patientProfile),
        doctorName: conv.doctorProfile?.fullName || 'Doctor',
      },
      messages: messages.map((m) => ({
        ...m,
        isMine: m.senderUserId === userId,
        createdAt: m.createdAt.toISOString(),
      })),
    };
  }

  async sendChatMessage(userId: string, conversationId: string, content: string) {
    const { facility } = await this.resolveAuthenticatedFacility(userId);
    const conv = await this.assertConversationInFacility(facility.id, conversationId);
    const trimmed = String(content || '').trim();
    if (!trimmed) {
      throw new BadRequestException('Message content cannot be empty');
    }
    if (trimmed.length > 4000) {
      throw new BadRequestException('Message content must not exceed 4000 characters');
    }

    const msg = await this.prisma.directMessage.create({
      data: {
        conversationId: conv.id,
        senderUserId: userId,
        senderRole: 'FACILITY_ADMIN',
        content: trimmed,
        isRead: false,
      },
    });
    await this.prisma.conversation.update({
      where: { id: conv.id },
      data: { lastMessageAt: new Date() },
    });

    return {
      id: msg.id,
      conversationId: msg.conversationId,
      senderUserId: msg.senderUserId,
      senderRole: msg.senderRole,
      content: msg.content,
      isMine: true,
      createdAt: msg.createdAt.toISOString(),
    };
  }

  // ─── Support Tickets (reuses existing SupportService, strictly user-scoped) ───

  async getSupportTickets(userId: string) {
    await this.resolveAuthenticatedFacility(userId);
    if (!this.supportService) {
      return [];
    }
    const res = await this.supportService.getTickets(userId, ['FACILITY_ADMIN'], {
      page: 1,
      limit: 50,
    });
    return (res.data || []).filter((t: any) => t.userId === userId);
  }

  async createSupportTicket(
    userId: string,
    body: { subject: string; description: string; category?: string; priority?: string },
  ) {
    const { user, facility } = await this.resolveAuthenticatedFacility(userId);
    if (!this.supportService) {
      throw new BadRequestException('Support service is unavailable');
    }
    const subject = String(body.subject || '').trim();
    const description = String(body.description || '').trim();
    if (subject.length < 3 || description.length < 5) {
      throw new BadRequestException('Subject and description are required');
    }
    return this.supportService.createTicket(userId, user.email || undefined, facility.name, {
      subject: `[${facility.facilityCode}] ${subject}`,
      description,
      category: (body.category || 'GENERAL') as any,
      priority: (body.priority || 'MEDIUM') as any,
    });
  }

  async replySupportTicket(userId: string, ticketId: string, message: string) {
    await this.resolveAuthenticatedFacility(userId);
    if (!this.supportService) {
      throw new BadRequestException('Support service is unavailable');
    }
    const trimmed = String(message || '').trim();
    if (!trimmed) {
      throw new BadRequestException('Reply message cannot be empty');
    }
    const ticket = await this.supportService.getTicketById(ticketId, userId, ['FACILITY_ADMIN']);
    if (!ticket || ticket.userId !== userId) {
      throw new NotFoundException('Support ticket not found for your facility');
    }
    return this.supportService.addReply(ticketId, userId, ['FACILITY_ADMIN'], { message: trimmed });
  }
}
