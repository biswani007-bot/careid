import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { createHash } from 'node:crypto';
import { DatabaseService } from '@database/database.service';
import { OpenDentalCryptoService } from './opendental-crypto.service';
import { OpenDentalClientService, type OpenDentalCredentials } from './opendental-client.service';
import type { TriggerOpenDentalSyncDto, UpsertOpenDentalConfigDto } from './dto/opendental.dto';
import { normalizeFacilityPermissions } from '@modules/facility-admin/facility-rbac';

export const OPENDENTAL_PROVIDER = 'OPENDENTAL';
export const DEFAULT_OPENDENTAL_BASE_URL = 'https://api.opendental.com/api/v1';

interface AuthorizedFacilityContext {
  facilityId: string;
  facilityName: string;
  facilityCode: string;
  role: 'FACILITY_ADMIN' | 'DOCTOR';
  availableFacilities: Array<{
    id: string;
    name: string;
    facilityCode: string;
    assignmentType: string;
  }>;
}

@Injectable()
export class OpenDentalService {
  constructor(
    private readonly prisma: DatabaseService,
    private readonly crypto: OpenDentalCryptoService,
    private readonly client: OpenDentalClientService,
  ) {}

  private normalizeRoles(roles?: string[] | string): string[] {
    if (Array.isArray(roles)) return roles.map((r) => String(r).toUpperCase());
    if (typeof roles === 'string' && roles.trim()) return [roles.trim().toUpperCase()];
    return [];
  }

  /**
   * Authoritative server-side facility resolution.
   * Never trusts a client-supplied facilityId without verifying active ownership/mapping.
   */
  async resolveAuthorizedFacility(
    userId: string,
    rolesInput?: string[] | string,
    requestedFacilityId?: string,
  ): Promise<AuthorizedFacilityContext> {
    if (!userId) {
      throw new ForbiddenException('Authenticated user identity is required');
    }
    const roles = this.normalizeRoles(rolesInput);
    const isFacilityAdmin = roles.includes('FACILITY_ADMIN');
    const isDoctor =
      roles.includes('DOCTOR') ||
      roles.includes('VETERINARIAN') ||
      roles.includes('DOCTOR_VET');

    if (isFacilityAdmin) {
      const user = await this.prisma.user.findUnique({
        where: { id: userId },
        select: { id: true, email: true },
      });
      const email = user?.email?.trim().toLowerCase();
      if (!user || !email) {
        throw new ForbiddenException('No facility admin email associated with this account');
      }

      // 1. Check active FacilityMembership first (supports membership-based MAIN_FACILITY_ADMIN & FACILITY_MANAGER)
      let facility: { id: string; name: string; facilityCode: string } | null = null;
      let facilityRole: 'MAIN_FACILITY_ADMIN' | 'FACILITY_MANAGER' = 'MAIN_FACILITY_ADMIN';
      let rawPermissions: unknown = [];
      if ((this.prisma as any).facilityMembership?.findFirst) {
        const membership = await (this.prisma as any).facilityMembership.findFirst({
          where: {
            userId: user.id,
            isActive: true,
            facility: { isDeleted: false },
          },
          include: {
            customRole: true,
            facility: { select: { id: true, name: true, facilityCode: true } },
          },
          orderBy: { createdAt: 'asc' },
        });
        if (membership?.facility) {
          facility = membership.facility;
          facilityRole =
            membership.facilityRole === 'FACILITY_MANAGER'
              ? 'FACILITY_MANAGER'
              : 'MAIN_FACILITY_ADMIN';
          rawPermissions =
            membership.customRole && membership.customRole.isActive
              ? membership.customRole.permissions
              : membership.permissions;
        }
      }

      // 2. Fall back to legacy Facility.adminLoginEmail
      if (!facility) {
        facility = await this.prisma.facility.findFirst({
          where: {
            adminLoginEmail: { equals: email, mode: 'insensitive' },
            isDeleted: false,
          },
          select: { id: true, name: true, facilityCode: true },
        });
      }

      if (!facility) {
        throw new ForbiddenException('No active facility is assigned to this Facility Admin account');
      }
      if (facilityRole === 'FACILITY_MANAGER') {
        const perms = normalizeFacilityPermissions(rawPermissions);
        if (!perms.includes('OPENDENTAL')) {
          throw new ForbiddenException('You do not have permission to access OpenDental integration.');
        }
      }
      if (requestedFacilityId && requestedFacilityId.trim() && requestedFacilityId.trim() !== facility.id) {
        throw new ForbiddenException('Facility Admin cannot access another facility OpenDental configuration');
      }
      return {
        facilityId: facility.id,
        facilityName: facility.name,
        facilityCode: facility.facilityCode,
        role: 'FACILITY_ADMIN',
        availableFacilities: [
          { id: facility.id, name: facility.name, facilityCode: facility.facilityCode, assignmentType: 'ADMIN' },
        ],
      };
    }

    if (isDoctor) {
      const doctor = await this.prisma.doctorProfile.findFirst({
        where: { userId, isDeleted: false },
        select: { id: true },
      });
      if (!doctor) {
        throw new ForbiddenException('No active doctor profile found for this account');
      }
      const mappings = await this.prisma.doctorFacility.findMany({
        where: {
          doctorId: doctor.id,
          isActive: true,
          facility: { isDeleted: false },
        },
        include: {
          facility: { select: { id: true, name: true, facilityCode: true } },
        },
        orderBy: [{ createdAt: 'asc' }],
      });
      if (!mappings.length) {
        throw new ForbiddenException('No active facility is mapped to this doctor account');
      }

      const availableFacilities = mappings.map((m) => ({
        id: m.facility.id,
        name: m.facility.name,
        facilityCode: m.facility.facilityCode,
        assignmentType: m.assignmentType || 'PRIMARY',
      }));

      let chosen =
        mappings.find((m) => m.assignmentType === 'PRIMARY') || mappings[0];

      if (requestedFacilityId && requestedFacilityId.trim()) {
        const match = mappings.find((m) => m.facilityId === requestedFacilityId.trim());
        if (!match) {
          throw new ForbiddenException('You are not authorized to manage OpenDental settings for this facility');
        }
        chosen = match;
      }

      return {
        facilityId: chosen.facility.id,
        facilityName: chosen.facility.name,
        facilityCode: chosen.facility.facilityCode,
        role: 'DOCTOR',
        availableFacilities,
      };
    }

    throw new ForbiddenException('Only Facility Admins and Doctors can manage OpenDental integration');
  }

