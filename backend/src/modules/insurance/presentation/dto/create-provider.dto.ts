import { IsNotEmpty, IsString, IsOptional, IsNumber, IsBoolean, IsArray, ValidateNested, IsDateString, IsEnum, IsIn, Min } from 'class-validator';
import { Type, Transform } from 'class-transformer';
import { ApiProperty, PartialType } from '@nestjs/swagger';

export enum InsurancePolicyStatus {
  DRAFT = 'DRAFT',
  ACTIVE = 'ACTIVE',
  SUSPENDED = 'SUSPENDED',
  EXPIRED = 'EXPIRED',
  CANCELLED = 'CANCELLED',
  ARCHIVED = 'ARCHIVED',
}

export class CreateProviderDto {
  @ApiProperty({ example: 'State Life Health Insurance' })
  @IsNotEmpty()
  @IsString()
  name!: string;

  @ApiProperty({ example: 'SLIC-HEALTH', description: 'Unique provider code' })
  @IsNotEmpty()
  @IsString()
  code!: string;

  @ApiProperty({ example: 'support@statelife.com', required: false })
  @IsOptional()
  @IsString()
  contactEmail?: string;

  @ApiProperty({ example: '+92-51-111-111-222', required: false })
  @IsOptional()
  @IsString()
  contactPhone?: string;

  @ApiProperty({ example: 'Plot 14, Blue Area, Islamabad', required: false })
  @IsOptional()
  @IsString()
  address?: string;

  @ApiProperty({ example: 'PPO', enum: ['PPO', 'HMO', 'EPO', 'POS'], required: false })
  @IsOptional()
  @IsString()
  networkType?: string;
}

export class CreatePlanDto {
  @ApiProperty({ example: 'provider-uuid-1' })
  @IsNotEmpty()
  @IsString()
  providerId!: string;

  @ApiProperty({ example: 'Gold Comprehensive Health Plan' })
  @IsNotEmpty()
  @IsString()
  name!: string;

  @ApiProperty({ example: 'GOLD-360-COMP' })
  @IsNotEmpty()
  @IsString()
  planCode!: string;

  @ApiProperty({ example: 'COMPREHENSIVE', required: false })
  @IsOptional()
  @IsString()
  planType?: string;

  @ApiProperty({ example: 500, required: false })
  @IsOptional()
  @IsNumber()
  deductibleAmount?: number;

  @ApiProperty({ example: 25, required: false })
  @IsOptional()
  @IsNumber()
  copayAmount?: number;

  @ApiProperty({ example: 500000, required: false })
  @IsOptional()
  @IsNumber()
  maxCoverageLimit?: number;

  @ApiProperty({ example: true, required: false })
  @IsOptional()
  @IsBoolean()
  preAuthRequired?: boolean;

  @ApiProperty({ example: 30, required: false })
  @IsOptional()
  @IsNumber()
  waitingPeriodDays?: number;
}

export class CreateBeneficiaryDto {
  @ApiProperty({ example: 'Jane Doe' })
  @IsNotEmpty()
  @IsString()
  fullName!: string;

  @ApiProperty({ example: 'SPOUSE' })
  @IsNotEmpty()
  @IsString()
  relationship!: string;

  @ApiProperty({ example: '1992-08-20', required: false })
  @IsOptional()
  @IsDateString()
  dateOfBirth?: string;

  @ApiProperty({ example: false, required: false })
  @IsOptional()
  @IsBoolean()
  isPrimary?: boolean;
}

export class CreateFullPolicyDto {
  @ApiProperty({ example: 'State Life Health Insurance' })
  @IsNotEmpty()
  @IsString()
  providerName!: string;

  @ApiProperty({ example: 'provider-uuid-1', required: false })
  @IsOptional()
  @IsString()
  providerId?: string;

  @ApiProperty({ example: 'plan-uuid-1', required: false })
  @IsOptional()
  @IsString()
  planId?: string;

  @ApiProperty({ example: 'POL-9988776655' })
  @IsNotEmpty()
  @IsString()
  policyNumber!: string;

  @ApiProperty({ example: 'GRP-100200', required: false, nullable: true })
  @Transform(({ value }) => (value === '' ? undefined : value))
  @IsOptional()
  @IsString()
  groupNumber?: string | null;

  @ApiProperty({ example: 'John Doe', required: false, nullable: true })
  @Transform(({ value }) => (value === '' ? undefined : value))
  @IsOptional()
  @IsString()
  memberName?: string | null;

  @ApiProperty({ example: 'Health', enum: ['Health', 'Dental', 'Vision', 'Other'], required: false, nullable: true })
  @Transform(({ value }) => (value === '' ? undefined : value))
  @IsOptional()
  @IsIn(['Health', 'Dental', 'Vision', 'Other'])
  insuranceType?: string | null;

  @ApiProperty({ example: true, required: false, nullable: true })
  @Transform(({ value }) => {
    if (value === 'true') return true;
    if (value === 'false') return false;
    if (value === '' || value === undefined) return undefined;
    return value;
  })
  @IsOptional()
  @IsBoolean()
  isPrimary?: boolean | null;

