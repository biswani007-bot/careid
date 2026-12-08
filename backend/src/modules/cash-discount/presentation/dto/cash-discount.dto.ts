import {
  IsEnum,
  IsNotEmpty,
  IsNumber,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  MaxLength,
  Min,
} from 'class-validator';
import { Type } from 'class-transformer';

export enum CashDiscountPaymentPreferenceDto {
  FULL_PAYMENT = 'FULL_PAYMENT',
  FINANCING = 'FINANCING',
}

export class CreateCashDiscountRequestDto {
  @IsUUID()
  facilityId!: string;

  @IsUUID()
  procedureId!: string;

  @IsUUID()
  doctorProfileId!: string;

  @IsEnum(CashDiscountPaymentPreferenceDto)
  paymentPreference!: CashDiscountPaymentPreferenceDto;

  @IsOptional()
  @IsString()
  @IsNotEmpty()
  financingPackageId?: string;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  @Max(100)
  requestedDiscountPercent?: number;

  @IsOptional()
  @IsString()
  @MaxLength(1000)
  patientNotes?: string;

  @IsOptional()
  @IsString()
  @MaxLength(128)
  idempotencyKey?: string;
}

export class ApproveCashDiscountRequestDto {
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  @Max(100)
  approvedDiscountPercent?: number;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  approvedDiscountAmount?: number;

  @IsOptional()
  @IsString()
  @MaxLength(1000)
  doctorNotes?: string;
}

export class RejectCashDiscountRequestDto {
  @IsString()
  @IsNotEmpty()
  @MaxLength(1000)
  rejectionReason!: string;

  @IsOptional()
  @IsString()
  @MaxLength(1000)
  doctorNotes?: string;
}

export class CounterOfferCashDiscountRequestDto {
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  @Max(100)
  counterOfferDiscountPercent?: number;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  counterOfferDiscountAmount?: number;

  @IsString()
  @IsNotEmpty()
  @MaxLength(1000)
  counterOfferNotes!: string;
}

export class SupervisorCashDiscountDecisionDto {
  @IsEnum(['APPROVE', 'REJECT'])
  decision!: 'APPROVE' | 'REJECT';

  @IsOptional()
  @IsString()
  @MaxLength(1000)
  supervisorNotes?: string;

  @IsOptional()
  @IsString()
  @MaxLength(1000)
  rejectionReason?: string;
}
