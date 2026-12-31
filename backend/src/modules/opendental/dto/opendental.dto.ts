import { IsArray, IsIn, IsOptional, IsString, MaxLength } from 'class-validator';
import { ApiPropertyOptional } from '@nestjs/swagger';

export class UpsertOpenDentalConfigDto {
  @ApiPropertyOptional({ description: 'Facility ID (required only when a Doctor switches among multiple active mapped facilities)' })
  @IsOptional()
  @IsString()
  facilityId?: string;

  @ApiPropertyOptional({ description: 'OpenDental API Base URL (defaults to https://api.opendental.com/api/v1)' })
  @IsOptional()
  @IsString()
  @MaxLength(300)
  baseUrl?: string;

  @ApiPropertyOptional({ description: 'OpenDental Developer API Key (omit when updating other fields to preserve existing saved key)' })
  @IsOptional()
  @IsString()
  @MaxLength(500)
  developerKey?: string;

  @ApiPropertyOptional({ description: 'OpenDental Customer API Key (omit when updating other fields to preserve existing saved key)' })
  @IsOptional()
  @IsString()
  @MaxLength(500)
  customerKey?: string;
}

export class TriggerOpenDentalSyncDto {
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  facilityId?: string;

  @ApiPropertyOptional({
    description: 'Subset of supported read-only resources to sync',
    example: ['PROVIDER', 'PATIENT', 'APPOINTMENT'],
  })
  @IsOptional()
  @IsArray()
  @IsIn(['PROVIDER', 'PATIENT', 'APPOINTMENT'], { each: true })
  resources?: Array<'PROVIDER' | 'PATIENT' | 'APPOINTMENT'>;
}
