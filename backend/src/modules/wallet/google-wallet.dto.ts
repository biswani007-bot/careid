import { IsIn, IsOptional, IsString, IsUUID } from 'class-validator';

export class CreateGoogleWalletSaveLinkDto {
  @IsOptional()
  @IsString()
  familyMemberId?: string;

  @IsOptional()
  @IsString()
  @IsIn(['SELF', 'FAMILY_MEMBER'])
  recipientType?: 'SELF' | 'FAMILY_MEMBER';
}

export class CreateAppointmentWalletPassDto {
  @IsUUID()
  appointmentId!: string;
}

export interface GoogleWalletSaveLinkResponse {
  success: boolean;
  walletProvider: 'GOOGLE';
  environment: 'TEST' | 'PRODUCTION';
  saveUrl: string;
  passObjectId: string;
  classId: string;
  objectId: string;
  issuerId: string;
  subjectType: 'SELF' | 'FAMILY_MEMBER' | 'PET';
  walletApiVerified: boolean;
  blocker?: string;
}
