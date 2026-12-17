import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsNotEmpty,
  IsString,
  IsOptional,
  IsNumber,
  IsArray,
  ValidateNested,
  Min,
  IsBoolean,
  IsInt,
  IsIn,
  IsUUID,
  Matches,
  ArrayMinSize,
} from 'class-validator';
import { Type } from 'class-transformer';

export class CreatePrescriptionItemDto {
  @ApiProperty({ description: 'Generic or brand drug name (e.g. Amoxicillin, Lisinopril, Metformin)' })
  @IsNotEmpty()
  @IsString()
  drugName!: string;

  @ApiProperty({ description: 'Strength and unit (e.g. 500mg, 10mg/mL)' })
  @IsNotEmpty()
  @IsString()
  dosage!: string;

  @ApiProperty({ description: 'Pharmaceutical dosage form (Tablet, Capsule, Oral Suspension, Topical Cream, Inhaler)' })
  @IsNotEmpty()
  @IsString()
  form!: string;

  @ApiPropertyOptional({ description: 'Route of administration (ORAL, IV, IM, TOPICAL, OPHTHALMIC, INHALATION)', default: 'ORAL' })
  @IsOptional()
  @IsString()
  route?: string;

  @ApiProperty({ description: 'Dosing frequency (Once daily, Twice daily (BID), Three times daily (TID), PRN as needed)' })
  @IsNotEmpty()
  @IsString()
  frequency!: string;

  @ApiProperty({ description: 'Treatment duration in days' })
  @IsNumber()
  @Min(1)
  durationDays!: number;

  @ApiPropertyOptional({ description: 'Special administration instructions (e.g. "Take after food with full glass of water")' })
  @IsOptional()
  @IsString()
  instructions?: string;
}

export class CreatePrescriptionMedicationAliasDto {
  @ApiProperty({ example: 'Amoxicillin' })
  @IsNotEmpty()
  @IsString()
  name!: string;

  @ApiProperty({ example: '500mg' })
  @IsNotEmpty()
  @IsString()
  dosage!: string;

  @ApiPropertyOptional({ example: 'Tablet' })
  @IsOptional()
  @IsString()
  form?: string;

  @ApiPropertyOptional({ example: 'ORAL' })
  @IsOptional()
  @IsString()
  route?: string;

  @ApiProperty({ example: 'Twice daily (BID)' })
  @IsNotEmpty()
  @IsString()
  frequency!: string;

  @ApiPropertyOptional({ example: '7 days' })
  @IsOptional()
  @IsString()
  duration?: string;

  @ApiPropertyOptional({ example: 7 })
  @IsOptional()
  @IsNumber()
  durationDays?: number;

  @ApiPropertyOptional({ example: 'Take after meals' })
  @IsOptional()
  @IsString()
  instructions?: string;
}

export class CreatePrescriptionDto {
  @ApiPropertyOptional({ description: 'Prescription title (Doctor Web/App alias)' })
  @IsOptional()
  @IsString()
  title?: string;

  @ApiPropertyOptional({ description: 'Clinical description or summary' })
  @IsOptional()
  @IsString()
  description?: string;

  @ApiPropertyOptional({ description: 'Clinical diagnosis text' })
  @IsOptional()
  @IsString()
  diagnosis?: string;

  @ApiPropertyOptional({ description: 'Associated ICD-10 or clinical diagnosis code' })
  @IsOptional()
  @IsString()
  diagnosisCode?: string;

  @ApiPropertyOptional({ description: 'Prescribing facility name' })
  @IsOptional()
  @IsString()
  facilityName?: string;

  @ApiPropertyOptional({ description: 'Report/prescription date ISO string' })
  @IsOptional()
  @IsString()
  reportDate?: string;

  @ApiPropertyOptional({ description: 'General clinical prescriber notes' })
  @IsOptional()
  @IsString()
  notes?: string;

  @ApiPropertyOptional({ description: 'Chief complaint recorded during consultation' })
  @IsOptional()
  @IsString()
  chiefComplaint?: string;

