import { IsOptional, IsString, IsBoolean, IsEnum, IsNotEmpty, IsDateString } from 'class-validator';
import { ApiProperty } from '@nestjs/swagger';
import { FamilyRelationshipType } from './invitation.dto';

export enum FamilyMemberStatus {
  ACTIVE = 'ACTIVE',
  INACTIVE = 'INACTIVE',
  ARCHIVED = 'ARCHIVED',
}

export class CreateFamilyMemberDto {
  @ApiProperty({ example: 'Maya Thompson', description: 'Full name of family member' })
  @IsNotEmpty()
  @IsString()
  fullName!: string;

  @ApiProperty({ example: '+16505550005', description: 'Contact phone number' })
  @IsNotEmpty()
  @IsString()
  phone!: string;

  @ApiProperty({ example: 'Sister', description: 'Human-readable relationship label' })
  @IsNotEmpty()
  @IsString()
  relationship!: string;

  @ApiProperty({ enum: FamilyRelationshipType, example: 'SIBLING', required: false })
  @IsOptional()
  @IsEnum(FamilyRelationshipType)
  relationshipType?: FamilyRelationshipType;

  @ApiProperty({ example: false, required: false })
  @IsOptional()
  @IsBoolean()
  isPrimary?: boolean;

  @ApiProperty({ example: false, required: false })
  @IsOptional()
  @IsBoolean()
  isGuardian?: boolean;

  @ApiProperty({ example: false, required: false })
  @IsOptional()
  @IsBoolean()
  isDependent?: boolean;

  @ApiProperty({ example: false, required: false })
  @IsOptional()
  @IsBoolean()
  isCaregiver?: boolean;

  @ApiProperty({ example: '1956-05-12', description: 'Optional date of birth (YYYY-MM-DD)', required: false })
  @IsOptional()
  @IsDateString()
  dateOfBirth?: string;

  @ApiProperty({ example: 'Supporting Doc: birth_cert.pdf', required: false })
  @IsOptional()
  @IsString()
  notes?: string;
}

export class UpdateFamilyMemberDto {
  @ApiProperty({ example: 'Jane Doe', required: false })
  @IsOptional()
  @IsString()
  fullName?: string;

  @ApiProperty({ example: 'Spouse', required: false })
  @IsOptional()
  @IsString()
  relationship?: string;

  @ApiProperty({ enum: FamilyRelationshipType, required: false })
  @IsOptional()
  @IsEnum(FamilyRelationshipType)
  relationshipType?: FamilyRelationshipType;

  @ApiProperty({ example: '+923001234567', required: false })
  @IsOptional()
  @IsString()
  phone?: string;

  @ApiProperty({ enum: FamilyMemberStatus, required: false })
  @IsOptional()
  @IsEnum(FamilyMemberStatus)
  status?: FamilyMemberStatus;

  @ApiProperty({ example: true, required: false })
  @IsOptional()
  @IsBoolean()
  isPrimary?: boolean;

  @ApiProperty({ example: '1956-05-12', description: 'Optional date of birth (YYYY-MM-DD)', required: false })
  @IsOptional()
  @IsDateString()
  dateOfBirth?: string;

  @ApiProperty({ example: 'Clinical notes', required: false })
  @IsOptional()
  @IsString()
  notes?: string;
}

export class FamilyMemberResponseDto {
  @ApiProperty({ type: String, nullable: true }) photoUrl?: string | null;
  @ApiProperty() id!: string;
  @ApiProperty() fullName!: string;
  @ApiProperty() relationship!: string;
  @ApiProperty() relationshipType!: string;
  @ApiProperty() phone!: string;
  @ApiProperty() status!: string;
  @ApiProperty() isPrimary!: boolean;
  @ApiProperty() isGuardian!: boolean;
  @ApiProperty() isDependent!: boolean;
  @ApiProperty() isCaregiver!: boolean;
  @ApiProperty() verificationStatus!: string;
  @ApiProperty({ type: String, nullable: true }) dateOfBirth?: string | null;
  @ApiProperty({ nullable: true }) notes?: string;
  @ApiProperty() createdAt!: string;
  @ApiProperty() updatedAt!: string;
}
