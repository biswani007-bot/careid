import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsString,
  IsNotEmpty,
  IsOptional,
  IsEnum,
  IsIn,
  IsUUID,
  IsDateString,
  IsInt,
  IsBoolean,
  Min,
  Max,
  Matches,
} from 'class-validator';
import { AppointmentStatus, AppointmentType } from '../../domain/entities/appointment.entity';
import { PaginationQueryDto } from '@common/dto/pagination.dto';

export class CreateAppointmentDto {
  @ApiPropertyOptional({ description: 'Target Patient Profile UUID (required for staff/doctor callers; optional for patient self-booking)' })
  @IsOptional()
  @IsUUID()
  patientProfileId?: string;

  @ApiProperty({ description: 'Target Doctor Profile UUID' })
  @IsNotEmpty()
  @IsUUID()
  doctorProfileId!: string;

  @ApiPropertyOptional({ description: 'Facility UUID' })
  @IsOptional()
  @IsUUID()
  facilityId?: string;

  @ApiPropertyOptional({ description: 'Schedule UUID' })
  @IsOptional()
  @IsUUID()
  scheduleId?: string;

  @ApiPropertyOptional({ description: 'Generated Slot UUID' })
  @IsOptional()
  @IsUUID()
  slotId?: string;

  @ApiPropertyOptional({ description: 'Doctor Consultation Service UUID' })
  @IsOptional()
  @IsUUID()
  consultationServiceId?: string;

  @ApiPropertyOptional({ description: 'Pet UUID (required for veterinary appointments)' })
  @IsOptional()
  @IsUUID()
  petId?: string;

  @ApiPropertyOptional({ description: 'Recipient type: SELF or FAMILY_MEMBER', enum: ['SELF', 'FAMILY_MEMBER'] })
  @IsOptional()
  @IsString()
  @IsIn(['SELF', 'FAMILY_MEMBER'])
  recipientType?: 'SELF' | 'FAMILY_MEMBER';

  @ApiPropertyOptional({ description: 'Family member / dependent patient profile UUID when recipientType is FAMILY_MEMBER' })
  @IsOptional()
  @IsUUID()
  familyMemberId?: string;

  @ApiProperty({ description: 'Appointment Date (YYYY-MM-DD or ISO 8601)', example: '2026-11-15' })
  @IsNotEmpty()
  @IsDateString()
  appointmentDate!: string;

  @ApiProperty({ description: 'Start Time (HH:mm in 24h format)', example: '09:30' })
  @IsNotEmpty()
  @IsString()
  @Matches(/^([01]\d|2[0-3]):([0-5]\d)$/, { message: 'startTime must be in HH:mm 24-hour format' })
  startTime!: string;

  @ApiPropertyOptional({ description: 'End Time (HH:mm in 24h format)', example: '09:45' })
  @IsOptional()
  @IsString()
  @Matches(/^([01]\d|2[0-3]):([0-5]\d)$/, { message: 'endTime must be in HH:mm 24-hour format' })
  endTime?: string;

  @ApiPropertyOptional({ description: 'Duration in minutes', default: 15, minimum: 5, maximum: 120 })
  @IsOptional()
  @IsInt()
  @Min(5)
  @Max(120)
  durationMinutes?: number;

  @ApiPropertyOptional({ enum: AppointmentType, default: AppointmentType.IN_PERSON })
  @IsOptional()
  @IsEnum(AppointmentType)
  type?: AppointmentType;

  @ApiPropertyOptional({ description: 'Clinical reason or chief complaint for booking' })
  @IsOptional()
  @IsString()
  reason?: string;

  @ApiPropertyOptional({ description: 'Additional appointment notes' })
  @IsOptional()
  @IsString()
  notes?: string;

  @ApiPropertyOptional({ description: 'Associated ratified Treatment Offer UUID' })
  @IsOptional()
  @IsUUID()
  treatmentOfferId?: string;