  private mapPublicConfig(config: any | null, ctx: AuthorizedFacilityContext) {
    if (!config) {
      return {
        configured: false,
        id: null,
        facilityId: ctx.facilityId,
        facilityName: ctx.facilityName,
        facilityCode: ctx.facilityCode,
        availableFacilities: ctx.availableFacilities,
        provider: OPENDENTAL_PROVIDER,
        baseUrl: DEFAULT_OPENDENTAL_BASE_URL,
        developerKeyMasked: '',
        customerKeyMasked: '',
        hasDeveloperKey: false,
        hasCustomerKey: false,
        isActive: false,
        connectionStatus: 'NOT_CONFIGURED',
        lastTestAt: null,
        lastTestStatus: null,
        lastTestMessage: null,
        lastSyncAt: null,
        lastSyncStatus: null,
        lastSyncError: null,
        syncCounts: null,
        updatedAt: null,
      };
    }

    return {
      configured: true,
      id: config.id,
      facilityId: ctx.facilityId,
      facilityName: ctx.facilityName,
      facilityCode: ctx.facilityCode,
      availableFacilities: ctx.availableFacilities,
      provider: config.provider,
      baseUrl: config.baseUrl || DEFAULT_OPENDENTAL_BASE_URL,
      developerKeyMasked: this.crypto.mask(config.developerKeyLast4 || ''),
      customerKeyMasked: this.crypto.mask(config.customerKeyLast4 || ''),
      hasDeveloperKey: Boolean(config.encryptedDeveloperKey),
      hasCustomerKey: Boolean(config.encryptedCustomerKey),
      isActive: Boolean(config.isActive),
      connectionStatus: config.connectionStatus || 'DISCONNECTED',
      lastTestAt: config.lastTestAt instanceof Date ? config.lastTestAt.toISOString() : config.lastTestAt || null,
      lastTestStatus: config.lastTestStatus || null,
      lastTestMessage: config.lastTestMessage || null,
      lastSyncAt: config.lastSyncAt instanceof Date ? config.lastSyncAt.toISOString() : config.lastSyncAt || null,
      lastSyncStatus: config.lastSyncStatus || null,
      lastSyncError: config.lastSyncError || null,
      syncCounts: config.syncCounts || null,
      updatedAt: config.updatedAt instanceof Date ? config.updatedAt.toISOString() : config.updatedAt || null,
    };
  }

