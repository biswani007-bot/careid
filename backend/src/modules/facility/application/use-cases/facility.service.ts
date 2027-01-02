import { Injectable, NotFoundException, ConflictException, ForbiddenException, BadRequestException, Inject, Optional } from '@nestjs/common';
import * as fs from 'fs';
import * as path from 'path';
import * as crypto from 'crypto';
import { DatabaseService } from '@database/database.service';
import { IFacilityRepository } from '../../domain/repositories/facility.repository.interface';
import {
  RegisterFacilityDto, CreateDepartmentDto, CreateRoomDto, AddFacilityLicenseDto,
  AddFacilityAccreditationDto, AttachFacilityDocumentDto, AssignDoctorToFacilityDto, FacilityActionDto,
  AddFacilityMemberDto,
} from '../../presentation/dto/register-facility.dto';
import {
  FacilityFullResponseDto, FullDepartmentResponseDto, RoomResponseDto,
  FacilityDocumentResponseDto, FacilityHistoryItemDto, FacilityStatsResponseDto,
} from '../../presentation/dto/facility-response.dto';
import { FacilityResponseDto, DepartmentResponseDto } from '../../presentation/dto/facility.dto';
import { DoctorProfileResponseDto } from '../../../doctor/presentation/dto/doctor-profile.dto';
import { QrService } from '@modules/qr/application/use-cases/qr.service';
import { QrEntityType } from '@modules/qr/presentation/dto/generate-qr.dto';
import { Logger } from 'nestjs-pino';

@Injectable()
export class FacilityService {
  constructor(
    @Inject('IFacilityRepository')
    private readonly repository: IFacilityRepository,
    private readonly qrService: QrService,
    private readonly logger: Logger,
    @Optional()
    private readonly db?: DatabaseService,
  ) {}

  private mapFacility(f: any): FacilityFullResponseDto {
    return {
      id: f.id,
      name: f.name,
      legalName: f.legalName || undefined,
      facilityCode: f.facilityCode,
      registrationNumber: f.registrationNumber,
      facilityType: f.facilityType,
      ownershipType: f.ownershipType,
      buildingName: f.buildingName || undefined,
      streetAddress: f.streetAddress,
      city: f.city,
      district: f.district || undefined,
      state: f.state,
      country: f.country,
      pinCode: f.pinCode || undefined,
      latitude: f.latitude ?? undefined,
      longitude: f.longitude ?? undefined,
      timezone: f.timezone || 'UTC',
      billingCurrency: f.billingCurrency || 'USD',
      unconfiguredPricingPolicy: f.unconfiguredPricingPolicy || 'REQUIRE_EXPLICIT_PRICE',
      phone: f.phone,
      emergencyPhone: f.emergencyPhone || undefined,
      email: f.email || undefined,
      adminLoginEmail: f.adminLoginEmail || undefined,
      website: f.website || undefined,
      profilePhotoUrl: this.buildFacilityLogoUrl(f.id, f.profilePhotoUrl),
      verificationStatus: f.verificationStatus,
      verificationNotes: f.verificationNotes || undefined,
      verifiedBy: f.verifiedBy || undefined,
      verifiedAt: f.verifiedAt?.toISOString() || undefined,
      isDeleted: f.isDeleted,
      branches: f.branches?.map((b: any) => ({
        id: b.id,
        branchName: b.branchName,
        branchCode: b.branchCode || undefined,
        address: b.address,
        city: b.city,
        state: b.state,
        phone: b.phone || undefined,
      })) || [],
      departments: f.departments?.map((d: any) => ({
        id: d.id,
        facilityId: d.facilityId,
        name: d.name,
        code: d.code || undefined,
        description: d.description || undefined,
        departmentHead: d.departmentHead || undefined,
        operatingHours: d.operatingHours || undefined,
        createdAt: d.createdAt.toISOString(),
      })) || [],
      rooms: f.rooms?.map((r: any) => ({
        id: r.id,
        facilityId: r.facilityId,
        departmentId: r.departmentId || undefined,
        roomNumber: r.roomNumber,
        roomName: r.roomName || undefined,
        building: r.building || undefined,
        block: r.block || undefined,
        floor: r.floor || undefined,
        wing: r.wing || undefined,
        roomCategory: r.roomCategory,
        capacity: r.capacity,
        isOperational: r.isOperational,
        createdAt: r.createdAt.toISOString(),
      })) || [],
      licenses: f.licenses?.map((l: any) => ({
        id: l.id,
        licenseType: l.licenseType,
        licenseNumber: l.licenseNumber,
        issuingAuthority: l.issuingAuthority,
        issueDate: l.issueDate ? new Date(l.issueDate).toISOString().split('T')[0] : undefined,
        expiryDate: l.expiryDate ? new Date(l.expiryDate).toISOString().split('T')[0] : undefined,
        renewalDate: l.renewalDate ? new Date(l.renewalDate).toISOString().split('T')[0] : undefined,
        verificationStatus: l.verificationStatus,
      })) || [],
      accreditations: f.accreditations?.map((a: any) => ({
        id: a.id,
        accreditationBody: a.accreditationBody,
        certificateNumber: a.certificateNumber,
        validFrom: a.validFrom ? new Date(a.validFrom).toISOString().split('T')[0] : undefined,
        validTo: a.validTo ? new Date(a.validTo).toISOString().split('T')[0] : undefined,
        status: a.status,
      })) || [],
      documents: f.documents?.map((doc: any) => ({
        id: doc.id,
        documentType: doc.documentType,
        medicalAttachmentId: doc.medicalAttachmentId || undefined,
        verificationStatus: doc.verificationStatus,
        createdAt: doc.createdAt.toISOString(),
      })) || [],
      createdAt: f.createdAt.toISOString(),
      updatedAt: f.updatedAt.toISOString(),
    };
  }

  // ─── Registration & Profile Management ────────────────────────────────────