  @ApiPropertyOptional({ description: 'Active procedure suite slot hold UUID to convert to booked appointment' })
  @IsOptional()
  @IsString()
  holdId?: string;

  @ApiPropertyOptional({ description: 'Linked Patient Referral UUID (when booking via referral)' })
  @IsOptional()
  @IsUUID()
  referralId?: string;

  @ApiPropertyOptional({ description: 'Assigned Facility Room UUID' })
  @IsOptional()
  @IsUUID()
  facilityRoomId?: string;
}

export class RescheduleAppointmentDto {
  @ApiPropertyOptional({ description: 'New Appointment Date (YYYY-MM-DD or ISO 8601)', example: '2026-11-20' })
  @IsOptional()
  @IsDateString()
  appointmentDate?: string;

  @ApiPropertyOptional({ description: 'Alias for appointmentDate (YYYY-MM-DD or ISO 8601)' })
  @IsOptional()
  @IsDateString()
  newDate?: string;

  @ApiPropertyOptional({ description: 'New Start Time (HH:mm)', example: '10:00' })
  @IsOptional()
  @IsString()
  @Matches(/^([01]\d|2[0-3]):([0-5]\d)$/, { message: 'startTime must be in HH:mm 24-hour format' })
  startTime?: string;

  @ApiPropertyOptional({ description: 'Alias for startTime (HH:mm)' })
  @IsOptional()
  @IsString()
  @Matches(/^([01]\d|2[0-3]):([0-5]\d)$/, { message: 'newStartTime must be in HH:mm 24-hour format' })
  newStartTime?: string;

  @ApiPropertyOptional({ description: 'New End Time (HH:mm)', example: '10:15' })
  @IsOptional()
  @IsString()
  @Matches(/^([01]\d|2[0-3]):([0-5]\d)$/, { message: 'endTime must be in HH:mm 24-hour format' })
  endTime?: string;

  @ApiPropertyOptional({ description: 'Alias for endTime (HH:mm)' })
  @IsOptional()
  @IsString()
  @Matches(/^([01]\d|2[0-3]):([0-5]\d)$/, { message: 'newEndTime must be in HH:mm 24-hour format' })
  newEndTime?: string;

  @ApiPropertyOptional({ description: 'New Slot UUID' })
  @IsOptional()
  @IsUUID()
  slotId?: string;

  @ApiPropertyOptional({ description: 'Updated duration in minutes', minimum: 5, maximum: 240 })
  @IsOptional()
  @IsInt()
  @Min(5)
  @Max(240)
  durationMinutes?: number;

  @ApiPropertyOptional({ description: 'Reason for rescheduling' })
  @IsOptional()
  @IsString()
  reason?: string;
}

export class CancelAppointmentDto {
  @ApiProperty({ description: 'Reason for cancellation', example: 'Patient requested reschedule due to conflict' })
  @IsNotEmpty()
  @IsString()
  cancellationReason!: string;

  @ApiPropertyOptional({ description: 'Optional clinician or patient remarks for cancellation' })
  @IsOptional()
  @IsString()
  remarks?: string;

  @ApiPropertyOptional({ description: 'If true and linked to a valid referral, return the referral back to the referring doctor' })
  @IsOptional()
  @IsBoolean()
  returnReferral?: boolean;
}

export class CancelDayAppointmentsDto {
  @ApiProperty({ description: 'Target date in YYYY-MM-DD (facility local timezone)', example: '2026-12-21' })
  @IsNotEmpty()
  @IsString()
  @Matches(/^\d{4}-\d{2}-\d{2}$/, { message: 'date must be in YYYY-MM-DD format' })
  date!: string;

  @ApiProperty({ description: 'Cancellation reason', example: 'Physician Availability / Emergency' })
  @IsNotEmpty()
  @IsString()
  cancellationReason!: string;

  @ApiPropertyOptional({ description: 'Optional explanation for affected patients' })
  @IsOptional()
  @IsString()
  remarks?: string;