  @ApiPropertyOptional({ description: 'Patient symptoms recorded during consultation' })
  @IsOptional()
  @IsString()
  symptoms?: string;

  @ApiPropertyOptional({ description: 'Optional additional/secondary clinical diagnosis' })
  @IsOptional()
  @IsString()
  additionalDiagnosis?: string;

  @ApiPropertyOptional({ description: 'Clinical findings / examination notes' })
  @IsOptional()
  @IsString()
  clinicalFindings?: string;

  @ApiPropertyOptional({ description: 'General medical advice (hydration, rest, lifestyle)' })
  @IsOptional()
  @IsString()
  medicalAdvice?: string;

  @ApiPropertyOptional({ description: 'Follow-up instructions for patient' })
  @IsOptional()
  @IsString()
  followUpInstructions?: string;

  @ApiPropertyOptional({ description: 'Additional clinical remarks' })
  @IsOptional()
  @IsString()
  clinicalRemarks?: string;

  @ApiPropertyOptional({ enum: ['ASSESSED_NONE', 'ASSESSED_PRESENT', 'UNKNOWN'], description: 'Consultation allergy assessment state' })
  @IsOptional()
  @IsIn(['ASSESSED_NONE', 'ASSESSED_PRESENT', 'UNKNOWN'])
  allergyStatus?: 'ASSESSED_NONE' | 'ASSESSED_PRESENT' | 'UNKNOWN';

  @ApiPropertyOptional({ type: [String], description: 'Allergies documented during current consultation' })
  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  assessedAllergies?: string[];

  @ApiPropertyOptional({ enum: ['ASSESSED_NONE', 'ASSESSED_PRESENT', 'UNKNOWN'], description: 'Consultation medication history state' })
  @IsOptional()
  @IsIn(['ASSESSED_NONE', 'ASSESSED_PRESENT', 'UNKNOWN'])
  medicationHistoryStatus?: 'ASSESSED_NONE' | 'ASSESSED_PRESENT' | 'UNKNOWN';

  @ApiPropertyOptional({ type: [String], description: 'Current medications documented during current consultation' })
  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  assessedCurrentMedications?: string[];

  @ApiPropertyOptional({ description: 'Prescription lifecycle status (DRAFT or ACTIVE)', default: 'ACTIVE' })
  @IsOptional()
  @IsIn(['DRAFT', 'ACTIVE'])
  status?: string;

  @ApiPropertyOptional({ enum: ['SELF', 'FAMILY_MEMBER'], description: 'Clinical subject scope (SELF or FAMILY_MEMBER)' })
  @IsOptional()
  @IsString()
  @IsIn(['SELF', 'FAMILY_MEMBER'])
  recipientType?: 'SELF' | 'FAMILY_MEMBER';

  @ApiPropertyOptional({ description: 'Target family member UUID when recipientType is FAMILY_MEMBER' })
  @IsOptional()
  @IsString()
  familyMemberId?: string;

  @ApiPropertyOptional({ description: 'Associated appointment UUID for clinical subject validation' })
  @IsOptional()
  @IsString()
  appointmentId?: string;

  @ApiPropertyOptional({ description: 'Associated encounter UUID for clinical subject validation' })
  @IsOptional()
  @IsString()
  encounterId?: string;

  @ApiPropertyOptional({ enum: ['SELF', 'FAMILY_MEMBER'], description: 'Client assertion of the clinical subject type; must match verified ownership' })
  @IsOptional()
  @IsIn(['SELF', 'FAMILY_MEMBER'])
  clinicalSubjectType?: 'SELF' | 'FAMILY_MEMBER';

  @ApiPropertyOptional({ description: 'Client assertion of the exact clinical subject UUID' })
  @IsOptional()
  @IsUUID()
  clinicalSubjectId?: string;

  @ApiPropertyOptional({ description: 'Client assertion of the booking account profile UUID' })
  @IsOptional()
  @IsUUID()
  bookingAccountId?: string;

  @ApiPropertyOptional({ description: 'Per-doctor creation retry key; identical retries return the existing prescription' })
  @IsOptional()
  @IsString()
  @Matches(/^[A-Za-z0-9_-]{1,128}$/)
  idempotencyKey?: string;

