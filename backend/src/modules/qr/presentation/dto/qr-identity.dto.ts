import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsBoolean, IsOptional, ValidateNested } from 'class-validator';

export class UpdateQrSharedFieldsDto {
  @ApiPropertyOptional() @IsOptional() @IsBoolean() fullName?: boolean;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() careIdNumber?: boolean;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() dateOfBirth?: boolean;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() bloodGroup?: boolean;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() gender?: boolean;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() profilePhoto?: boolean;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() mobileNumber?: boolean;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() emailAddress?: boolean;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() residentialAddress?: boolean;
}

export class UpdateQrPreferencesDto {
  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  qrSharingEnabled?: boolean;

  @ApiPropertyOptional({ type: UpdateQrSharedFieldsDto })
  @IsOptional()
  @ValidateNested()
  @Type(() => UpdateQrSharedFieldsDto)
  fields?: UpdateQrSharedFieldsDto;
}

export class QrSharedFieldsDto {
  @ApiProperty() fullName!: boolean;
  @ApiProperty() careIdNumber!: boolean;
  @ApiProperty() dateOfBirth!: boolean;
  @ApiProperty() bloodGroup!: boolean;
  @ApiProperty() gender!: boolean;
  @ApiProperty() profilePhoto!: boolean;
  @ApiProperty() mobileNumber!: boolean;
  @ApiProperty() emailAddress!: boolean;
  @ApiProperty() residentialAddress!: boolean;
}

export class QrPreferencesResponseDto {
  @ApiProperty() qrSharingEnabled!: boolean;
  @ApiProperty({ type: QrSharedFieldsDto }) fields!: QrSharedFieldsDto;
  @ApiProperty({ nullable: true }) updatedAt!: string | null;
}

export type QrIdentityStatus = 'ACTIVE' | 'EXPIRED' | 'REVOKED' | 'DISABLED' | 'NONE';

export class QrIdentityMeResponseDto {
  @ApiProperty({ nullable: true }) id!: string | null;
  @ApiProperty({ enum: ['ACTIVE', 'EXPIRED', 'REVOKED', 'DISABLED', 'NONE'] }) status!: QrIdentityStatus;
  @ApiProperty({ enum: ['LOCAL', 'LIVE'] }) environment!: 'LOCAL' | 'LIVE';
  @ApiProperty({ enum: ['PATIENT_IDENTITY_QR', 'DEPENDENT_IDENTITY_QR', 'PET_IDENTITY_QR'] })
  qrType!: 'PATIENT_IDENTITY_QR' | 'DEPENDENT_IDENTITY_QR' | 'PET_IDENTITY_QR';
  @ApiProperty({ nullable: true, example: 'CAREID-QR-V1:<opaque-token>' }) qrPayload!: string | null;
  @ApiProperty({ nullable: true, example: 'CAREID-QR-V1' })
  tokenFormat!: 'CAREID-QR-V1' | 'CAREID-DEP-QR-V1' | 'CAREID-PET-QR-V1' | null;
  @ApiProperty({ nullable: true, deprecated: true }) qrUrl!: string | null;
  @ApiProperty() qrSharingEnabled!: boolean;
  @ApiProperty({ nullable: true }) issuedAt!: string | null;
  @ApiProperty({ nullable: true }) expiresAt!: string | null;
  @ApiProperty({ nullable: true }) revokedAt!: string | null;
  @ApiProperty({ nullable: true }) tokenPreview!: string | null;
  @ApiProperty({ enum: ['SELF', 'FAMILY_MEMBER', 'PET'] })
  clinicalSubjectType!: 'SELF' | 'FAMILY_MEMBER' | 'PET';
  @ApiProperty() clinicalSubjectId!: string;
  @ApiProperty({ nullable: true }) familyMemberId!: string | null;
  @ApiPropertyOptional({ nullable: true }) petId?: string | null;
  @ApiPropertyOptional({ nullable: true }) petSpecies?: string | null;
  @ApiPropertyOptional({ nullable: true }) petBreed?: string | null;
  @ApiProperty() bookingAccountId!: string;
  @ApiProperty() patientName!: string;
  @ApiProperty({ nullable: true }) guardianName!: string | null;
  @ApiProperty({ nullable: true }) relationship!: string | null;
  @ApiProperty() careIdNumber!: string;
  @ApiPropertyOptional() regenerated?: boolean;
}

export class EnsureQrIdentityResponseDto extends QrIdentityMeResponseDto {
  @ApiProperty() regenerated!: boolean;
}

export class ReplaceQrIdentityResponseDto extends QrIdentityMeResponseDto {
  @ApiProperty() replaced!: boolean;
}

export class QrAccessHistoryItemDto {
  @ApiProperty() id!: string;
  @ApiProperty() scannedAt!: string;
  @ApiProperty() qrStatus!: string;
  @ApiProperty() accessOutcome!: string;
  @ApiProperty({ type: [String] }) disclosedFields!: string[];
  @ApiProperty() viewerIdentity!: string;
  @ApiProperty({ nullable: true }) tokenPreview!: string | null;
}

export class QrAccessHistoryResponseDto {
  @ApiProperty({ type: [QrAccessHistoryItemDto] }) items!: QrAccessHistoryItemDto[];
  @ApiProperty() total!: number;
}

export type QrPublicState =
  | 'LOCAL_BLOCKED'
  | 'INVALID'
  | 'REVOKED'
  | 'EXPIRED'
  | 'DISABLED'
  | 'ACTIVE';

export class QrPublicPatientDetailsDto {
  @ApiPropertyOptional() fullName?: string;
  @ApiPropertyOptional() careIdNumber?: string;
  @ApiPropertyOptional() dateOfBirth?: string;
  @ApiPropertyOptional() bloodGroup?: string;
  @ApiPropertyOptional() gender?: string;
  @ApiPropertyOptional({ nullable: true }) photoUrl?: string | null;
  @ApiPropertyOptional() mobileNumber?: string;
  @ApiPropertyOptional() emailAddress?: string;
  @ApiPropertyOptional() residentialAddress?: string;
}

export class QrPublicResolveResponseDto {
  @ApiProperty({ enum: ['LOCAL_BLOCKED', 'INVALID', 'REVOKED', 'EXPIRED', 'DISABLED', 'ACTIVE'] })
  state!: QrPublicState;

  @ApiProperty({ nullable: true })
  message!: string | null;

  @ApiPropertyOptional({ type: QrPublicPatientDetailsDto })
  patient?: QrPublicPatientDetailsDto;
}