  @ApiPropertyOptional({ description: 'Optional facility UUID to scope cancellation' })
  @IsOptional()
  @IsUUID()
  facilityId?: string;

  @ApiPropertyOptional({ description: 'If true, returns eligible counts without mutating appointments or slots' })
  @IsOptional()
  @IsBoolean()
  dryRun?: boolean;
}

export class CancelDayAppointmentsResponseDto {
  @ApiProperty() date!: string;
  @ApiProperty() doctorProfileId!: string;
  @ApiProperty({ nullable: true }) facilityId?: string | null;
  @ApiProperty() dryRun!: boolean;
  @ApiProperty() eligibleCount!: number;
  @ApiProperty() cancelledCount!: number;
  @ApiProperty() skippedCount!: number;
  @ApiProperty() protectedInProgressCount!: number;
  @ApiProperty() slotsBlockedCount!: number;
  @ApiProperty() notificationsQueued!: number;
  @ApiProperty({ type: [String] }) failures!: string[];
}

export class UpdateAppointmentStatusDto {
  @ApiProperty({ enum: AppointmentStatus, description: 'New appointment status' })
  @IsNotEmpty()
  @IsEnum(AppointmentStatus)
  status!: AppointmentStatus;

  @ApiPropertyOptional({ description: 'Optional operational or clinical notes' })
  @IsOptional()
  @IsString()
  notes?: string;
}

export class AppointmentQueryDto extends PaginationQueryDto {
  @ApiPropertyOptional({ description: 'Filter by Patient Profile UUID' })
  @IsOptional()
  @IsUUID()
  patientProfileId?: string;

  @ApiPropertyOptional({ description: 'Filter by Doctor Profile UUID' })
  @IsOptional()
  @IsUUID()
  doctorProfileId?: string;

  @ApiPropertyOptional({ description: 'Filter by Facility UUID' })
  @IsOptional()
  @IsUUID()
  facilityId?: string;

  @ApiPropertyOptional({ enum: AppointmentStatus, description: 'Filter by Appointment Status' })
  @IsOptional()
  @IsEnum(AppointmentStatus)
  status?: AppointmentStatus;

  @ApiPropertyOptional({ enum: AppointmentType, description: 'Filter by Consultation Type' })
  @IsOptional()
  @IsEnum(AppointmentType)
  type?: AppointmentType;

  @ApiPropertyOptional({ description: 'Filter by Pet UUID' })
  @IsOptional()
  @IsUUID()
  petId?: string;

  @ApiPropertyOptional({ description: 'Filter by clinical practice type' })
  @IsOptional()
  @IsString()
  practiceType?: string;

  @ApiPropertyOptional({ description: 'Filter by recipientType: SELF or FAMILY_MEMBER' })
  @IsOptional()
  @IsString()
  recipientType?: string;

  @ApiPropertyOptional({ description: 'Filter by family member UUID (or SELF)' })
  @IsOptional()
  @IsString()
  familyMemberId?: string;

  @ApiPropertyOptional({ description: 'Filter from date (inclusive, YYYY-MM-DD)' })
  @IsOptional()
  @IsDateString()
  fromDate?: string;

  @ApiPropertyOptional({ description: 'Filter to date (inclusive, YYYY-MM-DD)' })
  @IsOptional()
  @IsDateString()
  toDate?: string;
}

export class EmergencyContactSummaryDto {
  @ApiProperty() name!: string;
  @ApiProperty() relationship!: string;
  @ApiProperty() phone!: string;
}

export class InsuranceSummaryDto {
  @ApiProperty() hasActiveInsurance!: boolean;
  @ApiPropertyOptional() providerName?: string | null;
  @ApiPropertyOptional() policyNumberMasked?: string | null;
  @ApiPropertyOptional() verificationStatus?: string | null;
}

