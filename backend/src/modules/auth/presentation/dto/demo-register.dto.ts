import { IsIn, IsNotEmpty, IsOptional, IsString, Matches, MaxLength } from 'class-validator';
import { ApiProperty } from '@nestjs/swagger';

export class DemoRegisterDto {
  @ApiProperty({
    example: '+919876543210',
    description: 'Any valid E.164 phone number used strictly as an isolated demo identifier',
  })
  @IsNotEmpty({ message: 'Phone number is required' })
  @IsString()
  @Matches(/^\+[1-9]\d{6,14}$/, {
    message: 'Phone number must follow E.164 format (e.g. +919876543210)',
  })
  phone!: string;

  @ApiProperty({ example: 'PATIENT', enum: ['PATIENT', 'DOCTOR'], required: false })
  @IsOptional()
  @IsString()
  @IsIn(['PATIENT', 'DOCTOR'])
  role?: 'PATIENT' | 'DOCTOR';

  @ApiProperty({ example: 'Demo Patient', required: false })
  @IsOptional()
  @IsString()
  @MaxLength(120)
  fullName?: string;

  @ApiProperty({ example: 'General Medicine', required: false })
  @IsOptional()
  @IsString()
  @MaxLength(120)
  specialty?: string;

  @ApiProperty({ example: 'DEMO-MED-001', required: false })
  @IsOptional()
  @IsString()
  @MaxLength(64)
  licenseNumber?: string;
}

export class DemoRegisterResponseDto {
  @ApiProperty({ example: 'demo:+919876543210' })
  demoIdentifier!: string;

  @ApiProperty({ example: '+919876543210' })
  phone!: string;

  @ApiProperty({ example: 'PATIENT' })
  role!: string;

  @ApiProperty({ example: 'Demo account registered. Request OTP and verify with the demo OTP.' })
  message!: string;
}
