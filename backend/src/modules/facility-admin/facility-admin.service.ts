import {
  Injectable,
  ForbiddenException,
  NotFoundException,
  BadRequestException,
  ConflictException,
  Optional,
} from '@nestjs/common';
import * as fs from 'node:fs/promises';
import * as path from 'node:path';
import { randomUUID } from 'node:crypto';
import { DatabaseService } from '@database/database.service';
import { SupportService } from '@modules/support/application/use-cases/support.service';
import { FacilityService } from '@modules/facility/application/use-cases/facility.service';
import { AddFacilityMemberDto } from '@modules/facility/presentation/dto/register-facility.dto';
import {
  FACILITY_MODULE_KEYS,
  FACILITY_MODULES_META,
  type FacilityModuleKey,
  effectiveFacilityPermissions,
  normalizeFacilityPermissions,
  normalizeRoleCode,
  assertFacilityModuleAccess,
} from './facility-rbac';

@Injectable()
export class FacilityAdminService {
  constructor(
    private readonly prisma: DatabaseService,
    private readonly supportService?: SupportService,
    @Optional() private readonly facilityService?: FacilityService,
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
      select: {
        id: true,
        fullName: true,
        email: true,
        phone: true,
        status: true,
        avatarUrl: true,
        avatarKey: true,
      },
    });
    if (!user || !user.email) {
      throw new ForbiddenException('No Facility Admin login email associated with this account');
    }
    const normalizedEmail = user.email.trim().toLowerCase();

    // 1. Check explicit multi-admin FacilityMembership first (additive architecture)
    let facility: any = null;
    let facilityRole: 'MAIN_FACILITY_ADMIN' | 'FACILITY_MANAGER' = 'MAIN_FACILITY_ADMIN';
    let rawPermissions: unknown = [];
    let customRoleId: string | null = null;
    let customRoleName: string | null = null;
    if ((this.prisma as any).facilityMembership?.findFirst) {
      const membership = await (this.prisma as any).facilityMembership.findFirst({
        where: {
          userId: user.id,
          isActive: true,
          facility: { isDeleted: false },
        },
        include: {
          customRole: true,
          facility: {
            include: {
              departments: { orderBy: { name: 'asc' } },
              licenses: true,
              accreditations: true,
              documents: { include: { medicalAttachment: true } },
            },
          },
        },
        orderBy: { createdAt: 'asc' },
      });
      if (membership?.facility) {
        facility = membership.facility;
        const customRole = membership.customRole;
        const isAuthoritativeCustomNonMain =
          Boolean(customRole) &&
          customRole.code !== 'MAIN_FACILITY_ADMIN' &&
          !customRole.isProtected;
        facilityRole =
          membership.facilityRole === 'FACILITY_MANAGER' || isAuthoritativeCustomNonMain
            ? 'FACILITY_MANAGER'
            : 'MAIN_FACILITY_ADMIN';
        customRoleId = membership.customRoleId || null;
        customRoleName = customRole?.name || null;
        rawPermissions =
          customRole && customRole.isActive
            ? customRole.permissions
            : membership.permissions;
      }
    }

    // 2. Fall back to legacy Facility.adminLoginEmail for existing first-admin accounts
    if (!facility) {
      facility = await this.prisma.facility.findFirst({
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
    }

    if (!facility) {
      throw new ForbiddenException('No active facility is assigned to this Facility Admin account');
    }
    const permissions = effectiveFacilityPermissions(facilityRole, rawPermissions);
    return { user, facility, facilityRole, permissions, customRoleId, customRoleName };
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

  private async getMappedDoctorIds(facilityId: string): Promise<string[]> {
    const rows = await this.prisma.doctorFacility.findMany({
      where: { facilityId, isActive: true, doctor: { isDeleted: false } },
      select: { doctorId: true },
    });
    return rows.map((r) => r.doctorId);
  }

  /**
   * Shared strict facility-scoped appointment filter.
   * - Includes appointments explicitly assigned to `facilityId`.
   * - Includes legacy `facilityId = null` appointments ONLY when `doctorProfileId`
   *   belongs to the authenticated facility's active mapped doctors.
   * - Excludes soft-deleted appointments and appointments assigned to any other facility.
   */
  private buildFacilityAppointmentWhere(
    facilityId: string,
    mappedDoctorIds: string[],
  ): Record<string, any> {
    return {
      isDeleted: false,
      OR: [
        { facilityId },
        ...(mappedDoctorIds.length > 0
          ? [{ facilityId: null, doctorProfileId: { in: mappedDoctorIds } }]
          : []),
      ],
    };
  }

  /**
   * Computes start/end calendar date bounds for "today" in the facility's IANA timezone
   * (DST-safe via Intl.DateTimeFormat). Falls back to UTC if timezone is missing/invalid.
   */
  private getFacilityTodayBounds(timezone?: string | null, referenceDate: Date = new Date()) {
    let tz = (timezone || 'UTC').trim() || 'UTC';
    try {
      new Intl.DateTimeFormat('en-CA', { timeZone: tz }).format(referenceDate);
    } catch {
      tz = 'UTC';
    }
    const parts = new Intl.DateTimeFormat('en-CA', {
      timeZone: tz,
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
    }).formatToParts(referenceDate);
    const y = parts.find((p) => p.type === 'year')?.value || String(referenceDate.getUTCFullYear());
    const m = parts.find((p) => p.type === 'month')?.value || String(referenceDate.getUTCMonth() + 1).padStart(2, '0');
    const d = parts.find((p) => p.type === 'day')?.value || String(referenceDate.getUTCDate()).padStart(2, '0');
    const todayKey = `${y}-${m}-${d}`;
    const start = new Date(`${todayKey}T00:00:00.000Z`);
    const end = new Date(start.getTime() + 24 * 60 * 60 * 1000);
    return { timezone: tz, todayKey, start, end };
  }

  private async enrichRecipientAndPetNames(
    rows: Array<{ petId?: string | null; familyMemberId?: string | null }>,
  ) {
    const petIds = Array.from(new Set(rows.map((r) => r.petId).filter(Boolean) as string[]));
    const familyIds = Array.from(new Set(rows.map((r) => r.familyMemberId).filter(Boolean) as string[]));
    const petNameMap = new Map<string, string>();
    const familyNameMap = new Map<string, string>();

    if (petIds.length > 0 && (this.prisma as any).pet?.findMany) {
      const pets = await (this.prisma as any).pet.findMany({
        where: { id: { in: petIds } },
        select: { id: true, name: true },
      });
      for (const p of pets) {
        if (p?.id && p?.name) petNameMap.set(p.id, String(p.name));
      }
    }

    if (familyIds.length > 0 && (this.prisma as any).familyMember?.findMany) {
      const members = await (this.prisma as any).familyMember.findMany({
        where: { id: { in: familyIds } },
        select: { id: true, fullName: true },
      });
      for (const fm of members) {
        const name = fm?.fullName ? String(fm.fullName).trim() : '';
        if (fm?.id && name) familyNameMap.set(fm.id, name);
      }
    }

    return { petNameMap, familyNameMap };
  }

  private buildAdminAvatarUrl(user: { avatarKey?: string | null; avatarUrl?: string | null }): string | null {
    if (user.avatarKey) return '/api/v1/facility-admin/me/photo';
    const raw = typeof user.avatarUrl === 'string' ? user.avatarUrl.trim() : '';
    if (raw && /^https?:\/\//i.test(raw)) return raw;
    if (raw && raw.includes('/facility-admin/me/photo')) return raw;
    return null;
  }

  private buildFacilityLogoUrl(rawPhotoUrl?: string | null): string | null {
    const raw = typeof rawPhotoUrl === 'string' ? rawPhotoUrl.trim() : '';
    if (!raw) return null;
    if (/^https?:\/\//i.test(raw)) return raw;
    if (raw.includes('facility-logo-')) return '/api/v1/facility-admin/facility/logo';
    if (raw.includes('/facility-admin/facility/logo')) return raw;
    return null;
  }

  private getFacilityLogoDir(): string {
    return path.resolve(process.cwd(), 'data', 'uploads', 'facilities', 'logos');
  }

  async getMe(userId: string) {
    const { user, facility, facilityRole, permissions, customRoleId, customRoleName } =
      await this.resolveAuthenticatedFacility(userId);
    return {
      user: {
        id: user.id,
        fullName: (user as any).fullName || null,
        email: user.email,
        phone: user.phone,
        status: user.status,
        role: 'FACILITY_ADMIN',
        facilityRole,
        customRoleId,
        customRoleName:
          customRoleName ||
          (facilityRole === 'MAIN_FACILITY_ADMIN'
            ? 'Main Facility Admin'
            : 'Facility Manager'),
        permissions,
        avatarUrl: this.buildAdminAvatarUrl(user as any),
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
        profilePhotoUrl: this.buildFacilityLogoUrl(facility.profilePhotoUrl),
      },
    };
  }

  async updateMe(userId: string, body: Record<string, any>) {
    const { user } = await this.resolveAuthenticatedFacility(userId);

    const blockedFields = [
      'id',
      'email',
      'passwordHash',
      'status',
      'accountVerificationStatus',
      'accountVerifiedAt',
      'accountVerificationMethod',
      'accountVerifiedById',
      'avatarUrl',
      'avatarKey',
      'role',
      'roles',
    ];
    for (const f of blockedFields) {
      if (body[f] !== undefined) {
        throw new ForbiddenException(`Cannot modify restricted account field: ${f}`);
      }
    }

    const updateData: Record<string, any> = {};
    if (body.fullName !== undefined) {
      const name = String(body.fullName ?? '').trim();
      if (name.length > 150) {
        throw new BadRequestException('Full name must be 150 characters or fewer.');
      }
      updateData.fullName = name.length > 0 ? name : null;
    }
    if (body.phone !== undefined) {
      const phone = String(body.phone ?? '').trim();
      if (!phone) {
        throw new BadRequestException('Phone number cannot be empty.');
      }
      if (!/^[+0-9()\s-]{6,25}$/.test(phone)) {
        throw new BadRequestException('Please enter a valid phone number.');
      }
      if (phone !== user.phone) {
        const conflict = await this.prisma.user.findUnique({
          where: { phone },
          select: { id: true },
        });
        if (conflict && conflict.id !== user.id) {
          throw new BadRequestException('This phone number is already associated with another account.');
        }
        updateData.phone = phone;
      }
    }

    if (Object.keys(updateData).length > 0) {
      await this.prisma.user.update({
        where: { id: user.id },
        data: updateData,
      });
    }

    return this.getMe(userId);
  }

  async uploadMyAvatar(
    userId: string,
    file?: { originalname?: string; mimetype?: string; size?: number; buffer?: Buffer },
  ) {
    const { user } = await this.resolveAuthenticatedFacility(userId);
    if (!file?.buffer || file.buffer.length === 0) {
      throw new BadRequestException('Please select an image file to upload.');
    }
    if (file.buffer.length > 5 * 1024 * 1024) {
      throw new BadRequestException('Profile photo must be 5 MB or smaller.');
    }
    const detected = this.detectAllowedImageType(file.buffer, file.mimetype, file.originalname);
    if (!detected) {
      throw new BadRequestException('Unsupported image format. Allowed: JPG, JPEG, PNG, WebP.');
    }

    const photosDir = path.resolve(process.cwd(), 'data', 'uploads', 'photos');
    await fs.mkdir(photosDir, { recursive: true });
    const safeName = `fa-admin-${user.id}-${randomUUID()}.${detected.ext}`;
    const fullPath = path.join(photosDir, safeName);
    if (!fullPath.startsWith(photosDir + path.sep)) {
      throw new BadRequestException('Invalid photo storage path.');
    }

    await fs.writeFile(fullPath, file.buffer);
    const oldKey = (user as any).avatarKey ? path.basename(String((user as any).avatarKey)) : '';

    try {
      await this.prisma.user.update({
        where: { id: user.id },
        data: {
          avatarKey: safeName,
          avatarUrl: '/api/v1/facility-admin/me/photo',
        },
      });
    } catch (err) {
      await fs.unlink(fullPath).catch(() => undefined);
      throw err;
    }

    if (oldKey && oldKey.startsWith('fa-admin-')) {
      const oldPath = path.join(photosDir, oldKey);
      if (oldPath.startsWith(photosDir + path.sep)) {
        await fs.unlink(oldPath).catch(() => undefined);
      }
    }

    return {
      avatarUrl: '/api/v1/facility-admin/me/photo',
    };
  }

  async getMyAvatarFile(userId: string): Promise<{ buffer: Buffer; contentType: string }> {
    const { user } = await this.resolveAuthenticatedFacility(userId);
    const rawKey = String((user as any).avatarKey || '').trim();
    if (!rawKey) {
      throw new NotFoundException('Profile photo not found');
    }
    const safeName = this.sanitizePhotoFilename(rawKey);
    const photosDir = path.resolve(process.cwd(), 'data', 'uploads', 'photos');
    const fullPath = path.join(photosDir, safeName);
    if (!fullPath.startsWith(photosDir + path.sep)) {
      throw new NotFoundException('Profile photo unavailable');
    }
    try {
      const buffer = await fs.readFile(fullPath);
      return { buffer, contentType: this.getImageContentType(safeName) };
    } catch {
      throw new NotFoundException('Profile photo file not found');
    }
  }

  async getDashboard(userId: string) {
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'DASHBOARD');
    const fid = facility.id;
    const { start: todayStart, end: todayEnd, todayKey, timezone: facilityTimezone } =
      this.getFacilityTodayBounds(facility.timezone);

    const doctorMappings = await this.prisma.doctorFacility.findMany({
      where: { facilityId: fid, isActive: true, doctor: { isDeleted: false } },
      include: {
        doctor: {
          select: {
            id: true,
            fullName: true,
            providerIdentifier: true,
            primarySpecialization: true,
            clinicalPracticeType: true,
            profilePhotoUrl: true,
            verificationStatus: true,
          },
        },
      },
      orderBy: [{ doctor: { clinicalPracticeType: 'asc' } }, { doctor: { fullName: 'asc' } }],
    });

    const mappedDoctorIds = doctorMappings.map((m) => m.doctor.id);
    const apptScopeWhere = this.buildFacilityAppointmentWhere(fid, mappedDoctorIds);

    const [appointments, recentAppointments] = await Promise.all([
      this.prisma.appointment.findMany({
        where: apptScopeWhere,
        select: {
          id: true,
          patientProfileId: true,
          doctorProfileId: true,
          appointmentDate: true,
          status: true,
        },
      }),
      this.prisma.appointment.findMany({
        where: apptScopeWhere,
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take: 10,
        include: {
          patientProfile: { select: { id: true, firstName: true, lastName: true } },
          doctorProfile: {
            select: {
              id: true,
              fullName: true,
              primarySpecialization: true,
              clinicalPracticeType: true,
            },
          },
        },
      }),
    ]);

    const { petNameMap, familyNameMap } = await this.enrichRecipientAndPetNames(recentAppointments);

    const patientIds = new Set<string>();
    let todaysAppointments = 0;
    let completedAppointments = 0;
    let upcomingAppointments = 0;
    let cancelledAppointments = 0;
    let inProgressAppointments = 0;
    let noShowAppointments = 0;
    const doctorApptCounts = new Map<
      string,
      { total: number; completed: number; upcoming: number; cancelled: number; inProgress: number; noShow: number }
    >();

    const completedStatuses = new Set(['COMPLETED']);
    const cancelledStatuses = new Set(['CANCELLED', 'CANCELLED_BY_PATIENT', 'CANCELLED_BY_DOCTOR', 'REJECTED']);
    const noShowStatuses = new Set(['NO_SHOW']);
    const inProgressStatuses = new Set(['IN_PROGRESS']);
    const upcomingStatuses = new Set(['PENDING', 'CONFIRMED', 'SCHEDULED', 'CHECKED_IN', 'IN_PROGRESS', 'RESCHEDULED']);

    const seenApptIds = new Set<string>();
    for (const appt of appointments) {
      if (seenApptIds.has(appt.id)) continue;
      seenApptIds.add(appt.id);

      patientIds.add(appt.patientProfileId);
      const st = String(appt.status || '').toUpperCase();
      if (appt.appointmentDate >= todayStart && appt.appointmentDate < todayEnd) {
        todaysAppointments++;
      }

      const cur = doctorApptCounts.get(appt.doctorProfileId) || {
        total: 0,
        completed: 0,
        upcoming: 0,
        cancelled: 0,
        inProgress: 0,
        noShow: 0,
      };
      cur.total++;

      if (completedStatuses.has(st)) {
        completedAppointments++;
        cur.completed++;
      } else if (cancelledStatuses.has(st)) {
        cancelledAppointments++;
        cur.cancelled++;
      } else if (noShowStatuses.has(st)) {
        noShowAppointments++;
        cur.noShow++;
      } else {
        if (inProgressStatuses.has(st)) {
          inProgressAppointments++;
          cur.inProgress++;
        }
        if (upcomingStatuses.has(st) && appt.appointmentDate >= todayStart) {
          upcomingAppointments++;
          cur.upcoming++;
        }
      }
      doctorApptCounts.set(appt.doctorProfileId, cur);
    }

    return {
      facility: {
        id: facility.id,
        name: facility.name,
        facilityCode: facility.facilityCode,
        timezone: facilityTimezone,
        todayDate: todayKey,
        verificationStatus: facility.verificationStatus,
      },
      stats: {
        totalMappedDoctors: doctorMappings.length,
        totalPatients: patientIds.size,
        todaysAppointments,
        totalAppointments: seenApptIds.size,
        completedAppointments,
        upcomingAppointments,
        cancelledAppointments,
        inProgressAppointments,
        noShowAppointments,
      },
      doctorActivity: doctorMappings.map((m) => {
        const counts = doctorApptCounts.get(m.doctor.id) || {
          total: 0,
          completed: 0,
          upcoming: 0,
          cancelled: 0,
          inProgress: 0,
          noShow: 0,
        };
        return {
          doctorId: m.doctor.id,
          fullName: m.doctor.fullName,
          providerIdentifier: m.doctor.providerIdentifier,
          specialty: m.doctor.primarySpecialization,
          clinicalPracticeType: (m.doctor as any).clinicalPracticeType || 'HUMAN_HEALTHCARE',
          profilePhotoUrl: m.doctor.profilePhotoUrl,
          verificationStatus: m.doctor.verificationStatus,
          totalAppointments: counts.total,
          completedAppointments: counts.completed,
          upcomingAppointments: counts.upcoming,
          cancelledAppointments: counts.cancelled,
          inProgressAppointments: counts.inProgress,
          noShowAppointments: counts.noShow,
        };
      }),
      recentAppointments: recentAppointments.map((a) => {
        const petName = a.petId ? petNameMap.get(a.petId) || null : null;
        const familyName = a.familyMemberId ? familyNameMap.get(a.familyMemberId) || null : null;
        const basePatientName = this.patientDisplayName(a.patientProfile);
        return {
          id: a.id,
          appointmentNumber: a.appointmentNumber,
          patientName: familyName || basePatientName,
          ownerName: basePatientName,
          petId: a.petId || null,
          petName,
          familyMemberId: a.familyMemberId || null,
          recipientType: a.recipientType || 'SELF',
          doctorName: a.doctorProfile?.fullName || 'Doctor',
          doctorSpecialty: a.doctorProfile?.primarySpecialization || '',
          doctorPracticeType: (a.doctorProfile as any)?.clinicalPracticeType || 'HUMAN_HEALTHCARE',
          appointmentDate: a.appointmentDate.toISOString().split('T')[0],
          startTime: a.startTime,
          endTime: a.endTime,
          type: a.type,
          status: a.status,
          createdAt: a.createdAt ? a.createdAt.toISOString() : undefined,
        };
      }),
    };
  }

  async getDoctors(userId: string, search?: string) {
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'DOCTOR_MANAGEMENT');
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
          where: {
            ...this.buildFacilityAppointmentWhere(fid, doctorIds),
            doctorProfileId: { in: doctorIds },
          },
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
        profilePhotoUrl: this.buildDoctorPhotoUrl(d.id, d.profilePhotoUrl),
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
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'DOCTOR_MANAGEMENT');
    const mapping = await this.assertDoctorMappedToFacility(facility.id, doctorId);
    const d = mapping.doctor;
    const { start: todayStart } = this.getFacilityTodayBounds(facility.timezone);

    const appts = await this.prisma.appointment.findMany({
      where: {
        ...this.buildFacilityAppointmentWhere(facility.id, [doctorId]),
        doctorProfileId: doctorId,
      },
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
      profilePhotoUrl: this.buildDoctorPhotoUrl(d.id, d.profilePhotoUrl),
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
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'DOCTOR_MANAGEMENT');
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
          select: {
            id: true,
            title: true,
            timezone: true,
            slotDurationMinutes: true,
            isActive: true,
            workingHours: {
              orderBy: [{ dayOfWeek: 'asc' }, { startTime: 'asc' }],
              select: {
                id: true,
                dayOfWeek: true,
                sessionType: true,
                startTime: true,
                endTime: true,
                breakStart: true,
                breakEnd: true,
                isEnabled: true,
              },
            },
          },
        })
      : [];
    const scheduleIds = schedules.map((s: any) => s.id);

    const dayOrder = [
      { dayOfWeek: 1, dayName: 'Monday' },
      { dayOfWeek: 2, dayName: 'Tuesday' },
      { dayOfWeek: 3, dayName: 'Wednesday' },
      { dayOfWeek: 4, dayName: 'Thursday' },
      { dayOfWeek: 5, dayName: 'Friday' },
      { dayOfWeek: 6, dayName: 'Saturday' },
      { dayOfWeek: 0, dayName: 'Sunday' },
    ];
    const weeklyMap = new Map<number, Array<{
      id: string;
      sessionType: string;
      startTime: string;
      endTime: string;
      breakStart: string | null;
      breakEnd: string | null;
      scheduleTitle: string;
    }>>();
    for (const sch of schedules as any[]) {
      if (sch.isActive === false) continue;
      for (const wh of sch.workingHours || []) {
        if (!wh.isEnabled) continue;
        const list = weeklyMap.get(wh.dayOfWeek) || [];
        list.push({
          id: wh.id,
          sessionType: String(wh.sessionType || 'MORNING'),
          startTime: wh.startTime,
          endTime: wh.endTime,
          breakStart: wh.breakStart || null,
          breakEnd: wh.breakEnd || null,
          scheduleTitle: sch.title || 'Schedule',
        });
        weeklyMap.set(wh.dayOfWeek, list);
      }
    }
    const weeklyTimetable = dayOrder.map(({ dayOfWeek, dayName }) => {
      const periods = (weeklyMap.get(dayOfWeek) || []).sort((a, b) =>
        a.startTime.localeCompare(b.startTime),
      );
      return {
        dayOfWeek,
        dayName,
        isAvailable: periods.length > 0,
        periods,
      };
    });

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
          ...this.buildFacilityAppointmentWhere(facility.id, [doctorId]),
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
      weeklyTimetable,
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
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'APPOINTMENTS');
    const fid = facility.id;
    const { start: todayStart, end: todayEnd } = this.getFacilityTodayBounds(facility.timezone);
    const mappedDoctorIds = await this.getMappedDoctorIds(fid);
    const baseScope = this.buildFacilityAppointmentWhere(fid, mappedDoctorIds);

    const page = Math.max(1, Number(query.page) || 1);
    const limit = Math.min(100, Math.max(1, Number(query.limit) || 20));
    const skip = (page - 1) * limit;

    const andConditions: any[] = [baseScope];
    if (query.doctorId) andConditions.push({ doctorProfileId: query.doctorId });
    if (query.patientId) andConditions.push({ patientProfileId: query.patientId });
    if (query.status && query.status.toUpperCase() !== 'ALL') {
      andConditions.push({ status: query.status.toUpperCase() });
    }
    if (query.startDate || query.endDate) {
      const dateCond: Record<string, Date> = {};
      if (query.startDate && /^\d{4}-\d{2}-\d{2}$/.test(query.startDate)) {
        dateCond.gte = new Date(`${query.startDate}T00:00:00.000Z`);
      }
      if (query.endDate && /^\d{4}-\d{2}-\d{2}$/.test(query.endDate)) {
        const end = new Date(`${query.endDate}T00:00:00.000Z`);
        end.setUTCDate(end.getUTCDate() + 1);
        dateCond.lt = end;
      }
      andConditions.push({ appointmentDate: dateCond });
    }
    if (query.search?.trim()) {
      const q = query.search.trim();
      andConditions.push({
        OR: [
          { appointmentNumber: { contains: q, mode: 'insensitive' } },
          { patientProfile: { firstName: { contains: q, mode: 'insensitive' } } },
          { patientProfile: { lastName: { contains: q, mode: 'insensitive' } } },
          { doctorProfile: { fullName: { contains: q, mode: 'insensitive' } } },
        ],
      });
    }
    const where: any = { AND: andConditions };

    const [allForStats, total, items] = await Promise.all([
      this.prisma.appointment.findMany({
        where: baseScope,
        select: { id: true, appointmentDate: true, status: true },
      }),
      this.prisma.appointment.count({ where }),
      this.prisma.appointment.findMany({
        where,
        skip,
        take: limit,
        orderBy: [{ appointmentDate: 'desc' }, { startTime: 'desc' }, { id: 'desc' }],
        include: {
          patientProfile: { select: { id: true, firstName: true, lastName: true } },
          doctorProfile: {
            select: {
              id: true,
              fullName: true,
              providerIdentifier: true,
              primarySpecialization: true,
              clinicalPracticeType: true,
            },
          },
        },
      }),
    ]);

    let today = 0;
    let upcoming = 0;
    let completed = 0;
    let cancelled = 0;
    let inProgress = 0;
    let noShow = 0;
    const seenIds = new Set<string>();
    for (const a of allForStats) {
      if (a.id && seenIds.has(a.id)) continue;
      if (a.id) seenIds.add(a.id);
      const st = String(a.status).toUpperCase();
      if (a.appointmentDate >= todayStart && a.appointmentDate < todayEnd) today++;
      if (st === 'COMPLETED') completed++;
      else if (st.includes('CANCEL') || st === 'REJECTED') cancelled++;
      else if (st === 'NO_SHOW') noShow++;
      else {
        if (st === 'IN_PROGRESS') inProgress++;
        if (a.appointmentDate >= todayStart) upcoming++;
      }
    }

    return {
      stats: {
        totalAppointments: allForStats.length,
        todaysAppointments: today,
        upcomingAppointments: upcoming,
        completedAppointments: completed,
        cancelledAppointments: cancelled,
        inProgressAppointments: inProgress,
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
        doctorPracticeType: (a.doctorProfile as any)?.clinicalPracticeType || 'HUMAN_HEALTHCARE',
        appointmentDate: a.appointmentDate.toISOString().split('T')[0],
        startTime: a.startTime,
        endTime: a.endTime,
        type: a.type,
        status: a.status,
      })),
    };
  }

  private async getScopedPatientIds(facilityId: string): Promise<string[]> {
    const mappedDoctorIds = await this.getMappedDoctorIds(facilityId);
    const rows = await this.prisma.appointment.findMany({
      where: this.buildFacilityAppointmentWhere(facilityId, mappedDoctorIds),
      select: { patientProfileId: true },
      distinct: ['patientProfileId'],
    });
    return rows.map((r) => r.patientProfileId);
  }

  private formatAddress(p: {
    address?: string | null;
    currentAddressLine1?: string | null;
    currentAddressLine2?: string | null;
    currentCity?: string | null;
    currentState?: string | null;
    currentPostalCode?: string | null;
    currentCountry?: string | null;
  }): string | null {
    const parts = [
      p.currentAddressLine1,
      p.currentAddressLine2,
      p.currentCity,
      p.currentState,
      p.currentPostalCode,
      p.currentCountry,
    ].filter((v) => v && String(v).trim().length > 0);
    if (parts.length > 0) return parts.join(', ');
    return p.address && String(p.address).trim().length > 0 ? String(p.address).trim() : null;
  }

  private async getPetsByOwnerUserIds(ownerUserIds: string[]) {
    const unique = Array.from(new Set(ownerUserIds.filter(Boolean)));
    if (unique.length === 0 || !(this.prisma as any).pet?.findMany) return [];
    return (this.prisma as any).pet.findMany({
      where: { ownerUserId: { in: unique }, isDeleted: false },
      select: {
        id: true,
        ownerUserId: true,
        name: true,
        species: true,
        breed: true,
        gender: true,
        age: true,
        dob: true,
        weight: true,
        microchipId: true,
        photoKey: true,
        notes: true,
      },
      orderBy: { name: 'asc' },
    });
  }

  private buildDoctorPhotoUrl(doctorId: string, rawPhotoUrl?: string | null): string | null {
    const raw = typeof rawPhotoUrl === 'string' ? rawPhotoUrl.trim() : '';
    if (!raw) return null;
    if (/^https?:\/\//i.test(raw)) return raw;
    if (raw.includes('/doctors/photo/file/') || raw.includes('/photo/file/')) {
      return `/api/v1/facility-admin/doctors/${encodeURIComponent(doctorId)}/photo`;
    }
    return raw;
  }

  async getDoctorPhoto(
    userId: string,
    doctorId: string,
  ): Promise<{ buffer: Buffer; contentType: string }> {
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'DOCTOR_MANAGEMENT');
    const mapping = await this.assertDoctorMappedToFacility(facility.id, doctorId);
    const raw = typeof mapping.doctor.profilePhotoUrl === 'string'
      ? mapping.doctor.profilePhotoUrl.trim()
      : '';
    if (!raw) {
      throw new NotFoundException('Doctor profile photo not found');
    }

    const safeName = this.sanitizePhotoFilename(raw);
    const photosDir = path.resolve(process.cwd(), 'data', 'uploads', 'photos');
    const fullPath = path.join(photosDir, safeName);
    if (!fullPath.startsWith(photosDir + path.sep)) {
      throw new NotFoundException('Photo unavailable');
    }

    try {
      const buffer = await fs.readFile(fullPath);
      return { buffer, contentType: this.getImageContentType(safeName) };
    } catch {
      throw new NotFoundException('Doctor profile photo file not found');
    }
  }

  private buildSubjectPhotoUrl(
    subjectType: 'MAIN_PATIENT' | 'FAMILY_MEMBER' | 'PET',
    id: string,
    photoKey?: string | null,
    rawPhotoUrl?: string | null,
  ): string | null {
    const raw = typeof rawPhotoUrl === 'string' ? rawPhotoUrl.trim() : '';
    if (raw && /^https?:\/\//i.test(raw)) {
      return raw;
    }
    const key = typeof photoKey === 'string' ? photoKey.trim() : '';
    if (key || (raw && raw.includes('/photo/file/'))) {
      return `/api/v1/facility-admin/patients/${subjectType}/${encodeURIComponent(id)}/photo`;
    }
    return null;
  }

  private getImageContentType(filename: string): string {
    const ext = path.extname(filename).toLowerCase();
    if (ext === '.png') return 'image/png';
    if (ext === '.webp') return 'image/webp';
    return 'image/jpeg';
  }

  private sanitizePhotoFilename(rawKey: string): string {
    const base = path.basename(rawKey.trim());
    if (!base || !/^[a-zA-Z0-9._-]+\.(jpg|jpeg|png|webp)$/i.test(base)) {
      throw new NotFoundException('Photo unavailable');
    }
    return base;
  }

  async getSubjectPhoto(
    userId: string,
    subjectType: 'MAIN_PATIENT' | 'FAMILY_MEMBER' | 'PET',
    subjectId: string,
  ): Promise<{ buffer: Buffer; contentType: string }> {
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, ['PATIENT_DETAILS', 'HEALTH_RECORDS']);
    const scopedPatientIds = await this.getScopedPatientIds(facility.id);
    if (scopedPatientIds.length === 0) {
      throw new NotFoundException('Photo not found for this facility');
    }

    let candidateDir = '';
    let rawKey = '';

    if (subjectType === 'MAIN_PATIENT') {
      if (!scopedPatientIds.includes(subjectId)) {
        throw new NotFoundException('Patient is not associated with your assigned facility');
      }
      const p = await this.prisma.patientProfile.findUnique({
        where: { id: subjectId },
        select: { photoKey: true, photoUrl: true },
      });
      if (!p) throw new NotFoundException('Patient not found');
      rawKey = p.photoKey || (p.photoUrl ? path.basename(p.photoUrl) : '');
      candidateDir = path.resolve(process.cwd(), 'data', 'uploads', 'photos');
    } else if (subjectType === 'FAMILY_MEMBER') {
      const fm = (this.prisma as any).familyMember?.findFirst
        ? await (this.prisma as any).familyMember.findFirst({
            where: { id: subjectId, patientProfileId: { in: scopedPatientIds } },
            select: { photoKey: true },
          })
        : null;
      if (!fm) {
        throw new NotFoundException('Family member is not associated with your assigned facility');
      }
      rawKey = fm.photoKey || '';
      candidateDir = path.resolve(process.cwd(), 'data', 'uploads', 'family-photos');
    } else {
      const owners = await this.prisma.patientProfile.findMany({
        where: { id: { in: scopedPatientIds } },
        select: { userId: true },
      });
      const pet = (this.prisma as any).pet?.findFirst
        ? await (this.prisma as any).pet.findFirst({
            where: {
              id: subjectId,
              ownerUserId: { in: owners.map((o) => o.userId) },
              isDeleted: false,
            },
            select: { photoKey: true },
          })
        : null;
      if (!pet) {
        throw new NotFoundException('Pet is not associated with your assigned facility');
      }
      rawKey = pet.photoKey || '';
      candidateDir = path.resolve(process.cwd(), 'data', 'uploads', 'pet-photos');
    }

    if (!rawKey) {
      throw new NotFoundException('Photo not found');
    }
    const safeName = this.sanitizePhotoFilename(rawKey);
    const fullPath = path.join(candidateDir, safeName);
    if (!fullPath.startsWith(candidateDir + path.sep)) {
      throw new NotFoundException('Photo unavailable');
    }

    try {
      const buffer = await fs.readFile(fullPath);
      return { buffer, contentType: this.getImageContentType(safeName) };
    } catch {
      throw new NotFoundException('Photo file not found on storage');
    }
  }

  async getPatients(userId: string, search?: string, internalSkipModuleCheck = false) {
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    if (!internalSkipModuleCheck) {
      assertFacilityModuleAccess(facilityRole, permissions, ['PATIENTS', 'PATIENT_DETAILS']);
    }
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
                { patientNumber: { contains: search.trim(), mode: 'insensitive' } },
              ],
            }
          : {}),
      },
      select: {
        id: true,
        userId: true,
        patientNumber: true,
        firstName: true,
        lastName: true,
        gender: true,
        dateOfBirth: true,
        bloodGroup: true,
        photoUrl: true,
        photoKey: true,
        createdAt: true,
        user: { select: { email: true, phone: true } },
        familyMembers: {
          where: { status: { not: 'ARCHIVED' } },
          select: {
            id: true,
            fullName: true,
            relationship: true,
            relationshipType: true,
            phone: true,
            dateOfBirth: true,
            photoKey: true,
            status: true,
          },
          orderBy: { fullName: 'asc' },
        },
      },
      orderBy: [{ firstName: 'asc' }, { lastName: 'asc' }],
    });

    const pets = await this.getPetsByOwnerUserIds(patients.map((p: any) => p.userId));
    const petsByOwner = new Map<string, any[]>();
    for (const pet of pets) {
      const list = petsByOwner.get(pet.ownerUserId) || [];
      list.push({
        id: pet.id,
        name: pet.name,
        species: pet.species,
        breed: pet.breed || null,
        gender: pet.gender || null,
        age: pet.age ?? null,
        dob: pet.dob || null,
        photoUrl: this.buildSubjectPhotoUrl('PET', pet.id, pet.photoKey, null),
      });
      petsByOwner.set(pet.ownerUserId, list);
    }

    return patients.map((p: any) => {
      const mainName = this.patientDisplayName(p);
      const patientPets = petsByOwner.get(p.userId) || [];
      return {
        id: p.id,
        patientNumber: p.patientNumber || null,
        fullName: mainName,
        entityType: 'MAIN_PATIENT',
        relationshipLabel: 'Main Patient',
        gender: p.gender,
        dateOfBirth: p.dateOfBirth ? p.dateOfBirth.toISOString().split('T')[0] : null,
        bloodGroup: p.bloodGroup,
        email: p.user?.email || null,
        phone: p.user?.phone || null,
        photoUrl: this.buildSubjectPhotoUrl('MAIN_PATIENT', p.id, p.photoKey, p.photoUrl),
        familyMembers: (p.familyMembers || []).map((fm: any) => ({
          id: fm.id,
          fullName: fm.fullName,
          relationship: fm.relationship || fm.relationshipType || 'Family Member',
          relationshipLabel: `Family Member of ${mainName}`,
          phone: fm.phone || null,
          dateOfBirth: fm.dateOfBirth ? fm.dateOfBirth.toISOString().split('T')[0] : null,
          photoUrl: this.buildSubjectPhotoUrl('FAMILY_MEMBER', fm.id, fm.photoKey, null),
          status: fm.status,
        })),
        pets: patientPets.map((pt: any) => ({
          ...pt,
          relationshipLabel: `Pet of ${mainName}`,
        })),
        familyMembersCount: (p.familyMembers || []).length,
        petsCount: patientPets.length,
        createdAt: p.createdAt.toISOString(),
      };
    });
  }

  async getPatientSubjects(userId: string, search?: string) {
    const { facilityRole, permissions } = await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, [
      'PATIENTS',
      'PATIENT_DETAILS',
      'HEALTH_RECORDS',
      'CONSULTATIONS',
      'PRESCRIPTIONS',
    ]);
    const patients = await this.getPatients(userId, undefined, true);
    const q = (search || '').trim().toLowerCase();
    const subjects: Array<{
      key: string;
      subjectType: 'MAIN_PATIENT' | 'FAMILY_MEMBER' | 'PET';
      id: string;
      displayName: string;
      identifier: string;
      relationshipLabel: string;
      relationship?: string | null;
      mainPatientId: string;
      mainPatientName: string;
      photoUrl: string | null;
      species?: string | null;
    }> = [];

    for (const p of patients) {
      subjects.push({
        key: `MAIN_PATIENT:${p.id}`,
        subjectType: 'MAIN_PATIENT',
        id: p.id,
        displayName: p.fullName,
        identifier: p.patientNumber || p.id.slice(0, 8),
        relationshipLabel: 'Main Patient',
        mainPatientId: p.id,
        mainPatientName: p.fullName,
        photoUrl: p.photoUrl || null,
      });
      for (const fm of p.familyMembers || []) {
        subjects.push({
          key: `FAMILY_MEMBER:${fm.id}`,
          subjectType: 'FAMILY_MEMBER',
          id: fm.id,
          displayName: fm.fullName,
          identifier: fm.id.slice(0, 8),
          relationshipLabel: `Family Member of ${p.fullName}`,
          relationship: fm.relationship,
          mainPatientId: p.id,
          mainPatientName: p.fullName,
          photoUrl: fm.photoUrl || null,
        });
      }
      for (const pt of p.pets || []) {
        subjects.push({
          key: `PET:${pt.id}`,
          subjectType: 'PET',
          id: pt.id,
          displayName: pt.name,
          identifier: pt.id.slice(0, 8),
          relationshipLabel: `Pet of ${p.fullName}`,
          mainPatientId: p.id,
          mainPatientName: p.fullName,
          photoUrl: pt.photoUrl || null,
          species: pt.species || null,
        });
      }
    }

    if (!q) return subjects;
    return subjects.filter(
      (s) =>
        s.displayName.toLowerCase().includes(q) ||
        s.identifier.toLowerCase().includes(q) ||
        s.id.toLowerCase().includes(q) ||
        s.mainPatientName.toLowerCase().includes(q) ||
        s.relationshipLabel.toLowerCase().includes(q),
    );
  }

  async getPatientDetail(
    userId: string,
    patientId: string,
    subjectType?: 'MAIN_PATIENT' | 'FAMILY_MEMBER' | 'PET',
  ) {
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, ['PATIENTS', 'PATIENT_DETAILS']);
    const mappedDoctorIds = await this.getMappedDoctorIds(facility.id);
    const apptScope = this.buildFacilityAppointmentWhere(facility.id, mappedDoctorIds);
    const scopedPatientIds = await this.getScopedPatientIds(facility.id);

    const resolvedType = subjectType || 'MAIN_PATIENT';

    if (resolvedType === 'FAMILY_MEMBER') {
      if (!(this.prisma as any).familyMember?.findFirst) {
        throw new NotFoundException('Family member profile is unavailable');
      }
      const fm = await (this.prisma as any).familyMember.findFirst({
        where: {
          id: patientId,
          patientProfileId: { in: scopedPatientIds },
        },
        include: {
          patientProfile: { select: { id: true, firstName: true, lastName: true, patientNumber: true } },
        },
      });
      if (!fm) {
        throw new NotFoundException('Family member is not associated with your assigned facility');
      }
      const mainName = this.patientDisplayName(fm.patientProfile);
      const appointments = await this.prisma.appointment.findMany({
        where: { ...apptScope, familyMemberId: fm.id },
        orderBy: [{ appointmentDate: 'desc' }, { startTime: 'desc' }],
        include: { doctorProfile: { select: { id: true, fullName: true, primarySpecialization: true } } },
      });
      return {
        id: fm.id,
        entityType: 'FAMILY_MEMBER',
        relationshipLabel: `Family Member of ${mainName}`,
        relationship: fm.relationship || fm.relationshipType || null,
        fullName: fm.fullName,
        phone: fm.phone || null,
        dateOfBirth: fm.dateOfBirth ? fm.dateOfBirth.toISOString().split('T')[0] : null,
        photoUrl: this.buildSubjectPhotoUrl('FAMILY_MEMBER', fm.id, fm.photoKey, null),
        status: fm.status,
        notes: fm.notes || null,
        mainPatient: {
          id: fm.patientProfileId,
          fullName: mainName,
          patientNumber: fm.patientProfile?.patientNumber || null,
        },
        familyMembers: [],
        pets: [],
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

    if (resolvedType === 'PET') {
      if (!(this.prisma as any).pet?.findFirst) {
        throw new NotFoundException('Pet profile is unavailable');
      }
      const scopedOwners = scopedPatientIds.length
        ? await this.prisma.patientProfile.findMany({
            where: { id: { in: scopedPatientIds } },
            select: { id: true, userId: true, firstName: true, lastName: true, patientNumber: true },
          })
        : [];
      const ownerUserIds = scopedOwners.map((o) => o.userId);
      const pet = await (this.prisma as any).pet.findFirst({
        where: {
          id: patientId,
          ownerUserId: { in: ownerUserIds },
          isDeleted: false,
        },
      });
      if (!pet) {
        throw new NotFoundException('Pet is not associated with your assigned facility');
      }
      const ownerProfile = scopedOwners.find((o) => o.userId === pet.ownerUserId);
      const mainName = this.patientDisplayName(ownerProfile);
      const appointments = await this.prisma.appointment.findMany({
        where: { ...apptScope, petId: pet.id },
        orderBy: [{ appointmentDate: 'desc' }, { startTime: 'desc' }],
        include: { doctorProfile: { select: { id: true, fullName: true, primarySpecialization: true } } },
      });
      return {
        id: pet.id,
        entityType: 'PET',
        relationshipLabel: `Pet of ${mainName}`,
        fullName: pet.name,
        species: pet.species,
        breed: pet.breed || null,
        gender: pet.gender || null,
        age: pet.age ?? null,
        dateOfBirth: pet.dob || null,
        weight: pet.weight ?? null,
        microchipId: pet.microchipId || null,
        notes: pet.notes || null,
        photoUrl: this.buildSubjectPhotoUrl('PET', pet.id, pet.photoKey, null),
        mainPatient: ownerProfile
          ? {
              id: ownerProfile.id,
              fullName: mainName,
              patientNumber: ownerProfile.patientNumber || null,
            }
          : null,
        familyMembers: [],
        pets: [],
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

    const hasAppt = await this.prisma.appointment.findFirst({
      where: { ...apptScope, patientProfileId: patientId },
      select: { id: true },
    });
    if (!hasAppt) {
      throw new NotFoundException('Patient is not associated with your assigned facility');
    }
    const patient = await this.prisma.patientProfile.findUnique({
      where: { id: patientId },
      select: {
        id: true,
        userId: true,
        patientNumber: true,
        firstName: true,
        lastName: true,
        gender: true,
        dateOfBirth: true,
        bloodGroup: true,
        photoUrl: true,
        photoKey: true,
        address: true,
        currentAddressLine1: true,
        currentAddressLine2: true,
        currentCity: true,
        currentState: true,
        currentPostalCode: true,
        currentCountry: true,
        knownAllergies: true,
        chronicConditions: true,
        heightCm: true,
        weightKg: true,
        createdAt: true,
        user: { select: { email: true, phone: true } },
        familyMembers: {
          where: { status: { not: 'ARCHIVED' } },
          select: {
            id: true,
            fullName: true,
            relationship: true,
            relationshipType: true,
            phone: true,
            dateOfBirth: true,
            photoKey: true,
            status: true,
          },
          orderBy: { fullName: 'asc' },
        },
      },
    });
    if (!patient) throw new NotFoundException('Patient not found');
    const mainName = this.patientDisplayName(patient);
    const [appointments, pets] = await Promise.all([
      this.prisma.appointment.findMany({
        where: { ...apptScope, patientProfileId: patientId },
        orderBy: [{ appointmentDate: 'desc' }, { startTime: 'desc' }],
        include: { doctorProfile: { select: { id: true, fullName: true, primarySpecialization: true } } },
      }),
      this.getPetsByOwnerUserIds([patient.userId]),
    ]);

    return {
      id: patient.id,
      entityType: 'MAIN_PATIENT',
      relationshipLabel: 'Main Patient',
      patientNumber: patient.patientNumber || null,
      fullName: mainName,
      gender: patient.gender,
      bloodGroup: patient.bloodGroup,
      email: patient.user?.email || null,
      phone: patient.user?.phone || null,
      address: this.formatAddress(patient),
      photoUrl: this.buildSubjectPhotoUrl('MAIN_PATIENT', patient.id, (patient as any).photoKey, patient.photoUrl),
      heightCm: patient.heightCm ?? null,
      weightKg: patient.weightKg ?? null,
      knownAllergies: patient.knownAllergies || [],
      chronicConditions: patient.chronicConditions || [],
      createdAt: patient.createdAt,
      dateOfBirth: patient.dateOfBirth ? patient.dateOfBirth.toISOString().split('T')[0] : null,
      familyMembers: (patient.familyMembers || []).map((fm: any) => ({
        id: fm.id,
        fullName: fm.fullName,
        relationship: fm.relationship || fm.relationshipType || 'Family Member',
        relationshipLabel: `Family Member of ${mainName}`,
        phone: fm.phone || null,
        dateOfBirth: fm.dateOfBirth ? fm.dateOfBirth.toISOString().split('T')[0] : null,
        photoUrl: this.buildSubjectPhotoUrl('FAMILY_MEMBER', fm.id, fm.photoKey, null),
        status: fm.status,
      })),
      pets: pets.map((pet: any) => ({
        id: pet.id,
        name: pet.name,
        species: pet.species,
        breed: pet.breed || null,
        gender: pet.gender || null,
        age: pet.age ?? null,
        dob: pet.dob || null,
        photoUrl: this.buildSubjectPhotoUrl('PET', pet.id, pet.photoKey, null),
        relationshipLabel: `Pet of ${mainName}`,
      })),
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

  async getHealthRecords(
    userId: string,
    subjectType?: 'MAIN_PATIENT' | 'FAMILY_MEMBER' | 'PET',
    subjectId?: string,
  ) {
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'HEALTH_RECORDS');
    const patientIds = await this.getScopedPatientIds(facility.id);
    if (patientIds.length === 0) return [];

    const parseOcrMeta = (clinicalNotes?: string | null): Record<string, any> | null => {
      if (!clinicalNotes || typeof clinicalNotes !== 'string') return null;
      const trimmed = clinicalNotes.trim();
      if (!trimmed.startsWith('{')) return null;
      try {
        const parsed = JSON.parse(trimmed);
        return parsed && typeof parsed === 'object' ? parsed : null;
      } catch {
        return null;
      }
    };

    const classifyMedicalRecordMetadata = (r: {
      sourceType?: string | null;
      chiefComplaint?: string | null;
      clinicalNotes?: string | null;
    }): {
      category: 'MEDICAL' | 'DENTAL' | 'VISION';
      subcategory: 'LAB_REPORT' | 'PRESCRIPTION' | 'IMMUNIZATION' | null;
    } => {
      const ocr = parseOcrMeta(r.clinicalNotes);
      const docType = String(ocr?.documentType || '').trim().toLowerCase();
      const selectedSub = String(ocr?.selectedSubCategory || '').trim().toLowerCase();
      const ocrCategory = String(ocr?.category || ocr?.domain || '').trim().toLowerCase();
      const ocrFacility = String(ocr?.facilityName || '').trim().toLowerCase();
      const ocrDoctor = String(ocr?.attendingDoctor || '').trim().toLowerCase();
      const complaint = String(r.chiefComplaint || '').trim().toLowerCase();
      const source = String(r.sourceType || '').trim().toLowerCase();

      const dentalPattern = /\b(dental|dentist|tooth|teeth|oral|orthodont\w*|bitewing|prophylaxis|periodont\w*|caries|endodont\w*|dds|dmd)\b/i;
      const visionPattern = /\b(vision|optom\w*|orthopt\w*|ophthalm\w*|retinal|optical|eye\s*(?:&|and)\s*vision|eye\s+care|eye\s+exam\w*|visual\s+acuity|od)\b/i;

      // 1. Respect explicit structured category/domain metadata first, then other reliable structured fields
      let category: 'MEDICAL' | 'DENTAL' | 'VISION' = 'MEDICAL';
      if (ocrCategory) {
        if (dentalPattern.test(ocrCategory)) category = 'DENTAL';
        else if (visionPattern.test(ocrCategory)) category = 'VISION';
      } else {
        const domainText = `${docType} ${complaint} ${ocrFacility} ${ocrDoctor}`;
        if (dentalPattern.test(domainText)) {
          category = 'DENTAL';
        } else if (visionPattern.test(domainText)) {
          category = 'VISION';
        }
      }

      // 2. Subcategory classification (independent of main category; strictly 3 subcategories or null)
      let subcategory: 'LAB_REPORT' | 'PRESCRIPTION' | 'IMMUNIZATION' | null = null;
      if (
        docType === 'lab report' ||
        docType === 'laboratory report' ||
        selectedSub === 'lab report' ||
        complaint === 'lab_report' ||
        complaint === 'lab report' ||
        source.includes('lab')
      ) {
        subcategory = 'LAB_REPORT';
      } else if (
        docType === 'prescription' ||
        selectedSub === 'prescription' ||
        source.includes('prescri') ||
        complaint.startsWith('rx:') ||
        complaint.startsWith('prescription')
      ) {
        subcategory = 'PRESCRIPTION';
      } else if (
        docType.includes('immun') ||
        docType.includes('vaccin') ||
        selectedSub.includes('immun') ||
        selectedSub.includes('vaccin') ||
        complaint === 'vaccination' ||
        complaint === 'immunization' ||
        source.includes('immun') ||
        source.includes('vaccin')
      ) {
        subcategory = 'IMMUNIZATION';
      }

      return { category, subcategory };
    };

    // Strict subject-isolated mode (patient-first workflow with hierarchical categories)
    if (subjectType && subjectId) {
      if (subjectType === 'MAIN_PATIENT' || subjectType === 'FAMILY_MEMBER') {
        let subjectName = '';
        let medWhere: Record<string, any>;
        let childWhere: Record<string, any>;
        let rxWhere: Record<string, any>;

        if (subjectType === 'MAIN_PATIENT') {
          if (!patientIds.includes(subjectId)) {
            throw new NotFoundException('Patient is not associated with your assigned facility');
          }
          const pat = await this.prisma.patientProfile.findUnique({
            where: { id: subjectId },
            select: { firstName: true, lastName: true },
          });
          subjectName = this.patientDisplayName(pat);
          medWhere = { patientProfileId: subjectId, familyMemberId: null, petId: null, isDeleted: false };
          childWhere = { patientProfileId: subjectId, familyMemberId: null };
          rxWhere = { patientProfileId: subjectId, familyMemberId: null };
        } else {
          const fm = (this.prisma as any).familyMember?.findFirst
            ? await (this.prisma as any).familyMember.findFirst({
                where: { id: subjectId, patientProfileId: { in: patientIds } },
                select: { id: true, fullName: true },
              })
            : null;
          if (!fm) {
            throw new NotFoundException('Family member is not associated with your assigned facility');
          }
          subjectName = fm.fullName;
          medWhere = { familyMemberId: fm.id, petId: null, isDeleted: false };
          childWhere = { familyMemberId: fm.id };
          rxWhere = { familyMemberId: fm.id };
        }

        const [medRecords, labReports, prescriptions, vaccinations, dentalRecords, visionRecords] =
          await Promise.all([
            this.prisma.medicalRecord.findMany({
              where: medWhere,
              orderBy: { createdAt: 'desc' },
              take: 100,
              select: {
                id: true,
                title: true,
                sourceType: true,
                chiefComplaint: true,
                clinicalNotes: true,
                status: true,
                createdAt: true,
              },
            }),
            (this.prisma as any).laboratoryReport?.findMany
              ? (this.prisma as any).laboratoryReport.findMany({
                  where: childWhere,
                  orderBy: { reportedDate: 'desc' },
                  take: 100,
                  select: { id: true, laboratoryName: true, specimenType: true, sourceType: true, status: true, reportedDate: true, createdAt: true },
                })
              : Promise.resolve([]),
            (this.prisma as any).prescription?.findMany
              ? (this.prisma as any).prescription.findMany({
                  where: rxWhere,
                  orderBy: { createdAt: 'desc' },
                  take: 100,
                  select: { id: true, title: true, diagnosis: true, status: true, prescribedAt: true, createdAt: true },
                })
              : Promise.resolve([]),
            (this.prisma as any).vaccinationRecord?.findMany
              ? (this.prisma as any).vaccinationRecord.findMany({
                  where: { ...childWhere, isDeleted: false },
                  orderBy: { createdAt: 'desc' },
                  take: 100,
                  select: {
                    id: true,
                    doseNumber: true,
                    status: true,
                    facilityName: true,
                    administeredDate: true,
                    createdAt: true,
                    vaccine: { select: { name: true } },
                  },
                })
              : Promise.resolve([]),
            (this.prisma as any).dentalRecord?.findMany
              ? (this.prisma as any).dentalRecord.findMany({
                  where: { ...childWhere, isArchived: false },
                  orderBy: { treatmentDate: 'desc' },
                  take: 100,
                  select: { id: true, procedureName: true, toothNumber: true, status: true, treatmentDate: true, createdAt: true },
                })
              : Promise.resolve([]),
            (this.prisma as any).visionRecord?.findMany
              ? (this.prisma as any).visionRecord.findMany({
                  where: { ...childWhere, isArchived: false },
                  orderBy: { examinationDate: 'desc' },
                  take: 100,
                  select: { id: true, clinicalNotes: true, recommendations: true, status: true, examinationDate: true, createdAt: true },
                })
              : Promise.resolve([]),
          ]);

        const unified = [
          ...medRecords.map((r) => {
            const cls = classifyMedicalRecordMetadata(r);
            return {
              id: r.id,
              title: r.title,
              category: cls.category,
              subcategory: cls.subcategory,
              recordType: r.sourceType || 'MEDICAL_RECORD',
              sourceType: r.sourceType || 'UPLOAD',
              recordDate: r.createdAt.toISOString().split('T')[0],
              status: r.status,
              patientId: subjectId,
              patientName: subjectName,
              createdAt: r.createdAt.toISOString(),
            };
          }),
          ...labReports.map((l: any) => ({
            id: `lab-${l.id}`,
            title: l.laboratoryName
              ? `${l.laboratoryName}${l.specimenType ? ` — ${l.specimenType}` : ''}`
              : 'Laboratory Report',
            category: 'MEDICAL' as const,
            subcategory: 'LAB_REPORT' as const,
            recordType: 'LAB_REPORT',
            sourceType: l.sourceType || 'LABORATORY',
            recordDate: (l.reportedDate || l.createdAt).toISOString().split('T')[0],
            status: l.status || 'FINAL',
            patientId: subjectId,
            patientName: subjectName,
            createdAt: (l.reportedDate || l.createdAt).toISOString(),
          })),
          ...prescriptions.map((rx: any) => ({
            id: `rx-${rx.id}`,
            title: rx.title || rx.diagnosis || 'Prescription',
            category: 'MEDICAL' as const,
            subcategory: 'PRESCRIPTION' as const,
            recordType: 'PRESCRIPTION',
            sourceType: 'PRESCRIPTION',
            recordDate: (rx.prescribedAt || rx.createdAt).toISOString().split('T')[0],
            status: rx.status || 'ACTIVE',
            patientId: subjectId,
            patientName: subjectName,
            createdAt: (rx.prescribedAt || rx.createdAt).toISOString(),
          })),
          ...vaccinations.map((v: any) => ({
            id: `vac-${v.id}`,
            title: v.vaccine?.name
              ? `${v.vaccine.name}${v.doseNumber ? ` (Dose ${v.doseNumber})` : ''}`
              : `Immunization${v.doseNumber ? ` (Dose ${v.doseNumber})` : ''}`,
            category: 'MEDICAL' as const,
            subcategory: 'IMMUNIZATION' as const,
            recordType: 'IMMUNIZATION',
            sourceType: v.facilityName || 'IMMUNIZATION',
            recordDate: (v.administeredDate || v.createdAt).toISOString().split('T')[0],
            status: v.status || 'COMPLETED',
            patientId: subjectId,
            patientName: subjectName,
            createdAt: (v.administeredDate || v.createdAt).toISOString(),
          })),
          ...dentalRecords.map((d: any) => ({
            id: `den-${d.id}`,
            title: d.procedureName
              ? `${d.procedureName}${d.toothNumber ? ` (Tooth ${d.toothNumber})` : ''}`
              : 'Dental Record',
            category: 'DENTAL' as const,
            subcategory: null,
            recordType: 'DENTAL_RECORD',
            sourceType: 'DENTAL',
            recordDate: (d.treatmentDate || d.createdAt).toISOString().split('T')[0],
            status: d.status || 'COMPLETED',
            patientId: subjectId,
            patientName: subjectName,
            createdAt: (d.treatmentDate || d.createdAt).toISOString(),
          })),
          ...visionRecords.map((vr: any) => ({
            id: `vis-${vr.id}`,
            title: vr.recommendations || vr.clinicalNotes || 'Vision Examination',
            category: 'VISION' as const,
            subcategory: null,
            recordType: 'VISION_RECORD',
            sourceType: 'VISION',
            recordDate: (vr.examinationDate || vr.createdAt).toISOString().split('T')[0],
            status: vr.status || 'FINAL',
            patientId: subjectId,
            patientName: subjectName,
            createdAt: (vr.examinationDate || vr.createdAt).toISOString(),
          })),
        ];

        return unified.sort((a, b) => b.createdAt.localeCompare(a.createdAt));
      }

      if (subjectType === 'PET') {
        const owners = await this.prisma.patientProfile.findMany({
          where: { id: { in: patientIds } },
          select: { id: true, userId: true },
        });
        const ownerUserIds = owners.map((o) => o.userId);
        const pet = (this.prisma as any).pet?.findFirst
          ? await (this.prisma as any).pet.findFirst({
              where: { id: subjectId, ownerUserId: { in: ownerUserIds }, isDeleted: false },
              select: { id: true, name: true },
            })
          : null;
        if (!pet) {
          throw new NotFoundException('Pet is not associated with your assigned facility');
        }
        const [medRecords, petClinicalRecords, petVaccinations] = await Promise.all([
          this.prisma.medicalRecord.findMany({
            where: { petId: pet.id, isDeleted: false },
            orderBy: { createdAt: 'desc' },
            take: 100,
            select: {
              id: true,
              title: true,
              sourceType: true,
              chiefComplaint: true,
              clinicalNotes: true,
              status: true,
              createdAt: true,
            },
          }),
          (this.prisma as any).petClinicalRecord?.findMany
            ? (this.prisma as any).petClinicalRecord.findMany({
                where: { petId: pet.id },
                orderBy: { createdAt: 'desc' },
                take: 100,
                select: {
                  id: true,
                  diagnosis: true,
                  doctorName: true,
                  createdAt: true,
                },
              })
            : Promise.resolve([]),
          (this.prisma as any).petVaccination?.findMany
            ? (this.prisma as any).petVaccination.findMany({
                where: { petId: pet.id },
                orderBy: { createdAt: 'desc' },
                take: 100,
                select: {
                  id: true,
                  vaccineName: true,
                  administeredDate: true,
                  clinicName: true,
                  createdAt: true,
                },
              })
            : Promise.resolve([]),
        ]);
        const combined = [
          ...medRecords.map((r) => {
            const cls = classifyMedicalRecordMetadata(r);
            return {
              id: r.id,
              title: r.title,
              category: cls.category,
              subcategory: cls.subcategory,
              recordType: r.sourceType || 'PET_MEDICAL_RECORD',
              sourceType: r.sourceType || 'UPLOAD',
              recordDate: r.createdAt.toISOString().split('T')[0],
              status: r.status,
              patientId: pet.id,
              patientName: pet.name,
              createdAt: r.createdAt.toISOString(),
            };
          }),
          ...petClinicalRecords.map((pr: any) => ({
            id: `pcr-${pr.id}`,
            title: pr.diagnosis || 'Veterinary Clinical Record',
            category: 'MEDICAL' as const,
            subcategory: null,
            recordType: 'VETERINARY_CLINICAL',
            sourceType: pr.doctorName ? `Dr. ${pr.doctorName}` : 'VETERINARY_VISIT',
            recordDate: pr.createdAt.toISOString().split('T')[0],
            status: 'FINAL',
            patientId: pet.id,
            patientName: pet.name,
            createdAt: pr.createdAt.toISOString(),
          })),
          ...petVaccinations.map((pv: any) => ({
            id: `pvac-${pv.id}`,
            title: pv.vaccineName || 'Pet Immunization',
            category: 'MEDICAL' as const,
            subcategory: 'IMMUNIZATION' as const,
            recordType: 'PET_IMMUNIZATION',
            sourceType: pv.clinicName || 'VETERINARY_IMMUNIZATION',
            recordDate: pv.administeredDate || pv.createdAt.toISOString().split('T')[0],
            status: 'COMPLETED',
            patientId: pet.id,
            patientName: pet.name,
            createdAt: pv.createdAt.toISOString(),
          })),
        ];
        return combined.sort((a, b) => b.createdAt.localeCompare(a.createdAt));
      }
    }

    // Backwards-compatible fallback when no subject filter is supplied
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
        chiefComplaint: true,
        clinicalNotes: true,
        status: true,
        patientProfileId: true,
        patientProfile: { select: { firstName: true, lastName: true } },
        createdAt: true,
      },
    });

    return records.map((r) => {
      const cls = classifyMedicalRecordMetadata(r);
      return {
        id: r.id,
        title: r.title,
        category: cls.category,
        subcategory: cls.subcategory,
        recordType: r.sourceType || 'MEDICAL_RECORD',
        sourceType: r.sourceType || 'UPLOAD',
        recordDate: r.createdAt.toISOString().split('T')[0],
        status: r.status,
        patientId: r.patientProfileId,
        patientName: this.patientDisplayName(r.patientProfile),
        createdAt: r.createdAt.toISOString(),
      };
    });
  }

  private buildAttachmentStreamUrl(
    attachmentId: string,
    subjectType: 'MAIN_PATIENT' | 'FAMILY_MEMBER' | 'PET',
    subjectId: string,
  ): string {
    return `/api/v1/facility-admin/health-records/attachments/${encodeURIComponent(attachmentId)}?subjectType=${encodeURIComponent(subjectType)}&subjectId=${encodeURIComponent(subjectId)}`;
  }

  private getFileContentType(filename: string, fallbackMime?: string | null): string {
    const ext = path.extname(filename).toLowerCase();
    if (ext === '.pdf') return 'application/pdf';
    if (ext === '.png') return 'image/png';
    if (ext === '.webp') return 'image/webp';
    if (ext === '.jpg' || ext === '.jpeg') return 'image/jpeg';
    return fallbackMime || 'application/octet-stream';
  }

  async getHealthRecordAttachmentFile(
    userId: string,
    attachmentId: string,
    subjectType: 'MAIN_PATIENT' | 'FAMILY_MEMBER' | 'PET',
    subjectId: string,
  ): Promise<{ buffer: Buffer; contentType: string; fileName: string }> {
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'HEALTH_RECORDS');
    const scopedPatientIds = await this.getScopedPatientIds(facility.id);
    if (scopedPatientIds.length === 0) {
      throw new NotFoundException('Attachment not found for this facility');
    }

    const att = (this.prisma as any).medicalAttachment?.findFirst
      ? await (this.prisma as any).medicalAttachment.findFirst({
          where: { id: attachmentId, isDeleted: false },
          include: {
            medicalRecord: { select: { id: true, patientProfileId: true, familyMemberId: true, petId: true, isDeleted: true } },
          },
        })
      : null;

    if (!att) {
      throw new NotFoundException('Attachment not found');
    }

    // Strict facility + subject isolation check
    if (subjectType === 'MAIN_PATIENT') {
      if (!scopedPatientIds.includes(subjectId)) {
        throw new NotFoundException('Patient is not associated with your assigned facility');
      }
      if (att.patientProfileId !== subjectId || att.familyMemberId || att.medicalRecord?.petId) {
        throw new NotFoundException('Attachment does not belong to the selected patient');
      }
    } else if (subjectType === 'FAMILY_MEMBER') {
      const fm = (this.prisma as any).familyMember?.findFirst
        ? await (this.prisma as any).familyMember.findFirst({
            where: { id: subjectId, patientProfileId: { in: scopedPatientIds } },
            select: { id: true },
          })
        : null;
      if (!fm || att.familyMemberId !== fm.id) {
        throw new NotFoundException('Attachment does not belong to the selected family member');
      }
    } else {
      const owners = await this.prisma.patientProfile.findMany({
        where: { id: { in: scopedPatientIds } },
        select: { userId: true },
      });
      const pet = (this.prisma as any).pet?.findFirst
        ? await (this.prisma as any).pet.findFirst({
            where: { id: subjectId, ownerUserId: { in: owners.map((o) => o.userId) }, isDeleted: false },
            select: { id: true },
          })
        : null;
      if (!pet || att.medicalRecord?.petId !== pet.id) {
        throw new NotFoundException('Attachment does not belong to the selected pet');
      }
    }

    const rawKey = String(att.storageKey || att.fileName || '').trim();
    const safeName = path.basename(rawKey);
    if (!safeName || !/^[a-zA-Z0-9._-]+\.(pdf|jpg|jpeg|png|webp)$/i.test(safeName)) {
      throw new NotFoundException('Attachment file format is unsupported or unavailable');
    }

    const attachmentsDir = path.resolve(process.cwd(), 'data', 'uploads', 'attachments');
    const fullPath = path.join(attachmentsDir, safeName);
    if (!fullPath.startsWith(attachmentsDir + path.sep)) {
      throw new NotFoundException('Attachment unavailable');
    }

    try {
      const buffer = await fs.readFile(fullPath);
      return {
        buffer,
        contentType: this.getFileContentType(safeName, att.mimeType),
        fileName: att.originalName || safeName,
      };
    } catch {
      throw new NotFoundException('Attachment file not found on storage');
    }
  }

  async getHealthRecordDetail(
    userId: string,
    recordId: string,
    subjectType: 'MAIN_PATIENT' | 'FAMILY_MEMBER' | 'PET',
    subjectId: string,
  ) {
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'HEALTH_RECORDS');
    const scopedPatientIds = await this.getScopedPatientIds(facility.id);
    if (scopedPatientIds.length === 0) {
      throw new NotFoundException('Record not found for this facility');
    }

    // Validate subject belongs to facility
    if (subjectType === 'MAIN_PATIENT') {
      if (!scopedPatientIds.includes(subjectId)) {
        throw new NotFoundException('Patient is not associated with your assigned facility');
      }
    } else if (subjectType === 'FAMILY_MEMBER') {
      const fm = (this.prisma as any).familyMember?.findFirst
        ? await (this.prisma as any).familyMember.findFirst({
            where: { id: subjectId, patientProfileId: { in: scopedPatientIds } },
            select: { id: true },
          })
        : null;
      if (!fm) throw new NotFoundException('Family member is not associated with your assigned facility');
    } else {
      const owners = await this.prisma.patientProfile.findMany({
        where: { id: { in: scopedPatientIds } },
        select: { userId: true },
      });
      const pet = (this.prisma as any).pet?.findFirst
        ? await (this.prisma as any).pet.findFirst({
            where: { id: subjectId, ownerUserId: { in: owners.map((o) => o.userId) }, isDeleted: false },
            select: { id: true },
          })
        : null;
      if (!pet) throw new NotFoundException('Pet is not associated with your assigned facility');
    }

    const mapAttachments = (atts: any[] = []) =>
      atts.map((a) => ({
        id: a.id,
        fileName: a.originalName || a.fileName || 'Document',
        mimeType: a.mimeType || 'application/octet-stream',
        url: this.buildAttachmentStreamUrl(a.id, subjectType, subjectId),
      }));

    if (recordId.startsWith('rx-')) {
      const realId = recordId.slice(3);
      const rx = (this.prisma as any).prescription?.findFirst
        ? await (this.prisma as any).prescription.findFirst({
            where: {
              id: realId,
              ...(subjectType === 'MAIN_PATIENT'
                ? { patientProfileId: subjectId, familyMemberId: null }
                : { familyMemberId: subjectId }),
            },
            include: {
              doctorProfile: { select: { fullName: true } },
              items: true,
            },
          })
        : null;
      if (!rx) throw new NotFoundException('Prescription not found');
      return {
        id: recordId,
        title: rx.title || rx.diagnosis || 'Prescription',
        category: 'MEDICAL',
        subcategory: 'PRESCRIPTION',
        status: rx.status || 'ACTIVE',
        recordDate: (rx.prescribedAt || rx.createdAt).toISOString().split('T')[0],
        sourceType: 'PRESCRIPTION',
        attachments: [],
        ocrText: null,
        structuredContent: {
          attendingDoctor: rx.doctorProfile?.fullName || null,
          documentedDiagnosis: rx.diagnosis || null,
          clinicalNotes: rx.notes || null,
          followUpInstructions: rx.followUpInstructions || null,
          medications: (rx.items || []).map((it: any) => ({
            name: it.medicationName || it.name || 'Medication',
            dosage: it.dosage || it.strength || null,
            frequency: it.frequency || null,
            duration: it.duration || null,
            instructions: it.instructions || null,
          })),
        },
      };
    }

    if (recordId.startsWith('lab-')) {
      const realId = recordId.slice(4);
      const lab = (this.prisma as any).laboratoryReport?.findFirst
        ? await (this.prisma as any).laboratoryReport.findFirst({
            where: {
              id: realId,
              ...(subjectType === 'MAIN_PATIENT'
                ? { patientProfileId: subjectId, familyMemberId: null }
                : { familyMemberId: subjectId }),
            },
            include: { attachment: true, testItems: true },
          })
        : null;
      if (!lab) throw new NotFoundException('Laboratory report not found');
      return {
        id: recordId,
        title: lab.laboratoryName
          ? `${lab.laboratoryName}${lab.specimenType ? ` — ${lab.specimenType}` : ''}`
          : 'Laboratory Report',
        category: 'MEDICAL',
        subcategory: 'LAB_REPORT',
        status: lab.status || 'FINAL',
        recordDate: (lab.reportedDate || lab.createdAt).toISOString().split('T')[0],
        sourceType: lab.sourceType || 'LABORATORY',
        attachments: lab.attachment && !lab.attachment.isDeleted ? mapAttachments([lab.attachment]) : [],
        ocrText: null,
        structuredContent: {
          facilityName: lab.laboratoryName || null,
          specimenType: lab.specimenType || null,
          clinicalNotes: lab.overallNotes || null,
          laboratoryInvestigations: (lab.testItems || []).map((t: any) => ({
            testName: t.testName,
            value: t.textValue || (t.numericValue != null ? String(t.numericValue) : null),
            unit: t.unit || null,
            referenceRange: t.referenceRange || null,
          })),
        },
      };
    }

    if (recordId.startsWith('vac-')) {
      const realId = recordId.slice(4);
      const vac = (this.prisma as any).vaccinationRecord?.findFirst
        ? await (this.prisma as any).vaccinationRecord.findFirst({
            where: {
              id: realId,
              isDeleted: false,
              ...(subjectType === 'MAIN_PATIENT'
                ? { patientProfileId: subjectId, familyMemberId: null }
                : { familyMemberId: subjectId }),
            },
            include: { vaccine: { select: { name: true } } },
          })
        : null;
      if (!vac) throw new NotFoundException('Vaccination record not found');
      return {
        id: recordId,
        title: vac.vaccine?.name ? `${vac.vaccine.name} (Dose ${vac.doseNumber || 1})` : 'Immunization',
        category: 'MEDICAL',
        subcategory: 'IMMUNIZATION',
        status: vac.status || 'COMPLETED',
        recordDate: (vac.administeredDate || vac.createdAt).toISOString().split('T')[0],
        sourceType: vac.facilityName || 'IMMUNIZATION',
        attachments: [],
        ocrText: null,
        structuredContent: {
          vaccineName: vac.vaccine?.name || null,
          doseNumber: vac.doseNumber || null,
          facilityName: vac.facilityName || null,
          administeredBy: vac.administeredBy || null,
          batchNumber: vac.batchNumber || null,
          clinicalNotes: vac.notes || null,
        },
      };
    }

    if (recordId.startsWith('den-')) {
      const realId = recordId.slice(4);
      const d = (this.prisma as any).dentalRecord?.findFirst
        ? await (this.prisma as any).dentalRecord.findFirst({
            where: {
              id: realId,
              isArchived: false,
              ...(subjectType === 'MAIN_PATIENT'
                ? { patientProfileId: subjectId, familyMemberId: null }
                : { familyMemberId: subjectId }),
            },
            include: { attachments: { where: { isDeleted: false } } },
          })
        : null;
      if (!d) throw new NotFoundException('Dental record not found');
      return {
        id: recordId,
        title: d.procedureName ? `${d.procedureName}${d.toothNumber ? ` (Tooth ${d.toothNumber})` : ''}` : 'Dental Record',
        category: 'DENTAL',
        subcategory: null,
        status: d.status || 'COMPLETED',
        recordDate: (d.treatmentDate || d.createdAt).toISOString().split('T')[0],
        sourceType: 'DENTAL',
        attachments: mapAttachments(d.attachments),
        ocrText: null,
        structuredContent: {
          procedureName: d.procedureName || null,
          toothNumber: d.toothNumber || null,
          toothSurface: d.toothSurface || null,
          clinicalNotes: d.clinicalFindings || null,
        },
      };
    }

    if (recordId.startsWith('vis-')) {
      const realId = recordId.slice(4);
      const vr = (this.prisma as any).visionRecord?.findFirst
        ? await (this.prisma as any).visionRecord.findFirst({
            where: {
              id: realId,
              isArchived: false,
              ...(subjectType === 'MAIN_PATIENT'
                ? { patientProfileId: subjectId, familyMemberId: null }
                : { familyMemberId: subjectId }),
            },
            include: { attachments: { where: { isDeleted: false } } },
          })
        : null;
      if (!vr) throw new NotFoundException('Vision record not found');
      return {
        id: recordId,
        title: vr.recommendations || vr.clinicalNotes || 'Vision Examination',
        category: 'VISION',
        subcategory: null,
        status: vr.status || 'FINAL',
        recordDate: (vr.examinationDate || vr.createdAt).toISOString().split('T')[0],
        sourceType: 'VISION',
        attachments: mapAttachments(vr.attachments),
        ocrText: null,
        structuredContent: {
          clinicalNotes: vr.clinicalNotes || null,
          recommendations: vr.recommendations || null,
          rightEyeOd: {
            sphere: vr.odSphere ?? null,
            cylinder: vr.odCylinder ?? null,
            axis: vr.odAxis ?? null,
            visualAcuity: vr.odVisualAcuity || null,
          },
          leftEyeOs: {
            sphere: vr.osSphere ?? null,
            cylinder: vr.osCylinder ?? null,
            axis: vr.osAxis ?? null,
            visualAcuity: vr.osVisualAcuity || null,
          },
        },
      };
    }

    if (recordId.startsWith('pcr-')) {
      const realId = recordId.slice(4);
      const pr = (this.prisma as any).petClinicalRecord?.findFirst
        ? await (this.prisma as any).petClinicalRecord.findFirst({
            where: { id: realId, petId: subjectId },
          })
        : null;
      if (!pr) throw new NotFoundException('Pet clinical record not found');
      return {
        id: recordId,
        title: pr.diagnosis || 'Veterinary Clinical Record',
        category: 'MEDICAL',
        subcategory: null,
        status: 'FINAL',
        recordDate: pr.createdAt.toISOString().split('T')[0],
        sourceType: pr.doctorName ? `Dr. ${pr.doctorName}` : 'VETERINARY_VISIT',
        attachments: [],
        ocrText: null,
        structuredContent: {
          attendingDoctor: pr.doctorName || null,
          documentedDiagnosis: pr.diagnosis || null,
          treatmentPlan: pr.treatmentPlan || null,
          clinicalNotes: pr.notes || null,
          vitals: {
            weightKg: pr.weightKg ?? null,
            temperatureC: pr.temperatureC ?? null,
          },
        },
      };
    }

    if (recordId.startsWith('pvac-')) {
      const realId = recordId.slice(5);
      const pv = (this.prisma as any).petVaccination?.findFirst
        ? await (this.prisma as any).petVaccination.findFirst({
            where: { id: realId, petId: subjectId },
          })
        : null;
      if (!pv) throw new NotFoundException('Pet vaccination record not found');
      return {
        id: recordId,
        title: pv.vaccineName || 'Pet Immunization',
        category: 'MEDICAL',
        subcategory: 'IMMUNIZATION',
        status: 'COMPLETED',
        recordDate: pv.administeredDate || pv.createdAt.toISOString().split('T')[0],
        sourceType: pv.clinicName || 'VETERINARY_IMMUNIZATION',
        attachments: [],
        ocrText: null,
        structuredContent: {
          vaccineName: pv.vaccineName || null,
          facilityName: pv.clinicName || null,
          veterinarian: pv.veterinarian || null,
          dose: pv.dose || null,
          batchNumber: pv.batchNumber || null,
          clinicalNotes: pv.notes || null,
        },
      };
    }

    // Default: MedicalRecord (UUID)
    const mrWhere: Record<string, any> = { id: recordId, isDeleted: false };
    if (subjectType === 'MAIN_PATIENT') {
      mrWhere.patientProfileId = subjectId;
      mrWhere.familyMemberId = null;
      mrWhere.petId = null;
    } else if (subjectType === 'FAMILY_MEMBER') {
      mrWhere.familyMemberId = subjectId;
      mrWhere.petId = null;
    } else {
      mrWhere.petId = subjectId;
    }

    const mr = await this.prisma.medicalRecord.findFirst({
      where: mrWhere,
      include: {
        attachments: { where: { isDeleted: false }, orderBy: { createdAt: 'desc' } },
      },
    });
    if (!mr) throw new NotFoundException('Health record not found');

    let parsedOcr: Record<string, any> | null = null;
    if (mr.clinicalNotes && typeof mr.clinicalNotes === 'string' && mr.clinicalNotes.trim().startsWith('{')) {
      try {
        const obj = JSON.parse(mr.clinicalNotes.trim());
        if (obj && typeof obj === 'object') parsedOcr = obj;
      } catch {
        parsedOcr = null;
      }
    }

    const docType = String(parsedOcr?.documentType || '').trim().toLowerCase();
    const selectedSub = String(parsedOcr?.selectedSubCategory || '').trim().toLowerCase();
    const ocrCategory = String(parsedOcr?.category || parsedOcr?.domain || '').trim().toLowerCase();
    const ocrFacility = String(parsedOcr?.facilityName || '').trim().toLowerCase();
    const ocrDoctor = String(parsedOcr?.attendingDoctor || '').trim().toLowerCase();
    const complaint = String(mr.chiefComplaint || '').trim().toLowerCase();
    const source = String(mr.sourceType || '').trim().toLowerCase();
    const dentalPattern = /\b(dental|dentist|tooth|teeth|oral|orthodont\w*|bitewing|prophylaxis|periodont\w*|caries|endodont\w*|dds|dmd)\b/i;
    const visionPattern = /\b(vision|optom\w*|orthopt\w*|ophthalm\w*|retinal|optical|eye\s*(?:&|and)\s*vision|eye\s+care|eye\s+exam\w*|visual\s+acuity|od)\b/i;
    let category: 'MEDICAL' | 'DENTAL' | 'VISION' = 'MEDICAL';
    if (ocrCategory) {
      if (dentalPattern.test(ocrCategory)) category = 'DENTAL';
      else if (visionPattern.test(ocrCategory)) category = 'VISION';
    } else {
      const domainText = `${docType} ${complaint} ${ocrFacility} ${ocrDoctor}`;
      if (dentalPattern.test(domainText)) category = 'DENTAL';
      else if (visionPattern.test(domainText)) category = 'VISION';
    }
    let subcategory: 'LAB_REPORT' | 'PRESCRIPTION' | 'IMMUNIZATION' | null = null;
    if (docType === 'lab report' || docType === 'laboratory report' || selectedSub === 'lab report' || complaint === 'lab_report' || complaint === 'lab report' || source.includes('lab')) {
      subcategory = 'LAB_REPORT';
    } else if (docType === 'prescription' || selectedSub === 'prescription' || source.includes('prescri') || complaint.startsWith('rx:') || complaint.startsWith('prescription')) {
      subcategory = 'PRESCRIPTION';
    } else if (docType.includes('immun') || docType.includes('vaccin') || selectedSub.includes('immun') || selectedSub.includes('vaccin') || complaint === 'vaccination' || complaint === 'immunization' || source.includes('immun') || source.includes('vaccin')) {
      subcategory = 'IMMUNIZATION';
    }

    return {
      id: mr.id,
      title: mr.title,
      category,
      subcategory,
      status: mr.status,
      recordDate: mr.createdAt.toISOString().split('T')[0],
      sourceType: mr.sourceType || 'UPLOAD',
      attachments: mapAttachments(mr.attachments),
      ocrText: parsedOcr ? null : mr.clinicalNotes || null,
      structuredContent: parsedOcr
        ? {
            ...parsedOcr,
            chiefComplaint: mr.chiefComplaint || null,
            treatmentPlan: mr.treatmentPlan || null,
            followUpInstructions: mr.followUpInstructions || null,
          }
        : mr.chiefComplaint || mr.treatmentPlan || mr.followUpInstructions
        ? {
            chiefComplaint: mr.chiefComplaint || null,
            treatmentPlan: mr.treatmentPlan || null,
            followUpInstructions: mr.followUpInstructions || null,
          }
        : null,
    };
  }

  async getConsultations(userId: string) {
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'CONSULTATIONS');
    const mappedDoctorIds = await this.getMappedDoctorIds(facility.id);
    const items = await this.prisma.appointment.findMany({
      where: this.buildFacilityAppointmentWhere(facility.id, mappedDoctorIds),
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
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'PRESCRIPTIONS');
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

  private mapOwnFacilityResponse(facility: any) {
    return {
      id: facility.id,
      name: facility.name,
      legalName: facility.legalName || null,
      facilityCode: facility.facilityCode,
      registrationNumber: facility.registrationNumber || null,
      facilityType: facility.facilityType,
      ownershipType: facility.ownershipType,
      buildingName: facility.buildingName || null,
      streetAddress: facility.streetAddress || '',
      city: facility.city || '',
      district: facility.district || null,
      state: facility.state || '',
      country: facility.country || '',
      pinCode: facility.pinCode || null,
      latitude: facility.latitude ?? null,
      longitude: facility.longitude ?? null,
      timezone: facility.timezone || 'UTC',
      billingCurrency: facility.billingCurrency || 'USD',
      phone: facility.phone || '',
      emergencyPhone: facility.emergencyPhone || null,
      email: facility.email || null,
      website: facility.website || null,
      profilePhotoUrl: this.buildFacilityLogoUrl(facility.profilePhotoUrl),
      verificationStatus: facility.verificationStatus,
      updatedAt: facility.updatedAt instanceof Date ? facility.updatedAt.toISOString() : facility.updatedAt || null,
    };
  }

  async getOwnFacility(userId: string) {
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'FACILITY_MANAGEMENT');
    return this.mapOwnFacilityResponse(facility);
  }

  async updateOwnFacility(userId: string, body: Record<string, any>) {
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'FACILITY_MANAGEMENT');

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
      'profilePhotoUrl',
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
      'registrationNumber',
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
    if (allowed.registrationNumber === null) {
      throw new BadRequestException('Registration number cannot be empty');
    }
    if (allowed.phone === null) {
      throw new BadRequestException('Facility phone cannot be empty');
    }
    if (body.latitude !== undefined) {
      const raw = String(body.latitude ?? '').trim();
      if (!raw) {
        allowed.latitude = null;
      } else {
        const num = Number(raw);
        if (!Number.isFinite(num) || num < -90 || num > 90) {
          throw new BadRequestException('Latitude must be a valid number between -90 and 90.');
        }
        allowed.latitude = num;
      }
    }
    if (body.longitude !== undefined) {
      const raw = String(body.longitude ?? '').trim();
      if (!raw) {
        allowed.longitude = null;
      } else {
        const num = Number(raw);
        if (!Number.isFinite(num) || num < -180 || num > 180) {
          throw new BadRequestException('Longitude must be a valid number between -180 and 180.');
        }
        allowed.longitude = num;
      }
    }

    if (allowed.registrationNumber && allowed.registrationNumber !== facility.registrationNumber) {
      const conflict = await this.prisma.facility.findUnique({
        where: { registrationNumber: allowed.registrationNumber },
        select: { id: true },
      });
      if (conflict && conflict.id !== facility.id) {
        throw new BadRequestException('Another facility is already registered with this registration number.');
      }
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

    return this.mapOwnFacilityResponse(updated);
  }

  async uploadFacilityLogo(
    userId: string,
    file?: { originalname?: string; mimetype?: string; size?: number; buffer?: Buffer },
  ) {
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'FACILITY_MANAGEMENT');
    if (!file?.buffer || file.buffer.length === 0) {
      throw new BadRequestException('Please select a logo image file to upload.');
    }
    if (file.buffer.length > 5 * 1024 * 1024) {
      throw new BadRequestException('Facility logo must be 5 MB or smaller.');
    }
    const detected = this.detectAllowedImageType(file.buffer, file.mimetype, file.originalname);
    if (!detected) {
      throw new BadRequestException('Unsupported image format. Allowed: JPG, JPEG, PNG, WebP.');
    }

    const logoDir = this.getFacilityLogoDir();
    await fs.mkdir(logoDir, { recursive: true });
    const safeName = `facility-logo-${facility.id}-${randomUUID()}.${detected.ext}`;
    const fullPath = path.join(logoDir, safeName);
    if (!fullPath.startsWith(logoDir + path.sep)) {
      throw new BadRequestException('Invalid logo storage path.');
    }

    await fs.writeFile(fullPath, file.buffer);
    const oldRaw = String(facility.profilePhotoUrl || '');
    const oldFile = oldRaw.includes('facility-logo-') ? path.basename(oldRaw) : '';

    try {
      await this.prisma.facility.update({
        where: { id: facility.id },
        data: { profilePhotoUrl: safeName },
      });
    } catch (err) {
      await fs.unlink(fullPath).catch(() => undefined);
      throw err;
    }

    if (oldFile && oldFile.startsWith('facility-logo-')) {
      const oldPath = path.join(logoDir, oldFile);
      if (oldPath.startsWith(logoDir + path.sep)) {
        await fs.unlink(oldPath).catch(() => undefined);
      }
    }

    await this.prisma.facilityAuditLog.create({
      data: {
        facilityId: facility.id,
        action: 'FACILITY_LOGO_UPDATED',
        performedBy: userId,
        details: 'Updated facility logo',
      },
    });

    return {
      profilePhotoUrl: '/api/v1/facility-admin/facility/logo',
    };
  }

  async getFacilityLogoFile(userId: string): Promise<{ buffer: Buffer; contentType: string }> {
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'FACILITY_MANAGEMENT');
    const raw = String(facility.profilePhotoUrl || '').trim();
    if (!raw || !raw.includes('facility-logo-')) {
      throw new NotFoundException('Facility logo not found');
    }
    const safeName = this.sanitizePhotoFilename(raw);
    const logoDir = this.getFacilityLogoDir();
    const fullPath = path.join(logoDir, safeName);
    if (!fullPath.startsWith(logoDir + path.sep)) {
      throw new NotFoundException('Facility logo unavailable');
    }
    try {
      const buffer = await fs.readFile(fullPath);
      return { buffer, contentType: this.getImageContentType(safeName) };
    } catch {
      throw new NotFoundException('Facility logo file not found');
    }
  }

  // ─── Facility Images Gallery ──────────────────────────────────────────────

  private getFacilityGalleryDir(): string {
    return path.resolve(process.cwd(), 'data', 'uploads', 'facilities', 'gallery');
  }

  private detectAllowedImageType(
    buffer: Buffer,
    mimeType?: string,
    originalName?: string,
  ): { ext: string; contentType: string } | null {
    const ext = path.extname(originalName || '').toLowerCase();
    const mime = String(mimeType || '').toLowerCase().trim();

    const isJpegMagic =
      buffer.length >= 3 && buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff;
    const isPngMagic =
      buffer.length >= 8 &&
      buffer[0] === 0x89 &&
      buffer[1] === 0x50 &&
      buffer[2] === 0x4e &&
      buffer[3] === 0x47 &&
      buffer[4] === 0x0d &&
      buffer[5] === 0x0a &&
      buffer[6] === 0x1a &&
      buffer[7] === 0x0a;
    const isWebpMagic =
      buffer.length >= 12 &&
      buffer.subarray(0, 4).toString('ascii') === 'RIFF' &&
      buffer.subarray(8, 12).toString('ascii') === 'WEBP';

    if (isJpegMagic && (mime === 'image/jpeg' || mime === 'image/jpg' || ext === '.jpg' || ext === '.jpeg')) {
      return { ext: 'jpg', contentType: 'image/jpeg' };
    }
    if (isPngMagic && (mime === 'image/png' || ext === '.png')) {
      return { ext: 'png', contentType: 'image/png' };
    }
    if (isWebpMagic && (mime === 'image/webp' || ext === '.webp')) {
      return { ext: 'webp', contentType: 'image/webp' };
    }
    return null;
  }

  private mapFacilityImageResponse(img: any) {
    return {
      id: img.id,
      originalName: img.originalName || 'Facility Image',
      mimeType: img.mimeType,
      sizeBytes: img.sizeBytes,
      caption: img.caption || null,
      sortOrder: img.sortOrder ?? 0,
      createdAt: img.createdAt instanceof Date ? img.createdAt.toISOString() : String(img.createdAt || ''),
      url: `/api/v1/facility-admin/facility/images/${encodeURIComponent(img.id)}/file`,
    };
  }

  async getFacilityImages(userId: string) {
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'FACILITY_MANAGEMENT');
    const rows = await (this.prisma as any).facilityImage.findMany({
      where: { facilityId: facility.id, isDeleted: false },
      orderBy: [{ sortOrder: 'asc' }, { createdAt: 'asc' }],
    });
    return rows.map((img: any) => this.mapFacilityImageResponse(img));
  }

  async uploadFacilityImages(
    userId: string,
    files: Array<{ originalname?: string; mimetype?: string; size?: number; buffer?: Buffer }>,
    caption?: string,
  ) {
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'FACILITY_MANAGEMENT');
    if (!Array.isArray(files) || files.length === 0) {
      throw new BadRequestException('Please select at least one image to upload.');
    }

    const maxSizeBytes = 5 * 1024 * 1024;
    const cleanCaption = caption && caption.trim() ? caption.trim().slice(0, 200) : null;
    const galleryDir = this.getFacilityGalleryDir();
    await fs.mkdir(galleryDir, { recursive: true });

    const existingAgg = await (this.prisma as any).facilityImage.aggregate({
      where: { facilityId: facility.id, isDeleted: false },
      _max: { sortOrder: true },
    });
    let nextSort = (existingAgg?._max?.sortOrder ?? -1) + 1;

    const uploaded: any[] = [];
    const failed: Array<{ fileName: string; reason: string }> = [];

    for (const file of files) {
      const fileName = String(file?.originalname || 'image').slice(0, 180);
      try {
        if (!file?.buffer || file.buffer.length === 0) {
          failed.push({ fileName, reason: 'Empty file.' });
          continue;
        }
        if (file.buffer.length > maxSizeBytes) {
          failed.push({ fileName, reason: 'File exceeds the 5 MB limit.' });
          continue;
        }
        const detected = this.detectAllowedImageType(file.buffer, file.mimetype, fileName);
        if (!detected) {
          failed.push({
            fileName,
            reason: 'Unsupported or invalid image format. Allowed: JPG, JPEG, PNG, WebP.',
          });
          continue;
        }

        const safeFileName = `facility-${facility.id}-${randomUUID()}.${detected.ext}`;
        const fullPath = path.join(galleryDir, safeFileName);
        if (!fullPath.startsWith(galleryDir + path.sep)) {
          failed.push({ fileName, reason: 'Invalid storage path.' });
          continue;
        }

        await fs.writeFile(fullPath, file.buffer);
        try {
          const created = await (this.prisma as any).facilityImage.create({
            data: {
              facilityId: facility.id,
              storageKey: safeFileName,
              originalName: path.basename(fileName),
              mimeType: detected.contentType,
              sizeBytes: file.buffer.length,
              caption: cleanCaption,
              sortOrder: nextSort++,
              uploadedBy: userId,
            },
          });
          uploaded.push(this.mapFacilityImageResponse(created));
        } catch (dbErr) {
          await fs.unlink(fullPath).catch(() => undefined);
          throw dbErr;
        }
      } catch {
        failed.push({ fileName, reason: 'Failed to save image.' });
      }
    }

    if (uploaded.length > 0) {
      await this.prisma.facilityAuditLog.create({
        data: {
          facilityId: facility.id,
          action: 'FACILITY_IMAGES_UPLOADED',
          performedBy: userId,
          details: `Uploaded ${uploaded.length} gallery image(s)` + (failed.length ? ` (${failed.length} failed)` : ''),
        },
      });
    }

    return { uploaded, failed };
  }

  async getFacilityImageFile(
    userId: string,
    imageId: string,
  ): Promise<{ buffer: Buffer; contentType: string }> {
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'FACILITY_MANAGEMENT');
    const img = await (this.prisma as any).facilityImage.findFirst({
      where: { id: imageId, facilityId: facility.id, isDeleted: false },
    });
    if (!img) {
      throw new NotFoundException('Facility image not found');
    }

    const safeName = this.sanitizePhotoFilename(img.storageKey);
    const galleryDir = this.getFacilityGalleryDir();
    const fullPath = path.join(galleryDir, safeName);
    if (!fullPath.startsWith(galleryDir + path.sep)) {
      throw new NotFoundException('Facility image unavailable');
    }

    try {
      const buffer = await fs.readFile(fullPath);
      return {
        buffer,
        contentType: img.mimeType || this.getImageContentType(safeName),
      };
    } catch {
      throw new NotFoundException('Facility image file not found');
    }
  }

  async deleteFacilityImage(userId: string, imageId: string) {
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'FACILITY_MANAGEMENT');
    const img = await (this.prisma as any).facilityImage.findFirst({
      where: { id: imageId, facilityId: facility.id, isDeleted: false },
    });
    if (!img) {
      throw new NotFoundException('Facility image not found');
    }

    await (this.prisma as any).facilityImage.update({
      where: { id: img.id },
      data: { isDeleted: true },
    });

    const safeName = path.basename(String(img.storageKey || ''));
    if (safeName) {
      const galleryDir = this.getFacilityGalleryDir();
      const fullPath = path.join(galleryDir, safeName);
      if (fullPath.startsWith(galleryDir + path.sep)) {
        await fs.unlink(fullPath).catch(() => undefined);
      }
    }

    await this.prisma.facilityAuditLog.create({
      data: {
        facilityId: facility.id,
        action: 'FACILITY_IMAGE_DELETED',
        performedBy: userId,
        details: `Deleted gallery image ${img.id}`,
      },
    });

    return { success: true, id: img.id };
  }

  // ─── Facility Role Management (MAIN_FACILITY_ADMIN only) ──────────────────

  private assertMainFacilityAdmin(facilityRole?: string) {
    if (facilityRole !== 'MAIN_FACILITY_ADMIN') {
      throw new ForbiddenException(
        'Only Main Facility Admin accounts can view or add facility role accounts.',
      );
    }
  }

  async listMyFacilityMembers(userId: string) {
    const { facility, facilityRole } = await this.resolveAuthenticatedFacility(userId);
    this.assertMainFacilityAdmin(facilityRole);
    if (!this.facilityService) {
      throw new BadRequestException('Facility membership service is unavailable.');
    }
    return this.facilityService.listFacilityMembers(facility.id);
  }

  async addMyFacilityMember(
    userId: string,
    dto: AddFacilityMemberDto,
    file?: { originalname?: string; mimetype?: string; size?: number; buffer?: Buffer },
  ) {
    const { facility, facilityRole } = await this.resolveAuthenticatedFacility(userId);
    this.assertMainFacilityAdmin(facilityRole);
    if (!this.facilityService) {
      throw new BadRequestException('Facility membership service is unavailable.');
    }
    // Never trust a client-supplied facilityId; always use server-resolved facility.id
    return this.facilityService.addFacilityMember(facility.id, dto, userId, file);
  }

  // ─── Role-Based Access Control (MAIN_FACILITY_ADMIN only) ─────────────────

  async getRbacMembers(userId: string) {
    const { facility, facilityRole } = await this.resolveAuthenticatedFacility(userId);
    this.assertMainFacilityAdmin(facilityRole);

    const rows = await (this.prisma as any).facilityMembership.findMany({
      where: {
        facilityId: facility.id,
        isActive: true,
        facilityRole: 'FACILITY_MANAGER',
      },
      include: {
        user: {
          select: {
            id: true,
            fullName: true,
            email: true,
            phone: true,
            status: true,
          },
        },
      },
      orderBy: { createdAt: 'asc' },
    });

    return {
      facilityId: facility.id,
      facilityName: facility.name,
      availableModules: FACILITY_MODULES_META,
      managers: rows.map((m: any) => ({
        id: m.id,
        facilityId: m.facilityId,
        userId: m.userId,
        facilityRole: m.facilityRole,
        permissions: normalizeFacilityPermissions(m.permissions),
        isActive: m.isActive,
        user: {
          id: m.user?.id || m.userId,
          fullName: m.user?.fullName || null,
          email: m.user?.email || null,
          phone: m.user?.phone || null,
          status: m.user?.status || 'ACTIVE',
        },
      })),
    };
  }

  async updateRbacMemberPermissions(
    userId: string,
    memberId: string,
    rawPermissions: unknown,
  ) {
    const { facility, facilityRole } = await this.resolveAuthenticatedFacility(userId);
    this.assertMainFacilityAdmin(facilityRole);

    if (!Array.isArray(rawPermissions)) {
      throw new BadRequestException('Permissions must be an array of module keys.');
    }
    const validSet = new Set<string>(FACILITY_MODULE_KEYS);
    for (const item of rawPermissions) {
      if (typeof item !== 'string') {
        throw new BadRequestException(`Invalid module permission key: ${String(item)}`);
      }
      const upper = item.trim().toUpperCase();
      // Safely ignore legacy always-enabled PROFILE key without rejecting updates
      if (upper === 'PROFILE') continue;
      if (!validSet.has(upper)) {
        throw new BadRequestException(`Invalid module permission key: ${String(item)}`);
      }
    }
    const normalized = normalizeFacilityPermissions(rawPermissions);

    const target = await (this.prisma as any).facilityMembership.findFirst({
      where: {
        id: memberId,
        facilityId: facility.id,
        isActive: true,
      },
      include: {
        user: {
          select: {
            id: true,
            fullName: true,
            email: true,
            phone: true,
            status: true,
          },
        },
      },
    });
    if (!target) {
      throw new NotFoundException('Facility Manager membership not found in your facility.');
    }
    if (target.facilityRole !== 'FACILITY_MANAGER') {
      throw new ForbiddenException(
        'Main Facility Admin always retains full access and cannot be restricted.',
      );
    }

    const updated = await (this.prisma as any).facilityMembership.update({
      where: { id: target.id },
      data: { permissions: normalized },
    });

    try {
      await this.prisma.facilityAuditLog.create({
        data: {
          facilityId: facility.id,
          action: 'FACILITY_MANAGER_PERMISSIONS_UPDATED',
          performedBy: userId,
          details: `Updated permissions for ${target.user?.email || target.userId}: ${normalized.join(', ') || '(none)'}`,
        },
      });
    } catch {
      // Do not fail permission update if audit log insert fails
    }

    return {
      id: updated.id,
      facilityId: updated.facilityId,
      userId: updated.userId,
      facilityRole: updated.facilityRole,
      permissions: normalized,
      isActive: updated.isActive,
      user: target.user,
    };
  }

  // ─── Dynamic Facility Roles Management (MAIN_FACILITY_ADMIN only) ─────────

  private async ensureDefaultFacilityRoles(facilityId: string, actorUserId?: string) {
    const model = (this.prisma as any).facilityCustomRole;
    if (!model?.findFirst) return;

    const existingMain = await model.findFirst({
      where: { facilityId, code: 'MAIN_FACILITY_ADMIN' },
    });
    if (!existingMain) {
      await model.create({
        data: {
          facilityId,
          name: 'Main Facility Admin',
          code: 'MAIN_FACILITY_ADMIN',
          description: 'Full unrestricted access to all facility modules and role management.',
          permissions: [...FACILITY_MODULE_KEYS],
          isSystem: true,
          isProtected: true,
          isActive: true,
          createdBy: actorUserId || null,
        },
      });
    }

    // Normalize any legacy FACILITY_MANAGER row to a normal dynamic custom role
    const existingMgr = await model.findFirst({
      where: { facilityId, code: 'FACILITY_MANAGER' },
    });
    if (existingMgr && existingMgr.isSystem) {
      await model.update({
        where: { id: existingMgr.id },
        data: { isSystem: false, isProtected: false },
      });
    }

    // Backfill legacy FACILITY_MANAGER memberships missing customRoleId without recreating deleted roles
    const orphanMgrMemberships = await (this.prisma as any).facilityMembership.findMany({
      where: {
        facilityId,
        facilityRole: 'FACILITY_MANAGER',
        customRoleId: null,
        isActive: true,
      },
      select: { id: true, permissions: true },
    });
    if (orphanMgrMemberships.length > 0) {
      let mgrRole = existingMgr;
      if (!mgrRole) {
        mgrRole = await model.create({
          data: {
            facilityId,
            name: 'Facility Manager',
            code: 'FACILITY_MANAGER',
            description: 'Operational facility role with customizable module permissions.',
            permissions: normalizeFacilityPermissions(orphanMgrMemberships[0]?.permissions),
            isSystem: false,
            isProtected: false,
            isActive: true,
            createdBy: actorUserId || null,
          },
        });
      }
      await (this.prisma as any).facilityMembership.updateMany({
        where: {
          facilityId,
          facilityRole: 'FACILITY_MANAGER',
          customRoleId: null,
        },
        data: { customRoleId: mgrRole.id },
      });
    }
  }

  async getRbacRoles(userId: string) {
    const { facility, facilityRole } = await this.resolveAuthenticatedFacility(userId);
    this.assertMainFacilityAdmin(facilityRole);
    await this.ensureDefaultFacilityRoles(facility.id, userId);

    const roleRows = await (this.prisma as any).facilityCustomRole.findMany({
      where: { facilityId: facility.id, isActive: true },
      orderBy: [{ isProtected: 'desc' }, { isSystem: 'desc' }, { createdAt: 'asc' }],
    });

    const memberships = await (this.prisma as any).facilityMembership.findMany({
      where: { facilityId: facility.id, isActive: true },
      select: { id: true, userId: true, facilityRole: true, customRoleId: true },
    });

    // Include legacy adminLoginEmail user in Main Facility Admin count if not already in memberships
    let legacyAdminExtra = 0;
    if (facility.adminLoginEmail) {
      const legacyUser = await this.prisma.user.findFirst({
        where: { email: { equals: facility.adminLoginEmail, mode: 'insensitive' } },
        select: { id: true },
      });
      if (legacyUser && !memberships.some((m: any) => m.userId === legacyUser.id)) {
        legacyAdminExtra = 1;
      }
    }

    const roles = roleRows.map((r: any) => {
      let memberCount = 0;
      if (r.code === 'MAIN_FACILITY_ADMIN') {
        memberCount =
          memberships.filter(
            (m: any) => m.customRoleId === r.id || (!m.customRoleId && m.facilityRole === 'MAIN_FACILITY_ADMIN'),
          ).length + legacyAdminExtra;
      } else {
        memberCount = memberships.filter((m: any) => m.customRoleId === r.id).length;
      }

      return {
        id: r.id,
        facilityId: r.facilityId,
        name: r.name,
        code: r.code,
        description: r.description || '',
        permissions: r.isProtected
          ? [...FACILITY_MODULE_KEYS]
          : normalizeFacilityPermissions(r.permissions),
        isSystem: Boolean(r.isSystem),
        isProtected: Boolean(r.isProtected),
        isActive: Boolean(r.isActive),
        memberCount,
        accessStatus: r.isProtected ? 'Protected' : 'Active',
        createdAt: r.createdAt instanceof Date ? r.createdAt.toISOString() : r.createdAt,
      };
    });

    return {
      facilityId: facility.id,
      facilityName: facility.name,
      availableModules: FACILITY_MODULES_META,
      roles,
    };
  }

  async createRbacRole(
    userId: string,
    body: { name?: string; description?: string },
  ) {
    const { facility, facilityRole } = await this.resolveAuthenticatedFacility(userId);
    this.assertMainFacilityAdmin(facilityRole);
    await this.ensureDefaultFacilityRoles(facility.id, userId);

    const name = String(body?.name || '').trim();
    const description = String(body?.description || '').trim();
    if (!name || name.length < 2 || name.length > 80) {
      throw new BadRequestException('Role name is required (2–80 characters).');
    }
    if (description.length > 300) {
      throw new BadRequestException('Description must be 300 characters or fewer.');
    }
    const code = normalizeRoleCode(name);
    if (!code) {
      throw new BadRequestException('Role name must contain alphanumeric characters.');
    }

    const dup = await (this.prisma as any).facilityCustomRole.findFirst({
      where: {
        facilityId: facility.id,
        OR: [{ code }, { name: { equals: name, mode: 'insensitive' } }],
      },
    });
    if (dup) {
      throw new ConflictException(`A role named "${name}" already exists in this facility.`);
    }

    const created = await (this.prisma as any).facilityCustomRole.create({
      data: {
        facilityId: facility.id,
        name,
        code,
        description: description || null,
        permissions: [],
        isSystem: false,
        isProtected: false,
        isActive: true,
        createdBy: userId,
      },
    });

    try {
      await this.prisma.facilityAuditLog.create({
        data: {
          facilityId: facility.id,
          action: 'FACILITY_CUSTOM_ROLE_CREATED',
          performedBy: userId,
          details: `Created custom role "${name}" (${code})`,
        },
      });
    } catch {
      // Non-blocking audit log
    }

    return {
      id: created.id,
      facilityId: created.facilityId,
      name: created.name,
      code: created.code,
      description: created.description || '',
      permissions: [],
      isSystem: false,
      isProtected: false,
      isActive: true,
      memberCount: 0,
      accessStatus: 'Active',
    };
  }

  async updateRbacRolePermissions(
    userId: string,
    roleId: string,
    rawPermissions: unknown,
  ) {
    const { facility, facilityRole } = await this.resolveAuthenticatedFacility(userId);
    this.assertMainFacilityAdmin(facilityRole);
    await this.ensureDefaultFacilityRoles(facility.id, userId);

    if (!Array.isArray(rawPermissions)) {
      throw new BadRequestException('Permissions must be an array of module keys.');
    }
    const validSet = new Set<string>(FACILITY_MODULE_KEYS);
    for (const item of rawPermissions) {
      if (typeof item !== 'string') {
        throw new BadRequestException(`Invalid module permission key: ${String(item)}`);
      }
      const upper = item.trim().toUpperCase();
      // Safely ignore legacy always-enabled PROFILE key without rejecting updates
      if (upper === 'PROFILE') continue;
      if (!validSet.has(upper)) {
        throw new BadRequestException(`Invalid module permission key: ${String(item)}`);
      }
    }
    const normalized = normalizeFacilityPermissions(rawPermissions);

    const role = await (this.prisma as any).facilityCustomRole.findFirst({
      where: { id: roleId, facilityId: facility.id, isActive: true },
    });
    if (!role) {
      throw new NotFoundException('Role not found in your facility.');
    }
    if (role.isProtected || role.code === 'MAIN_FACILITY_ADMIN') {
      throw new ForbiddenException(
        'Main Facility Admin is protected and always retains full access.',
      );
    }

    const updated = await (this.prisma as any).facilityCustomRole.update({
      where: { id: role.id },
      data: { permissions: normalized },
    });

    // Sync membership cache for all members assigned to this role
    await (this.prisma as any).facilityMembership.updateMany({
      where: {
        facilityId: facility.id,
        customRoleId: role.id,
      },
      data: { permissions: normalized },
    });

    try {
      await this.prisma.facilityAuditLog.create({
        data: {
          facilityId: facility.id,
          action: 'FACILITY_ROLE_PERMISSIONS_UPDATED',
          performedBy: userId,
          details: `Updated permissions for role "${role.name}": ${normalized.join(', ') || '(none)'}`,
        },
      });
    } catch {
      // Non-blocking audit log
    }

    return {
      id: updated.id,
      facilityId: updated.facilityId,
      name: updated.name,
      code: updated.code,
      description: updated.description || '',
      permissions: normalized,
      isSystem: Boolean(updated.isSystem),
      isProtected: Boolean(updated.isProtected),
      isActive: Boolean(updated.isActive),
    };
  }

  async deleteRbacRole(userId: string, roleId: string) {
    const { facility, facilityRole } = await this.resolveAuthenticatedFacility(userId);
    this.assertMainFacilityAdmin(facilityRole);

    const role = await (this.prisma as any).facilityCustomRole.findFirst({
      where: { id: roleId, facilityId: facility.id, isActive: true },
    });
    if (!role) {
      throw new NotFoundException('Role not found in your facility.');
    }
    if (role.isProtected || role.isSystem) {
      throw new ForbiddenException('System and protected roles cannot be deleted.');
    }

    const assignedCount = await (this.prisma as any).facilityMembership.count({
      where: { facilityId: facility.id, customRoleId: role.id, isActive: true },
    });
    if (assignedCount > 0) {
      throw new ConflictException(
        `Cannot delete "${role.name}" because ${assignedCount} active member(s) are assigned to it.`,
      );
    }

    await (this.prisma as any).facilityCustomRole.update({
      where: { id: role.id },
      data: { isActive: false },
    });

    return { deleted: true, id: role.id };
  }

  async getRbacRoleMembers(userId: string, roleId: string) {
    const { facility, facilityRole } = await this.resolveAuthenticatedFacility(userId);
    this.assertMainFacilityAdmin(facilityRole);

    const role = await (this.prisma as any).facilityCustomRole.findFirst({
      where: { id: roleId, facilityId: facility.id, isActive: true },
    });
    if (!role) {
      throw new NotFoundException('Role not found in your facility.');
    }

    const isMainRole = role.code === 'MAIN_FACILITY_ADMIN' || Boolean(role.isProtected);

    const memberships = await (this.prisma as any).facilityMembership.findMany({
      where: {
        facilityId: facility.id,
        isActive: true,
        ...(isMainRole
          ? {
              OR: [
                { customRoleId: role.id },
                { customRoleId: null, facilityRole: 'MAIN_FACILITY_ADMIN' },
              ],
            }
          : { customRoleId: role.id }),
      },
      include: {
        customRole: { select: { id: true, name: true, code: true } },
        user: {
          select: {
            id: true,
            fullName: true,
            email: true,
            phone: true,
            status: true,
            avatarKey: true,
            avatarUrl: true,
          },
        },
      },
      orderBy: { createdAt: 'asc' },
    });

    const buildAvatarUrl = (u: any): string | null => {
      if (u?.avatarKey && u?.id) {
        return `/api/v1/facility-admin/rbac/members/${encodeURIComponent(u.id)}/photo`;
      }
      if (typeof u?.avatarUrl === 'string' && /^https:\/\//i.test(u.avatarUrl)) {
        return u.avatarUrl;
      }
      return null;
    };

    const members = memberships.map((m: any) => ({
      id: m.id,
      userId: m.user?.id || m.userId,
      fullName: m.user?.fullName || null,
      email: m.user?.email || null,
      phone: m.user?.phone || null,
      status: m.user?.status || 'ACTIVE',
      isActive: Boolean(m.isActive),
      isLegacyPrimary: false,
      customRoleId: m.customRoleId || role.id,
      customRoleName: m.customRole?.name || role.name,
      avatarUrl: buildAvatarUrl(m.user),
    }));

    // Include legacy first Facility Admin from Facility.adminLoginEmail for MAIN_FACILITY_ADMIN if absent
    if (isMainRole && facility.adminLoginEmail) {
      const legacyEmail = String(facility.adminLoginEmail).trim().toLowerCase();
      const exists = members.some(
        (m: any) => String(m.email || '').trim().toLowerCase() === legacyEmail,
      );
      if (!exists) {
        const legacyUser = await this.prisma.user.findFirst({
          where: { email: { equals: legacyEmail, mode: 'insensitive' } },
          select: {
            id: true,
            fullName: true,
            email: true,
            phone: true,
            status: true,
            avatarKey: true,
            avatarUrl: true,
          },
        });
        if (legacyUser) {
          members.unshift({
            id: `legacy-${facility.id}-${legacyUser.id}`,
            userId: legacyUser.id,
            fullName: (legacyUser as any).fullName || null,
            email: legacyUser.email || null,
            phone: legacyUser.phone || null,
            status: legacyUser.status || 'ACTIVE',
            isActive: legacyUser.status === 'ACTIVE',
            isLegacyPrimary: true,
            customRoleId: role.id,
            customRoleName: role.name,
            avatarUrl: buildAvatarUrl(legacyUser),
          });
        }
      }
    }

    return {
      role: {
        id: role.id,
        name: role.name,
        code: role.code,
        isProtected: Boolean(role.isProtected),
      },
      totalCount: members.length,
      members,
    };
  }

  async getRbacMemberPhotoFile(
    userId: string,
    memberUserId: string,
  ): Promise<{ buffer: Buffer; contentType: string }> {
    const { facility, facilityRole } = await this.resolveAuthenticatedFacility(userId);
    this.assertMainFacilityAdmin(facilityRole);

    const membership = await (this.prisma as any).facilityMembership.findFirst({
      where: {
        facilityId: facility.id,
        userId: memberUserId,
        isActive: true,
      },
      include: {
        user: { select: { id: true, avatarKey: true } },
      },
    });

    let avatarKey = membership?.user?.avatarKey || null;

    if (!membership && facility.adminLoginEmail) {
      const legacyUser = await this.prisma.user.findFirst({
        where: {
          id: memberUserId,
          email: { equals: String(facility.adminLoginEmail).trim(), mode: 'insensitive' },
        },
        select: { id: true, avatarKey: true },
      });
      if (!legacyUser) {
        throw new NotFoundException('Member not found in your facility.');
      }
      avatarKey = (legacyUser as any).avatarKey || null;
    } else if (!membership) {
      throw new NotFoundException('Member not found in your facility.');
    }

    const safeName = avatarKey ? path.basename(String(avatarKey)) : '';
    if (!safeName) {
      throw new NotFoundException('Profile photo not found.');
    }

    const photosDir = path.resolve(process.cwd(), 'data', 'uploads', 'photos');
    const fullPath = path.join(photosDir, safeName);
    if (!fullPath.startsWith(photosDir + path.sep)) {
      throw new NotFoundException('Profile photo not found.');
    }

    try {
      const buffer = await fs.readFile(fullPath);
      const ext = path.extname(safeName).toLowerCase();
      const contentType =
        ext === '.png'
          ? 'image/png'
          : ext === '.webp'
          ? 'image/webp'
          : 'image/jpeg';
      return { buffer, contentType };
    } catch {
      throw new NotFoundException('Profile photo file not found.');
    }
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
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'OFFICE_CHAT');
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
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'OFFICE_CHAT');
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
    const { facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'OFFICE_CHAT');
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
    const { facilityRole, permissions } = await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'SUPPORT');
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
    const { user, facility, facilityRole, permissions } =
      await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'SUPPORT');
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
    const { facilityRole, permissions } = await this.resolveAuthenticatedFacility(userId);
    assertFacilityModuleAccess(facilityRole, permissions, 'SUPPORT');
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