  @ApiPropertyOptional({ example: true, description: 'CR-08: Whether patient should receive pharmacy pickup reminder' })
  @IsOptional()
  @IsBoolean()
  pickupReminderEnabled?: boolean;

  @ApiPropertyOptional({ example: 2, description: 'CR-08: Reminder interval in hours post-consultation' })
  @IsOptional()
  @IsInt()
  pickupReminderHours?: number;

  @ApiPropertyOptional({ type: [CreatePrescriptionItemDto], description: 'Medication items to be dispensed' })
  @IsOptional()
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => CreatePrescriptionItemDto)
  items?: CreatePrescriptionItemDto[];

  @ApiPropertyOptional({ type: [CreatePrescriptionMedicationAliasDto], description: 'Doctor Web/App medication items alias' })
  @IsOptional()
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => CreatePrescriptionMedicationAliasDto)
  medications?: CreatePrescriptionMedicationAliasDto[];
}

export class DiscontinuePrescriptionDto {
  @ApiProperty({ description: 'Clinical reason for discontinuing medication' })
  @IsNotEmpty()
  @IsString()
  reason!: string;
}

export class CreateRefillDto {
  @ApiPropertyOptional({ description: 'Refill notes or dispensation remarks' })
  @IsOptional()
  @IsString()
  notes?: string;
}

export class ScreeningMedicationDto {
  @IsString()
  @Matches(/\S/)
  drugName!: string;
  @IsOptional() @IsString() dosage?: string;
  @IsOptional() @IsString() form?: string;
  @IsOptional() @IsString() route?: string;
  @IsOptional() @IsString() frequency?: string;
  @IsOptional() @IsNumber() @Min(1) durationDays?: number;
  @IsOptional() @IsString() instructions?: string;
}

export class CheckDrugInteractionRequestDto {
  @ApiPropertyOptional({ description: 'Patient Profile UUID to verify documented allergies and active medications' })
  @IsOptional()
  @IsString()
  patientProfileId?: string;

  @IsOptional() @IsUUID() bookingAccountId?: string;
  @IsOptional() @IsUUID() familyMemberId?: string;
  @IsOptional() @IsIn(['SELF', 'FAMILY_MEMBER']) recipientType?: 'SELF' | 'FAMILY_MEMBER';
  @IsOptional() @IsIn(['SELF', 'FAMILY_MEMBER']) clinicalSubjectType?: 'SELF' | 'FAMILY_MEMBER';
  @IsOptional() @IsUUID() clinicalSubjectId?: string;
  @IsOptional() @IsUUID() appointmentId?: string;
  @IsOptional() @IsUUID() encounterId?: string;

  @ApiPropertyOptional({ enum: ['ASSESSED_NONE', 'ASSESSED_PRESENT', 'UNKNOWN'] })
  @IsOptional()
  @IsIn(['ASSESSED_NONE', 'ASSESSED_PRESENT', 'UNKNOWN'])
  allergyStatus?: 'ASSESSED_NONE' | 'ASSESSED_PRESENT' | 'UNKNOWN';

  @ApiPropertyOptional({ type: [String] })
  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  assessedAllergies?: string[];

  @ApiPropertyOptional({ enum: ['ASSESSED_NONE', 'ASSESSED_PRESENT', 'UNKNOWN'] })
  @IsOptional()
  @IsIn(['ASSESSED_NONE', 'ASSESSED_PRESENT', 'UNKNOWN'])
  medicationHistoryStatus?: 'ASSESSED_NONE' | 'ASSESSED_PRESENT' | 'UNKNOWN';

  @ApiPropertyOptional({ type: [String] })
  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  assessedCurrentMedications?: string[];

  @ApiProperty({ type: [ScreeningMedicationDto], description: 'List of proposed medications to screen' })
  @IsArray()
  @ArrayMinSize(1)
  @ValidateNested({ each: true })
  @Type(() => ScreeningMedicationDto)
  medications!: ScreeningMedicationDto[];
}

