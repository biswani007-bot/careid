export interface QrSharedFieldsConfig {
  fullName: boolean;
  careIdNumber: boolean;
  dateOfBirth: boolean;
  bloodGroup: boolean;
  gender: boolean;
  profilePhoto: boolean;
  mobileNumber: boolean;
  emailAddress: boolean;
  residentialAddress: boolean;
}

export interface PatientIdentityProfileEntity {
  id: string;
  userId: string;
  patientNumber?: string | null;
  firstName?: string | null;
  lastName?: string | null;
  dateOfBirth?: Date | null;
  gender?: string | null;
  bloodGroup?: string | null;
  address?: string | null;
  currentAddressLine1?: string | null;
  currentAddressLine2?: string | null;
  currentCity?: string | null;
  currentState?: string | null;
  currentDistrict?: string | null;
  currentPostalCode?: string | null;
  currentCountry?: string | null;
  photoUrl?: string | null;
  photoKey?: string | null;
  qrSharingEnabled: boolean;
  qrSharedFields?: unknown;
  qrPreferencesUpdatedAt?: Date | null;
  user?: {
    phone?: string | null;
    email?: string | null;
    status?: string | null;
  } | null;
}

export interface FamilyMemberIdentityEntity {
  id: string;
  patientProfileId: string;
  fullName: string;
  relationship: string;
  relationshipType?: string | null;
  phone?: string | null;
  status: string;
  archivedAt?: Date | null;
  patientProfile?: PatientIdentityProfileEntity | null;
}

export interface PetIdentityEntity {
  id: string;
  ownerUserId: string;
  name: string;
  species: string;
  breed?: string | null;
  age?: number | null;
  dob?: string | null;
  gender?: string | null;
  weight?: number | null;
  microchipId?: string | null;
  owner?: {
    id: string;
    phone?: string | null;
    email?: string | null;
    status?: string | null;
    patientProfile?: {
      id: string;
      firstName?: string | null;
      lastName?: string | null;
      patientNumber?: string | null;
    } | null;
  } | null;
}

export class QrCodeEntity {
  id!: string;
  entityId!: string;
  entityType!: string;
  ownerId!: string;
  familyMemberId?: string | null;
  petId?: string | null;
  token!: string;
  tokenHash?: string | null;
  encryptedToken?: string | null;
  tokenPreview?: string | null;
  environment?: 'LOCAL' | 'LIVE' | string;
  signature!: string;
  status!: string;
  version!: number;
  nonce!: string;
  checksum?: string | null;
  issuedAt!: Date;
  expiresAt!: Date;
  rotatedAt?: Date | null;
  revokedAt?: Date | null;
  revocationReason?: string | null;
  isDeleted!: boolean;
  deletedAt?: Date | null;
  createdAt!: Date;
  updatedAt!: Date;
}

export class QrHistoryEntity {
  id!: string;
  qrCodeId!: string;
  action!: string;
  previousToken?: string | null;
  newToken?: string | null;
  previousStatus?: string | null;
  newStatus!: string;
  reason?: string | null;
  performedBy?: string | null;
  createdAt!: Date;
}

export class QrScanLogEntity {
  id!: string;
  qrCodeId?: string | null;
  entityId!: string;
  entityType!: string;
  verifierUserId?: string | null;
  validationResult!: string;
  accessOutcome?: string | null;
  disclosedFields?: unknown;
  viewerIdentity?: string | null;
  failureReason?: string | null;
  deviceInfo?: string | null;
  ipAddress?: string | null;
  location?: string | null;
  platform?: string | null;
  scannedAt!: Date;
}

export class QrAuditLogEntity {
  id!: string;
  qrCodeId?: string | null;
  action!: string;
  performedBy?: string | null;
  details?: string | null;
  ipAddress?: string | null;
  createdAt!: Date;
}

export class QrConfigurationEntity {
  id!: string;
  entityType!: string;
  defaultValidityDays!: number;
  allowRotation!: boolean;
  requireOneTimeScan!: boolean;
  secretKeyHash?: string | null;
  updatedAt!: Date;
}
