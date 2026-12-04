import { IsOptional, IsString, IsDateString, IsBoolean } from 'class-validator';
import { Transform } from 'class-transformer';
import { ApiPropertyOptional } from '@nestjs/swagger';
import { PaginationQueryDto } from '@common/dto/pagination.dto';

export class DoctorPatientRecordsQueryDto extends PaginationQueryDto {
  @ApiPropertyOptional({ description: 'Filter by record status (FINAL, DRAFT, ARCHIVED, AMENDED)' })
  @IsOptional()
  @IsString()
  status?: string;

  @ApiPropertyOptional({
    description:
      'Filter by record category (ALL, GENERAL_MEDICAL, MEDICAL, DENTAL, VISION, PET, CLINICAL_NOTE, LAB_REPORT, LAB_RESULT)',
  })
  @IsOptional()
  @IsString()
  category?: string;

  @ApiPropertyOptional({ description: 'Filter by record created on or after ISO timestamp' })
  @IsOptional()
  @IsDateString()
  startDate?: string;

  @ApiPropertyOptional({ description: 'Filter by record created on or before ISO timestamp' })
  @IsOptional()
  @IsDateString()
  endDate?: string;

  @ApiPropertyOptional({ description: 'Include archived records (default: false)' })
  @IsOptional()
  @Transform(({ value }) => value === 'true' || value === true)
  @IsBoolean()
  includeArchived?: boolean = false;

  @ApiPropertyOptional({ description: 'Clinical subject scope (SELF or FAMILY_MEMBER)' })
  @IsOptional()
  @IsString()
  recipientType?: string;

  @ApiPropertyOptional({ description: 'Target family member UUID (or SELF)' })
  @IsOptional()
  @IsString()
  familyMemberId?: string;
}

