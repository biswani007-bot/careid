import { Injectable, Inject } from '@nestjs/common';
import { DatabaseService } from '../../../../database/database.service';
import { IQrRepository } from '../../domain/repositories/qr.repository.interface';
import {
  QrCodeEntity,
  QrHistoryEntity,
  QrScanLogEntity,
  QrAuditLogEntity,
  PatientIdentityProfileEntity,
  FamilyMemberIdentityEntity,
  PetIdentityEntity,
  QrSharedFieldsConfig,
} from '../../domain/entities/qr.entity';

const VALID_ENTITY_TYPES = [
  'HEALTH_CARD',
  'MEDICAL_RECORD',
  'MEDICAL_REPORT',
  'INSURANCE',
  'IMMUNISATION',
  'DOCTOR_ID',
  'FACILITY_ID',
  'STAFF_ID',
  'EMERGENCY_CARD',
  'CUSTOM',
  'PATIENT_IDENTITY',
  'DEPENDENT_IDENTITY',
  'PET_IDENTITY',
  'APPOINTMENT',
];

const PATIENT_IDENTITY_PROFILE_SELECT = {
  id: true,
  userId: true,
  patientNumber: true,
  firstName: true,
  lastName: true,
  dateOfBirth: true,
  gender: true,
  bloodGroup: true,
  address: true,
  currentAddressLine1: true,
  currentAddressLine2: true,
  currentCity: true,
  currentState: true,
  currentDistrict: true,
  currentPostalCode: true,
  currentCountry: true,
  photoUrl: true,
  photoKey: true,
  qrSharingEnabled: true,
  qrSharedFields: true,
  qrPreferencesUpdatedAt: true,
  user: {
    select: {
      phone: true,
      email: true,
      status: true,
    },
  },
} as const;

@Injectable()
export class QrRepository implements IQrRepository {
  constructor(@Inject(DatabaseService) private readonly db: DatabaseService | any) {}

  private withClient(client: any): QrRepository {
    return client === this.db ? this : new QrRepository(client);
  }

  async runInTransaction<T>(fn: (txRepo: IQrRepository) => Promise<T>, lockProfileId?: string): Promise<T> {
    if (typeof this.db?.$transaction === 'function') {
      return this.db.$transaction(async (tx: any) => {
        if (lockProfileId && typeof tx?.$executeRaw === 'function') {
          await tx.$executeRaw`SELECT id FROM "patient_profiles" WHERE id = ${lockProfileId} FOR UPDATE`;
        }
        return fn(this.withClient(tx));
      });
    }
    return fn(this);
  }

  async findProfileByUserId(userId: string) {
    return this.db.patientProfile.findUnique({ where: { userId }, select: { id: true } });
  }

  async findPatientIdentityProfileByUserId(userId: string): Promise<PatientIdentityProfileEntity | null> {
    return (await this.db.patientProfile.findUnique({
      where: { userId },
      select: PATIENT_IDENTITY_PROFILE_SELECT,
    })) as unknown as PatientIdentityProfileEntity | null;
  }

  async findPatientIdentityProfileById(profileId: string): Promise<PatientIdentityProfileEntity | null> {
    return (await this.db.patientProfile.findUnique({
      where: { id: profileId },
      select: PATIENT_IDENTITY_PROFILE_SELECT,
    })) as unknown as PatientIdentityProfileEntity | null;
  }

  async findFamilyMemberForGuardian(familyMemberId: string): Promise<FamilyMemberIdentityEntity | null> {
    if (!this.db.familyMember?.findUnique) return null;
    return (await this.db.familyMember.findUnique({
      where: { id: familyMemberId },
      select: {
        id: true,
        patientProfileId: true,
        fullName: true,
        relationship: true,
        relationshipType: true,
        phone: true,
        status: true,
        archivedAt: true,
        patientProfile: {
          select: PATIENT_IDENTITY_PROFILE_SELECT,
        },
      },
    })) as unknown as FamilyMemberIdentityEntity | null;
  }

