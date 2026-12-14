import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Inject,
  Injectable,
  InternalServerErrorException,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Logger } from 'nestjs-pino';
import * as crypto from 'crypto';
import { B2StorageService } from '@modules/storage/infrastructure/b2-storage.service';
import { IQrRepository } from '../../domain/repositories/qr.repository.interface';
import {
  FamilyMemberIdentityEntity,
  PatientIdentityProfileEntity,
  PetIdentityEntity,
  QrCodeEntity,
  QrSharedFieldsConfig,
} from '../../domain/entities/qr.entity';
import {
  EnsureQrIdentityResponseDto,
  QrAccessHistoryResponseDto,
  QrIdentityMeResponseDto,
  QrIdentityStatus,
  QrPreferencesResponseDto,
  QrPublicResolveResponseDto,
  ReplaceQrIdentityResponseDto,
  UpdateQrPreferencesDto,
} from '../../presentation/dto/qr-identity.dto';
import {
  buildCanonicalQrPayload,
  buildDependentQrPayload,
  buildPetQrPayload,
  buildTokenPreview,
  decryptQrToken,
  encryptQrToken,
  generateOpaqueQrToken,
  hashQrToken,
  isValidOpaqueQrTokenFormat,
  QrRuntimeConfig,
  resolveQrRuntimeConfig,
} from '../../infrastructure/security/qr-crypto.util';

export const DEFAULT_QR_SHARED_FIELDS: QrSharedFieldsConfig = {
  fullName: true,
  careIdNumber: true,
  dateOfBirth: false,
  bloodGroup: false,
  gender: false,
  profilePhoto: false,
  mobileNumber: false,
  emailAddress: false,
  residentialAddress: false,
};

const FIELD_OVERRIDE_QUERY_KEYS = new Set([
  'fields',
  'field',
  'include',
  'includes',
  'select',
  'columns',
  'column',
  'attributes',
  'scope',
  'expand',
  'only',
  'exclude',
  'omit',
  'projection',
  'show',
  'with',
  'all',
  'full',
  'raw',
]);

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

@Injectable()
export class QrIdentityService {
  constructor(
    @Inject('IQrRepository')
    private readonly repository: IQrRepository,
    private readonly logger: Logger,
    @Optional() private readonly configService?: ConfigService,
    @Optional() private readonly b2StorageService?: B2StorageService,
  ) {}

  private getConfig(): QrRuntimeConfig {
    return resolveQrRuntimeConfig(this.configService);
  }

  normalizeSharedFields(raw: unknown): QrSharedFieldsConfig {
    const obj = raw && typeof raw === 'object' && !Array.isArray(raw) ? (raw as Record<string, unknown>) : {};
    return {
      fullName: typeof obj.fullName === 'boolean' ? obj.fullName : DEFAULT_QR_SHARED_FIELDS.fullName,
      careIdNumber:
        typeof obj.careIdNumber === 'boolean' ? obj.careIdNumber : DEFAULT_QR_SHARED_FIELDS.careIdNumber,
      dateOfBirth:
        typeof obj.dateOfBirth === 'boolean' ? obj.dateOfBirth : DEFAULT_QR_SHARED_FIELDS.dateOfBirth,
      bloodGroup:
        typeof obj.bloodGroup === 'boolean' ? obj.bloodGroup : DEFAULT_QR_SHARED_FIELDS.bloodGroup,
      gender: typeof obj.gender === 'boolean' ? obj.gender : DEFAULT_QR_SHARED_FIELDS.gender,
      profilePhoto:
        typeof obj.profilePhoto === 'boolean' ? obj.profilePhoto : DEFAULT_QR_SHARED_FIELDS.profilePhoto,
      mobileNumber:
        typeof obj.mobileNumber === 'boolean' ? obj.mobileNumber : DEFAULT_QR_SHARED_FIELDS.mobileNumber,
      emailAddress:
        typeof obj.emailAddress === 'boolean' ? obj.emailAddress : DEFAULT_QR_SHARED_FIELDS.emailAddress,
      residentialAddress:
        typeof obj.residentialAddress === 'boolean'
          ? obj.residentialAddress
          : DEFAULT_QR_SHARED_FIELDS.residentialAddress,
    };
  }

  private formatFullName(profile: PatientIdentityProfileEntity): string {
    const parts = [profile.firstName, profile.lastName]
      .filter((v): v is string => typeof v === 'string' && v.trim().length > 0)
      .map((v) => v.trim());
    return parts.length > 0 ? parts.join(' ') : 'Not provided';
  }

  private formatCareIdNumber(profile: PatientIdentityProfileEntity): string {
    return profile.patientNumber && profile.patientNumber.trim().length > 0
      ? profile.patientNumber.trim()
      : 'Not provided';
  }

  private formatDependentCareIdNumber(
    profile: PatientIdentityProfileEntity,
    familyMemberId: string,
  ): string {
    const cleanId = familyMemberId.replace(/[^a-zA-Z0-9]/g, '').toUpperCase();
    return profile.patientNumber && profile.patientNumber.trim().length > 0
      ? `${profile.patientNumber.trim()}-FM-${cleanId.slice(0, 6)}`
      : `CID-FM-${cleanId.slice(0, 8)}`;
  }

  private tryDecryptQrToken(
    encryptedToken: string | null | undefined,
    keyHex: string,
    aadOwnerId: string,
    mode: string,
  ): string | null {
    if (!encryptedToken) return null;
    try {
      return decryptQrToken(encryptedToken, keyHex, aadOwnerId, mode);
    } catch (err: any) {
      this.logger.warn({
        msg: 'Failed to decrypt stored QR token; treating as unrecoverable',
        error: err?.message || 'Decryption failed',
      });
      return null;
    }
  }

  private formatResidentialAddress(profile: PatientIdentityProfileEntity): string {
    const parts = [
      profile.currentAddressLine1,
      profile.currentAddressLine2,
      profile.currentCity,
      profile.currentDistrict,
      profile.currentState,
      profile.currentPostalCode,
      profile.currentCountry,
    ]
      .filter((v): v is string => typeof v === 'string' && v.trim().length > 0)
      .map((v) => v.trim());

    if (parts.length > 0) {
      return parts.join(', ');
    }
    if (profile.address && profile.address.trim().length > 0) {
      return profile.address.trim();
    }
    return 'Not provided';
  }

  private hasProfilePhoto(profile: PatientIdentityProfileEntity): boolean {
    return Boolean(
      (profile.photoKey && profile.photoKey.trim().length > 0) ||
        (profile.photoUrl && profile.photoUrl.trim().length > 0),
    );
  }