  private async ensureFacilityAdminUser(rawEmail?: string | null, excludeFacilityId?: string) {
    const email = (rawEmail || '').trim().toLowerCase();
    if (!email) return;
    const prisma = (this.repository as any).db || (this.repository as any).prisma;
    if (!prisma?.user || !prisma?.role || !prisma?.userRole) return;

    // Prevent two active facilities from sharing the same Facility Admin Login Email.
    if (prisma.facility?.findFirst) {
      const conflictFac = await prisma.facility.findFirst({
        where: {
          isDeleted: false,
          adminLoginEmail: { equals: email, mode: 'insensitive' },
          ...(excludeFacilityId ? { id: { not: excludeFacilityId } } : {}),
        },
        select: { id: true, name: true },
      });
      if (conflictFac) {
        throw new ConflictException(
          `This Facility Admin Login Email is already assigned to facility "${conflictFac.name}".`,
        );
      }
    }

    const execute = async (tx: any) => {
      // Case-insensitive lookup to prevent duplicate accounts for the same email.
      let user = await tx.user.findFirst({
        where: { email: { equals: email, mode: 'insensitive' } },
      });

      if (user) {
        const existingRoles = tx.userRole.findMany
          ? await tx.userRole.findMany({
              where: { userId: user.id },
              include: { role: { select: { name: true } } },
            })
          : [];
        const roleNames: string[] = existingRoles
          .map((ur: any) => String(ur.role?.name || '').toUpperCase())
          .filter(Boolean);

        if (roleNames.includes('SUPER_ADMIN') || roleNames.includes('ADMIN')) {
          throw new ConflictException(
            'This email belongs to a Super Admin/Admin account and cannot be assigned as a Facility Admin login email.',
          );
        }
      } else {
        user = await tx.user.create({
          data: {
            email,
            phone: `fa:${email}`,
            status: 'ACTIVE',
          },
        });
      }

      let role = await tx.role.findFirst({ where: { name: 'FACILITY_ADMIN' } });
      if (!role) {
        role = await tx.role.create({
          data: { name: 'FACILITY_ADMIN', description: 'Facility Administrator' },
        });
      }
      const existingRole = await tx.userRole.findFirst({
        where: { userId: user.id, roleId: role.id },
      });
      if (!existingRole) {
        await tx.userRole.create({
          data: { userId: user.id, roleId: role.id },
        });
      }
    };

    try {
      if (typeof prisma.$transaction === 'function') {
        await prisma.$transaction(execute);
      } else {
        await execute(prisma);
      }
    } catch (err: any) {
      if (err instanceof ConflictException) throw err;
      if (err?.code === 'P2002') {
        // Concurrent request created the user/role first — retry link check once cleanly.
        const existing = await prisma.user.findFirst({
          where: { email: { equals: email, mode: 'insensitive' } },
        });
        if (!existing) throw err;
        return;
      }
      this.logger.warn({ msg: 'Facility Admin user provisioning skipped', err });
    }
  }

  async registerFacility(userId: string, dto: RegisterFacilityDto): Promise<FacilityFullResponseDto> {
    const regDup = await this.repository.findFacilityByRegistrationNumber(dto.registrationNumber);
    if (regDup) {
      throw new ConflictException('Facility registration number already registered');
    }

    if (dto.adminLoginEmail) {
      await this.ensureFacilityAdminUser(dto.adminLoginEmail);
    }

    const created = await this.repository.createFacility({
      ...dto,
      registeredBy: userId,
    });

    // Issue QR digital verification identity
    try {
      const qr = await this.qrService.generateQr(userId, {
        entityId: created.id,
        entityType: QrEntityType.FACILITY_ID,
      });
      (created as any).qrToken = qr.token;
    } catch (err) {
      this.logger.warn({ msg: 'QR generation skipped for facility', err });
    }

    await this.repository.createAuditLog({
      facilityId: created.id,
      action: 'REGISTERED',
      performedBy: userId,
      details: `Facility profile created with code ${created.facilityCode}`,
    });

    return this.mapFacility(created);
  }

  // ─── Multi-Admin / Facility Manager Memberships (Super Admin Only) ────────