export class DrugInteractionAlertDto {
  @ApiProperty()
  drugA!: string;

  @ApiProperty()
  drugB!: string;

  @ApiProperty()
  severity!: 'MAJOR' | 'MODERATE' | 'MINOR';

  @ApiProperty()
  clinicalDescription!: string;

  @ApiProperty()
  recommendation!: string;

  @ApiProperty()
  source!: string;
}

export class AllergyAlertDto {
  @ApiProperty()
  drugName!: string;

  @ApiProperty()
  allergyMatched!: string;

  @ApiProperty()
  severity!: string;

  @ApiProperty()
  reaction!: string;
}

export class DuplicateTherapyAlertDto {
  @ApiProperty()
  drugA!: string;

  @ApiProperty()
  drugB!: string;

  @ApiProperty()
  therapeuticClass!: string;

  @ApiProperty()
  warning!: string;
}

export class CheckDrugInteractionResponseDto {
  @ApiProperty()
  hasConflict!: boolean;

  @ApiProperty({ enum: ['MAJOR', 'MODERATE', 'MINOR', 'NONE', 'UNKNOWN'] })
  severity!: 'MAJOR' | 'MODERATE' | 'MINOR' | 'NONE' | 'UNKNOWN';

  @ApiProperty({ enum: ['COMPLETE', 'INCOMPLETE'] })
  screeningStatus!: 'COMPLETE' | 'INCOMPLETE';

  @ApiProperty({ type: [String] })
  missingData!: string[];

  @ApiPropertyOptional({ enum: ['NO_HISTORICAL_RECORDS', 'NOT_ASSESSED', 'ASSESSED_NEGATIVE', 'ASSESSED_PRESENT', 'UNKNOWN', 'UNAVAILABLE'] })
  allergyHistoryState?: string;

  @ApiPropertyOptional({ enum: ['NO_HISTORICAL_RECORDS', 'NOT_ASSESSED', 'ASSESSED_NEGATIVE', 'ASSESSED_PRESENT', 'UNKNOWN', 'UNAVAILABLE'] })
  medicationHistoryState?: string;

  @ApiPropertyOptional({ description: 'Backend-authoritative prescription issuance eligibility' })
  issuable?: boolean;

  @ApiPropertyOptional() patientProfileId?: string;
  @ApiPropertyOptional() recipientType?: 'SELF' | 'FAMILY_MEMBER';
  @ApiPropertyOptional({ nullable: true }) familyMemberId?: string | null;
  @ApiPropertyOptional() clinicalSubjectId?: string;

  @ApiProperty({ type: [DrugInteractionAlertDto] })
  interactions!: DrugInteractionAlertDto[];

  @ApiProperty({ type: [AllergyAlertDto] })
  allergyAlerts!: AllergyAlertDto[];

  @ApiProperty({ type: [DuplicateTherapyAlertDto] })
  duplicateTherapyAlerts!: DuplicateTherapyAlertDto[];
}

export class PrescriptionItemResponseDto {
  @ApiProperty()
  id!: string;

  @ApiProperty()
  prescriptionId!: string;

  @ApiProperty()
  drugName!: string;

  @ApiProperty()
  dosage!: string;

  @ApiProperty()
  form!: string;

  @ApiProperty()
  route!: string;

  @ApiProperty()
  frequency!: string;

  @ApiProperty()
  durationDays!: number;

  @ApiPropertyOptional()
  instructions?: string;
}

export class PrescriptionMedicationAliasResponseDto {
  @ApiProperty()
  name!: string;

  @ApiProperty()
  dosage!: string;

  @ApiPropertyOptional()
  form?: string;

  @ApiPropertyOptional()
  route?: string;

  @ApiProperty()
  frequency!: string;

  @ApiProperty()
  duration!: string;

  @ApiPropertyOptional()
  instructions?: string;
}

export class PrescriptionRefillResponseDto {
  @ApiProperty()
  id!: string;

  @ApiProperty()
  prescriptionId!: string;

  @ApiProperty()
  refillDate!: string;

