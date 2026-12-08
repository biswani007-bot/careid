import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsNotEmpty, IsOptional, IsString, IsNumber, Min, IsBoolean, IsUUID } from 'class-validator';
import { Type } from 'class-transformer';

export class FinancingOptionResponseDto {
  @ApiProperty() id!: string;
  @ApiProperty() partnerName!: string;
  @ApiProperty() name!: string;
  @ApiProperty() description!: string;
  @ApiProperty() minAmount!: number;
  @ApiProperty() maxAmount!: number;
  @ApiProperty({ type: [Number] }) tenureMonths!: number[];
  @ApiProperty() interestRate!: number;
  @ApiProperty() processingFee!: number;
  @ApiProperty({ type: [String] }) features!: string[];
  @ApiPropertyOptional() isDemonstrationCatalog?: boolean;
  @ApiPropertyOptional() disclaimer?: string;
}

export class ApplyFinancingDto {
  @ApiProperty({ example: 'opt-zerocost-care' })
  @IsNotEmpty()
  @IsString()
  optionId!: string;

  @ApiProperty({ example: 'fac-1001', required: false })
  @IsOptional()
  @IsString()
  facilityId?: string;

  @ApiProperty({ example: 'Orthopedic Knee Replacement Surgery', required: false })
  @IsOptional()
  @IsString()
  treatmentName?: string;

  @ApiPropertyOptional({ example: 'a689df60-58c1-4213-bbd6-5421f9cc49ef' })
  @IsOptional()
  @IsUUID()
  treatmentOfferId?: string;

  @ApiPropertyOptional({ example: 'b689df60-58c1-4213-bbd6-5421f9cc49ef' })
  @IsOptional()
  @IsUUID()
  financingOfferId?: string;

  @ApiProperty({ example: 50000 })
  @IsNotEmpty()
  @Type(() => Number)
  @IsNumber()
  @Min(1)
  requestedAmount!: number;

  @ApiProperty({ example: 6, description: 'Tenure in months' })
  @IsNotEmpty()
  @Type(() => Number)
  @IsNumber()
  @Min(1)
  tenureMonths!: number;

  @ApiProperty({ example: 65000, required: false })
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  monthlyIncome?: number;

  @ApiProperty({ example: 'SALARIED', required: false, enum: ['SALARIED', 'SELF_EMPLOYED', 'BUSINESS', 'OTHER'] })
  @IsOptional()
  @IsString()
  employmentType?: string;

  @ApiProperty({ example: 'ABCDE1234F', required: false })
  @IsOptional()
  @IsString()
  panOrNationalId?: string;

  @ApiProperty({ example: 'Planned surgery next month', required: false })
  @IsOptional()
  @IsString()
  notes?: string;
}

export class UpdateApplicationStatusDto {
  @ApiProperty({ enum: ['PENDING', 'UNDER_REVIEW', 'APPROVED', 'REJECTED', 'DISBURSED'] })
  @IsNotEmpty()
  @IsString()
  status!: string;

  @ApiProperty({ required: false })
  @IsOptional()
  @IsString()
  notes?: string;
}

export class AcceptFinancingOfferDto {
  @ApiPropertyOptional({
    description: 'Patient acceptance notes or special instructions for underwriting',
    example: 'Patient accepts verified partner financing terms. Initiate credit underwriting review.',
  })
  @IsOptional()
  @IsString()
  notes?: string;

  @ApiPropertyOptional({
    description: 'Patient consent confirmation for credit underwriting',
    example: true,
  })
  @IsOptional()
  @IsBoolean()
  signatureConsent?: boolean;
}

export class RejectFinancingOfferDto {
  @ApiPropertyOptional({
    description: 'Patient decline rationale for financing assistance',
    example: 'Patient declined financing assistance; choosing self-pay.',
  })
  @IsOptional()
  @IsString()
  reason?: string;

  @ApiPropertyOptional({
    description: 'Alias for reason',
    example: 'Patient declined financing assistance; choosing self-pay.',
  })
  @IsOptional()
  @IsString()
  declineReason?: string;
}

export class FinancingApplicationResponseDto {
  @ApiProperty() id!: string;
  @ApiProperty() applicationNumber!: string;
  @ApiProperty() userId!: string;
  @ApiProperty() optionId!: string;
  @ApiProperty() partnerName!: string;
  @ApiProperty({ nullable: true }) treatmentName?: string;
  @ApiPropertyOptional({ nullable: true }) treatmentOfferId?: string | null;
  @ApiPropertyOptional({ nullable: true }) offerNumber?: string | null;
  @ApiPropertyOptional({ nullable: true }) financingOfferId?: string | null;
  @ApiPropertyOptional({ nullable: true }) facilityId?: string | null;
  @ApiPropertyOptional({ nullable: true }) facilityName?: string | null;
  @ApiPropertyOptional({ nullable: true }) patientName?: string | null;
  @ApiProperty() requestedAmount!: number;
  @ApiProperty() tenureMonths!: number;
  @ApiProperty() monthlyEstimatedEmi!: number;
  @ApiProperty() status!: string;
  @ApiProperty({ nullable: true }) adminNotes?: string;
  @ApiProperty() createdAt!: string;
  @ApiProperty() updatedAt!: string;
  @ApiPropertyOptional() isDemonstrationStorage?: boolean;
  @ApiPropertyOptional() storageNotice?: string;
}

export class CalculateFinancingPlanDto {
  @ApiProperty({ example: '99213' })
  @IsNotEmpty()
  @IsString()
  procedureCode!: string;

  @ApiProperty({ example: 'a689df60-58c1-4213-bbd6-5421f9cc49ef' })
  @IsNotEmpty()
  @IsString()
  facilityId!: string;

  @ApiProperty({ example: 'pkg-uuid' })
  @IsNotEmpty()
  @IsString()
  packageId!: string;

  @ApiProperty({ example: 12 })
  @IsNotEmpty()
  @Type(() => Number)
  @IsNumber()
  @Min(1)
  tenureMonths!: number;

  @ApiPropertyOptional({ example: 'offer-uuid' })
  @IsOptional()
  @IsString()
  offerId?: string;
}

export class AcceptFinancingAgreementDto extends CalculateFinancingPlanDto {
  @ApiProperty({ example: 'fin-accept-1733512345-abc' })
  @IsNotEmpty()
  @IsString()
  idempotencyKey!: string;

  @ApiProperty({ example: true })
  @IsBoolean()
  patientConfirmed!: boolean;
}

