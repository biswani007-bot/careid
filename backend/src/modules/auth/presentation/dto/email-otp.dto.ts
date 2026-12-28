import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsEmail, IsIn, IsNotEmpty, IsOptional, IsString, IsUUID, Matches } from 'class-validator';

export class RequestEmailOtpDto {
  @ApiProperty({ example: 'patient@example.com' })
  @IsEmail()
  email!: string;

  @ApiProperty({ enum: ['SIGNUP', 'LOGIN', 'DOCTOR_LOGIN', 'FACILITY_ADMIN_LOGIN'], default: 'LOGIN' })
  @IsIn(['SIGNUP', 'LOGIN', 'DOCTOR_LOGIN', 'FACILITY_ADMIN_LOGIN'])
  purpose!: 'SIGNUP' | 'LOGIN' | 'DOCTOR_LOGIN' | 'FACILITY_ADMIN_LOGIN';

  @ApiPropertyOptional({ example: '+16505550101' })
  @IsOptional()
  @IsString()
  phone?: string;

  @ApiPropertyOptional({ example: 'PATIENT' })
  @IsOptional()
  @IsString()
  role?: string;
}

export class RequestEmailOtpResponseDto {
  @ApiProperty({ example: '550e8400-e29b-41d4-a716-446655440000' })
  challengeId!: string;

  @ApiProperty({ example: 'If eligible, a 6-digit verification code has been sent to the email address.' })
  message!: string;
}

export class VerifyEmailOtpDto {
  @ApiProperty({ example: '550e8400-e29b-41d4-a716-446655440000' })
  @IsUUID()
  challengeId!: string;

  @ApiProperty({ example: '482910' })
  @IsString()
  @Matches(/^\d{6}$/, { message: 'OTP must be a 6-digit numeric code' })
  otpCode!: string;

  @ApiProperty({ example: 'patient@example.com' })
  @IsEmail()
  email!: string;

  @ApiProperty({ enum: ['SIGNUP', 'LOGIN', 'DOCTOR_LOGIN', 'FACILITY_ADMIN_LOGIN'] })
  @IsIn(['SIGNUP', 'LOGIN', 'DOCTOR_LOGIN', 'FACILITY_ADMIN_LOGIN'])
  purpose!: 'SIGNUP' | 'LOGIN' | 'DOCTOR_LOGIN' | 'FACILITY_ADMIN_LOGIN';

  @ApiPropertyOptional({ example: 'PATIENT' })
  @IsOptional()
  @IsString()
  role?: string;
}

export class ResendEmailOtpDto {
  @ApiProperty({ example: '550e8400-e29b-41d4-a716-446655440000' })
  @IsUUID()
  challengeId!: string;

  @ApiProperty({ enum: ['SIGNUP', 'LOGIN', 'DOCTOR_LOGIN', 'FACILITY_ADMIN_LOGIN'] })
  @IsIn(['SIGNUP', 'LOGIN', 'DOCTOR_LOGIN', 'FACILITY_ADMIN_LOGIN'])
  purpose!: 'SIGNUP' | 'LOGIN' | 'DOCTOR_LOGIN' | 'FACILITY_ADMIN_LOGIN';

  @ApiPropertyOptional({ example: 'patient@example.com' })
  @IsOptional()
  @IsEmail()
  email?: string;
}
