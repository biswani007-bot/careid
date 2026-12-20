import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';

export class QrHistoryItemDto {
  @ApiProperty() id!: string;
  @ApiProperty() qrCodeId!: string;
  @ApiProperty() action!: string;
  @ApiProperty({ nullable: true }) previousToken?: string;
  @ApiProperty({ nullable: true }) newToken?: string;
  @ApiProperty({ nullable: true }) previousStatus?: string;
  @ApiProperty() newStatus!: string;
  @ApiProperty({ nullable: true }) reason?: string;
  @ApiProperty({ nullable: true }) performedBy?: string;
  @ApiProperty() createdAt!: string;
}

export class QrScanLogItemDto {
  @ApiProperty() id!: string;
  @ApiProperty({ nullable: true }) qrCodeId?: string;
  @ApiProperty() entityId!: string;
  @ApiProperty() entityType!: string;
  @ApiProperty({ nullable: true }) verifierUserId?: string;
  @ApiProperty() validationResult!: string;
  @ApiProperty({ nullable: true }) accessOutcome?: string;
  @ApiProperty({ nullable: true }) patientName?: string;
  @ApiProperty({ nullable: true }) guardianName?: string;
  @ApiProperty({ nullable: true }) bookingAccountId?: string;
  @ApiProperty({ nullable: true }) familyMemberId?: string | null;
  @ApiProperty({ nullable: true }) recipientType?: 'SELF' | 'FAMILY_MEMBER';
  @ApiProperty({ nullable: true }) failureReason?: string;
  @ApiProperty({ nullable: true }) deviceInfo?: string;
  @ApiProperty({ nullable: true }) ipAddress?: string;
  @ApiProperty({ nullable: true }) location?: string;
  @ApiProperty({ nullable: true }) platform?: string;
  @ApiProperty() scannedAt!: string;
}

export class QrResponseDto {
  @ApiProperty() id!: string;
  @ApiProperty() entityId!: string;
  @ApiProperty() entityType!: string;
  @ApiProperty() ownerId!: string;
  @ApiProperty() token!: string;
  @ApiProperty() signature!: string;
  @ApiProperty() status!: string;
  @ApiProperty() version!: number;
  @ApiProperty() nonce!: string;
  @ApiProperty({ nullable: true }) checksum?: string;
  @ApiProperty() issuedAt!: string;
  @ApiProperty() expiresAt!: string;
  @ApiProperty({ nullable: true }) rotatedAt?: string;
  @ApiProperty({ nullable: true }) revokedAt?: string;
  @ApiProperty({ nullable: true }) revocationReason?: string;
  @ApiProperty() isDeleted!: boolean;
  @ApiProperty() createdAt!: string;
  @ApiProperty() updatedAt!: string;
}

export class QrVerifiedPatientSummaryDto {
  @ApiProperty() id!: string;
  @ApiPropertyOptional({ nullable: true }) patientNumber?: string | null;
  @ApiPropertyOptional({ nullable: true }) careIdNumber?: string | null;
  @ApiPropertyOptional({ nullable: true }) fullName?: string | null;
  @ApiPropertyOptional({ nullable: true }) firstName?: string | null;
  @ApiPropertyOptional({ nullable: true }) lastName?: string | null;
  @ApiPropertyOptional({ nullable: true }) dateOfBirth?: string | null;
  @ApiPropertyOptional({ nullable: true }) gender?: string | null;
  @ApiPropertyOptional({ nullable: true }) bloodGroup?: string | null;
  @ApiPropertyOptional({ nullable: true }) photoUrl?: string | null;
  @ApiPropertyOptional({ nullable: true }) mobileNumber?: string | null;
  @ApiPropertyOptional({ nullable: true }) emailAddress?: string | null;
  @ApiPropertyOptional({ nullable: true }) residentialAddress?: string | null;
}

export class QrVerifiedFamilyMemberSummaryDto {
  @ApiProperty() id!: string;
  @ApiProperty() fullName!: string;
  @ApiProperty({ nullable: true }) relationship!: string | null;
  @ApiProperty({ nullable: true }) gender!: string | null;
  @ApiProperty({ nullable: true }) dateOfBirth!: string | null;
  @ApiProperty() careIdNumber!: string;
}

