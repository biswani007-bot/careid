import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsBoolean,
  IsIn,
  IsInt,
  IsNotEmpty,
  IsNumber,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  MaxLength,
  Min,
  MinLength,
} from 'class-validator';

export const ALLOWED_CONSULTATION_TYPES = [
  'IN_PERSON',
  'VIDEO',
  'AUDIO',
  'FOLLOW_UP',
  'HOME_VISIT',
  'PROCEDURE_CONSULT',
] as const;

export type ConsultationTypeValue = (typeof ALLOWED_CONSULTATION_TYPES)[number];

export class CreateConsultationServiceDto {
  @ApiProperty({ example: 'Comprehensive Cardiology Consultation' })
  @IsString()
  @IsNotEmpty()
  @MaxLength(150)
  name!: string;

  @ApiProperty({ enum: ALLOWED_CONSULTATION_TYPES, example: 'IN_PERSON' })
  @IsString()
  @IsIn(ALLOWED_CONSULTATION_TYPES)
  consultationType!: ConsultationTypeValue;

  @ApiProperty({ example: 30, minimum: 5, maximum: 240 })
  @IsInt()
  @Min(5)
  @Max(240)
  durationMinutes!: number;

  @ApiProperty({ example: 120.0, minimum: 0 })
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  price!: number;

  @ApiPropertyOptional({ example: 'USD', default: 'USD' })
  @IsOptional()
  @IsString()
  @MinLength(3)
  @MaxLength(10)
  currency?: string;

  @ApiPropertyOptional({ description: 'Optional facility UUID where service is offered' })
  @IsOptional()
  @IsUUID()
  facilityId?: string;

  @ApiPropertyOptional({ example: 'Full clinical exam, vitals, and ECG review.' })
  @IsOptional()
  @IsString()
  @MaxLength(1000)
  description?: string;

  @ApiPropertyOptional({ example: 'Please bring prior lab reports and fast for 8 hours.' })
  @IsOptional()
  @IsString()
  @MaxLength(1000)
  preparationInstructions?: string;

  @ApiPropertyOptional({ default: true })
  @IsOptional()
  @IsBoolean()
  isActive?: boolean;
}

export class UpdateConsultationServiceDto {
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @IsNotEmpty()
  @MaxLength(150)
  name?: string;

  @ApiPropertyOptional({ enum: ALLOWED_CONSULTATION_TYPES })
  @IsOptional()
  @IsString()
  @IsIn(ALLOWED_CONSULTATION_TYPES)
  consultationType?: ConsultationTypeValue;

  @ApiPropertyOptional({ minimum: 5, maximum: 240 })
  @IsOptional()
  @IsInt()
  @Min(5)
  @Max(240)
  durationMinutes?: number;

  @ApiPropertyOptional({ minimum: 0 })
  @IsOptional()
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  price?: number;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @MinLength(3)
  @MaxLength(10)
  currency?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  facilityId?: string | null;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @MaxLength(1000)
  description?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @MaxLength(1000)
  preparationInstructions?: string | null;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  isActive?: boolean;
}

export class ToggleConsultationServiceStatusDto {
  @ApiProperty({ example: true })
  @IsBoolean()
  isActive!: boolean;
}

export class ConsultationServiceResponseDto {
  @ApiProperty() id!: string;
  @ApiProperty() doctorProfileId!: string;
  @ApiPropertyOptional({ nullable: true }) facilityId?: string;
  @ApiPropertyOptional({ nullable: true }) facilityName?: string;
  @ApiProperty() name!: string;
  @ApiProperty() consultationType!: string;
  @ApiProperty() durationMinutes!: number;
  @ApiProperty({ example: 120.0 }) price!: number;
  @ApiProperty({ example: 'USD' }) currency!: string;
  @ApiProperty({ example: 'HUMAN_HEALTHCARE' }) practiceType!: string;
  @ApiPropertyOptional({ nullable: true }) description?: string;
  @ApiPropertyOptional({ nullable: true }) preparationInstructions?: string;
  @ApiProperty() isActive!: boolean;
  @ApiProperty() createdAt!: string;
  @ApiProperty() updatedAt!: string;
}
