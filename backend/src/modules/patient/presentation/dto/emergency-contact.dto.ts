import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsNotEmpty, IsOptional, IsString, MaxLength } from 'class-validator';

export class CreateEmergencyContactDto {
  @ApiProperty({ example: 'John Doe', description: 'Emergency contact full name' })
  @IsString()
  @IsNotEmpty()
  @MaxLength(120)
  name!: string;

  @ApiProperty({ example: '+16505550199', description: 'Emergency contact phone number (E.164 or standard format)' })
  @IsString()
  @IsNotEmpty()
  @MaxLength(32)
  phone!: string;

  @ApiProperty({ example: 'Spouse', description: 'Relationship to the patient' })
  @IsString()
  @IsNotEmpty()
  @MaxLength(60)
  relationship!: string;

  @ApiPropertyOptional({ example: true, description: 'Whether this contact should be marked as primary ICE' })
  @IsOptional()
  @IsBoolean()
  isPrimary?: boolean;
}

export class UpdateEmergencyContactDto {
  @ApiPropertyOptional({ example: 'Jane Doe', description: 'Emergency contact full name' })
  @IsOptional()
  @IsString()
  @IsNotEmpty()
  @MaxLength(120)
  name?: string;

  @ApiPropertyOptional({ example: '+16505550198', description: 'Emergency contact phone number (E.164 or standard format)' })
  @IsOptional()
  @IsString()
  @IsNotEmpty()
  @MaxLength(32)
  phone?: string;

  @ApiPropertyOptional({ example: 'Parent', description: 'Relationship to the patient' })
  @IsOptional()
  @IsString()
  @IsNotEmpty()
  @MaxLength(60)
  relationship?: string;

  @ApiPropertyOptional({ example: true, description: 'Whether this contact should be marked as primary ICE' })
  @IsOptional()
  @IsBoolean()
  isPrimary?: boolean;
}

export class EmergencyContactResponseDto {
  @ApiProperty()
  id!: string;

  @ApiProperty()
  name!: string;

  @ApiProperty()
  phone!: string;

  @ApiProperty()
  relationship!: string;

  @ApiProperty()
  isPrimary!: boolean;

  @ApiProperty()
  createdAt!: string;

  @ApiProperty()
  updatedAt!: string;
}