export class QrVerifiedGuardianSummaryDto {
  @ApiProperty() id!: string;
  @ApiProperty() fullName!: string;
}

export class QrVerifiedPetSummaryDto {
  @ApiProperty() id!: string;
  @ApiProperty() name!: string;
  @ApiProperty() species!: string;
  @ApiProperty({ nullable: true }) breed!: string | null;
  @ApiProperty({ nullable: true }) gender!: string | null;
  @ApiProperty({ nullable: true }) dateOfBirth!: string | null;
  @ApiProperty({ nullable: true }) weight?: number | null;
  @ApiProperty({ nullable: true }) photoUrl!: string | null;
  @ApiProperty({ nullable: true }) microchipId!: string | null;
}

export class QrClinicalAccessSummaryDto {
  @ApiProperty() hasRecordAccess!: boolean;
  @ApiProperty() hasProfileAccess!: boolean;
  @ApiProperty() accessSource!: string;
  @ApiProperty() consentStatus!: string;
  @ApiPropertyOptional() granted?: boolean;
  @ApiPropertyOptional() accessLevel?: string;
  @ApiPropertyOptional({ nullable: true }) reason?: string;
}

export class QrVerificationResultDto {
  @ApiProperty({ example: true }) isValid!: boolean;
  @ApiPropertyOptional({ example: true }) valid?: boolean;
  @ApiProperty({ example: 'VALID' }) status!: string;
  @ApiPropertyOptional({ example: 'QR_EXPIRED', nullable: true }) errorCode?: string;
  @ApiPropertyOptional({ example: 'CANONICAL_V1', nullable: true }) tokenFormat?: string;
  @ApiPropertyOptional({ example: 'PATIENT_IDENTITY_QR' }) qrType?: string;
  @ApiPropertyOptional({ example: 'SELF' }) clinicalSubjectType?: 'SELF' | 'FAMILY_MEMBER' | 'PET';
  @ApiPropertyOptional({ example: 'entity-uuid-123' }) clinicalSubjectId?: string;
  @ApiPropertyOptional({ nullable: true }) familyMemberId?: string | null;
  @ApiPropertyOptional({ nullable: true }) petId?: string | null;
  @ApiPropertyOptional({ example: 'owner-uuid-456' }) bookingAccountId?: string;
  @ApiProperty({ example: 'PATIENT_IDENTITY' }) entityType!: string;
  @ApiProperty({ example: 'entity-uuid-123' }) entityId!: string;
  @ApiProperty({ example: 'owner-uuid-456' }) ownerId!: string;
  @ApiPropertyOptional({ nullable: true }) failureReason?: string;
  @ApiProperty() scannedAt!: string;
  @ApiPropertyOptional({ type: QrVerifiedPatientSummaryDto }) patient?: QrVerifiedPatientSummaryDto;
  @ApiPropertyOptional({ type: QrVerifiedFamilyMemberSummaryDto, nullable: true })
  familyMember?: QrVerifiedFamilyMemberSummaryDto | null;
  @ApiPropertyOptional({ type: QrVerifiedGuardianSummaryDto, nullable: true })
  guardian?: QrVerifiedGuardianSummaryDto | null;
  @ApiPropertyOptional({ type: QrVerifiedPetSummaryDto, nullable: true })
  pet?: QrVerifiedPetSummaryDto | null;
  @ApiPropertyOptional({ type: QrClinicalAccessSummaryDto }) clinicalAccess?: QrClinicalAccessSummaryDto;
}

export class QrAnalyticsResponseDto {
  @ApiProperty() totalQrs!: number;
  @ApiProperty() activeQrs!: number;
  @ApiProperty() revokedQrs!: number;
  @ApiProperty() totalScans!: number;
  @ApiProperty() successfulScans!: number;
  @ApiProperty() failedScans!: number;
  @ApiProperty({ type: Object }) scansByEntity!: Record<string, number>;
}