  private buildMeResponse(params: {
    profile: PatientIdentityProfileEntity;
    qr: QrCodeEntity | null;
    status: QrIdentityStatus;
    qrPayload: string | null;
    cfg: QrRuntimeConfig;
    familyMember?: FamilyMemberIdentityEntity | null;
    regenerated?: boolean;
  }): QrIdentityMeResponseDto {
    const { profile, qr, status, qrPayload, cfg, familyMember, regenerated } = params;
    const isDependent = Boolean(familyMember);
    const isActive = status === 'ACTIVE' && Boolean(qrPayload);
    const guardianFullName = this.formatFullName(profile);

    return {
      id: qr?.id ?? null,
      status,
      environment: cfg.mode,
      qrType: isDependent ? 'DEPENDENT_IDENTITY_QR' : 'PATIENT_IDENTITY_QR',
      qrPayload: isActive ? qrPayload : null,
      tokenFormat: isActive ? (isDependent ? 'CAREID-DEP-QR-V1' : 'CAREID-QR-V1') : null,
      qrUrl: null,
      qrSharingEnabled: isDependent ? true : Boolean(profile.qrSharingEnabled),
      issuedAt: qr?.issuedAt ? new Date(qr.issuedAt).toISOString() : null,
      expiresAt: qr?.expiresAt ? new Date(qr.expiresAt).toISOString() : null,
      revokedAt: qr?.revokedAt ? new Date(qr.revokedAt).toISOString() : null,
      tokenPreview: qr?.tokenPreview ?? null,
      clinicalSubjectType: isDependent ? 'FAMILY_MEMBER' : 'SELF',
      clinicalSubjectId: isDependent ? familyMember!.id : profile.id,
      familyMemberId: isDependent ? familyMember!.id : null,
      bookingAccountId: profile.id,
      patientName: isDependent ? familyMember!.fullName : guardianFullName,
      guardianName: isDependent ? guardianFullName : null,
      relationship: isDependent ? familyMember!.relationship || null : null,
      careIdNumber: isDependent
        ? this.formatDependentCareIdNumber(profile, familyMember!.id)
        : this.formatCareIdNumber(profile),
      regenerated: Boolean(regenerated),
    };
  }