  private decryptCredentials(config: any): OpenDentalCredentials {
    return {
      baseUrl: config.baseUrl || DEFAULT_OPENDENTAL_BASE_URL,
      developerKey: this.crypto.decrypt(config.encryptedDeveloperKey),
      customerKey: this.crypto.decrypt(config.encryptedCustomerKey),
    };
  }

  private async logAudit(facilityId: string, userId: string, action: string, details: string) {
    try {
      await this.prisma.facilityAuditLog.create({
        data: { facilityId, action, performedBy: userId, details },
      });
    } catch {
      // Never block primary action on audit write failure
    }
  }

  async getConfig(userId: string, roles?: string[] | string, requestedFacilityId?: string) {
    const ctx = await this.resolveAuthorizedFacility(userId, roles, requestedFacilityId);
    const config = await (this.prisma as any).facilityEhrIntegration.findUnique({
      where: {
        facilityId_provider: { facilityId: ctx.facilityId, provider: OPENDENTAL_PROVIDER },
      },
    });
    return this.mapPublicConfig(config, ctx);
  }

  async upsertConfig(
    userId: string,
    roles: string[] | string | undefined,
    dto: UpsertOpenDentalConfigDto,
  ) {
    const ctx = await this.resolveAuthorizedFacility(userId, roles, dto.facilityId);
    let baseUrl: string;
    try {
      baseUrl = this.client.normalizeBaseUrl(dto.baseUrl);
    } catch (e: unknown) {
      throw new BadRequestException(e instanceof Error ? e.message : 'Invalid Base URL');
    }

    const existing = await (this.prisma as any).facilityEhrIntegration.findUnique({
      where: {
        facilityId_provider: { facilityId: ctx.facilityId, provider: OPENDENTAL_PROVIDER },
      },
    });

    const newDevKey = dto.developerKey?.trim() || '';
    const newCustKey = dto.customerKey?.trim() || '';

    if (!existing) {
      if (!newDevKey || !newCustKey) {
        throw new BadRequestException(
          'Both Developer API Key and Customer API Key are required to configure OpenDental.',
        );
      }
      const created = await (this.prisma as any).facilityEhrIntegration.create({
        data: {
          facilityId: ctx.facilityId,
          provider: OPENDENTAL_PROVIDER,
          baseUrl,
          encryptedDeveloperKey: this.crypto.encrypt(newDevKey),
          encryptedCustomerKey: this.crypto.encrypt(newCustKey),
          developerKeyLast4: this.crypto.last4(newDevKey),
          customerKeyLast4: this.crypto.last4(newCustKey),
          isActive: false,
          connectionStatus: 'DISCONNECTED',
          createdByUserId: userId,
          updatedByUserId: userId,
        },
      });
      await this.logAudit(ctx.facilityId, userId, 'OPENDENTAL_CONFIG_CREATED', `Created by ${ctx.role}`);
      return this.mapPublicConfig(created, ctx);
    }

    const credsChanged = Boolean(newDevKey || newCustKey || baseUrl !== existing.baseUrl);
    const updateData: Record<string, any> = {
      baseUrl,
      updatedByUserId: userId,
    };
    if (newDevKey) {
      updateData.encryptedDeveloperKey = this.crypto.encrypt(newDevKey);
      updateData.developerKeyLast4 = this.crypto.last4(newDevKey);
    }
    if (newCustKey) {
      updateData.encryptedCustomerKey = this.crypto.encrypt(newCustKey);
      updateData.customerKeyLast4 = this.crypto.last4(newCustKey);
    }
    if (credsChanged) {
      updateData.connectionStatus = 'DISCONNECTED';
      updateData.isActive = false;
      updateData.lastTestStatus = null;
      updateData.lastTestMessage = 'Credentials updated. Please run Test Connection to verify.';
    }

    const updated = await (this.prisma as any).facilityEhrIntegration.update({
      where: { id: existing.id },
      data: updateData,
    });
    await this.logAudit(
      ctx.facilityId,
      userId,
      'OPENDENTAL_CONFIG_UPDATED',
      `Updated by ${ctx.role}${credsChanged ? ' (credentials changed)' : ''}`,
    );
    return this.mapPublicConfig(updated, ctx);
  }