  async updatePatientQrPreferences(
    profileId: string,
    data: {
      qrSharingEnabled: boolean;
      qrSharedFields: QrSharedFieldsConfig;
      qrPreferencesUpdatedAt: Date;
    },
  ): Promise<PatientIdentityProfileEntity> {
    return (await this.db.patientProfile.update({
      where: { id: profileId },
      data: {
        qrSharingEnabled: data.qrSharingEnabled,
        qrSharedFields: data.qrSharedFields as any,
        qrPreferencesUpdatedAt: data.qrPreferencesUpdatedAt,
      },
      select: PATIENT_IDENTITY_PROFILE_SELECT,
    })) as unknown as PatientIdentityProfileEntity;
  }

  async createQr(data: any): Promise<QrCodeEntity> {
    const created = await this.db.qrCode.create({
      data: {
        entityId: data.entityId,
        entityType: data.entityType as any,
        ownerId: data.ownerId,
        ...(data.familyMemberId !== undefined ? { familyMemberId: data.familyMemberId } : {}),
        ...(data.petId !== undefined ? { petId: data.petId } : {}),
        token: data.token,
        ...(data.tokenHash !== undefined ? { tokenHash: data.tokenHash } : {}),
        ...(data.encryptedToken !== undefined ? { encryptedToken: data.encryptedToken } : {}),
        ...(data.tokenPreview !== undefined ? { tokenPreview: data.tokenPreview } : {}),
        ...(data.environment !== undefined ? { environment: data.environment as any } : {}),
        signature: data.signature,
        status: data.status || 'ACTIVE',
        version: data.version || 1,
        nonce: data.nonce,
        checksum: data.checksum || null,
        expiresAt: new Date(data.expiresAt),
      },
    });

    const isIdentityQr =
      data.skipHistoryToken === true ||
      data.entityType === 'PATIENT_IDENTITY' ||
      data.entityType === 'DEPENDENT_IDENTITY' ||
      data.entityType === 'PET_IDENTITY';
    await this.createHistory({
      qrCodeId: created.id,
      action: 'GENERATED',
      newToken: isIdentityQr ? (data.tokenPreview || undefined) : data.token,
      newStatus: 'ACTIVE',
      reason: data.historyReason || 'Initial QR identity generation',
      performedBy: data.performedBy || data.ownerId,
    });

    return created as unknown as QrCodeEntity;
  }