  private async getProfileByUserIdOrThrow(
    repo: IQrRepository,
    userId: string,
  ): Promise<PatientIdentityProfileEntity> {
    if (!repo.findPatientIdentityProfileByUserId) {
      throw new InternalServerErrorException('Repository does not support identity profiles');
    }
    const profile = await repo.findPatientIdentityProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found');
    }
    return profile;
  }

  private async issueNewIdentityQr(
    repo: IQrRepository,
    profile: PatientIdentityProfileEntity,
    userId: string,
    cfg: QrRuntimeConfig,
    action: 'GENERATED' | 'REPLACED',
    previousPreview?: string | null,
  ): Promise<{ qr: QrCodeEntity; rawToken: string }> {
    const rawToken = generateOpaqueQrToken();
    const tokenHash = hashQrToken(rawToken, cfg.pepper);
    const tokenPreview = buildTokenPreview(rawToken);
    const encryptedToken = encryptQrToken(rawToken, cfg.encryptionKeyHex, profile.id, cfg.mode);
    const expiresAt = new Date(Date.now() + cfg.defaultTtlHours * 60 * 60 * 1000);
    const nonce = crypto.randomBytes(16).toString('hex');

    const qr = await repo.createQr({
      entityId: profile.id,
      entityType: 'PATIENT_IDENTITY',
      ownerId: profile.id,
      token: `sha256:${tokenHash}`,
      tokenHash,
      encryptedToken,
      tokenPreview,
      environment: cfg.mode,
      signature: `sha256:${tokenHash}`,
      nonce,
      checksum: tokenHash,
      expiresAt,
      skipHistoryToken: true,
      performedBy: userId,
      historyReason:
        action === 'REPLACED' ? 'Patient explicitly replaced QR code' : 'Patient identity QR generated',
    });

    if (action === 'REPLACED') {
      await repo.createHistory({
        qrCodeId: qr.id,
        action: 'REPLACED',
        previousToken: previousPreview || undefined,
        newToken: tokenPreview,
        previousStatus: 'REVOKED',
        newStatus: 'ACTIVE',
        reason: 'REPLACED_BY_PATIENT',
        performedBy: userId,
      });
    }

    await repo.createAuditLog({
      qrCodeId: qr.id,
      action,
      performedBy: userId,
      details: `${action} PATIENT_IDENTITY QR (${cfg.mode}) preview=${tokenPreview}`,
    });

    return { qr, rawToken };
  }

  async getMyIdentityQr(userId: string): Promise<QrIdentityMeResponseDto> {
    const cfg = this.getConfig();
    const profile = await this.getProfileByUserIdOrThrow(this.repository, userId);

    const active = this.repository.findActiveIdentityQr
      ? await this.repository.findActiveIdentityQr(profile.id, cfg.mode)
      : null;
    const latest =
      active ||
      (this.repository.findLatestIdentityQr
        ? await this.repository.findLatestIdentityQr(profile.id, cfg.mode)
        : null);

    if (!profile.qrSharingEnabled) {
      return this.buildMeResponse({
        profile,
        qr: latest,
        status: 'DISABLED',
        qrPayload: null,
        cfg,
      });
    }

    if (!latest) {
      return this.buildMeResponse({
        profile,
        qr: null,
        status: 'NONE',
        qrPayload: null,
        cfg,
      });
    }

    const now = new Date();
    if (latest.status === 'REVOKED') {
      return this.buildMeResponse({
        profile,
        qr: latest,
        status: 'REVOKED',
        qrPayload: null,
        cfg,
      });
    }

    if (latest.status === 'EXPIRED' || new Date(latest.expiresAt) <= now) {
      if (latest.status === 'ACTIVE') {
        await this.repository.updateQr(latest.id, { status: 'EXPIRED' });
        latest.status = 'EXPIRED';
      }
      return this.buildMeResponse({
        profile,
        qr: latest,
        status: 'EXPIRED',
        qrPayload: null,
        cfg,
      });
    }

    if (latest.status !== 'ACTIVE' || !latest.encryptedToken) {
      return this.buildMeResponse({
        profile,
        qr: latest,
        status: 'NONE',
        qrPayload: null,
        cfg,
      });
    }

    const rawToken = this.tryDecryptQrToken(
      latest.encryptedToken,
      cfg.encryptionKeyHex,
      profile.id,
      cfg.mode,
    );
    if (!rawToken) {
      return this.buildMeResponse({
        profile,
        qr: latest,
        status: 'NONE',
        qrPayload: null,
        cfg,
      });
    }

    return this.buildMeResponse({
      profile,
      qr: latest,
      status: 'ACTIVE',
      qrPayload: buildCanonicalQrPayload(rawToken),
      cfg,
    });
  }

  async ensureMyIdentityQr(userId: string): Promise<EnsureQrIdentityResponseDto> {
    const cfg = this.getConfig();
    const initialProfile = await this.getProfileByUserIdOrThrow(this.repository, userId);

    if (!initialProfile.qrSharingEnabled) {
      throw new ConflictException({
        statusCode: 409,
        code: 'QR_SHARING_DISABLED',
        message: 'Public QR sharing is disabled. Enable sharing in preferences first.',
      });
    }

    const execute = async (txRepo: IQrRepository): Promise<EnsureQrIdentityResponseDto> => {
      const profile = await this.getProfileByUserIdOrThrow(txRepo, userId);
      if (!profile.qrSharingEnabled) {
        throw new ConflictException({
          statusCode: 409,
          code: 'QR_SHARING_DISABLED',
          message: 'Public QR sharing is disabled. Enable sharing in preferences first.',
        });
      }

      const active = txRepo.findActiveIdentityQr
        ? await txRepo.findActiveIdentityQr(profile.id, cfg.mode)
        : null;
      const now = new Date();

      if (active && new Date(active.expiresAt) > now) {
        const rawToken = this.tryDecryptQrToken(
          active.encryptedToken,
          cfg.encryptionKeyHex,
          profile.id,
          cfg.mode,
        );
        if (rawToken) {
          return {
            ...this.buildMeResponse({
              profile,
              qr: active,
              status: 'ACTIVE',
              qrPayload: buildCanonicalQrPayload(rawToken),
              cfg,
              regenerated: false,
            }),
            regenerated: false,
          };
        }

        await txRepo.updateQr(active.id, {
          status: 'ROTATED',
          rotatedAt: now,
          revocationReason: 'AUTO_REPAIRED_UNDECRYPTABLE',
        });
        await txRepo.createHistory({
          qrCodeId: active.id,
          action: 'ROTATED',
          previousToken: active.tokenPreview || undefined,
          previousStatus: 'ACTIVE',
          newStatus: 'ROTATED',
          reason: 'Missing or undecryptable encryptedToken auto-repaired',
          performedBy: userId,
        });
      } else if (active && new Date(active.expiresAt) <= now) {
        await txRepo.updateQr(active.id, { status: 'EXPIRED' });
        await txRepo.createHistory({
          qrCodeId: active.id,
          action: 'EXPIRED',
          previousToken: active.tokenPreview || undefined,
          previousStatus: 'ACTIVE',
          newStatus: 'EXPIRED',
          reason: 'Token TTL elapsed',
          performedBy: userId,
        });
      }

      const { qr, rawToken } = await this.issueNewIdentityQr(txRepo, profile, userId, cfg, 'GENERATED');
      return {
        ...this.buildMeResponse({
          profile,
          qr,
          status: 'ACTIVE',
          qrPayload: buildCanonicalQrPayload(rawToken),
          cfg,
          regenerated: true,
        }),
        regenerated: true,
      };
    };

    if (this.repository.runInTransaction) {
      return this.repository.runInTransaction(execute, initialProfile.id);
    }
    return execute(this.repository);
  }

  async replaceMyIdentityQr(userId: string): Promise<ReplaceQrIdentityResponseDto> {
    const cfg = this.getConfig();
    const initialProfile = await this.getProfileByUserIdOrThrow(this.repository, userId);

    if (!initialProfile.qrSharingEnabled) {
      throw new ConflictException({
        statusCode: 409,
        code: 'QR_SHARING_DISABLED',
        message: 'Public QR sharing is disabled. Enable sharing in preferences first.',
      });
    }

    const execute = async (txRepo: IQrRepository): Promise<ReplaceQrIdentityResponseDto> => {
      const profile = await this.getProfileByUserIdOrThrow(txRepo, userId);
      if (!profile.qrSharingEnabled) {
        throw new ConflictException({
          statusCode: 409,
          code: 'QR_SHARING_DISABLED',
          message: 'Public QR sharing is disabled. Enable sharing in preferences first.',
        });
      }

      let previousPreview: string | null = null;
      const now = new Date();
      const existingQrs = await txRepo.findQrsByOwner(profile.id, 'PATIENT_IDENTITY');
      const activeInEnv = existingQrs.filter(
        (q) => q.status === 'ACTIVE' && (q.environment || 'LOCAL') === cfg.mode,
      );

      for (const oldQr of activeInEnv) {
        previousPreview = oldQr.tokenPreview || null;
        await txRepo.updateQr(oldQr.id, {
          status: 'REVOKED',
          revokedAt: now,
          revocationReason: 'REPLACED_BY_PATIENT',
        });
        await txRepo.createHistory({
          qrCodeId: oldQr.id,
          action: 'REVOKED',
          previousToken: oldQr.tokenPreview || undefined,
          previousStatus: 'ACTIVE',
          newStatus: 'REVOKED',
          reason: 'REPLACED_BY_PATIENT',
          performedBy: userId,
        });
      }

      const { qr, rawToken } = await this.issueNewIdentityQr(
        txRepo,
        profile,
        userId,
        cfg,
        'REPLACED',
        previousPreview,
      );

      return {
        ...this.buildMeResponse({
          profile,
          qr,
          status: 'ACTIVE',
          qrPayload: buildCanonicalQrPayload(rawToken),
          cfg,
          regenerated: true,
        }),
        replaced: true,
      };
    };

    if (this.repository.runInTransaction) {
      return this.repository.runInTransaction(execute, initialProfile.id);
    }
    return execute(this.repository);
  }

  async revokeMyIdentityQr(userId: string): Promise<QrIdentityMeResponseDto> {
    const cfg = this.getConfig();
    const initialProfile = await this.getProfileByUserIdOrThrow(this.repository, userId);

    const execute = async (
      txRepo: IQrRepository,
    ): Promise<
      | { outcome: 'NOT_FOUND' }
      | { outcome: 'EXPIRED' }
      | { outcome: 'REVOKED'; response: QrIdentityMeResponseDto }
    > => {
      const profile = await this.getProfileByUserIdOrThrow(txRepo, userId);
      const active = txRepo.findActiveIdentityQr
        ? await txRepo.findActiveIdentityQr(profile.id, cfg.mode)
        : null;

      if (!active) {
        const latest = txRepo.findLatestIdentityQr
          ? await txRepo.findLatestIdentityQr(profile.id, cfg.mode)
          : null;
        if (latest && latest.status === 'EXPIRED') {
          return { outcome: 'EXPIRED' };
        }
        return { outcome: 'NOT_FOUND' };
      }

      const now = new Date();
      if (new Date(active.expiresAt) <= now) {
        await txRepo.updateQr(active.id, { status: 'EXPIRED' });
        await txRepo.createHistory({
          qrCodeId: active.id,
          action: 'EXPIRED',
          previousToken: active.tokenPreview || undefined,
          previousStatus: active.status,
          newStatus: 'EXPIRED',
          reason: 'Token TTL elapsed before revoke',
          performedBy: userId,
        });
        return { outcome: 'EXPIRED' };
      }

      const updated = await txRepo.updateQr(active.id, {
        status: 'REVOKED',
        revokedAt: now,
        revocationReason: 'REVOKED_BY_PATIENT',
      });

      await txRepo.createHistory({
        qrCodeId: active.id,
        action: 'REVOKED',
        previousToken: active.tokenPreview || undefined,
        previousStatus: active.status,
        newStatus: 'REVOKED',
        reason: 'REVOKED_BY_PATIENT',
        performedBy: userId,
      });

      await txRepo.createAuditLog({
        qrCodeId: active.id,
        action: 'REVOKED',
        performedBy: userId,
        details: `REVOKED PATIENT_IDENTITY QR (${cfg.mode}) preview=${active.tokenPreview || '***'}`,
      });

      return {
        outcome: 'REVOKED',
        response: this.buildMeResponse({
          profile,
          qr: updated,
          status: 'REVOKED',
          qrPayload: null,
          cfg,
        }),
      };
    };

    const result = this.repository.runInTransaction
      ? await this.repository.runInTransaction(execute, initialProfile.id)
      : await execute(this.repository);

    if (result.outcome === 'EXPIRED') {
      throw new ConflictException({
        statusCode: 409,
        code: 'QR_EXPIRED',
        message: 'Active identity QR code has already expired',
      });
    }
    if (result.outcome === 'NOT_FOUND') {
      throw new NotFoundException('No active identity QR code found to revoke');
    }
    return result.response;
  }

  // ─── Dependent Identity QR Lifecycle (R4, R9) ───────────────────────────────

  private async getOwnedActiveFamilyMemberOrThrow(
    repo: IQrRepository,
    userId: string,
    familyMemberId: string,
  ): Promise<{ profile: PatientIdentityProfileEntity; member: FamilyMemberIdentityEntity }> {
    if (!familyMemberId || !UUID_REGEX.test(familyMemberId)) {
      throw new BadRequestException('Invalid familyMemberId format. Must be a valid UUID');
    }
    const profile = await this.getProfileByUserIdOrThrow(repo, userId);
    if (!repo.findFamilyMemberForGuardian) {
      throw new InternalServerErrorException('Repository does not support family member lookup');
    }
    const member = await repo.findFamilyMemberForGuardian(familyMemberId);
    if (!member) {
      throw new NotFoundException('Family member not found');
    }
    if (member.patientProfileId !== profile.id) {
      throw new ForbiddenException('Access denied: family member does not belong to your account');
    }
    if (member.status === 'ARCHIVED' || member.archivedAt !== null) {
      throw new NotFoundException('Family member not found or archived');
    }
    if (member.status !== 'ACTIVE') {
      throw new BadRequestException('Family member is inactive and cannot issue an identity QR code');
    }
    return { profile, member };
  }

  private dependentAadOwnerId(profileId: string, familyMemberId: string): string {
    return `${profileId}:fm:${familyMemberId}`;
  }

  private petAadOwnerId(ownerUserId: string, petId: string): string {
    return `pet:${ownerUserId}:${petId}`;
  }

  private buildPetMeResponse(params: {
    pet: PetIdentityEntity;
    qr: QrCodeEntity;
    rawToken: string;
    cfg: QrRuntimeConfig;
    regenerated?: boolean;
  }): QrIdentityMeResponseDto {
    const { pet, qr, rawToken, cfg, regenerated } = params;
    const ownerProfile = pet.owner?.patientProfile;
    const guardianName = ownerProfile
      ? [ownerProfile.firstName, ownerProfile.lastName].filter(Boolean).join(' ').trim() || 'Pet Guardian'
      : 'Pet Guardian';

    return {
      id: qr.id,
      status: 'ACTIVE',
      environment: cfg.mode,
      qrType: 'PET_IDENTITY_QR',
      qrPayload: buildPetQrPayload(rawToken),
      tokenFormat: 'CAREID-PET-QR-V1',
      qrUrl: null,
      qrSharingEnabled: true,
      issuedAt: qr.issuedAt ? new Date(qr.issuedAt).toISOString() : null,
      expiresAt: qr.expiresAt ? new Date(qr.expiresAt).toISOString() : null,
      revokedAt: qr.revokedAt ? new Date(qr.revokedAt).toISOString() : null,
      tokenPreview: qr.tokenPreview ?? null,
      clinicalSubjectType: 'PET',
      clinicalSubjectId: pet.id,
      familyMemberId: null,
      petId: pet.id,
      petSpecies: pet.species,
      petBreed: pet.breed ?? null,
      bookingAccountId: ownerProfile?.id || pet.ownerUserId,
      patientName: pet.name,
      guardianName,
      relationship: 'PET',
      careIdNumber: `PET-${pet.id.slice(0, 8).toUpperCase()}`,
      regenerated: Boolean(regenerated),
    };
  }

  private async issueNewPetQr(
    repo: IQrRepository,
    pet: PetIdentityEntity,
    userId: string,
    cfg: QrRuntimeConfig,
  ): Promise<{ qr: QrCodeEntity; rawToken: string }> {
    const rawToken = generateOpaqueQrToken();
    const tokenHash = hashQrToken(rawToken, cfg.pepper);
    const tokenPreview = buildTokenPreview(rawToken);
    const encryptedToken = encryptQrToken(
      rawToken,
      cfg.encryptionKeyHex,
      this.petAadOwnerId(pet.ownerUserId, pet.id),
      cfg.mode,
    );
    const expiresAt = new Date(Date.now() + cfg.defaultTtlHours * 60 * 60 * 1000);
    const nonce = crypto.randomBytes(16).toString('hex');
    const ownerProfileId = pet.owner?.patientProfile?.id || pet.ownerUserId;

    const qr = await repo.createQr({
      entityId: pet.id,
      entityType: 'PET_IDENTITY',
      ownerId: ownerProfileId,
      petId: pet.id,
      token: `sha256:${tokenHash}`,
      tokenHash,
      encryptedToken,
      tokenPreview,
      environment: cfg.mode,
      signature: `sha256:${tokenHash}`,
      nonce,
      checksum: tokenHash,
      expiresAt,
      skipHistoryToken: true,
      performedBy: userId,
      historyReason: 'Pet identity QR generated',
    });

    await repo.createAuditLog({
      qrCodeId: qr.id,
      action: 'GENERATED',
      performedBy: userId,
      details: `GENERATED PET_IDENTITY QR (${cfg.mode}) pet=${pet.id} preview=${tokenPreview}`,
    });

    return { qr, rawToken };
  }

  async getOrEnsurePetIdentityQr(userId: string, petId: string): Promise<QrIdentityMeResponseDto> {
    if (!petId || !UUID_REGEX.test(petId)) {
      throw new BadRequestException('Invalid petId format. Must be a valid UUID');
    }
    const cfg = this.getConfig();

    const execute = async (txRepo: IQrRepository): Promise<QrIdentityMeResponseDto> => {
      if (!txRepo.findPetById) {
        throw new InternalServerErrorException('Repository does not support pet lookup');
      }
      const pet = await txRepo.findPetById(petId);
      if (!pet) {
        throw new NotFoundException('Pet not found');
      }
      if (pet.ownerUserId !== userId) {
        throw new ForbiddenException('Access denied: pet does not belong to your account');
      }

      const active = txRepo.findActivePetQr
        ? await txRepo.findActivePetQr(pet.id, cfg.mode)
        : null;
      const now = new Date();

      if (active && new Date(active.expiresAt) > now) {
        const rawToken = this.tryDecryptQrToken(
          active.encryptedToken,
          cfg.encryptionKeyHex,
          this.petAadOwnerId(pet.ownerUserId, pet.id),
          cfg.mode,
        );
        if (rawToken) {
          return this.buildPetMeResponse({
            pet,
            qr: active,
            rawToken,
            cfg,
            regenerated: false,
          });
        }
        await txRepo.updateQr(active.id, {
          status: 'ROTATED',
          rotatedAt: now,
          revocationReason: 'AUTO_REPAIRED_UNDECRYPTABLE',
        });
      } else if (active && new Date(active.expiresAt) <= now) {
        await txRepo.updateQr(active.id, { status: 'EXPIRED' });
      }

      const { qr, rawToken } = await this.issueNewPetQr(txRepo, pet, userId, cfg);
      return this.buildPetMeResponse({
        pet,
        qr,
        rawToken,
        cfg,
        regenerated: true,
      });
    };

    if (this.repository.runInTransaction) {
      return this.repository.runInTransaction(execute, petId);
    }
    return execute(this.repository);
  }

  private async issueNewDependentQr(
    repo: IQrRepository,
    profile: PatientIdentityProfileEntity,
    member: FamilyMemberIdentityEntity,
    userId: string,
    cfg: QrRuntimeConfig,
    action: 'GENERATED' | 'REPLACED',
    previousPreview?: string | null,
  ): Promise<{ qr: QrCodeEntity; rawToken: string }> {
    const rawToken = generateOpaqueQrToken();
    const tokenHash = hashQrToken(rawToken, cfg.pepper);
    const tokenPreview = buildTokenPreview(rawToken);
    const encryptedToken = encryptQrToken(
      rawToken,
      cfg.encryptionKeyHex,
      this.dependentAadOwnerId(profile.id, member.id),
      cfg.mode,
    );
    const expiresAt = new Date(Date.now() + cfg.defaultTtlHours * 60 * 60 * 1000);
    const nonce = crypto.randomBytes(16).toString('hex');

    const qr = await repo.createQr({
      entityId: member.id,
      entityType: 'DEPENDENT_IDENTITY',
      ownerId: profile.id,
      familyMemberId: member.id,
      token: `sha256:${tokenHash}`,
      tokenHash,
      encryptedToken,
      tokenPreview,
      environment: cfg.mode,
      signature: `sha256:${tokenHash}`,
      nonce,
      checksum: tokenHash,
      expiresAt,
      skipHistoryToken: true,
      performedBy: userId,
      historyReason:
        action === 'REPLACED'
          ? 'Guardian explicitly replaced dependent QR code'
          : 'Dependent identity QR generated',
    });

    if (action === 'REPLACED') {
      await repo.createHistory({
        qrCodeId: qr.id,
        action: 'REPLACED',
        previousToken: previousPreview || undefined,
        newToken: tokenPreview,
        previousStatus: 'REVOKED',
        newStatus: 'ACTIVE',
        reason: 'REPLACED_BY_GUARDIAN',
        performedBy: userId,
      });
    }

    await repo.createAuditLog({
      qrCodeId: qr.id,
      action,
      performedBy: userId,
      details: `${action} DEPENDENT_IDENTITY QR (${cfg.mode}) member=${member.id} preview=${tokenPreview}`,
    });

    return { qr, rawToken };
  }

  async getFamilyIdentityQr(userId: string, familyMemberId: string): Promise<QrIdentityMeResponseDto> {
    const cfg = this.getConfig();
    const { profile, member } = await this.getOwnedActiveFamilyMemberOrThrow(
      this.repository,
      userId,
      familyMemberId,
    );

    const active = this.repository.findActiveDependentQr
      ? await this.repository.findActiveDependentQr(profile.id, member.id, cfg.mode)
      : null;
    const latest =
      active ||
      (this.repository.findLatestDependentQr
        ? await this.repository.findLatestDependentQr(profile.id, member.id, cfg.mode)
        : null);

    if (!latest) {
      return this.buildMeResponse({
        profile,
        familyMember: member,
        qr: null,
        status: 'NONE',
        qrPayload: null,
        cfg,
      });
    }

    const now = new Date();
    if (latest.status === 'REVOKED') {
      return this.buildMeResponse({
        profile,
        familyMember: member,
        qr: latest,
        status: 'REVOKED',
        qrPayload: null,
        cfg,
      });
    }

    if (latest.status === 'EXPIRED' || new Date(latest.expiresAt) <= now) {
      if (latest.status === 'ACTIVE') {
        await this.repository.updateQr(latest.id, { status: 'EXPIRED' });
        latest.status = 'EXPIRED';
      }
      return this.buildMeResponse({
        profile,
        familyMember: member,
        qr: latest,
        status: 'EXPIRED',
        qrPayload: null,
        cfg,
      });
    }

    if (latest.status !== 'ACTIVE' || !latest.encryptedToken) {
      return this.buildMeResponse({
        profile,
        familyMember: member,
        qr: latest,
        status: 'NONE',
        qrPayload: null,
        cfg,
      });
    }

    const rawToken = this.tryDecryptQrToken(
      latest.encryptedToken,
      cfg.encryptionKeyHex,
      this.dependentAadOwnerId(profile.id, member.id),
      cfg.mode,
    );
    if (!rawToken) {
      return this.buildMeResponse({
        profile,
        familyMember: member,
        qr: latest,
        status: 'NONE',
        qrPayload: null,
        cfg,
      });
    }

    return this.buildMeResponse({
      profile,
      familyMember: member,
      qr: latest,
      status: 'ACTIVE',
      qrPayload: buildDependentQrPayload(rawToken),
      cfg,
    });
  }

  async ensureFamilyIdentityQr(
    userId: string,
    familyMemberId: string,
  ): Promise<EnsureQrIdentityResponseDto> {
    const cfg = this.getConfig();
    const initial = await this.getOwnedActiveFamilyMemberOrThrow(
      this.repository,
      userId,
      familyMemberId,
    );

    const execute = async (txRepo: IQrRepository): Promise<EnsureQrIdentityResponseDto> => {
      const { profile, member } = await this.getOwnedActiveFamilyMemberOrThrow(
        txRepo,
        userId,
        familyMemberId,
      );

      const active = txRepo.findActiveDependentQr
        ? await txRepo.findActiveDependentQr(profile.id, member.id, cfg.mode)
        : null;
      const now = new Date();

      if (active && new Date(active.expiresAt) > now) {
        const rawToken = this.tryDecryptQrToken(
          active.encryptedToken,
          cfg.encryptionKeyHex,
          this.dependentAadOwnerId(profile.id, member.id),
          cfg.mode,
        );
        if (rawToken) {
          return {
            ...this.buildMeResponse({
              profile,
              familyMember: member,
              qr: active,
              status: 'ACTIVE',
              qrPayload: buildDependentQrPayload(rawToken),
              cfg,
              regenerated: false,
            }),
            regenerated: false,
          };
        }

        await txRepo.updateQr(active.id, {
          status: 'ROTATED',
          rotatedAt: now,
          revocationReason: 'AUTO_REPAIRED_UNDECRYPTABLE',
        });
        await txRepo.createHistory({
          qrCodeId: active.id,
          action: 'ROTATED',
          previousToken: active.tokenPreview || undefined,
          previousStatus: 'ACTIVE',
          newStatus: 'ROTATED',
          reason: 'Missing or undecryptable dependent encryptedToken auto-repaired',
          performedBy: userId,
        });
      } else if (active && new Date(active.expiresAt) <= now) {
        await txRepo.updateQr(active.id, { status: 'EXPIRED' });
        await txRepo.createHistory({
          qrCodeId: active.id,
          action: 'EXPIRED',
          previousToken: active.tokenPreview || undefined,
          previousStatus: 'ACTIVE',
          newStatus: 'EXPIRED',
          reason: 'Dependent token TTL elapsed',
          performedBy: userId,
        });
      }

      const { qr, rawToken } = await this.issueNewDependentQr(
        txRepo,
        profile,
        member,
        userId,
        cfg,
        'GENERATED',
      );
      return {
        ...this.buildMeResponse({
          profile,
          familyMember: member,
          qr,
          status: 'ACTIVE',
          qrPayload: buildDependentQrPayload(rawToken),
          cfg,
          regenerated: true,
        }),
        regenerated: true,
      };
    };

    if (this.repository.runInTransaction) {
      return this.repository.runInTransaction(execute, initial.profile.id);
    }
    return execute(this.repository);
  }

  async replaceFamilyIdentityQr(
    userId: string,
    familyMemberId: string,
  ): Promise<ReplaceQrIdentityResponseDto> {
    const cfg = this.getConfig();
    const initial = await this.getOwnedActiveFamilyMemberOrThrow(
      this.repository,
      userId,
      familyMemberId,
    );

    const execute = async (txRepo: IQrRepository): Promise<ReplaceQrIdentityResponseDto> => {
      const { profile, member } = await this.getOwnedActiveFamilyMemberOrThrow(
        txRepo,
        userId,
        familyMemberId,
      );

      let previousPreview: string | null = null;
      const now = new Date();
      const existingQrs = txRepo.findQrsByDependent
        ? await txRepo.findQrsByDependent(profile.id, member.id, 'DEPENDENT_IDENTITY')
        : (await txRepo.findQrsByOwner(profile.id, 'DEPENDENT_IDENTITY')).filter(
            (q) => q.familyMemberId === member.id || q.entityId === member.id,
          );
      const activeInEnv = existingQrs.filter(
        (q) => q.status === 'ACTIVE' && (q.environment || 'LOCAL') === cfg.mode,
      );

      for (const oldQr of activeInEnv) {
        previousPreview = oldQr.tokenPreview || null;
        await txRepo.updateQr(oldQr.id, {
          status: 'REVOKED',
          revokedAt: now,
          revocationReason: 'REPLACED_BY_PATIENT',
        });
        await txRepo.createHistory({
          qrCodeId: oldQr.id,
          action: 'REVOKED',
          previousToken: oldQr.tokenPreview || undefined,
          previousStatus: 'ACTIVE',
          newStatus: 'REVOKED',
          reason: 'REPLACED_BY_GUARDIAN',
          performedBy: userId,
        });
      }

      const { qr, rawToken } = await this.issueNewDependentQr(
        txRepo,
        profile,
        member,
        userId,
        cfg,
        'REPLACED',
        previousPreview,
      );

      return {
        ...this.buildMeResponse({
          profile,
          familyMember: member,
          qr,
          status: 'ACTIVE',
          qrPayload: buildDependentQrPayload(rawToken),
          cfg,
          regenerated: true,
        }),
        replaced: true,
      };
    };

    if (this.repository.runInTransaction) {
      return this.repository.runInTransaction(execute, initial.profile.id);
    }
    return execute(this.repository);
  }

  async revokeFamilyIdentityQr(
    userId: string,
    familyMemberId: string,
  ): Promise<QrIdentityMeResponseDto> {
    const cfg = this.getConfig();
    const initial = await this.getOwnedActiveFamilyMemberOrThrow(
      this.repository,
      userId,
      familyMemberId,
    );

    const execute = async (
      txRepo: IQrRepository,
    ): Promise<
      | { outcome: 'NOT_FOUND' }
      | { outcome: 'EXPIRED' }
      | { outcome: 'REVOKED'; response: QrIdentityMeResponseDto }
    > => {
      const { profile, member } = await this.getOwnedActiveFamilyMemberOrThrow(
        txRepo,
        userId,
        familyMemberId,
      );

      const active = txRepo.findActiveDependentQr
        ? await txRepo.findActiveDependentQr(profile.id, member.id, cfg.mode)
        : null;

      if (!active) {
        const latest = txRepo.findLatestDependentQr
          ? await txRepo.findLatestDependentQr(profile.id, member.id, cfg.mode)
          : null;
        if (latest && latest.status === 'EXPIRED') {
          return { outcome: 'EXPIRED' };
        }
        return { outcome: 'NOT_FOUND' };
      }

      const now = new Date();
      if (new Date(active.expiresAt) <= now) {
        await txRepo.updateQr(active.id, { status: 'EXPIRED' });
        await txRepo.createHistory({
          qrCodeId: active.id,
          action: 'EXPIRED',
          previousToken: active.tokenPreview || undefined,
          previousStatus: active.status,
          newStatus: 'EXPIRED',
          reason: 'Dependent token TTL elapsed before revoke',
          performedBy: userId,
        });
        return { outcome: 'EXPIRED' };
      }

      const updated = await txRepo.updateQr(active.id, {
        status: 'REVOKED',
        revokedAt: now,
        revocationReason: 'REVOKED_BY_PATIENT',
      });

      await txRepo.createHistory({
        qrCodeId: active.id,
        action: 'REVOKED',
        previousToken: active.tokenPreview || undefined,
        previousStatus: active.status,
        newStatus: 'REVOKED',
        reason: 'REVOKED_BY_GUARDIAN',
        performedBy: userId,
      });

      await txRepo.createAuditLog({
        qrCodeId: active.id,
        action: 'REVOKED',
        performedBy: userId,
        details: `REVOKED DEPENDENT_IDENTITY QR (${cfg.mode}) member=${member.id} preview=${active.tokenPreview || '***'}`,
      });

      return {
        outcome: 'REVOKED',
        response: this.buildMeResponse({
          profile,
          familyMember: member,
          qr: updated,
          status: 'REVOKED',
          qrPayload: null,
          cfg,
        }),
      };
    };

    const result = this.repository.runInTransaction
      ? await this.repository.runInTransaction(execute, initial.profile.id)
      : await execute(this.repository);

    if (result.outcome === 'EXPIRED') {
      throw new ConflictException({
        statusCode: 409,
        code: 'QR_EXPIRED',
        message: 'Active dependent identity QR code has already expired',
      });
    }
    if (result.outcome === 'NOT_FOUND') {
      throw new NotFoundException('No active dependent identity QR code found to revoke');
    }
    return result.response;
  }

  async getMyPreferences(userId: string): Promise<QrPreferencesResponseDto> {
    const profile = await this.getProfileByUserIdOrThrow(this.repository, userId);
    return {
      qrSharingEnabled: Boolean(profile.qrSharingEnabled),
      fields: this.normalizeSharedFields(profile.qrSharedFields),
      updatedAt: profile.qrPreferencesUpdatedAt
        ? new Date(profile.qrPreferencesUpdatedAt).toISOString()
        : null,
    };
  }

  async updateMyPreferences(
    userId: string,
    dto: UpdateQrPreferencesDto,
  ): Promise<QrPreferencesResponseDto> {
    if (!this.repository.updatePatientQrPreferences) {
      throw new InternalServerErrorException('Repository does not support QR preferences');
    }
    const profile = await this.getProfileByUserIdOrThrow(this.repository, userId);
    const currentFields = this.normalizeSharedFields(profile.qrSharedFields);

    const nextFields: QrSharedFieldsConfig = {
      ...currentFields,
      ...(dto.fields
        ? {
            ...(dto.fields.fullName !== undefined ? { fullName: dto.fields.fullName } : {}),
            ...(dto.fields.careIdNumber !== undefined ? { careIdNumber: dto.fields.careIdNumber } : {}),
            ...(dto.fields.dateOfBirth !== undefined ? { dateOfBirth: dto.fields.dateOfBirth } : {}),
            ...(dto.fields.bloodGroup !== undefined ? { bloodGroup: dto.fields.bloodGroup } : {}),
            ...(dto.fields.gender !== undefined ? { gender: dto.fields.gender } : {}),
            ...(dto.fields.profilePhoto !== undefined ? { profilePhoto: dto.fields.profilePhoto } : {}),
            ...(dto.fields.mobileNumber !== undefined ? { mobileNumber: dto.fields.mobileNumber } : {}),
            ...(dto.fields.emailAddress !== undefined ? { emailAddress: dto.fields.emailAddress } : {}),
            ...(dto.fields.residentialAddress !== undefined
              ? { residentialAddress: dto.fields.residentialAddress }
              : {}),
          }
        : {}),
    };

    const nextEnabled =
      dto.qrSharingEnabled !== undefined ? dto.qrSharingEnabled : Boolean(profile.qrSharingEnabled);
    const updatedAt = new Date();

    const updated = await this.repository.updatePatientQrPreferences(profile.id, {
      qrSharingEnabled: nextEnabled,
      qrSharedFields: nextFields,
      qrPreferencesUpdatedAt: updatedAt,
    });

    await this.repository.createAuditLog({
      action: 'PREFERENCES_UPDATED',
      performedBy: userId,
      details: `Updated QR sharing preferences: enabled=${nextEnabled}`,
    });

    return {
      qrSharingEnabled: Boolean(updated.qrSharingEnabled),
      fields: this.normalizeSharedFields(updated.qrSharedFields),
      updatedAt: updated.qrPreferencesUpdatedAt
        ? new Date(updated.qrPreferencesUpdatedAt).toISOString()
        : updatedAt.toISOString(),
    };
  }

  assertNoFieldSelectionQueryParams(query: Record<string, unknown> | undefined, rejectAllParams = false): void {
    if (!query || typeof query !== 'object') return;
    const keys = Object.keys(query);
    if (keys.length === 0) return;

    if (rejectAllParams) {
      throw new BadRequestException('Query parameters are not permitted on public QR resolution');
    }

    for (const key of keys) {
      if (FIELD_OVERRIDE_QUERY_KEYS.has(key.trim().toLowerCase())) {
        throw new BadRequestException('Field selection overrides are not permitted on public QR endpoints');
      }
    }
  }

  async resolvePublicQr(
    rawToken: string,
    clientMeta?: { ipAddress?: string; userAgent?: string },
  ): Promise<QrPublicResolveResponseDto> {
    const cfg = this.getConfig();
    const isValidFormat = isValidOpaqueQrTokenFormat(rawToken);

    let qr: QrCodeEntity | null = null;
    if (isValidFormat && this.repository.findQrByTokenHash) {
      const tokenHash = hashQrToken(rawToken, cfg.pepper);
      qr = await this.repository.findQrByTokenHash(tokenHash);
    }

    const isIdentityType =
      qr?.entityType === 'PATIENT_IDENTITY' || qr?.entityType === 'DEPENDENT_IDENTITY';

    if (cfg.mode === 'LOCAL') {
      if (qr && !qr.isDeleted && isIdentityType && (qr.environment || 'LOCAL') === 'LOCAL') {
        await this.repository.createScanLog({
          qrCodeId: qr.id,
          entityId: qr.entityId,
          entityType: qr.entityType,
          validationResult: 'BLOCKED_LOCAL_ENV',
          accessOutcome: 'BLOCKED_LOCAL_ENV',
          disclosedFields: [],
          viewerIdentity: 'Anonymous viewer',
          failureReason: 'QR scanning is blocked in LOCAL environment',
          ipAddress: clientMeta?.ipAddress,
          deviceInfo: clientMeta?.userAgent,
          platform: 'PUBLIC_WEB',
        });
      }

      return {
        state: 'LOCAL_BLOCKED',
        message: 'QR Scanning Blocked — Patient details are available only in the live environment.',
      };
    }

    // LIVE mode: public endpoints NEVER query, return, or render patient PII.
    if (!isValidFormat || !qr || qr.isDeleted || !isIdentityType || qr.environment !== 'LIVE') {
      return {
        state: 'INVALID',
        message: 'Invalid CareID QR code.',
      };
    }

    if (qr.status === 'REVOKED' || qr.status === 'ROTATED') {
      await this.repository.createScanLog({
        qrCodeId: qr.id,
        entityId: qr.entityId,
        entityType: qr.entityType,
        validationResult: qr.status === 'ROTATED' ? 'ROTATED' : 'REVOKED',
        accessOutcome: 'DENIED_REVOKED',
        disclosedFields: [],
        viewerIdentity: 'Anonymous viewer',
        failureReason: qr.revocationReason || 'QR code revoked',
        ipAddress: clientMeta?.ipAddress,
        deviceInfo: clientMeta?.userAgent,
        platform: 'PUBLIC_WEB',
      });
      return {
        state: 'REVOKED',
        message: 'This CareID QR code is no longer available.',
      };
    }

    const now = new Date();
    if (qr.status === 'EXPIRED' || new Date(qr.expiresAt) <= now) {
      if (qr.status === 'ACTIVE') {
        await this.repository.updateQr(qr.id, { status: 'EXPIRED' });
      }
      await this.repository.createScanLog({
        qrCodeId: qr.id,
        entityId: qr.entityId,
        entityType: qr.entityType,
        validationResult: 'EXPIRED',
        accessOutcome: 'DENIED_EXPIRED',
        disclosedFields: [],
        viewerIdentity: 'Anonymous viewer',
        failureReason: 'QR code expired',
        ipAddress: clientMeta?.ipAddress,
        deviceInfo: clientMeta?.userAgent,
        platform: 'PUBLIC_WEB',
      });
      return {
        state: 'EXPIRED',
        message: 'This CareID QR code has expired.',
      };
    }

    if (qr.status !== 'ACTIVE') {
      return {
        state: 'INVALID',
        message: 'Invalid CareID QR code.',
      };
    }

    await this.repository.createScanLog({
      qrCodeId: qr.id,
      entityId: qr.entityId,
      entityType: qr.entityType,
      validationResult: 'BLOCKED_PUBLIC_WEB',
      accessOutcome: 'DENIED_AUTH_REQUIRED',
      disclosedFields: [],
      viewerIdentity: 'Anonymous viewer',
      failureReason: 'Authenticated CareID Doctor App verification is required',
      ipAddress: clientMeta?.ipAddress,
      deviceInfo: clientMeta?.userAgent,
      platform: 'PUBLIC_WEB',
    });

    return {
      state: 'DISABLED',
      message:
        'Authenticated CareID Doctor App verification is required. Patient details are not exposed on public web pages.',
    };
  }

  async streamPublicQrPhoto(_rawToken: string, res: any): Promise<void> {
    res.setHeader('Cache-Control', 'no-store, private');
    res.setHeader('Pragma', 'no-cache');
    res.setHeader('Expires', '0');
    res.setHeader('X-Content-Type-Options', 'nosniff');

    throw new ForbiddenException(
      'Public QR photo access is disabled; authenticated CareID workflow is required.',
    );
  }

  private mapAccessHistory(
    items: Array<any>,
    total: number,
  ): QrAccessHistoryResponseDto {
    return {
      items: items.map((item) => ({
        id: item.id,
        scannedAt: new Date(item.scannedAt).toISOString(),
        qrStatus: item.qrCode?.status || item.validationResult || 'UNKNOWN',
        accessOutcome: item.accessOutcome || item.validationResult || 'UNKNOWN',
        disclosedFields: Array.isArray(item.disclosedFields)
          ? item.disclosedFields.map((f: unknown) => String(f))
          : [],
        viewerIdentity:
          item.viewerIdentity && String(item.viewerIdentity).trim().length > 0
            ? String(item.viewerIdentity).trim()
            : 'Anonymous viewer',
        tokenPreview: item.qrCode?.tokenPreview ?? null,
      })),
      total,
    };
  }

  async getMyAccessHistory(userId: string): Promise<QrAccessHistoryResponseDto> {
    const profile = await this.getProfileByUserIdOrThrow(this.repository, userId);
    if (!this.repository.findIdentityScanHistory) {
      return { items: [], total: 0 };
    }
    const { items, total } = await this.repository.findIdentityScanHistory(profile.id);
    return this.mapAccessHistory(items, total);
  }

  async getPatientAccessHistoryForAdmin(
    patientProfileId: string,
  ): Promise<QrAccessHistoryResponseDto> {
    if (!patientProfileId || !UUID_REGEX.test(patientProfileId)) {
      throw new BadRequestException('Invalid patientProfileId format. Must be a valid UUID');
    }
    if (!this.repository.findPatientIdentityProfileById) {
      throw new InternalServerErrorException('Repository does not support identity profiles');
    }
    const profile = await this.repository.findPatientIdentityProfileById(patientProfileId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found');
    }
    if (!this.repository.findIdentityScanHistory) {
      return { items: [], total: 0 };
    }
    const { items, total } = await this.repository.findIdentityScanHistory(profile.id);
    return this.mapAccessHistory(items, total);
  }
}
