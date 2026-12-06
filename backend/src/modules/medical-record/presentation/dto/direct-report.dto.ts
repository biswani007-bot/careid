import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsIn, IsOptional, IsString, IsUUID, MaxLength } from 'class-validator';

export const DIRECT_REPORT_TYPES = ['IMAGING', 'CLINICAL_REPORT', 'LAB_REPORT'] as const;
export type DirectReportType = (typeof DIRECT_REPORT_TYPES)[number];

export const DIRECT_REPORT_DESTINATIONS = ['GENERAL_MEDICAL', 'DENTAL', 'VISION', 'PET'] as const;
export type DirectReportDestination = (typeof DIRECT_REPORT_DESTINATIONS)[number];

export const DIRECT_REPORT_RECIPIENT_TYPES = ['SELF', 'FAMILY_MEMBER'] as const;
export type DirectReportRecipientType = (typeof DIRECT_REPORT_RECIPIENT_TYPES)[number];

export class CreateDirectReportDto {
  @ApiProperty({ enum: DIRECT_REPORT_TYPES })
  @IsIn(DIRECT_REPORT_TYPES)
  reportType!: DirectReportType;

  @ApiProperty({ enum: DIRECT_REPORT_DESTINATIONS })
  @IsIn(DIRECT_REPORT_DESTINATIONS)
  recordDestination!: DirectReportDestination;

  @ApiPropertyOptional({ enum: DIRECT_REPORT_RECIPIENT_TYPES, default: 'SELF' })
  @IsOptional()
  @IsIn(DIRECT_REPORT_RECIPIENT_TYPES)
  recipientType?: DirectReportRecipientType;

  @ApiPropertyOptional({ description: 'Required when recipientType is FAMILY_MEMBER' })
  @IsOptional()
  @IsUUID()
  familyMemberId?: string;

  @ApiPropertyOptional({ description: 'Human-readable report title' })
  @IsOptional()
  @IsString()
  @MaxLength(200)
  reportTitle?: string;

  @ApiPropertyOptional({ description: 'Client-supplied idempotency key' })
  @IsOptional()
  @IsString()
  @MaxLength(128)
  idempotencyKey?: string;
}

export class DirectReportResponseDto {
  @ApiProperty()
  uploadId!: string;

  @ApiProperty()
  uploadState!: string;

  @ApiProperty()
  scanState!: string;

  @ApiProperty({ enum: DIRECT_REPORT_TYPES })
  reportType!: string;

  @ApiProperty({ enum: DIRECT_REPORT_DESTINATIONS })
  recordDestination!: string;

  @ApiProperty({ enum: DIRECT_REPORT_RECIPIENT_TYPES })
  recipientType!: string;

  @ApiPropertyOptional()
  familyMemberId!: string | null;

  @ApiProperty()
  reportTitle!: string;

  @ApiProperty()
  originalFilename!: string;

  @ApiProperty()
  canonicalMimeType!: string;

  @ApiProperty()
  fileSize!: number;

  @ApiProperty()
  sha256!: string;

  @ApiPropertyOptional()
  medicalRecordId!: string | null;

  @ApiPropertyOptional()
  originalAttachmentId!: string | null;

  @ApiPropertyOptional()
  originalVersionId!: string | null;

  @ApiPropertyOptional()
  originalVersion!: number | null;

  @ApiPropertyOptional()
  publishedAt!: Date | null;

  @ApiProperty()
  createdAt!: Date;
}
