import {
  IsArray,
  IsNumber,
  IsOptional,
  IsString,
  Max,
  Min,
  ValidateNested,
} from 'class-validator';
import { Type } from 'class-transformer';
import { ApiProperty } from '@nestjs/swagger';

export class PatientMedicationItemDto {
  @ApiProperty({ example: 'Atorvastatin 20mg' })
  @IsString()
  name!: string;

  @ApiProperty({ example: '20mg', required: false })
  @IsOptional()
  @IsString()
  strength?: string;

  @ApiProperty({ example: '1 tablet', required: false })
  @IsOptional()
  @IsString()
  dosage?: string;

  @ApiProperty({ example: 'daily', required: false })
  @IsOptional()
  @IsString()
  frequency?: string;

  @ApiProperty({ example: 'Evening', required: false })
  @IsOptional()
  @IsString()
  timing?: string;

  @ApiProperty({ example: '1 tablet • daily • Evening', required: false })
  @IsOptional()
  @IsString()
  schedule?: string;
}

export class PatientSurgeryItemDto {
  @ApiProperty({ example: 'Appendectomy (2018)' })
  @IsString()
  name!: string;

  @ApiProperty({ example: '2018', required: false })
  @IsOptional()
  @IsString()
  year?: string;

  @ApiProperty({ example: 'March', required: false })
  @IsOptional()
  @IsString()
  month?: string;

  @ApiProperty({ required: false })
  @IsOptional()
  @IsString()
  notes?: string;
}

export class UpdateMedicalSummaryDto {
  @ApiProperty({ example: 'O+', required: false })
  @IsOptional()
  @IsString()
  bloodGroup?: string;

  @ApiProperty({ example: ['Penicillin', 'Nuts'], type: [String], required: false })
  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  knownAllergies?: string[];

  @ApiProperty({ example: ['Diabetes Type 2', 'Hypertension'], type: [String], required: false })
  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  chronicConditions?: string[];

  @ApiProperty({ example: ['Visual Impairment'], type: [String], required: false })
  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  disabilities?: string[];

  @ApiProperty({ example: 175, required: false })
  @IsOptional()
  @IsNumber()
  @Min(30)
  @Max(280)
  heightCm?: number;

  @ApiProperty({ example: 70, required: false })
  @IsOptional()
  @IsNumber()
  @Min(1)
  @Max(500)
  weightKg?: number;

  @ApiProperty({ type: [PatientMedicationItemDto], required: false })
  @IsOptional()
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => PatientMedicationItemDto)
  currentMedications?: PatientMedicationItemDto[];

  @ApiProperty({ type: [PatientSurgeryItemDto], required: false })
  @IsOptional()
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => PatientSurgeryItemDto)
  previousSurgeries?: PatientSurgeryItemDto[];

  @ApiProperty({ example: ['Diabetes'], type: [String], required: false })
  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  familyHealthHistory?: string[];
}