  private buildFacilityMemberAvatarUrl(
    facilityId: string,
    user: { id?: string; avatarKey?: string | null; avatarUrl?: string | null },
  ): string | null {
    if (!user?.id) return null;
    if (user.avatarKey) {
      return `/api/v1/facilities/${encodeURIComponent(facilityId)}/members/${encodeURIComponent(user.id)}/photo`;
    }
    const raw = typeof user.avatarUrl === 'string' ? user.avatarUrl.trim() : '';
    if (raw && /^https?:\/\//i.test(raw)) return raw;
    return null;
  }

  async listFacilityRoles(facilityId: string) {
    const prisma = (this.repository as any).db || (this.repository as any).prisma;
    const facility = await prisma.facility.findFirst({
      where: { id: facilityId, isDeleted: false },
      select: { id: true, name: true, facilityCode: true },
    });
    if (!facility) {
      throw new NotFoundException('Facility not found');
    }

    // Ensure protected MAIN_FACILITY_ADMIN database role exists for this facility
    if (prisma.facilityCustomRole?.findFirst) {
      const existingMain = await prisma.facilityCustomRole.findFirst({
        where: { facilityId: facility.id, code: 'MAIN_FACILITY_ADMIN' },
      });
      if (!existingMain) {
        await prisma.facilityCustomRole.create({
          data: {
            facilityId: facility.id,
            name: 'Main Facility Admin',
            code: 'MAIN_FACILITY_ADMIN',
            description: 'Full unrestricted access to all facility modules and role management.',
            permissions: [
              'DASHBOARD',
              'PATIENTS',
              'PATIENT_DETAILS',
              'HEALTH_RECORDS',
              'CONSULTATIONS',
              'PRESCRIPTIONS',
              'DOCTOR_MANAGEMENT',
              'APPOINTMENTS',
              'FACILITY_MANAGEMENT',
              'OFFICE_CHAT',
              'OPENDENTAL',
              'SUPPORT',
            ],
            isSystem: true,
            isProtected: true,
            isActive: true,
          },
        });
      }
    }

    const rows = await prisma.facilityCustomRole.findMany({
      where: { facilityId: facility.id, isActive: true },
      orderBy: [{ isProtected: 'desc' }, { isSystem: 'desc' }, { createdAt: 'asc' }],
    });

    return {
      facilityId: facility.id,
      facilityName: facility.name,
      roles: rows.map((r: any) => ({
        id: r.id,
        name: r.name,
        code: r.code,
        description: r.description || '',
        permissions: Array.isArray(r.permissions) ? r.permissions : [],
        isSystem: Boolean(r.isSystem),
        isProtected: Boolean(r.isProtected),
        isActive: Boolean(r.isActive),
      })),
    };
  }

  async listFacilityMembers(facilityId: string) {
    const prisma = (this.repository as any).db || (this.repository as any).prisma;
    const facility = await prisma.facility.findFirst({
      where: { id: facilityId, isDeleted: false },
      select: { id: true, name: true, facilityCode: true, adminLoginEmail: true },
    });
    if (!facility) {
      throw new NotFoundException('Facility not found');
    }

    const rows = await prisma.facilityMembership.findMany({
      where: { facilityId: facility.id, isActive: true },
      orderBy: [{ createdAt: 'asc' }],
      include: {
        customRole: {
          select: { id: true, name: true, code: true },
        },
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
    });

    const mapped = rows.map((r: any) => ({
      id: r.id,
      facilityId: r.facilityId,
      userId: r.userId,
      facilityRole: r.facilityRole,
      customRoleId: r.customRoleId || null,
      customRoleName:
        r.customRole?.name ||
        (r.facilityRole === 'MAIN_FACILITY_ADMIN'
          ? 'Main Facility Admin'
          : 'Facility Manager'),
      isActive: r.isActive,
      isLegacyPrimary: false,
      createdAt: r.createdAt instanceof Date ? r.createdAt.toISOString() : String(r.createdAt || ''),
      user: {
        id: r.user?.id,
        fullName: r.user?.fullName || null,
        email: r.user?.email || null,
        phone: r.user?.phone || null,
        status: r.user?.status || 'ACTIVE',
        avatarUrl: this.buildFacilityMemberAvatarUrl(facility.id, r.user || {}),
      },
    }));

    // Include legacy first Facility Admin from Facility.adminLoginEmail if not already in memberships
    const legacyEmail = String(facility.adminLoginEmail || '').trim().toLowerCase();
    if (legacyEmail) {
      const alreadyIncluded = mapped.some(
        (m: any) => String(m.user?.email || '').trim().toLowerCase() === legacyEmail,
      );
      if (!alreadyIncluded) {
        const legacyUser = await prisma.user.findFirst({
          where: { email: { equals: legacyEmail, mode: 'insensitive' } },
          select: {
            id: true,
            fullName: true,
            email: true,
            phone: true,
            status: true,
            avatarKey: true,
            avatarUrl: true,
            createdAt: true,
          },
        });
        if (legacyUser) {
          mapped.unshift({
            id: `legacy-${facility.id}-${legacyUser.id}`,
            facilityId: facility.id,
            userId: legacyUser.id,
            facilityRole: 'MAIN_FACILITY_ADMIN',
            isActive: legacyUser.status === 'ACTIVE',
            isLegacyPrimary: true,
            createdAt:
              legacyUser.createdAt instanceof Date
                ? legacyUser.createdAt.toISOString()
                : String(legacyUser.createdAt || ''),
            user: {
              id: legacyUser.id,
              fullName: legacyUser.fullName || null,
              email: legacyUser.email || legacyEmail,
              phone: legacyUser.phone || null,
              status: legacyUser.status || 'ACTIVE',
              avatarUrl: this.buildFacilityMemberAvatarUrl(facility.id, legacyUser),
            },
          });
        }
      }
    }

    return {
      facilityId: facility.id,
      facilityName: facility.name,
      facilityCode: facility.facilityCode,
      members: mapped,
    };
  }

  async getFacilityMemberAvatarFile(
    facilityId: string,
    memberUserId: string,
  ): Promise<{ buffer: Buffer; contentType: string }> {
    const prisma = (this.repository as any).db || (this.repository as any).prisma;
    const facility = await prisma.facility.findFirst({
      where: { id: facilityId, isDeleted: false },
      select: { id: true, adminLoginEmail: true },
    });
    if (!facility) {
      throw new NotFoundException('Facility not found');
    }

    const user = await prisma.user.findUnique({
      where: { id: memberUserId },
      select: { id: true, email: true, avatarKey: true },
    });
    if (!user) {
      throw new NotFoundException('Member not found');
    }

    // Verify member belongs to THIS exact facility (active membership OR legacy primary email)
    const membership = await prisma.facilityMembership.findFirst({
      where: { facilityId: facility.id, userId: user.id, isActive: true },
      select: { id: true },
    });
    const legacyEmail = String(facility.adminLoginEmail || '').trim().toLowerCase();
    const isLegacyMember =
      Boolean(legacyEmail) && String(user.email || '').trim().toLowerCase() === legacyEmail;

    if (!membership && !isLegacyMember) {
      throw new NotFoundException('Member does not belong to this facility');
    }

    const rawKey = String(user.avatarKey || '').trim();
    if (!rawKey) {
      throw new NotFoundException('Member avatar not found');
    }

    const safeName = path.basename(rawKey);
    if (!safeName || !/^[a-zA-Z0-9._-]+\.(jpg|jpeg|png|webp)$/i.test(safeName)) {
      throw new NotFoundException('Member avatar unavailable');
    }

    const photosDir = path.resolve(process.cwd(), 'data', 'uploads', 'photos');
    const fullPath = path.join(photosDir, safeName);
    if (!fullPath.startsWith(photosDir + path.sep)) {
      throw new NotFoundException('Member avatar unavailable');
    }

    const ext = path.extname(safeName).toLowerCase();
    const contentType =
      ext === '.png' ? 'image/png' : ext === '.webp' ? 'image/webp' : 'image/jpeg';

    try {
      const buffer = await fs.promises.readFile(fullPath);
      return { buffer, contentType };
    } catch {
      throw new NotFoundException('Member avatar file not found');
    }
  }

  private buildFacilityLogoUrl(facilityId: string, rawPhotoUrl?: string | null): string | undefined {
    const raw = String(rawPhotoUrl || '').trim();
    if (!raw) return undefined;
    if (/^https?:\/\//i.test(raw)) return raw;
    if (raw.includes('facility-logo-')) {
      const safeFile = path.basename(raw);
      return `/api/v1/facilities/${encodeURIComponent(facilityId)}/logo?v=${encodeURIComponent(safeFile)}`;
    }
    return undefined;
  }

  async getFacilityLogoFile(facilityId: string): Promise<{ buffer: Buffer; contentType: string }> {
    const prisma = (this.repository as any).db || (this.repository as any).prisma;
    const facility = await prisma.facility.findFirst({
      where: { id: facilityId, isDeleted: false },
      select: { id: true, profilePhotoUrl: true },
    });
    if (!facility) {
      throw new NotFoundException('Facility not found');
    }

    const raw = String(facility.profilePhotoUrl || '').trim();
    if (!raw || !raw.includes('facility-logo-')) {
      throw new NotFoundException('Facility logo not found');
    }

    const safeName = path.basename(raw);
    if (!safeName || !/^[a-zA-Z0-9._-]+\.(jpg|jpeg|png|webp)$/i.test(safeName)) {
      throw new NotFoundException('Facility logo unavailable');
    }

    const logoDir = path.resolve(process.cwd(), 'data', 'uploads', 'facilities', 'logos');
    const fullPath = path.join(logoDir, safeName);
    if (!fullPath.startsWith(logoDir + path.sep)) {
      throw new NotFoundException('Facility logo unavailable');
    }

    const ext = path.extname(safeName).toLowerCase();
    const contentType =
      ext === '.png' ? 'image/png' : ext === '.webp' ? 'image/webp' : 'image/jpeg';

    try {
      const buffer = await fs.promises.readFile(fullPath);
      return { buffer, contentType };
    } catch {
      throw new NotFoundException('Facility logo file not found');
    }
  }

  private detectAllowedProfileImageType(
    buffer: Buffer,
    mimeType?: string,
    originalName?: string,
  ): { ext: string; contentType: string } | null {
    const ext = path.extname(originalName || '').toLowerCase();
    const mime = String(mimeType || '').toLowerCase().trim();

    const isJpeg = buffer.length >= 3 && buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff;
    const isPng =
      buffer.length >= 8 &&
      buffer[0] === 0x89 &&
      buffer[1] === 0x50 &&
      buffer[2] === 0x4e &&
      buffer[3] === 0x47 &&
      buffer[4] === 0x0d &&
      buffer[5] === 0x0a &&
      buffer[6] === 0x1a &&
      buffer[7] === 0x0a;
    const isWebp =
      buffer.length >= 12 &&
      buffer.subarray(0, 4).toString('ascii') === 'RIFF' &&
      buffer.subarray(8, 12).toString('ascii') === 'WEBP';

    if (isJpeg && (mime === 'image/jpeg' || mime === 'image/jpg' || ext === '.jpg' || ext === '.jpeg')) {
      return { ext: 'jpg', contentType: 'image/jpeg' };
    }
    if (isPng && (mime === 'image/png' || ext === '.png')) {
      return { ext: 'png', contentType: 'image/png' };
    }
    if (isWebp && (mime === 'image/webp' || ext === '.webp')) {
      return { ext: 'webp', contentType: 'image/webp' };
    }
    return null;
  }

  async addFacilityMember(
    facilityId: string,
    dto: AddFacilityMemberDto,
    actorUserId: string,
    file?: { originalname?: string; mimetype?: string; size?: number; buffer?: Buffer },
  ) {
    const prisma = (this.repository as any).db || (this.repository as any).prisma;
    const facility = await prisma.facility.findFirst({
      where: { id: facilityId, isDeleted: false },
      select: { id: true, name: true, facilityCode: true, adminLoginEmail: true },
    });
    if (!facility) {
      throw new NotFoundException('Facility not found');
    }

    const fullName = String(dto.fullName || '').trim();
    const email = String(dto.email || '').trim().toLowerCase();
    const phone = String(dto.phone || '').trim();
    let facilityRole = dto.facilityRole;
    const requestedCustomRoleId =
      typeof dto.customRoleId === 'string' && dto.customRoleId.trim()
        ? dto.customRoleId.trim()
        : null;
    let resolvedCustomRole: any = null;

    if (requestedCustomRoleId) {
      if (!prisma.facilityCustomRole?.findFirst) {
        throw new BadRequestException('Custom roles are not available.');
      }
      resolvedCustomRole = await prisma.facilityCustomRole.findFirst({
        where: {
          id: requestedCustomRoleId,
          facilityId: facility.id,
          isActive: true,
        },
      });
      if (!resolvedCustomRole) {
        throw new BadRequestException(
          'Selected role does not exist or does not belong to this facility.',
        );
      }
      facilityRole =
        resolvedCustomRole.code === 'MAIN_FACILITY_ADMIN'
          ? 'MAIN_FACILITY_ADMIN'
          : 'FACILITY_MANAGER';
    }

    if (!fullName || fullName.length > 150) {
      throw new BadRequestException('Full name is required (max 150 characters).');
    }
    if (!email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      throw new BadRequestException('Please enter a valid login email address.');
    }
    if (!phone || !/^[+0-9()\s-]{6,25}$/.test(phone)) {
      throw new BadRequestException('Please enter a valid phone number.');
    }
    if (facilityRole !== 'MAIN_FACILITY_ADMIN' && facilityRole !== 'FACILITY_MANAGER') {
      throw new BadRequestException('Only MAIN_FACILITY_ADMIN and FACILITY_MANAGER roles are allowed.');
    }

    // Validate optional profile picture BEFORE creating user/membership
    let validatedImage: { ext: string; buffer: Buffer } | null = null;
    if (file !== undefined && file !== null) {
      if (!file.buffer || file.buffer.length === 0) {
        throw new BadRequestException('Selected profile picture is empty.');
      }
      if (file.buffer.length > 5 * 1024 * 1024) {
        throw new BadRequestException('Profile picture must be 5 MB or smaller.');
      }
      const detected = this.detectAllowedProfileImageType(file.buffer, file.mimetype, file.originalname);
      if (!detected) {
        throw new BadRequestException('Unsupported profile picture format. Allowed: JPG, JPEG, PNG, WebP.');
      }
      validatedImage = { ext: detected.ext, buffer: file.buffer };
    }

    // Ensure email is not already the primary adminLoginEmail of another facility
    const otherAdminFac = await prisma.facility.findFirst({
      where: {
        isDeleted: false,
        id: { not: facility.id },
        adminLoginEmail: { equals: email, mode: 'insensitive' },
      },
      select: { id: true, name: true },
    });
    if (otherAdminFac) {
      throw new ConflictException(
        `This email is already assigned as the primary admin of facility "${otherAdminFac.name}".`,
      );
    }

    const result = await prisma.$transaction(async (tx: any) => {
      let user = await tx.user.findFirst({
        where: { email: { equals: email, mode: 'insensitive' } },
      });

      if (user) {
        const existingRoles = await tx.userRole.findMany({
          where: { userId: user.id },
          include: { role: { select: { name: true } } },
        });
        const roleNames: string[] = existingRoles
          .map((ur: any) => String(ur.role?.name || '').toUpperCase())
          .filter(Boolean);
        if (roleNames.includes('SUPER_ADMIN') || roleNames.includes('ADMIN')) {
          throw new ConflictException(
            'This email belongs to a Super Admin or Admin account and cannot be assigned a facility role.',
          );
        }

        // Prevent duplicate membership in this facility
        const existingSameFac = await tx.facilityMembership.findFirst({
          where: { facilityId: facility.id, userId: user.id, isActive: true },
        });
        if (existingSameFac) {
          throw new ConflictException(
            'This user already has an active role at this facility.',
          );
        }

        // Prevent cross-facility assignment conflict
        const existingOtherFac = await tx.facilityMembership.findFirst({
          where: { facilityId: { not: facility.id }, userId: user.id, isActive: true },
          include: { facility: { select: { name: true } } },
        });
        if (existingOtherFac) {
          throw new ConflictException(
            `This user is already assigned to facility "${existingOtherFac.facility?.name || 'another facility'}".`,
          );
        }

        // Preserve existing user fields & roles; fill fullName only if currently empty
        if (!user.fullName && fullName) {
          user = await tx.user.update({
            where: { id: user.id },
            data: { fullName },
          });
        }
      } else {
        const phoneConflict = await tx.user.findUnique({
          where: { phone },
          select: { id: true },
        });
        if (phoneConflict) {
          throw new ConflictException('This phone number is already registered to another account.');
        }

        user = await tx.user.create({
          data: {
            fullName,
            email,
            phone,
            status: 'ACTIVE',
          },
        });
      }

      // Ensure FACILITY_ADMIN role is attached so user can sign in via existing email OTP login
      let role = await tx.role.findFirst({ where: { name: 'FACILITY_ADMIN' } });
      if (!role) {
        role = await tx.role.create({
          data: { name: 'FACILITY_ADMIN', description: 'Facility Administrator' },
        });
      }
      const existingRole = await tx.userRole.findFirst({
        where: { userId: user.id, roleId: role.id },
      });
      if (!existingRole) {
        await tx.userRole.create({
          data: { userId: user.id, roleId: role.id },
        });
      }

      // Create/reactivate FacilityMembership WITHOUT touching Facility.adminLoginEmail
      const membershipData = {
        facilityRole,
        ...(resolvedCustomRole
          ? {
              customRoleId: resolvedCustomRole.id,
              permissions: Array.isArray(resolvedCustomRole.permissions)
                ? resolvedCustomRole.permissions
                : [],
            }
          : {}),
        isActive: true,
        assignedBy: actorUserId,
      };
      const membership = await tx.facilityMembership.upsert({
        where: {
          facilityId_userId: { facilityId: facility.id, userId: user.id },
        },
        create: {
          facilityId: facility.id,
          userId: user.id,
          ...membershipData,
        },
        update: membershipData,
      });

      return { user, membership };
    });

    // Store optional personal avatar against the User record ONLY (never Facility logo or gallery)
    if (validatedImage) {
      const photosDir = path.resolve(process.cwd(), 'data', 'uploads', 'photos');
      await fs.promises.mkdir(photosDir, { recursive: true });
      const safeName = `fa-admin-${result.user.id}-${crypto.randomUUID()}.${validatedImage.ext}`;
      const fullPath = path.join(photosDir, safeName);
      if (!fullPath.startsWith(photosDir + path.sep)) {
        throw new BadRequestException('Invalid profile photo storage path.');
      }
      await fs.promises.writeFile(fullPath, validatedImage.buffer);
      const oldKey = result.user.avatarKey ? path.basename(String(result.user.avatarKey)) : '';
      try {
        result.user = await prisma.user.update({
          where: { id: result.user.id },
          data: {
            avatarKey: safeName,
            avatarUrl: '/api/v1/facility-admin/me/photo',
          },
        });
      } catch (err) {
        await fs.promises.unlink(fullPath).catch(() => undefined);
        throw err;
      }
      if (oldKey && oldKey.startsWith('fa-admin-')) {
        const oldPath = path.join(photosDir, oldKey);
        if (oldPath.startsWith(photosDir + path.sep)) {
          await fs.promises.unlink(oldPath).catch(() => undefined);
        }
      }
    }

    await this.repository.createAuditLog({
      facilityId: facility.id,
      action: 'FACILITY_MEMBER_ADDED',
      performedBy: actorUserId,
      details: `Added ${facilityRole} account (${email})`,
    });

    return {
      id: result.membership.id,
      facilityId: facility.id,
      facilityName: facility.name,
      facilityCode: facility.facilityCode,
      userId: result.user.id,
      facilityRole: result.membership.facilityRole,
      isActive: result.membership.isActive,
      createdAt:
        result.membership.createdAt instanceof Date
          ? result.membership.createdAt.toISOString()
          : String(result.membership.createdAt || ''),
      user: {
        id: result.user.id,
        fullName: result.user.fullName || null,
        email: result.user.email,
        phone: result.user.phone,
        status: result.user.status,
        avatarUrl: result.user.avatarKey ? '/api/v1/facility-admin/me/photo' : result.user.avatarUrl || null,
      },
    };
  }

  async getFacilities(page = 1, limit = 50): Promise<FacilityFullResponseDto[]> {
    const facilities = await this.repository.findAllFacilities(false, page, limit);
    return facilities.map((f) => this.mapFacility(f));
  }

  async getFacilityById(id: string): Promise<FacilityFullResponseDto> {
    const facility = await this.repository.findFacilityById(id);
    if (!facility) {
      throw new NotFoundException('Facility profile not found in Master Registry');
    }
    return this.mapFacility(facility);
  }

  async updateFacility(
    id: string,
    dto: Partial<RegisterFacilityDto>,
    caller?: { userId: string; roles: string[] },
  ): Promise<FacilityFullResponseDto> {
    const facility = await this.repository.findFacilityById(id);
    if (!facility) throw new NotFoundException('Facility profile not found');

    if (caller) {
      const isSuperAdmin = caller.roles?.includes('SUPER_ADMIN');
      const isAdmin = caller.roles?.includes('ADMIN');
      if (!isSuperAdmin && !isAdmin) {
        const isFacilityAdmin = caller.roles?.includes('FACILITY_ADMIN');
        if (!isFacilityAdmin) {
          throw new ForbiddenException('Insufficient permissions to update facility details');
        }
        const isAffiliated = await this.repository.isUserAffiliatedWithFacility(id, caller.userId);
        if (!isAffiliated) {
          throw new ForbiddenException('You are not authorized to update details for a facility you are not affiliated with');
        }
      }
    }

    if (dto.adminLoginEmail !== undefined && dto.adminLoginEmail) {
      await this.ensureFacilityAdminUser(dto.adminLoginEmail, id);
    }

    const updated = await this.repository.updateFacility(id, dto);

    await this.repository.createAuditLog({
      facilityId: id,
      action: 'UPDATED',
      performedBy: caller?.userId,
      details: 'Updated facility profile details',
    });

    return this.mapFacility(updated);
  }

  async softDeleteFacility(id: string): Promise<{ message: string }> {
    const facility = await this.repository.findFacilityById(id);
    if (!facility) throw new NotFoundException('Facility profile not found');

    await this.repository.softDeleteFacility(id);
    return { message: 'Facility soft-deleted from active registry' };
  }

  // ─── Verification Workflow ───────────────────────────────────────────────

  async verifyFacility(id: string, dto: FacilityActionDto, adminUserId?: string): Promise<FacilityFullResponseDto> {
    const facility = await this.repository.findFacilityById(id);
    if (!facility) throw new NotFoundException('Facility profile not found');

    const prevStatus = facility.verificationStatus;
    const updated = await this.repository.updateFacility(id, {
      verificationStatus: 'VERIFIED',
      verificationNotes: dto.reason || 'Government & Healthcare Commission licenses verified',
      verifiedBy: adminUserId || 'ADMIN',
      verifiedAt: new Date(),
    });

    await this.repository.createHistory(id, {
      action: 'VERIFIED',
      previousStatus: prevStatus,
      newStatus: 'VERIFIED',
      reason: dto.reason || 'Licenses & accreditations verified',
      performedBy: adminUserId || 'ADMIN',
    });

    return this.mapFacility(updated);
  }

  async suspendFacility(id: string, dto: FacilityActionDto, adminUserId?: string): Promise<FacilityFullResponseDto> {
    const facility = await this.repository.findFacilityById(id);
    if (!facility) throw new NotFoundException('Facility profile not found');

    const prevStatus = facility.verificationStatus;
    const updated = await this.repository.updateFacility(id, {
      verificationStatus: 'SUSPENDED',
      verificationNotes: dto.reason || 'Operations suspended by authority',
    });

    await this.repository.createHistory(id, {
      action: 'SUSPENDED',
      previousStatus: prevStatus,
      newStatus: 'SUSPENDED',
      reason: dto.reason || 'Operations suspended',
      performedBy: adminUserId || 'ADMIN',
    });

    return this.mapFacility(updated);
  }

  async restoreFacility(id: string, dto: FacilityActionDto, adminUserId?: string): Promise<FacilityFullResponseDto> {
    const facility = await this.repository.findFacilityById(id, true);
    if (!facility) throw new NotFoundException('Facility profile not found');

    const prevStatus = facility.verificationStatus;
    const updated = await this.repository.updateFacility(id, {
      verificationStatus: 'VERIFIED',
      isDeleted: false,
      deletedAt: null,
    });

    await this.repository.createHistory(id, {
      action: 'RESTORED',
      previousStatus: prevStatus,
      newStatus: 'VERIFIED',
      reason: dto.reason || 'Facility restored',
      performedBy: adminUserId || 'ADMIN',
    });

    return this.mapFacility(updated);
  }

  // ─── Sub-entities (Departments, Rooms, Documents, Doctors) ───────────────

  async createDepartment(id: string, dto: CreateDepartmentDto): Promise<FullDepartmentResponseDto> {
    const facility = await this.repository.findFacilityById(id);
    if (!facility) throw new NotFoundException('Facility profile not found');

    const dept = await this.repository.createDepartment(id, dto);
    return {
      id: dept.id,
      facilityId: dept.facilityId,
      name: dept.name,
      code: dept.code || undefined,
      description: dept.description || undefined,
      departmentHead: dept.departmentHead || undefined,
      operatingHours: dept.operatingHours || undefined,
      createdAt: dept.createdAt.toISOString(),
    };
  }

  async getDepartments(id: string): Promise<FullDepartmentResponseDto[]> {
    const facility = await this.repository.findFacilityById(id);
    if (!facility) throw new NotFoundException('Facility profile not found');

    const depts = await this.repository.findDepartmentsByFacilityId(id);
    return depts.map((d) => ({
      id: d.id,
      facilityId: d.facilityId,
      name: d.name,
      code: d.code || undefined,
      description: d.description || undefined,
      departmentHead: d.departmentHead || undefined,
      operatingHours: d.operatingHours || undefined,
      createdAt: d.createdAt.toISOString(),
    }));
  }

  async createRoom(id: string, dto: CreateRoomDto): Promise<RoomResponseDto> {
    const facility = await this.repository.findFacilityById(id);
    if (!facility) throw new NotFoundException('Facility profile not found');

    const existingRooms = await this.repository.findRoomsByFacilityId(id);
    const isDuplicate = existingRooms.some(
      (r) => r.roomNumber.trim().toLowerCase() === dto.roomNumber.trim().toLowerCase(),
    );
    if (isDuplicate) {
      throw new ConflictException(`Room number '${dto.roomNumber}' already exists in this facility`);
    }

    const room = await this.repository.createRoom(id, dto);
    return {
      id: room.id,
      facilityId: room.facilityId,
      departmentId: room.departmentId || undefined,
      roomNumber: room.roomNumber,
      roomName: room.roomName || undefined,
      building: room.building || undefined,
      block: room.block || undefined,
      floor: room.floor || undefined,
      wing: room.wing || undefined,
      roomCategory: room.roomCategory,
      capacity: room.capacity,
      isOperational: room.isOperational,
      createdAt: room.createdAt.toISOString(),
    };
  }

  async getRooms(id: string): Promise<RoomResponseDto[]> {
    const facility = await this.repository.findFacilityById(id);
    if (!facility) throw new NotFoundException('Facility profile not found');

    const rooms = await this.repository.findRoomsByFacilityId(id);
    return rooms.map((r) => ({
      id: r.id,
      facilityId: r.facilityId,
      departmentId: r.departmentId || undefined,
      roomNumber: r.roomNumber,
      roomName: r.roomName || undefined,
      building: r.building || undefined,
      block: r.block || undefined,
      floor: r.floor || undefined,
      wing: r.wing || undefined,
      roomCategory: r.roomCategory,
      capacity: r.capacity,
      isOperational: r.isOperational,
      createdAt: r.createdAt.toISOString(),
    }));
  }

  async attachDocument(id: string, dto: AttachFacilityDocumentDto): Promise<FacilityDocumentResponseDto> {
    const facility = await this.repository.findFacilityById(id);
    if (!facility) throw new NotFoundException('Facility profile not found');

    const doc = await this.repository.attachDocument(id, dto);

    await this.repository.createAuditLog({
      facilityId: id,
      action: 'DOCUMENT_ATTACHED',
      details: `Attached ${dto.documentType} using MedicalAttachment ${dto.medicalAttachmentId}`,
    });

    return {
      id: doc.id,
      documentType: doc.documentType,
      medicalAttachmentId: doc.medicalAttachmentId || undefined,
      verificationStatus: doc.verificationStatus,
      createdAt: doc.createdAt.toISOString(),
    };
  }

  async getDocuments(id: string): Promise<FacilityDocumentResponseDto[]> {
    const facility = await this.repository.findFacilityById(id);
    if (!facility) throw new NotFoundException('Facility profile not found');

    const docs = await this.repository.findDocumentsByFacilityId(id);
    return docs.map((d) => ({
      id: d.id,
      documentType: d.documentType,
      medicalAttachmentId: d.medicalAttachmentId || undefined,
      verificationStatus: d.verificationStatus,
      createdAt: d.createdAt.toISOString(),
    }));
  }

  async assignDoctor(id: string, dto: AssignDoctorToFacilityDto): Promise<any> {
    const facility = await this.repository.findFacilityById(id);
    if (!facility) throw new NotFoundException('Facility profile not found');

    return this.repository.assignDoctor(id, dto);
  }

  async generateQr(userId: string, id: string): Promise<{ facilityId: string; qrToken: string }> {
    const facility = await this.repository.findFacilityById(id);
    if (!facility) throw new NotFoundException('Facility profile not found');

    const qr = await this.qrService.generateQr(userId, {
      entityId: id,
      entityType: QrEntityType.FACILITY_ID,
    });

    return { facilityId: id, qrToken: qr.token };
  }

  async getHistory(id: string): Promise<FacilityHistoryItemDto[]> {
    const facility = await this.repository.findFacilityById(id, true);
    if (!facility) throw new NotFoundException('Facility profile not found');

    const history = await this.repository.findHistoryByFacilityId(id);
    return history.map((h) => ({
      id: h.id,
      facilityId: h.facilityId,
      action: h.action,
      previousStatus: h.previousStatus || undefined,
      newStatus: h.newStatus,
      reason: h.reason || undefined,
      performedBy: h.performedBy || undefined,
      createdAt: h.createdAt.toISOString(),
    }));
  }

  // ─── Search & Stats ───────────────────────────────────────────────────────

  async searchFacilities(query: string): Promise<FacilityFullResponseDto[]> {
    if (!query || query.trim().length === 0) return [];
    const facilities = await this.repository.searchFacilities(query.trim());
    return facilities.map((f) => this.mapFacility(f));
  }

  async getStatistics(): Promise<FacilityStatsResponseDto> {
    return this.repository.getStatistics();
  }

  // ─── Legacy Method Hooks (Backward Compatibility) ──────────────────────────

  async listFacilities(): Promise<FacilityResponseDto[]> {
    const list = await this.repository.findAllFacilities();
    return list.map((f) => ({
      id: f.id,
      name: f.name,
      address: f.streetAddress,
      phone: f.phone,
    }));
  }

  async getFacilityDetails(facilityId: string): Promise<FacilityResponseDto> {
    const facility = await this.repository.findFacilityById(facilityId);
    if (!facility) throw new NotFoundException('Facility not found');
    return {
      id: facility.id,
      name: facility.name,
      address: facility.streetAddress,
      phone: facility.phone,
    };
  }

  async listDepartments(facilityId: string): Promise<DepartmentResponseDto[]> {
    const facility = await this.repository.findFacilityById(facilityId);
    if (!facility) throw new NotFoundException('Facility not found');

    const list = await this.repository.findDepartmentsByFacilityId(facilityId);
    return list.map((d) => ({
      id: d.id,
      name: d.name,
      description: d.description || undefined,
    }));
  }

  async listDoctors(facilityId: string): Promise<DoctorProfileResponseDto[]> {
    const facility = await this.repository.findFacilityById(facilityId);
    if (!facility) throw new NotFoundException('Facility not found');

    const list = await this.repository.findDoctorsByFacilityId(facilityId);
    return list.map((d) => ({
      id: d.id,
      fullName: d.fullName,
      specialization: d.primarySpecialization || 'General',
      credentials: d.medicalCouncil || 'MD',
    }));
  }

  private async getDefaultCurrency(): Promise<string> {
    if (!this.db) return 'USD';
    try {
      const conf = await (this.db as any).systemConfiguration.findUnique({
        where: { key: 'FINANCIAL_DEFAULT_CURRENCY' },
      });
      return conf?.value || 'USD';
    } catch {
      return 'USD';
    }
  }

  async getChargemaster(facilityId: string): Promise<any> {
    const facility = await this.repository.findFacilityById(facilityId);
    if (!facility) throw new NotFoundException('Facility profile not found');

    const defaultCurrency = await this.getDefaultCurrency();
    const facilityCurrency = (facility as any).billingCurrency || defaultCurrency;

    if (this.db) {
      try {
        const procedures = await (this.db as any).procedureCatalogue.findMany({
          where: { status: 'ACTIVE' },
          orderBy: { sortOrder: 'asc' },
        });

        const facilityOverrides = await (this.db as any).facilityProcedurePrice.findMany({
          where: { facilityId, isActive: true },
        });

        const overrideMap = new Map<string, any>();
        for (const ov of facilityOverrides) {
          overrideMap.set(ov.procedureId, ov);
        }

        const items = procedures.map((p: any) => {
          const override = overrideMap.get(p.id) || overrideMap.get(p.code);
          const charge = override ? Number(override.price) : Number(p.standardCharge);
          const cur = override?.currency || facilityCurrency;
          const isFacilityOverride = Boolean(override);

          return {
            id: p.id,
            cptCode: p.code,
            procedureName: p.name,
            category: p.category,
            description: p.description,
            department: p.category === 'CARDIOLOGY' ? 'Cath Lab' : 'Clinical Services',
            standardCharge: charge,
            baseCharge: Number(p.standardCharge),
            discountedCashPrice: Math.round(charge * 0.9),
            insuredPrice: Math.round(charge * 0.95),
            currency: cur,
            isFacilityOverride,
            effectiveFrom: override?.effectiveFrom || p.createdAt,
            effectiveTo: override?.effectiveTo || null,
            status: p.status,
          };
        });

        return {
          facilityId: facility.id,
          facilityName: facility.name,
          facilityType: facility.facilityType,
          currency: facilityCurrency,
          chargemasterVersion: '2026.1',
          lastUpdatedAt: facility.updatedAt ? new Date(facility.updatedAt).toISOString() : new Date().toISOString(),
          itemCount: items.length,
          items,
        };
      } catch (err: any) {
        this.logger.warn(`Could not load chargemaster from database: ${err.message}`);
      }
    }

    return {
      facilityId: facility.id,
      facilityName: facility.name,
      facilityType: facility.facilityType,
      currency: facilityCurrency,
      chargemasterVersion: '2026.1',
      lastUpdatedAt: new Date().toISOString(),
      itemCount: 0,
      items: [],
    };
  }

  async setFacilityProcedurePrice(
    facilityId: string,
    dto: { procedureCode: string; price: number; currency?: string; effectiveFrom?: string; effectiveTo?: string }
  ): Promise<any> {
    const facility = await this.repository.findFacilityById(facilityId);
    if (!facility) throw new NotFoundException('Facility profile not found');

    if (!this.db) throw new ConflictException('Database connection not available');

    const proc = await (this.db as any).procedureCatalogue.findFirst({
      where: { code: dto.procedureCode },
    });
    if (!proc) throw new NotFoundException(`Procedure with code '${dto.procedureCode}' not found in catalogue`);

    const effectiveFrom = dto.effectiveFrom ? new Date(dto.effectiveFrom) : new Date();
    const effectiveTo = dto.effectiveTo ? new Date(dto.effectiveTo) : null;
    const currency = dto.currency || (await this.getDefaultCurrency());

    // Deactivate previous active price override for this procedure and facility
    await (this.db as any).facilityProcedurePrice.updateMany({
      where: { facilityId, procedureId: proc.id, isActive: true },
      data: { isActive: false, effectiveTo: new Date() },
    });

    const created = await (this.db as any).facilityProcedurePrice.create({
      data: {
        facilityId,
        procedureId: proc.id,
        price: Number(dto.price),
        currency,
        effectiveFrom,
        effectiveTo,
        isActive: true,
      },
    });

    return {
      success: true,
      data: created,
      message: `Facility price override of ${currency} ${dto.price} configured for procedure '${proc.name}' at '${facility.name}'.`,
    };
  }

  async getFacilityProcedurePrice(facilityId: string, procedureCode: string): Promise<any> {
    const facility = await this.repository.findFacilityById(facilityId);
    if (!facility) throw new NotFoundException('Facility profile not found');

    if (!this.db) throw new ConflictException('Database connection not available');

    const proc = await (this.db as any).procedureCatalogue.findFirst({
      where: { code: procedureCode },
    });
    if (!proc) throw new NotFoundException(`Procedure '${procedureCode}' not found in catalogue`);

    const defaultCurrency = await this.getDefaultCurrency();
    const facilityCurrency = (facility as any).billingCurrency || defaultCurrency;
    const policy = (facility as any).unconfiguredPricingPolicy || 'REQUIRE_EXPLICIT_PRICE';

    const override = await (this.db as any).facilityProcedurePrice.findFirst({
      where: {
        facilityId,
        procedureId: proc.id,
        isActive: true,
        effectiveFrom: { lte: new Date() },
        OR: [{ effectiveTo: null }, { effectiveTo: { gte: new Date() } }],
      },
      orderBy: { effectiveFrom: 'desc' },
    });

    let effectivePrice = 0;
    let currency = facilityCurrency;
    let isFacilityOverride = false;
    let pricingAvailable = true;
    let pricingNotes = '';

    if (override) {
      effectivePrice = Number(override.price);
      currency = override.currency || facilityCurrency;
      isFacilityOverride = true;
      pricingNotes = 'Explicit facility chargemaster price override applied.';
    } else {
      // No explicit override exists. Apply facility unconfiguredPricingPolicy
      if (policy === 'ALLOW_COMPATIBLE_CATALOGUE') {
        const procCurrency = (proc as any).currency || 'USD';
        if (procCurrency === facilityCurrency) {
          effectivePrice = Number(proc.standardCharge);
          currency = facilityCurrency;
          isFacilityOverride = false;
          pricingNotes = 'Standard catalogue fallback authorized by compatible currency policy.';
        } else {
          pricingAvailable = false;
          effectivePrice = 0;
          pricingNotes = `Incompatible currency: Procedure catalogue currency is ${procCurrency} but facility operates in ${facilityCurrency}. Explicit override required.`;
        }
      } else {
        // REQUIRE_EXPLICIT_PRICE
        pricingAvailable = false;
        effectivePrice = 0;
        pricingNotes = `Explicit facility price required: Facility policy ${policy} prohibits standard catalogue fallback.`;
      }
    }

    return {
      facilityId: facility.id,
      facilityName: facility.name,
      procedureId: proc.id,
      cptCode: proc.code,
      procedureName: proc.name,
      category: proc.category,
      price: effectivePrice,
      effectivePrice,
      standardCharge: Number(proc.standardCharge),
      currency,
      isFacilityOverride,
      pricingAvailable,
      pricingNotes,
      facilityCurrency,
      pricingPolicy: policy,
      effectiveDate: override?.effectiveFrom || proc.createdAt,
    };
  }

  async getPricingRules(facilityId: string): Promise<any> {
    const facility = await this.repository.findFacilityById(facilityId);
    if (!facility) throw new NotFoundException('Facility profile not found');

    const defaultCurrency = await this.getDefaultCurrency();

    let maxDiscount = 30;
    let supervisorThreshold = 15;

    if (this.db) {
      try {
        const maxConf = await (this.db as any).systemConfiguration.findUnique({
          where: { key: 'DISCOUNT_MAX_DOCTOR_PERCENT' },
        });
        if (maxConf?.value) maxDiscount = Number(maxConf.value);

        const supConf = await (this.db as any).systemConfiguration.findUnique({
          where: { key: 'DISCOUNT_SUPERVISOR_THRESHOLD_PERCENT' },
        });
        if (supConf?.value) supervisorThreshold = Number(supConf.value);
      } catch {}
    }

    return {
      facilityId: facility.id,
      facilityName: facility.name,
      currency: defaultCurrency,
      rules: {
        standardDoctorDiscountThresholdPercent: supervisorThreshold,
        supervisorApprovalRequiredThresholdPercent: supervisorThreshold,
        maxDiscountCeilingPercent: maxDiscount,
        allowDoctorDiscretion: true,
        supervisorRoles: ['FACILITY_ADMIN', 'ADMIN', 'SUPER_ADMIN'],
      },
      effectiveDate:
        (facility as any).updatedAt?.toISOString?.() ||
        (facility as any).createdAt?.toISOString?.() ||
        null,
    };
  }

  private getFacilityMediaDir(): string {
    const dir = path.resolve(process.cwd(), 'data', 'uploads', 'facilities');
    if (!fs.existsSync(dir)) {
      fs.mkdirSync(dir, { recursive: true });
    }
    return dir;
  }

  private getFacilityMediaManifestPath(facilityId: string): string {
    const safeId = facilityId.replace(/[^a-zA-Z0-9_-]/g, '');
    return path.join(this.getFacilityMediaDir(), `manifest-${safeId}.json`);
  }

  private readFacilityMediaManifest(facilityId: string): any[] {
    const manifestPath = this.getFacilityMediaManifestPath(facilityId);
    if (!fs.existsSync(manifestPath)) return [];
    try {
      const raw = fs.readFileSync(manifestPath, 'utf-8');
      const parsed = JSON.parse(raw);
      return Array.isArray(parsed) ? parsed : [];
    } catch {
      return [];
    }
  }

  private writeFacilityMediaManifest(facilityId: string, items: any[]): void {
    const manifestPath = this.getFacilityMediaManifestPath(facilityId);
    const tmpPath = `${manifestPath}.${crypto.randomBytes(4).toString('hex')}.tmp`;
    fs.writeFileSync(tmpPath, JSON.stringify(items, null, 2), 'utf-8');
    fs.renameSync(tmpPath, manifestPath);
  }

  async listFacilityMedia(facilityId: string): Promise<any[]> {
    const facility = await this.repository.findFacilityById(facilityId);
    if (!facility) throw new NotFoundException('Facility not found');

    const items = this.readFacilityMediaManifest(facilityId);
    return items.map((m) => ({
      id: m.id,
      facilityId: m.facilityId,
      originalName: m.originalName,
      mimeType: m.mimeType,
      fileSize: m.fileSize,
      url: `/api/v1/facilities/${facilityId}/media/${m.id}`,
      createdAt: m.createdAt,
    }));
  }

  async uploadFacilityMedia(
    facilityId: string,
    file: { buffer?: Buffer; mimetype?: string; originalname?: string; size?: number },
    userId?: string,
  ): Promise<any> {
    const facility = await this.repository.findFacilityById(facilityId);
    if (!facility) throw new NotFoundException('Facility not found');
    if (!file || !file.buffer || file.buffer.length === 0) {
      throw new BadRequestException('Image file is required');
    }

    const allowedMimeToExt: Record<string, string> = {
      'image/jpeg': '.jpg',
      'image/jpg': '.jpg',
      'image/png': '.png',
      'image/webp': '.webp',
    };
    const mime = String(file.mimetype || '').toLowerCase();
    const ext = allowedMimeToExt[mime];
    if (!ext) {
      throw new BadRequestException('Unsupported file type. Allowed formats: JPEG, PNG, WebP.');
    }

    const maxBytes = 5 * 1024 * 1024;
    if (file.buffer.length > maxBytes) {
      throw new BadRequestException('File size exceeds maximum limit of 5 MB.');
    }

    const mediaId = crypto.randomUUID();
    const safeFacId = facilityId.replace(/[^a-zA-Z0-9_-]/g, '');
    const safeFilename = `fac-${safeFacId}-${Date.now()}-${crypto.randomBytes(6).toString('hex')}${ext}`;
    const fullPath = path.join(this.getFacilityMediaDir(), safeFilename);
    fs.writeFileSync(fullPath, file.buffer);

    const safeOriginalName = path.basename(String(file.originalname || `facility-photo${ext}`)).slice(0, 120);
    const entry = {
      id: mediaId,
      facilityId,
      originalName: safeOriginalName,
      fileName: safeFilename,
      mimeType: mime === 'image/jpg' ? 'image/jpeg' : mime,
      fileSize: file.buffer.length,
      uploadedBy: userId || null,
      createdAt: new Date().toISOString(),
    };

    const existing = this.readFacilityMediaManifest(facilityId);
    this.writeFacilityMediaManifest(facilityId, [entry, ...existing]);

    return {
      id: entry.id,
      facilityId: entry.facilityId,
      originalName: entry.originalName,
      mimeType: entry.mimeType,
      fileSize: entry.fileSize,
      url: `/api/v1/facilities/${facilityId}/media/${entry.id}`,
      createdAt: entry.createdAt,
    };
  }

  async getFacilityMediaFile(facilityId: string, mediaId: string): Promise<{ buffer: Buffer; mimeType: string; originalName: string }> {
    const facility = await this.repository.findFacilityById(facilityId);
    if (!facility) throw new NotFoundException('Facility not found');

    const items = this.readFacilityMediaManifest(facilityId);
    const found = items.find((m) => m.id === mediaId && m.facilityId === facilityId);
    if (!found) {
      throw new NotFoundException('Facility media item not found');
    }

    const safeFileName = path.basename(String(found.fileName));
    const fullPath = path.join(this.getFacilityMediaDir(), safeFileName);
    if (!fs.existsSync(fullPath)) {
      throw new NotFoundException('Facility media file missing from storage');
    }

    return {
      buffer: fs.readFileSync(fullPath),
      mimeType: found.mimeType || 'image/jpeg',
      originalName: found.originalName || safeFileName,
    };
  }
}