export class PatientSummaryDto {
  @ApiProperty() id!: string;
  @ApiPropertyOptional() userId?: string;
  @ApiProperty() firstName!: string;
  @ApiProperty() lastName!: string;
  @ApiPropertyOptional() fullName?: string;
  @ApiPropertyOptional() mrn?: string;
  @ApiPropertyOptional() patientNumber?: string;
  @ApiPropertyOptional() gender?: string;
  @ApiPropertyOptional() bloodGroup?: string | null;
  @ApiPropertyOptional() phone?: string;
  @ApiPropertyOptional() email?: string;
  @ApiPropertyOptional() dateOfBirth?: string;
  @ApiPropertyOptional() age?: number | null;
  @ApiPropertyOptional() photoUrl?: string;
  @ApiPropertyOptional({ type: EmergencyContactSummaryDto })
  emergencyContact?: EmergencyContactSummaryDto | null;
  @ApiPropertyOptional({ type: InsuranceSummaryDto })
  insuranceSummary?: InsuranceSummaryDto | null;
}

export class FacilityRoomSummaryDto {
  @ApiProperty() id!: string;
  @ApiProperty() roomNumber!: string;
  @ApiPropertyOptional() roomName?: string | null;
  @ApiPropertyOptional() floor?: string | null;
  @ApiPropertyOptional() wing?: string | null;
  @ApiPropertyOptional() roomType?: string | null;
}

export class ReferralDoctorSummaryDto {
  @ApiProperty() id!: string;
  @ApiProperty() fullName!: string;
  @ApiPropertyOptional() primarySpecialization?: string | null;
}

export class ReferralAttachmentSummaryDto {
  @ApiProperty() id!: string;
  @ApiProperty() fileName!: string;
  @ApiPropertyOptional() originalName?: string | null;
  @ApiPropertyOptional() fileType?: string | null;
  @ApiPropertyOptional() mimeType?: string | null;
  @ApiPropertyOptional() fileSize?: number | null;
  @ApiPropertyOptional() storageUrl?: string | null;
}

export class ReferralSummaryDto {
  @ApiProperty() id!: string;
  @ApiProperty() referralNumber!: string;
  @ApiProperty() status!: string;
  @ApiPropertyOptional() urgency?: string;
  @ApiPropertyOptional() priority?: string;
  @ApiPropertyOptional() reasonForReferral?: string | null;
  @ApiPropertyOptional() specialtyRequired?: string | null;
  @ApiProperty() createdAt!: string;
  @ApiPropertyOptional() returnedAt?: string | null;
  @ApiPropertyOptional() returnReason?: string | null;
  @ApiPropertyOptional({ type: ReferralDoctorSummaryDto })
  referringDoctor?: ReferralDoctorSummaryDto | null;
  @ApiPropertyOptional({ type: [ReferralAttachmentSummaryDto] })
  attachments?: ReferralAttachmentSummaryDto[];
}

export class ClinicalAlertItemDto {
  @ApiProperty() category!: 'ALLERGY' | 'CONDITION' | 'DISABILITY';
  @ApiProperty() severity!: string;
  @ApiProperty() label!: string;
  @ApiProperty() source!: string;
}

export class VaultRecordItemDto {
  @ApiProperty() id!: string;
  @ApiProperty() title!: string;
  @ApiProperty() recordType!: string;
  @ApiProperty() recordedAt!: string;
  @ApiPropertyOptional() summary?: string | null;
  @ApiProperty() attachmentCount!: number;
}

export class PreAuthorizedVaultRecordsDto {
  @ApiProperty() authorized!: boolean;
  @ApiProperty() sharedCount!: number;
  @ApiProperty({ type: [VaultRecordItemDto] })
  records!: VaultRecordItemDto[];
}

export class DoctorSummaryDto {
  @ApiProperty() id!: string;
  @ApiProperty() firstName!: string;
  @ApiProperty() lastName!: string;
  @ApiPropertyOptional() fullName?: string;
  @ApiPropertyOptional() specialization?: string;
  @ApiPropertyOptional() registrationNumber?: string;
  @ApiPropertyOptional() clinicalPracticeType?: string;
  @ApiPropertyOptional() profilePhotoUrl?: string;
  @ApiPropertyOptional() phone?: string;
  @ApiPropertyOptional() email?: string;
}

