import { IsNotEmpty, IsString, IsOptional, IsEnum, IsNumber, IsArray, IsDateString, Min, Max, IsIn, IsUrl, Matches } from 'class-validator';
import { ApiProperty } from '@nestjs/swagger';

export const ALLOWED_REPORT_MIME_TYPES = [
  'application/pdf',
  'image/jpeg',
  'image/png',
  'image/webp',
  'image/tiff',
  'application/dicom',
] as const;

export enum ReportCategory {
  LAB = 'LAB',
  RADIOLOGY = 'RADIOLOGY',
  PRESCRIPTION = 'PRESCRIPTION',
  REFERRAL = 'REFERRAL',
  DISCHARGE = 'DISCHARGE',
  VACCINATION = 'VACCINATION',
  CLINICAL_NOTES = 'CLINICAL_NOTES',
  INSURANCE = 'INSURANCE',
  CUSTOM = 'CUSTOM',
}

export class UploadReportDto {
  @ApiProperty({ enum: ['SELF', 'FAMILY_MEMBER'], required: false, description: 'Clinical subject scope' })
  @IsOptional()
  @IsString()
  recipientType?: 'SELF' | 'FAMILY_MEMBER';

  @ApiProperty({ example: 'family-member-uuid', required: false, description: 'Target family member UUID when recipientType=FAMILY_MEMBER' })
  @IsOptional()
  @IsString()
  familyMemberId?: string;

  @ApiProperty({ example: 'appointment-uuid', required: false, description: 'Optional associated appointment UUID' })
  @IsOptional()
  @IsString()
  appointmentId?: string;

  @ApiProperty({ example: 'Complete Blood Count (CBC) Lab Report' })
  @IsNotEmpty()
  @IsString()
  title!: string;

  @ApiProperty({ example: 'Routine blood panel covering WBC, RBC, hemoglobin, and platelets', required: false })
  @IsOptional()
  @IsString()
  description?: string;

  @ApiProperty({ enum: ReportCategory, example: 'LAB', required: false })
  @IsOptional()
  @IsEnum(ReportCategory)
  category?: ReportCategory;

  @ApiProperty({ example: '2026-07-30', required: false })
  @IsOptional()
  @IsDateString()
  reportDate?: string;

  @ApiProperty({ example: 'Dr. House', required: false })
  @IsOptional()
  @IsString()
  prescribedBy?: string;

  @ApiProperty({ example: 'Chugtai Labs', required: false })
  @IsOptional()
  @IsString()
  providerName?: string;

  @ApiProperty({ example: 'Main Branch Clinic', required: false })
  @IsOptional()
  @IsString()
  facilityName?: string;

  @ApiProperty({ example: 'Dr. John Watson', required: false })
  @IsOptional()
  @IsString()
  doctorName?: string;

  @ApiProperty({ example: 2, required: false })
  @IsOptional()
  @IsNumber()
  @Min(1)
  pageCount?: number;

  @ApiProperty({ example: 'en', required: false })
  @IsOptional()
  @IsString()
  language?: string;

  @ApiProperty({ example: ['blood', 'cbc', 'hematology'], type: [String], required: false })
  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  tags?: string[];

  @ApiProperty({ example: 'Patient felt slightly dizzy prior to sample collection', required: false })
  @IsOptional()
  @IsString()
  notes?: string;

  @ApiProperty({ example: 'cbc_report_2026.pdf' })
  @IsNotEmpty()
  @IsString()
  @Matches(/^(?!.*(\.\.|\0|[\\/]))[a-zA-Z0-9_. -]+$/, {
    message: 'fileName must not contain path separators (/, \\), path traversal (..), or null bytes',
  })
  fileName!: string;

  @ApiProperty({ example: 524288, description: 'File size in bytes (max 15MB)' })
  @IsNotEmpty()
  @IsNumber()
  @Min(1)
  @Max(15 * 1024 * 1024, { message: 'fileSize must not exceed 15MB (15728640 bytes)' })
  fileSize!: number;

  @ApiProperty({ example: 'application/pdf', enum: ALLOWED_REPORT_MIME_TYPES })
  @IsNotEmpty()
  @IsString()
  @IsIn(ALLOWED_REPORT_MIME_TYPES, { message: 'mimeType must be one of the permitted clinical report formats' })
  mimeType!: string;

