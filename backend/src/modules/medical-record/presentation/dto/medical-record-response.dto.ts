import { ApiProperty } from '@nestjs/swagger';
import { MedicalRecordAddendumResponseDto } from './addendum.dto';

export class MedicalAttachmentResponseDto {
  @ApiProperty() id!: string;
  @ApiProperty({ nullable: true }) medicalRecordId?: string;
  @ApiProperty() patientProfileId!: string;
  @ApiProperty({ nullable: true, required: false }) familyMemberId?: string | null;
  @ApiProperty({ nullable: true, required: false }) petId?: string | null;
  @ApiProperty({ required: false }) recipientType?: 'SELF' | 'FAMILY_MEMBER' | 'PET';
  @ApiProperty({ required: false }) clinicalSubjectName?: string;
  @ApiProperty() fileName!: string;
  @ApiProperty() originalName!: string;
  @ApiProperty() fileSize!: number;
  @ApiProperty() mimeType!: string;
  @ApiProperty() category!: string;
  @ApiProperty() storageKey!: string;
  @ApiProperty() storageUrl!: string;
  @ApiProperty({ nullable: true }) checksum?: string;
  @ApiProperty() version!: number;
  @ApiProperty() isDeleted!: boolean;
  @ApiProperty() virusScanStatus!: string;
  @ApiProperty({ nullable: true, required: false }) ocrJobId?: string;
  @ApiProperty({ nullable: true, required: false }) ocrStatus?: string;
  @ApiProperty({ nullable: true, required: false }) ocrText?: string;
  @ApiProperty({ nullable: true, required: false }) ocrConfidence?: number;
  @ApiProperty({ nullable: true, required: false }) ocrDocumentType?: string;
  @ApiProperty({ type: [Object], required: false }) ocrExtractedFields?: any[];
  @ApiProperty() createdAt!: string;
  @ApiProperty() updatedAt!: string;
}

export class AttachmentVersionResponseDto {
  @ApiProperty() id!: string;
  @ApiProperty() attachmentId!: string;
  @ApiProperty() version!: number;
  @ApiProperty() storageKey!: string;
  @ApiProperty() storageUrl!: string;
  @ApiProperty() fileSize!: number;
  @ApiProperty({ nullable: true }) createdById?: string;
  @ApiProperty() createdAt!: string;
}

export class MedicalRecordResponseDto {
  @ApiProperty() id!: string;
  @ApiProperty() patientProfileId!: string;
  @ApiProperty({ nullable: true, required: false }) familyMemberId?: string | null;
  @ApiProperty({ nullable: true, required: false }) petId?: string | null;
  @ApiProperty({ required: false }) recipientType?: 'SELF' | 'FAMILY_MEMBER' | 'PET';
  @ApiProperty({ required: false }) clinicalSubjectName?: string;
  @ApiProperty({ nullable: true, required: false }) clinicalSubjectRelationship?: string | null;
  @ApiProperty({ required: false }) sourceType?: string;
  @ApiProperty({ required: false }) isVerified?: boolean;
  @ApiProperty({ required: false }) verificationStatus?: string;
  @ApiProperty({ required: false }) isAmbiguousOwnership?: boolean;
  @ApiProperty({ required: false }) ownershipStatus?: string;
  @ApiProperty() title!: string;
  @ApiProperty({ nullable: true }) chiefComplaint?: string;
  @ApiProperty({ nullable: true }) clinicalNotes?: string;
  @ApiProperty({ nullable: true }) treatmentPlan?: string;
  @ApiProperty({ nullable: true }) followUpInstructions?: string;
  @ApiProperty({
    example: 'GENERAL_MEDICAL',
    enum: ['GENERAL_MEDICAL', 'DENTAL', 'VISION', 'PET', 'CLINICAL_NOTE', 'CLINICAL_REPORT', 'LAB_REPORT', 'IMAGING_RECORD'],
    required: false,
  })
  category?: string;
  @ApiProperty({ nullable: true, required: false }) subCategory?: string;
  @ApiProperty() status!: string;
  @ApiProperty() isDeleted!: boolean;
  @ApiProperty({ nullable: true }) deletedAt?: string;
  @ApiProperty({ type: [Object], required: false }) encounters?: any[];
  @ApiProperty({ type: [Object], required: false }) diagnoses?: any[];
  @ApiProperty({ type: [Object], required: false }) vitalSigns?: any[];
  @ApiProperty({ type: [Object], required: false }) procedures?: any[];
  @ApiProperty({ type: [MedicalAttachmentResponseDto], required: false }) attachments?: MedicalAttachmentResponseDto[];
  @ApiProperty({ nullable: true, required: false }) ocrJobId?: string;
  @ApiProperty({ nullable: true, required: false }) ocrStatus?: string;
  @ApiProperty({ nullable: true, required: false }) ocrText?: string;
  @ApiProperty({ nullable: true, required: false }) ocrConfidence?: number;
  @ApiProperty({ nullable: true, required: false }) ocrDocumentType?: string;
  @ApiProperty({ type: [Object], required: false }) ocrExtractedFields?: any[];
  @ApiProperty({ type: [MedicalRecordAddendumResponseDto], required: false }) addenda?: MedicalRecordAddendumResponseDto[];
  @ApiProperty({ example: false, required: false }) isFavorite?: boolean;
  @ApiProperty() createdAt!: string;
  @ApiProperty() updatedAt!: string;
}

export class MedicalTimelineItemDto {
  @ApiProperty() id!: string;
  @ApiProperty({ example: 'MEDICAL_RECORD' }) eventType!: string;
  @ApiProperty() title!: string;
  @ApiProperty({ nullable: true }) status?: string;
  @ApiProperty({ nullable: true }) category?: string;
  @ApiProperty() date!: string;
  @ApiProperty({ type: Object }) details!: any;
}