  async findQrById(id: string, includeDeleted = false): Promise<QrCodeEntity | null> {
    if (!id || typeof id !== 'string') return null;
    const isUuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id);
    if (!isUuid) return null;
    return (await this.db.qrCode.findFirst({
      where: { id, ...(includeDeleted ? {} : { isDeleted: false }) },
    })) as unknown as QrCodeEntity | null;
  }

  async findQrByToken(token: string): Promise<QrCodeEntity | null> {
    return (await this.db.qrCode.findUnique({
      where: { token },
    })) as unknown as QrCodeEntity | null;
  }

  async findQrByTokenHash(tokenHash: string): Promise<QrCodeEntity | null> {
    if (!tokenHash || typeof tokenHash !== 'string') return null;
    return (await this.db.qrCode.findUnique({
      where: { tokenHash },
    })) as unknown as QrCodeEntity | null;
  }

  async findQrByEntity(entityId: string, entityType: string): Promise<QrCodeEntity | null> {
    const upperType = entityType ? entityType.toUpperCase() : '';
    if (!VALID_ENTITY_TYPES.includes(upperType)) return null;
    return (await this.db.qrCode.findFirst({
      where: { entityId, entityType: upperType as any, isDeleted: false },
      orderBy: { createdAt: 'desc' },
    })) as unknown as QrCodeEntity | null;
  }

  async findQrsByOwner(ownerId: string, entityType?: string): Promise<QrCodeEntity[]> {
    let normalizedType: string | undefined;
    if (entityType) {
      const upper = entityType.toUpperCase();
      if (!VALID_ENTITY_TYPES.includes(upper)) return [];
      normalizedType = upper;
    }

    return (await this.db.qrCode.findMany({
      where: {
        ownerId,
        isDeleted: false,
        ...(normalizedType ? { entityType: normalizedType as any } : {}),
      },
      orderBy: { createdAt: 'desc' },
    })) as unknown as QrCodeEntity[];
  }

  async findActiveIdentityQr(ownerId: string, environment: 'LOCAL' | 'LIVE'): Promise<QrCodeEntity | null> {
    return (await this.db.qrCode.findFirst({
      where: {
        ownerId,
        entityType: 'PATIENT_IDENTITY' as any,
        environment: environment as any,
        status: 'ACTIVE',
        isDeleted: false,
      },
      orderBy: { createdAt: 'desc' },
    })) as unknown as QrCodeEntity | null;
  }

  async findLatestIdentityQr(ownerId: string, environment: 'LOCAL' | 'LIVE'): Promise<QrCodeEntity | null> {
    return (await this.db.qrCode.findFirst({
      where: {
        ownerId,
        entityType: 'PATIENT_IDENTITY' as any,
        environment: environment as any,
        isDeleted: false,
      },
      orderBy: { createdAt: 'desc' },
    })) as unknown as QrCodeEntity | null;
  }

  async findActiveDependentQr(
    ownerId: string,
    familyMemberId: string,
    environment: 'LOCAL' | 'LIVE',
  ): Promise<QrCodeEntity | null> {
    return (await this.db.qrCode.findFirst({
      where: {
        ownerId,
        familyMemberId,
        entityType: 'DEPENDENT_IDENTITY' as any,
        environment: environment as any,
        status: 'ACTIVE',
        isDeleted: false,
      },
      orderBy: { createdAt: 'desc' },
    })) as unknown as QrCodeEntity | null;
  }

  async findLatestDependentQr(
    ownerId: string,
    familyMemberId: string,
    environment: 'LOCAL' | 'LIVE',
  ): Promise<QrCodeEntity | null> {
    return (await this.db.qrCode.findFirst({
      where: {
        ownerId,
        familyMemberId,
        entityType: 'DEPENDENT_IDENTITY' as any,
        environment: environment as any,
        isDeleted: false,
      },
      orderBy: { createdAt: 'desc' },
    })) as unknown as QrCodeEntity | null;
  }

  async findQrsByDependent(
    ownerId: string,
    familyMemberId: string,
    entityType = 'DEPENDENT_IDENTITY',
  ): Promise<QrCodeEntity[]> {
    return (await this.db.qrCode.findMany({
      where: {
        ownerId,
        familyMemberId,
        entityType: entityType as any,
        isDeleted: false,
      },
      orderBy: { createdAt: 'desc' },
    })) as unknown as QrCodeEntity[];
  }

  async findPetById(petId: string): Promise<PetIdentityEntity | null> {
    if (!petId || typeof petId !== 'string') return null;
    const isUuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(petId);
    if (!isUuid) return null;
    return (await (this.db as any).pet.findFirst({
      where: { id: petId },
      select: {
        id: true,
        ownerUserId: true,
        name: true,
        species: true,
        breed: true,
        age: true,
        dob: true,
        gender: true,
        weight: true,
        microchipId: true,
        owner: {
          select: {
            id: true,
            phone: true,
            email: true,
            status: true,
            patientProfile: {
              select: {
                id: true,
                firstName: true,
                lastName: true,
                patientNumber: true,
              },
            },
          },
        },
      },
    })) as unknown as PetIdentityEntity | null;
  }

  async findActivePetQr(petId: string, environment: 'LOCAL' | 'LIVE'): Promise<QrCodeEntity | null> {
    return (await this.db.qrCode.findFirst({
      where: {
        petId,
        entityType: 'PET_IDENTITY' as any,
        environment: environment as any,
        status: 'ACTIVE',
        isDeleted: false,
      },
      orderBy: { createdAt: 'desc' },
    })) as unknown as QrCodeEntity | null;
  }

  async findLatestPetQr(petId: string, environment: 'LOCAL' | 'LIVE'): Promise<QrCodeEntity | null> {
    return (await this.db.qrCode.findFirst({
      where: {
        petId,
        entityType: 'PET_IDENTITY' as any,
        environment: environment as any,
        isDeleted: false,
      },
      orderBy: { createdAt: 'desc' },
    })) as unknown as QrCodeEntity | null;
  }

  async hasVeterinaryPetAccess(doctorUserId: string, petId: string): Promise<boolean> {
    if (!doctorUserId || !petId) return false;
    const rows = await this.db.$queryRaw<{ id: string }[]>`
      SELECT DISTINCT p.id
      FROM pets p
      JOIN doctor_profiles d ON d.user_id = ${doctorUserId}
      JOIN users clinician ON clinician.id = d.user_id
      WHERE NOT d.is_deleted
        AND d.verification_status = 'VERIFIED'
        AND d.clinical_practice_type = 'VETERINARY_MEDICINE'
        AND clinician.status = 'ACTIVE'
        AND (d.registration_expiry_date IS NULL OR d.registration_expiry_date >= NOW())
        AND p.id = ${petId}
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
      LIMIT 1
    `;
    return rows.length > 0;
  }

  async updateQr(id: string, data: any): Promise<QrCodeEntity> {
    return (await this.db.qrCode.update({
      where: { id },
      data: {
        token: data.token !== undefined ? data.token : undefined,
        tokenHash: data.tokenHash !== undefined ? data.tokenHash : undefined,
        encryptedToken: data.encryptedToken !== undefined ? data.encryptedToken : undefined,
        tokenPreview: data.tokenPreview !== undefined ? data.tokenPreview : undefined,
        environment: data.environment !== undefined ? (data.environment as any) : undefined,
        signature: data.signature !== undefined ? data.signature : undefined,
        status: data.status !== undefined ? (data.status as any) : undefined,
        version: data.version !== undefined ? data.version : undefined,
        nonce: data.nonce !== undefined ? data.nonce : undefined,
        checksum: data.checksum !== undefined ? data.checksum : undefined,
        expiresAt: data.expiresAt !== undefined ? (data.expiresAt ? new Date(data.expiresAt) : null) : undefined,
        rotatedAt: data.rotatedAt !== undefined ? data.rotatedAt : undefined,
        revokedAt: data.revokedAt !== undefined ? data.revokedAt : undefined,
        revocationReason: data.revocationReason !== undefined ? data.revocationReason : undefined,
        isDeleted: data.isDeleted !== undefined ? data.isDeleted : undefined,
        deletedAt: data.deletedAt !== undefined ? data.deletedAt : undefined,
      },
    })) as unknown as QrCodeEntity;
  }

  async softDeleteQr(id: string): Promise<void> {
    await this.db.qrCode.update({
      where: { id },
      data: { isDeleted: true, deletedAt: new Date() },
    });
  }

  async searchQrs(query: string): Promise<QrCodeEntity[]> {
    const q = query.toLowerCase();
    return (await this.db.qrCode.findMany({
      where: {
        isDeleted: false,
        OR: [
          { token: { contains: q, mode: 'insensitive' } },
          { entityId: { contains: q, mode: 'insensitive' } },
          { ownerId: { contains: q, mode: 'insensitive' } },
        ],
      },
      orderBy: { createdAt: 'desc' },
    })) as unknown as QrCodeEntity[];
  }

  async createHistory(data: {
    qrCodeId: string;
    action: string;
    previousToken?: string;
    newToken?: string;
    previousStatus?: string;
    newStatus: string;
    reason?: string;
    performedBy?: string;
  }): Promise<QrHistoryEntity> {
    return (await this.db.qrHistory.create({
      data: {
        qrCodeId: data.qrCodeId,
        action: data.action,
        previousToken: data.previousToken || null,
        newToken: data.newToken || null,
        previousStatus: data.previousStatus || null,
        newStatus: data.newStatus,
        reason: data.reason || null,
        performedBy: data.performedBy || null,
      },
    })) as unknown as QrHistoryEntity;
  }

  async findHistoryByQrId(qrCodeId: string): Promise<QrHistoryEntity[]> {
    return (await this.db.qrHistory.findMany({
      where: { qrCodeId },
      orderBy: { createdAt: 'desc' },
    })) as unknown as QrHistoryEntity[];
  }

  async createScanLog(data: {
    qrCodeId?: string;
    entityId: string;
    entityType: string;
    verifierUserId?: string;
    validationResult: string;
    accessOutcome?: string;
    disclosedFields?: string[];
    viewerIdentity?: string;
    failureReason?: string;
    deviceInfo?: string;
    ipAddress?: string;
    location?: string;
    platform?: string;
  }): Promise<QrScanLogEntity> {
    return (await this.db.qrScanLog.create({
      data: {
        qrCodeId: data.qrCodeId || null,
        entityId: data.entityId,
        entityType: data.entityType as any,
        verifierUserId: data.verifierUserId || null,
        validationResult: data.validationResult,
        accessOutcome: data.accessOutcome || null,
        disclosedFields: data.disclosedFields !== undefined ? (data.disclosedFields as any) : undefined,
        viewerIdentity: data.viewerIdentity || null,
        failureReason: data.failureReason || null,
        deviceInfo: data.deviceInfo || null,
        ipAddress: data.ipAddress || null,
        location: data.location || null,
        platform: data.platform || null,
      },
    })) as unknown as QrScanLogEntity;
  }

  async findScanLogsByQrId(qrCodeId: string): Promise<QrScanLogEntity[]> {
    return (await this.db.qrScanLog.findMany({
      where: { qrCodeId },
      orderBy: { scannedAt: 'desc' },
    })) as unknown as QrScanLogEntity[];
  }

  async findScanLogsByVerifier(verifierUserId: string): Promise<QrScanLogEntity[]> {
    return (await this.db.qrScanLog.findMany({
      where: { verifierUserId },
      orderBy: { scannedAt: 'desc' },
      take: 50,
    })) as unknown as QrScanLogEntity[];
  }

  async findIdentityScanHistory(patientProfileId: string, limit = 100) {
    const where = {
      entityId: patientProfileId,
      entityType: 'PATIENT_IDENTITY' as any,
    };

    const [items, total] = await Promise.all([
      this.db.qrScanLog.findMany({
        where,
        include: {
          qrCode: {
            select: {
              status: true,
              tokenPreview: true,
            },
          },
        },
        orderBy: { scannedAt: 'desc' },
        take: limit,
      }),
      this.db.qrScanLog.count({ where }),
    ]);

    return { items, total };
  }

  async createAuditLog(data: {
    qrCodeId?: string;
    action: string;
    performedBy?: string;
    details?: string;
  }): Promise<QrAuditLogEntity> {
    return (await this.db.qrAuditLog.create({
      data: {
        qrCodeId: data.qrCodeId || null,
        action: data.action,
        performedBy: data.performedBy || null,
        details: data.details || null,
      },
    })) as unknown as QrAuditLogEntity;
  }

  async getAnalytics() {
    try {
      const totalQrs = await this.db.qrCode.count({ where: { isDeleted: false } });
      const activeQrs = await this.db.qrCode.count({ where: { status: 'ACTIVE', isDeleted: false } });
      const revokedQrs = await this.db.qrCode.count({ where: { status: 'REVOKED', isDeleted: false } });
      const totalScans = await this.db.qrScanLog.count();
      const successfulScans = await this.db.qrScanLog.count({ where: { validationResult: 'VALID' } });
      const failedScans = totalScans - successfulScans;

      const scansByEntity: Record<string, number> = {};
      try {
        const scansGroup = await this.db.qrScanLog.groupBy({
          by: ['entityType'],
          _count: { id: true },
        });
        scansGroup.forEach((g: any) => {
          scansByEntity[g.entityType] = g._count.id;
        });
      } catch (err) {
        // GroupBy fallback if empty
      }

      return {
        totalQrs,
        activeQrs,
        revokedQrs,
        totalScans,
        successfulScans,
        failedScans,
        scansByEntity,
      };
    } catch (err) {
      return {
        totalQrs: 0,
        activeQrs: 0,
        revokedQrs: 0,
        totalScans: 0,
        successfulScans: 0,
        failedScans: 0,
        scansByEntity: {},
      };
    }
  }
}