export class FacilitySummaryDto {
  @ApiProperty() id!: string;
  @ApiProperty() name!: string;
  @ApiPropertyOptional() address?: string;
  @ApiPropertyOptional() streetAddress?: string;
  @ApiPropertyOptional() city?: string;
  @ApiPropertyOptional() state?: string;
  @ApiPropertyOptional() postalCode?: string;
  @ApiPropertyOptional() country?: string;
  @ApiPropertyOptional() phone?: string;
  @ApiPropertyOptional() emergencyPhone?: string;
  @ApiPropertyOptional() timezone?: string;
  @ApiPropertyOptional() latitude?: number;
  @ApiPropertyOptional() longitude?: number;
}

export class PetSummaryDto {
  @ApiProperty() id!: string;
  @ApiProperty() name!: string;
  @ApiProperty() species!: string;
  @ApiPropertyOptional() breed?: string;
  @ApiPropertyOptional() gender?: string;
  @ApiPropertyOptional() age?: number;
  @ApiPropertyOptional() dateOfBirth?: string;
  @ApiPropertyOptional() weight?: number;
  @ApiPropertyOptional() microchipId?: string;
  @ApiPropertyOptional() ownerUserId?: string;
}

export class AppointmentResponseDto {
  @ApiProperty() id!: string;
  @ApiProperty() appointmentNumber!: string;
  @ApiProperty() patientProfileId!: string;
  @ApiProperty() doctorProfileId!: string;
  @ApiPropertyOptional() facilityId?: string;
  @ApiPropertyOptional() scheduleId?: string;
  @ApiPropertyOptional() slotId?: string;
  @ApiPropertyOptional() consultationServiceId?: string;
  @ApiPropertyOptional() bookedPrice?: number;
  @ApiPropertyOptional() bookedCurrency?: string;
  @ApiPropertyOptional() bookedServiceName?: string;
  @ApiPropertyOptional() bookedServiceDescription?: string;
  @ApiPropertyOptional() timezone?: string;
  @ApiProperty() appointmentDate!: string;
  @ApiProperty() startTime!: string;
  @ApiProperty() endTime!: string;
  @ApiPropertyOptional() startAtUtc?: string;
  @ApiPropertyOptional() endAtUtc?: string;
  @ApiProperty() durationMinutes!: number;
  @ApiProperty({ enum: AppointmentType }) type!: AppointmentType;
  @ApiPropertyOptional({ enum: AppointmentType }) appointmentType?: AppointmentType;
  @ApiPropertyOptional() isVirtual?: boolean;
  @ApiProperty({ enum: AppointmentStatus }) status!: AppointmentStatus;
  @ApiPropertyOptional() reason?: string;
  @ApiPropertyOptional() reasonForVisit?: string | null;
  @ApiPropertyOptional() notes?: string;
  @ApiPropertyOptional() bookedBy?: string;
  @ApiPropertyOptional() cancelledAt?: string;
  @ApiPropertyOptional() cancellationReason?: string;
  @ApiPropertyOptional() cancelledBy?: string;
  @ApiPropertyOptional() rescheduledFromId?: string;
  @ApiPropertyOptional() bookingSource?: string;
  @ApiPropertyOptional() referralId?: string | null;
  @ApiPropertyOptional({ type: ReferralSummaryDto })
  referral?: ReferralSummaryDto | null;
  @ApiPropertyOptional() facilityRoomId?: string | null;
  @ApiPropertyOptional({ type: FacilityRoomSummaryDto })
  facilityRoom?: FacilityRoomSummaryDto | null;
  @ApiPropertyOptional({ type: [ClinicalAlertItemDto] })
  clinicalAlerts?: ClinicalAlertItemDto[];
  @ApiPropertyOptional({ type: PreAuthorizedVaultRecordsDto })
  preAuthorizedVaultRecords?: PreAuthorizedVaultRecordsDto;
  @ApiPropertyOptional() petId?: string;
  @ApiPropertyOptional({ type: PetSummaryDto })
  pet?: PetSummaryDto;
  @ApiProperty() createdAt!: string;
  @ApiProperty() updatedAt!: string;