  async testConnection(
    userId: string,
    roles?: string[] | string,
    requestedFacilityId?: string,
  ) {
    const ctx = await this.resolveAuthorizedFacility(userId, roles, requestedFacilityId);
    const config = await (this.prisma as any).facilityEhrIntegration.findUnique({
      where: {
        facilityId_provider: { facilityId: ctx.facilityId, provider: OPENDENTAL_PROVIDER },
      },
    });
    if (!config) {
      throw new NotFoundException('OpenDental integration is not configured for this facility.');
    }

    const creds = this.decryptCredentials(config);
    const result = await this.client.testConnection(creds);

    const updated = await (this.prisma as any).facilityEhrIntegration.update({
      where: { id: config.id },
      data: {
        lastTestAt: new Date(),
        lastTestStatus: result.success ? 'SUCCESS' : 'FAILED',
        lastTestMessage: result.message,
        connectionStatus: result.success ? 'CONNECTED' : 'ERROR',
        isActive: result.success ? config.isActive : false,
        updatedByUserId: userId,
      },
    });

    await this.logAudit(
      ctx.facilityId,
      userId,
      'OPENDENTAL_CONNECTION_TESTED',
      `Result=${result.success ? 'SUCCESS' : 'FAILED'} by ${ctx.role}`,
    );

    return {
      test: result,
      config: this.mapPublicConfig(updated, ctx),
    };
  }

  async activate(userId: string, roles?: string[] | string, requestedFacilityId?: string) {
    const ctx = await this.resolveAuthorizedFacility(userId, roles, requestedFacilityId);
    const config = await (this.prisma as any).facilityEhrIntegration.findUnique({
      where: {
        facilityId_provider: { facilityId: ctx.facilityId, provider: OPENDENTAL_PROVIDER },
      },
    });
    if (!config) {
      throw new NotFoundException('OpenDental integration is not configured for this facility.');
    }

    if (config.lastTestStatus !== 'SUCCESS') {
      throw new BadRequestException(
        'Please run a successful Test Connection before activating the OpenDental integration.',
      );
    }

    const updated = await (this.prisma as any).facilityEhrIntegration.update({
      where: { id: config.id },
      data: {
        isActive: true,
        connectionStatus: 'CONNECTED',
        updatedByUserId: userId,
      },
    });
    await this.logAudit(ctx.facilityId, userId, 'OPENDENTAL_ACTIVATED', `Activated by ${ctx.role}`);
    return this.mapPublicConfig(updated, ctx);
  }

  async disconnect(userId: string, roles?: string[] | string, requestedFacilityId?: string) {
    const ctx = await this.resolveAuthorizedFacility(userId, roles, requestedFacilityId);
    const config = await (this.prisma as any).facilityEhrIntegration.findUnique({
      where: {
        facilityId_provider: { facilityId: ctx.facilityId, provider: OPENDENTAL_PROVIDER },
      },
    });
    if (!config) {
      throw new NotFoundException('OpenDental integration is not configured for this facility.');
    }

    const updated = await (this.prisma as any).facilityEhrIntegration.update({
      where: { id: config.id },
      data: {
        isActive: false,
        connectionStatus: 'DISCONNECTED',
        updatedByUserId: userId,
      },
    });
    await this.logAudit(ctx.facilityId, userId, 'OPENDENTAL_DISCONNECTED', `Disconnected by ${ctx.role}`);
    return this.mapPublicConfig(updated, ctx);
  }