  @ApiProperty({ example: 'attachment-uuid-1', required: false, nullable: true })
  @Transform(({ value }) => (value === '' ? undefined : value))
  @IsOptional()
  @IsString()
  attachmentId?: string | null;

  @ApiProperty({ example: '/api/v1/attachments/file/att-123-card.pdf', required: false, nullable: true })
  @Transform(({ value }) => (value === '' ? undefined : value))
  @IsOptional()
  @IsString()
  documentUrl?: string | null;

  @ApiProperty({ example: 'insurance_front.jpg', required: false, nullable: true })
  @Transform(({ value }) => (value === '' ? undefined : value))
  @IsOptional()
  @IsString()
  documentName?: string | null;

  @ApiProperty({ example: 'image/jpeg', required: false, nullable: true })
  @Transform(({ value }) => (value === '' ? undefined : value))
  @IsOptional()
  @IsString()
  documentMimeType?: string | null;

  @ApiProperty({ example: 'attachment-uuid-2', required: false, nullable: true })
  @Transform(({ value }) => (value === '' ? undefined : value))
  @IsOptional()
  @IsString()
  backAttachmentId?: string | null;

  @ApiProperty({ example: '/api/v1/attachments/file/att-124-back.jpg', required: false, nullable: true })
  @Transform(({ value }) => (value === '' ? undefined : value))
  @IsOptional()
  @IsString()
  backDocumentUrl?: string | null;

  @ApiProperty({ example: 'insurance_back.jpg', required: false, nullable: true })
  @Transform(({ value }) => (value === '' ? undefined : value))
  @IsOptional()
  @IsString()
  backDocumentName?: string | null;

  @ApiProperty({ example: 'image/jpeg', required: false, nullable: true })
  @Transform(({ value }) => (value === '' ? undefined : value))
  @IsOptional()
  @IsString()
  backDocumentMimeType?: string | null;

  @ApiProperty({ enum: InsurancePolicyStatus, example: 'ACTIVE', required: false })
  @Transform(({ value }) => (value === '' ? undefined : value))
  @IsOptional()
  @IsEnum(InsurancePolicyStatus)
  status?: InsurancePolicyStatus;

  @ApiProperty({ example: 'Inpatient & Outpatient 80/20 coverage up to $500,000', required: false, nullable: true })
  @IsOptional()
  @IsString()
  coverageDetails?: string | null;

  @ApiProperty({ example: '2026-01-01', required: false, nullable: true })
  @Transform(({ value }) => (value === '' ? undefined : value))
  @IsOptional()
  @IsDateString()
  startDate?: string | null;

  @ApiProperty({ example: '2026-12-31', required: false, nullable: true })
  @Transform(({ value }) => (value === '' ? undefined : value))
  @IsOptional()
  @IsDateString()
  expiryDate?: string | null;

  @ApiProperty({ example: 25, required: false })
  @IsOptional()
  @IsNumber()
  copayAmount?: number;

  @ApiProperty({ example: 500, required: false })
  @IsOptional()
  @IsNumber()
  deductibleAmount?: number;

  @ApiProperty({ example: 500000, required: false })
  @IsOptional()
  @IsNumber()
  maxLimit?: number;

  @ApiProperty({ example: true, required: false })
  @IsOptional()
  @IsBoolean()
  preAuthRequired?: boolean;

  @ApiProperty({ required: false, nullable: true })
  @IsOptional()
  @IsString()
  secondaryProvider?: string | null;

  @ApiProperty({ required: false, nullable: true })
  @IsOptional()
  @IsString()
  secondaryPolicyNumber?: string | null;

  @ApiProperty({ required: false, nullable: true })
  @IsOptional()
  @IsString()
  secondaryCoverage?: string | null;

  @ApiProperty({ type: [CreateBeneficiaryDto], required: false })
  @IsOptional()
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => CreateBeneficiaryDto)
  beneficiaries?: CreateBeneficiaryDto[];
}

export class UpdateInsurancePolicyDto extends PartialType(CreateFullPolicyDto) {}

export class PolicyActionDto {
  @ApiProperty({ example: 'Action requested by policy holder/admin', required: false })
  @IsOptional()
  @IsString()
  reason?: string;
}

export class CreateClaimDraftDto {
  @ApiProperty({ example: 'policy-uuid-1' })
  @IsNotEmpty()
  @IsString()
  policyId!: string;

  @ApiProperty({ example: 1250.50, description: 'Total claimed amount in USD' })
  @IsNotEmpty()
  @IsNumber()
  @Min(0)
  totalAmount!: number;

  @ApiProperty({ example: ['ICD10-E11.9', 'ICD10-I10'], type: [String], required: false })
  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  diagnosisCodes?: string[];

  @ApiProperty({ example: '2026-07-28', required: false })
  @IsOptional()
  @IsDateString()
  treatmentDate?: string;

  @ApiProperty({ example: 'Inpatient consultation and lab test reimbursement claim', required: false })
  @IsOptional()
  @IsString()
  notes?: string;

  @ApiProperty({ example: ['medical-record-uuid-1'], type: [String], required: false })
  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  attachedRecordIds?: string[];

  @ApiProperty({ example: ['report-uuid-1'], type: [String], required: false })
  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  attachedReportIds?: string[];
}
