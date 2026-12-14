import {
  QrCodeEntity,
  QrHistoryEntity,
  QrScanLogEntity,
  QrAuditLogEntity,
  PatientIdentityProfileEntity,
  FamilyMemberIdentityEntity,
  PetIdentityEntity,
  QrSharedFieldsConfig,
} from '../entities/qr.entity';

export interface IQrRepository {
  findProfileByUserId(userId: string): Promise<{ id: string } | null>;
  findPatientIdentityProfileByUserId?(userId: string): Promise<PatientIdentityProfileEntity | null>;
  findPatientIdentityProfileById?(profileId: string): Promise<PatientIdentityProfileEntity | null>;
  findFamilyMemberForGuardian?(familyMemberId: string): Promise<FamilyMemberIdentityEntity | null>;
  findPetById?(petId: string): Promise<PetIdentityEntity | null>;
  hasVeterinaryPetAccess?(doctorUserId: string, petId: string): Promise<boolean>;
  updatePatientQrPreferences?(
    profileId: string,
    data: {
      qrSharingEnabled: boolean;
      qrSharedFields: QrSharedFieldsConfig;
      qrPreferencesUpdatedAt: Date;
    },
  ): Promise<PatientIdentityProfileEntity>;

  createQr(data: any): Promise<QrCodeEntity>;
  findQrById(id: string, includeDeleted?: boolean): Promise<QrCodeEntity | null>;
  findQrByToken(token: string): Promise<QrCodeEntity | null>;
  findQrByTokenHash?(tokenHash: string): Promise<QrCodeEntity | null>;
  findQrByEntity(entityId: string, entityType: string): Promise<QrCodeEntity | null>;
  findQrsByOwner(ownerId: string, entityType?: string): Promise<QrCodeEntity[]>;
  findActiveIdentityQr?(ownerId: string, environment: 'LOCAL' | 'LIVE'): Promise<QrCodeEntity | null>;
  findLatestIdentityQr?(ownerId: string, environment: 'LOCAL' | 'LIVE'): Promise<QrCodeEntity | null>;
  findActiveDependentQr?(
    ownerId: string,
    familyMemberId: string,
    environment: 'LOCAL' | 'LIVE',
  ): Promise<QrCodeEntity | null>;
  findLatestDependentQr?(
    ownerId: string,
    familyMemberId: string,
    environment: 'LOCAL' | 'LIVE',
  ): Promise<QrCodeEntity | null>;
  findQrsByDependent?(
    ownerId: string,
    familyMemberId: string,
    entityType?: string,
  ): Promise<QrCodeEntity[]>;
  findActivePetQr?(petId: string, environment: 'LOCAL' | 'LIVE'): Promise<QrCodeEntity | null>;
  findLatestPetQr?(petId: string, environment: 'LOCAL' | 'LIVE'): Promise<QrCodeEntity | null>;
  updateQr(id: string, data: any): Promise<QrCodeEntity>;
  softDeleteQr(id: string): Promise<void>;
  searchQrs(query: string): Promise<QrCodeEntity[]>;
  runInTransaction?<T>(fn: (txRepo: IQrRepository) => Promise<T>, lockProfileId?: string): Promise<T>;

  createHistory(data: {
    qrCodeId: string;
    action: string;
    previousToken?: string;
    newToken?: string;
    previousStatus?: string;
    newStatus: string;
    reason?: string;
    performedBy?: string;
  }): Promise<QrHistoryEntity>;
  findHistoryByQrId(qrCodeId: string): Promise<QrHistoryEntity[]>;

  createScanLog(data: {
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
  }): Promise<QrScanLogEntity>;
  findScanLogsByQrId(qrCodeId: string): Promise<QrScanLogEntity[]>;
  findScanLogsByVerifier(verifierUserId: string): Promise<QrScanLogEntity[]>;
  findIdentityScanHistory?(
    patientProfileId: string,
    limit?: number,
  ): Promise<{ items: Array<QrScanLogEntity & { qrCode?: { status?: string | null; tokenPreview?: string | null } | null }>; total: number }>;

  createAuditLog(data: {
    qrCodeId?: string;
    action: string;
    performedBy?: string;
    details?: string;
  }): Promise<QrAuditLogEntity>;

  getAnalytics(): Promise<{
    totalQrs: number;
    activeQrs: number;
    revokedQrs: number;
    totalScans: number;
    successfulScans: number;
    failedScans: number;
    scansByEntity: Record<string, number>;
  }>;
}