  @ApiProperty()
  refillNumber!: number;

  @ApiPropertyOptional()
  notes?: string;
}

export class PrescriptionResponseDto {
  @ApiProperty()
  id!: string;

  @ApiProperty()
  patientProfileId!: string;

  @ApiProperty()
  doctorId!: string;

  @ApiPropertyOptional()
  doctorName?: string;

  @ApiPropertyOptional()
  chiefComplaint?: string;

  @ApiPropertyOptional()
  symptoms?: string;

  @ApiPropertyOptional()
  additionalDiagnosis?: string;

  @ApiPropertyOptional()
  clinicalFindings?: string;

  @ApiPropertyOptional()
  medicalAdvice?: string;

  @ApiPropertyOptional()
  followUpInstructions?: string;

  @ApiPropertyOptional()
  clinicalRemarks?: string;

  @ApiPropertyOptional()
  title?: string;

  @ApiPropertyOptional()
  diagnosis?: string;

  @ApiPropertyOptional()
  diagnosisCode?: string;

  @ApiPropertyOptional()
  facilityName?: string;

  @ApiProperty({ enum: ['SELF', 'FAMILY_MEMBER'] })
  recipientType!: 'SELF' | 'FAMILY_MEMBER';

  @ApiPropertyOptional({ nullable: true })
  familyMemberId!: string | null;

  @ApiPropertyOptional({ nullable: true })
  appointmentId?: string | null;

  @ApiProperty()
  clinicalSubjectName!: string;

  @ApiPropertyOptional({ nullable: true })
  clinicalSubjectRelationship!: string | null;

  @ApiProperty({ example: 'Prescribed by Doctor' })
  sourceType!: 'Prescribed by Doctor' | 'Uploaded by Patient';

  @ApiProperty({ example: 'VERIFIED' })
  verificationStatus!: string;

  @ApiProperty({ example: true })
  isVerified!: boolean;

  @ApiProperty({ example: false })
  isLegacyMedicalReport!: boolean;

  @ApiProperty({ example: false })
  isAmbiguousOwnership!: boolean;

  @ApiProperty({ enum: ['SCOPED', 'UNSCOPED_LEGACY', 'SELF_VERIFIED'] })
  ownershipStatus!: 'SCOPED' | 'UNSCOPED_LEGACY' | 'SELF_VERIFIED';

  @ApiProperty()
  status!: string;

  @ApiPropertyOptional()
  discontinueReason?: string;

  @ApiPropertyOptional()
  notes?: string;

  @ApiProperty()
  prescribedAt!: string;

  @ApiProperty()
  createdAt!: string;

  @ApiProperty()
  updatedAt!: string;

  @ApiProperty({ type: [PrescriptionItemResponseDto] })
  items!: PrescriptionItemResponseDto[];

  @ApiProperty({ type: [PrescriptionMedicationAliasResponseDto] })
  medications!: PrescriptionMedicationAliasResponseDto[];

  @ApiProperty({ type: [PrescriptionRefillResponseDto] })
  refills!: PrescriptionRefillResponseDto[];

  @ApiPropertyOptional({ example: true, description: 'CR-08: Whether patient pharmacy pickup reminder is active' })
  pickupReminderEnabled?: boolean;

  @ApiPropertyOptional({ example: 2, description: 'CR-08: Reminder interval in hours post-consultation' })
  pickupReminderHours?: number;

  @ApiPropertyOptional({ example: false, description: 'CR-08: Whether prescription has been collected' })
  collected?: boolean;

  @ApiPropertyOptional({ example: '2026-11-22T12:00:00.000Z', description: 'CR-08: Collection timestamp' })
  collectedAt?: string;

  @ApiPropertyOptional({
    enum: ['ACTIVE', 'DISABLED', 'SUPPRESSED', 'NOT_CONFIGURED'],
    example: 'ACTIVE',
    description: 'CR-08: Authoritative reminder state derived from schedule/preference and collection status',
  })
  reminderStatus?: 'ACTIVE' | 'DISABLED' | 'SUPPRESSED' | 'NOT_CONFIGURED';
}