  @ApiProperty({ example: 'https://cdn.hvapi.com/reports/2026/07/cbc_report_2026.pdf' })
  @IsNotEmpty()
  @IsString()
  @IsUrl({ require_tld: false, require_protocol: true, protocols: ['http', 'https'] })
  storageUrl!: string;

  @ApiProperty({ example: 'reports/2026/07/cbc_report_2026.pdf', required: false })
  @IsOptional()
  @IsString()
  @Matches(/^(?!.*(\.\.|\0|\\))[a-zA-Z0-9_./-]+$/, {
    message: 'storageKey must not contain path traversal sequences (.., \\, null bytes)',
  })
  storageKey?: string;

  @ApiProperty({ example: 'a1b2c3d4e5f6...', required: false })
  @IsOptional()
  @IsString()
  checksum?: string;
}

export class UpdateReportDto {
  @ApiProperty({ example: 'Updated Report Title', required: false })
  @IsOptional()
  @IsString()
  title?: string;

  @ApiProperty({ required: false })
  @IsOptional()
  @IsString()
  description?: string;

  @ApiProperty({ enum: ReportCategory, required: false })
  @IsOptional()
  @IsEnum(ReportCategory)
  category?: ReportCategory;

  @ApiProperty({ required: false })
  @IsOptional()
  @IsDateString()
  reportDate?: string;

  @ApiProperty({ required: false })
  @IsOptional()
  @IsString()
  providerName?: string;

  @ApiProperty({ required: false })
  @IsOptional()
  @IsString()
  doctorName?: string;

  @ApiProperty({ required: false, type: [String] })
  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  tags?: string[];

  @ApiProperty({ required: false })
  @IsOptional()
  @IsString()
  notes?: string;
}

export class ReplaceReportFileDto {
  @ApiProperty({ example: 'cbc_report_2026_v2.pdf' })
  @IsNotEmpty()
  @IsString()
  @Matches(/^(?!.*(\.\.|\0|[\\/]))[a-zA-Z0-9_. -]+$/, {
    message: 'fileName must not contain path separators (/, \\), path traversal (..), or null bytes',
  })
  fileName!: string;

  @ApiProperty({ example: 600000, description: 'File size in bytes (max 15MB)' })
  @IsNotEmpty()
  @IsNumber()
  @Min(1)
  @Max(15 * 1024 * 1024, { message: 'fileSize must not exceed 15MB (15728640 bytes)' })
  fileSize!: number;

  @ApiProperty({ example: 'application/pdf', enum: ALLOWED_REPORT_MIME_TYPES })
  @IsNotEmpty()
  @IsString()
  @IsIn(ALLOWED_REPORT_MIME_TYPES, { message: 'mimeType must be one of the permitted clinical report formats' })
  mimeType!: string;

  @ApiProperty({ example: 'https://cdn.hvapi.com/reports/2026/07/cbc_report_2026_v2.pdf' })
  @IsNotEmpty()
  @IsString()
  @IsUrl({ require_tld: false, require_protocol: true, protocols: ['http', 'https'] })
  storageUrl!: string;

  @ApiProperty({ example: 'reports/2026/07/cbc_report_2026_v2.pdf', required: false })
  @IsOptional()
  @IsString()
  @Matches(/^(?!.*(\.\.|\0|\\))[a-zA-Z0-9_./-]+$/, {
    message: 'storageKey must not contain path traversal sequences (.., \\, null bytes)',
  })
  storageKey?: string;
}

export class VerifyReportDto {
  @ApiProperty({ example: 'Verified by Lab Technician #402', required: false })
  @IsOptional()
  @IsString()
  notes?: string;
}

export class ReportQueryDto {
  @ApiProperty({ required: false })
  @IsOptional()
  @IsString()
  category?: string;

  @ApiProperty({ required: false, enum: ['SELF', 'FAMILY_MEMBER'] })
  @IsOptional()
  @IsString()
  recipientType?: string;

  @ApiProperty({ required: false })
  @IsOptional()
  @IsString()
  familyMemberId?: string;

  @ApiProperty({ required: false })
  @IsOptional()
  @IsString()
  q?: string;

  @ApiProperty({ required: false })
  @IsOptional()
  @IsString()
  format?: string;
}