  async deleteConfig(userId: string, roles?: string[] | string, requestedFacilityId?: string) {
    const ctx = await this.resolveAuthorizedFacility(userId, roles, requestedFacilityId);
    const config = await (this.prisma as any).facilityEhrIntegration.findUnique({
      where: {
        facilityId_provider: { facilityId: ctx.facilityId, provider: OPENDENTAL_PROVIDER },
      },
    });
    if (!config) {
      throw new NotFoundException('OpenDental integration is not configured for this facility.');
    }

    // Cascades ONLY ehr_sync_records; CareID patients/appointments/clinical records are untouched.
    await (this.prisma as any).facilityEhrIntegration.delete({
      where: { id: config.id },
    });
    await this.logAudit(ctx.facilityId, userId, 'OPENDENTAL_CONFIG_DELETED', `Deleted by ${ctx.role}`);
    return {
      deleted: true,
      facilityId: ctx.facilityId,
      config: this.mapPublicConfig(null, ctx),
    };
  }

  private hashPayload(obj: unknown): string {
    return createHash('sha256').update(JSON.stringify(obj)).digest('hex');
  }

  /**
   * Safe, idempotent READ-ONLY synchronization from OpenDental into `ehr_sync_records`.
   * Does not overwrite CareID patient, appointment, prescription, or clinical records.
   */
  async syncNow(
    userId: string,
    roles: string[] | string | undefined,
    dto: TriggerOpenDentalSyncDto = {},
  ) {
    const ctx = await this.resolveAuthorizedFacility(userId, roles, dto.facilityId);
    const config = await (this.prisma as any).facilityEhrIntegration.findUnique({
      where: {
        facilityId_provider: { facilityId: ctx.facilityId, provider: OPENDENTAL_PROVIDER },
      },
    });
    if (!config) {
      throw new NotFoundException('OpenDental integration is not configured for this facility.');
    }
    if (!config.isActive) {
      throw new BadRequestException(
        'OpenDental integration is currently disconnected. Activate it after a successful connection test before syncing.',
      );
    }

    const resources =
      dto.resources && dto.resources.length > 0
        ? dto.resources
        : (['PROVIDER', 'PATIENT', 'APPOINTMENT'] as const);
    const creds = this.decryptCredentials(config);

    const counts: Record<string, number> = {
      providers: 0,
      patients: 0,
      appointments: 0,
    };
    const errors: string[] = [];

    const upsertSyncRow = async (
      resourceType: 'PROVIDER' | 'PATIENT' | 'APPOINTMENT',
      externalId: string,
      payload: unknown,
      metadata: Record<string, unknown>,
    ) => {
      if (!externalId) return;
      const hash = this.hashPayload(payload);
      await (this.prisma as any).ehrSyncRecord.upsert({
        where: {
          integrationId_resourceType_externalId: {
            integrationId: config.id,
            resourceType,
            externalId,
          },
        },
        create: {
          integrationId: config.id,
          facilityId: ctx.facilityId,
          resourceType,
          externalId,
          externalPayloadHash: hash,
          metadata,
          lastSyncedAt: new Date(),
        },
        update: {
          externalPayloadHash: hash,
          metadata,
          lastSyncedAt: new Date(),
        },
      });
    };

    if (resources.includes('PROVIDER')) {
      const res = await this.client.fetchProviders(creds);
      if (!res.ok) {
        errors.push(`Providers: ${res.errorMessage || 'Sync failed'}`);
      } else {
        for (const p of res.items) {
          const extId = String(p.ProvNum ?? '').trim();
          const displayName = [p.FName, p.LName].filter(Boolean).join(' ').trim() || p.Abbr || `Provider #${extId}`;
          await upsertSyncRow('PROVIDER', extId, p, {
            displayName,
            abbr: p.Abbr || null,
            isHidden: p.IsHidden === true || p.IsHidden === 'true' || p.IsHidden === '1',
          });
          counts.providers++;
        }
      }
    }

    if (resources.includes('PATIENT')) {
      const res = await this.client.fetchPatients(creds);
      if (!res.ok) {
        errors.push(`Patients: ${res.errorMessage || 'Sync failed'}`);
      } else {
        for (const pat of res.items) {
          const extId = String(pat.PatNum ?? '').trim();
          const displayName = [pat.FName, pat.LName].filter(Boolean).join(' ').trim() || `Patient #${extId}`;
          // Store minimal non-sensitive reference metadata only
          await upsertSyncRow('PATIENT', extId, pat, {
            displayName,
            status: pat.PatStatus || null,
            primaryProviderNum: pat.PriProv ? String(pat.PriProv) : null,
          });
          counts.patients++;
        }
      }
    }

    if (resources.includes('APPOINTMENT')) {
      const res = await this.client.fetchAppointments(creds);
      if (!res.ok) {
        errors.push(`Appointments: ${res.errorMessage || 'Sync failed'}`);
      } else {
        for (const apt of res.items) {
          const extId = String(apt.AptNum ?? '').trim();
          await upsertSyncRow('APPOINTMENT', extId, apt, {
            dateTime: apt.AptDateTime || null,
            status: apt.AptStatus || null,
            patientNum: apt.PatNum ? String(apt.PatNum) : null,
            providerNum: apt.ProvNum ? String(apt.ProvNum) : null,
          });
          counts.appointments++;
        }
      }
    }

    const totalSynced = counts.providers + counts.patients + counts.appointments;
    const syncStatus =
      errors.length === 0 ? 'SUCCESS' : totalSynced > 0 ? 'PARTIAL' : 'FAILED';
    const syncError = errors.length > 0 ? errors.join(' | ') : null;

    const updated = await (this.prisma as any).facilityEhrIntegration.update({
      where: { id: config.id },
      data: {
        lastSyncAt: syncStatus === 'FAILED' ? config.lastSyncAt : new Date(),
        lastSyncStatus: syncStatus,
        lastSyncError: syncError,
        syncCounts: counts,
        updatedByUserId: userId,
      },
    });

    await this.logAudit(
      ctx.facilityId,
      userId,
      'OPENDENTAL_SYNC_EXECUTED',
      `Status=${syncStatus}, counts=${JSON.stringify(counts)} by ${ctx.role}`,
    );

    return {
      status: syncStatus,
      counts,
      errors,
      config: this.mapPublicConfig(updated, ctx),
    };
  }

  async getSyncRecords(
    userId: string,
    roles?: string[] | string,
    requestedFacilityId?: string,
    resourceType?: string,
  ) {
    const ctx = await this.resolveAuthorizedFacility(userId, roles, requestedFacilityId);
    const config = await (this.prisma as any).facilityEhrIntegration.findUnique({
      where: {
        facilityId_provider: { facilityId: ctx.facilityId, provider: OPENDENTAL_PROVIDER },
      },
      select: { id: true },
    });
    if (!config) {
      return [];
    }

    const allowedType =
      resourceType && ['PROVIDER', 'PATIENT', 'APPOINTMENT'].includes(resourceType.toUpperCase())
        ? resourceType.toUpperCase()
        : undefined;

    const rows = await (this.prisma as any).ehrSyncRecord.findMany({
      where: {
        integrationId: config.id,
        facilityId: ctx.facilityId,
        ...(allowedType ? { resourceType: allowedType } : {}),
      },
      orderBy: [{ lastSyncedAt: 'desc' }],
      take: 100,
      select: {
        id: true,
        resourceType: true,
        externalId: true,
        metadata: true,
        lastSyncedAt: true,
      },
    });

    return rows;
  }
}