  @ApiPropertyOptional({ type: PatientSummaryDto })
  patient?: PatientSummaryDto;

  @ApiPropertyOptional({ type: DoctorSummaryDto })
  doctor?: DoctorSummaryDto;

  @ApiPropertyOptional({ type: FacilitySummaryDto })
  facility?: FacilitySummaryDto | null;
}

export class CancelDispatchStatusDto {
  @ApiProperty() appointmentCancelled!: boolean;
  @ApiProperty() slotReleased!: boolean;
  @ApiProperty() patientNotified!: boolean;
  @ApiProperty() referralReturned!: boolean;
  @ApiPropertyOptional() returnedReferralId?: string;
  @ApiProperty({ type: [String] }) notificationsSent!: string[];
}

export class CancelAppointmentResponseDto {
  @ApiProperty({ type: AppointmentResponseDto })
  appointment!: AppointmentResponseDto;

  @ApiProperty({ type: CancelDispatchStatusDto })
  dispatchStatus!: CancelDispatchStatusDto;
}

export class CreateSlotHoldDto {
  @ApiProperty({ description: 'Facility UUID' })
  @IsNotEmpty()
  @IsString()
  facilityId!: string;

  @ApiProperty({ description: 'Generated Slot UUID' })
  @IsNotEmpty()
  @IsString()
  slotId!: string;

  @ApiPropertyOptional({ description: 'Procedure Suite Category', example: 'CATH_LAB' })
  @IsOptional()
  @IsString()
  procedureCategory?: string;

  @ApiPropertyOptional({ description: 'Hold duration in minutes', default: 45, minimum: 5, maximum: 180 })
  @IsOptional()
  @IsInt()
  @Min(5)
  @Max(180)
  holdDurationMinutes?: number;
}

export class SlotHoldResponseDto {
  @ApiProperty() holdId!: string;
  @ApiProperty() slotId!: string;
  @ApiProperty() facilityId!: string;
  @ApiPropertyOptional() procedureCategory?: string;
  @ApiProperty() status!: string;
  @ApiProperty() heldAt!: string;
  @ApiProperty() expiresAt!: string;
  @ApiPropertyOptional() remainingSeconds?: number;
  @ApiPropertyOptional() isExpired?: boolean;
}

export class UpdateReadinessDto {
  @ApiPropertyOptional({ description: 'Fasting status confirmed' })
  @IsOptional()
  fastingConfirmed?: boolean;

  @ApiPropertyOptional({ description: 'Medication hold confirmed' })
  @IsOptional()
  medicationHoldConfirmed?: boolean;

  @ApiPropertyOptional({ description: 'Transportation arranged' })
  @IsOptional()
  transportationArranged?: boolean;

  @ApiPropertyOptional({ description: 'Surgical/Procedural consent verified' })
  @IsOptional()
  consentVerified?: boolean;

  @ApiPropertyOptional({ description: 'Vitals within clinical protocol threshold' })
  @IsOptional()
  vitalsWithinThreshold?: boolean;

  @ApiPropertyOptional({ enum: ['GO', 'NO_GO', 'CONDITIONAL_GO', 'PENDING'], default: 'PENDING' })
  @IsOptional()
  @IsString()
  decision?: string;

  @ApiPropertyOptional({ description: 'Clinical readiness notes' })
  @IsOptional()
  @IsString()
  notes?: string;
}

export class AppointmentCheckInDto {
  @ApiPropertyOptional({ description: 'ISO timestamp of check-in' })
  @IsOptional()
  @IsString()
  checkInTime?: string;

  @ApiPropertyOptional({ description: 'Facility UUID' })
  @IsOptional()
  @IsString()
  facilityId?: string;

  @ApiPropertyOptional({ description: 'Assigned Pre-Op Bay or Bed Number', example: 'BAY-04' })
  @IsOptional()
  @IsString()
  bedOrBayNumber?: string;

  @ApiPropertyOptional({ description: 'Check-in vitals object' })
  @IsOptional()
  vitals?: {
    bloodPressure?: string;
    heartRate?: number;
    oxygenSaturation?: number;
    temperature?: number;
  };

  @ApiPropertyOptional({ description: 'Check-in intake notes' })
  @IsOptional()
  @IsString()
  notes?: string;
}

export class UpdateCathLabChecklistDto {
  @ApiPropertyOptional({ description: 'WHO Sign In stage items' })
  @IsOptional()
  signIn?: {
    patientIdentityConfirmed?: boolean;
    siteMarked?: boolean;
    anesthesiaSafetyCheckCompleted?: boolean;
    pulseOximeterOn?: boolean;
    allergiesChecked?: boolean;
    completedBy?: string;
    completedAt?: string;
  };

  @ApiPropertyOptional({ description: 'WHO Time Out stage items' })
  @IsOptional()
  timeOut?: {
    allTeamMembersIntroduced?: boolean;
    patientNameProcedureSiteConfirmed?: boolean;
    anticipatedCriticalEventsReviewed?: boolean;
    antibioticProphylaxisAdministered?: boolean;
    imagingDisplayed?: boolean;
    completedBy?: string;
    completedAt?: string;
  };

  @ApiPropertyOptional({ description: 'WHO Sign Out stage items' })
  @IsOptional()
  signOut?: {
    procedureNameRecorded?: boolean;
    instrumentSpongeNeedleCountsCorrect?: boolean;
    specimenLabeled?: boolean;
    equipmentProblemsAddressed?: boolean;
    keyPostOpConcernsReviewed?: boolean;
    completedBy?: string;
    completedAt?: string;
  };

  @ApiPropertyOptional({ enum: ['INCOMPLETE', 'COMPLETED'] })
  @IsOptional()
  @IsString()
  overallStatus?: string;

  @ApiPropertyOptional({ description: 'Clinical checklist notes' })
  @IsOptional()
  @IsString()
  notes?: string;
}

export class AppointmentQrPassDto {
  @ApiProperty() appointmentId!: string;
  @ApiProperty() appointmentNumber!: string;
  @ApiProperty() qrPayload!: string;
  @ApiProperty() verificationUrl!: string;
  @ApiProperty() token!: string;
  @ApiProperty() expiresAt!: string;
  @ApiProperty() appointmentDate!: string;
  @ApiProperty() startTime!: string;
  @ApiProperty() endTime!: string;
  @ApiProperty() status!: string;
  @ApiPropertyOptional() patientName?: string;
  @ApiPropertyOptional() petName?: string;
  @ApiPropertyOptional() doctorName?: string;
  @ApiPropertyOptional() facilityName?: string;
}

export class VerifyAppointmentQrDto {
  @ApiProperty({ description: 'QR verification token or raw payload' })
  @IsNotEmpty()
  @IsString()
  token!: string;
}

export class CheckInAppointmentQrDto {
  @ApiProperty({ description: 'QR verification token' })
  @IsNotEmpty()
  @IsString()
  token!: string;

  @ApiPropertyOptional({ description: 'Kiosk identifier or desk number' })
  @IsOptional()
  @IsString()
  kioskIdentifier?: string;
}

export class PublicAppointmentVerificationDto {
  @ApiProperty() valid!: boolean;
  @ApiPropertyOptional() appointmentNumber?: string;
  @ApiPropertyOptional() facilityName?: string;
  @ApiPropertyOptional() appointmentDate?: string;
  @ApiPropertyOptional() startTime?: string;
  @ApiPropertyOptional() endTime?: string;
  @ApiPropertyOptional() status?: string;
  @ApiPropertyOptional() message?: string;
}
