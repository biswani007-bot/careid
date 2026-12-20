import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsArray,
  IsBoolean,
  IsIn,
  IsInt,
  IsNotEmpty,
  IsObject,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  MaxLength,
  Min,
} from 'class-validator';

export class BookWindowDto {
  @ApiProperty()
  @IsNotEmpty()
  @IsUUID()
  slotId!: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  patientProfileId?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  familyMemberId?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  petId?: string;

  @ApiPropertyOptional({ enum: ['SELF', 'FAMILY_MEMBER', 'PET'], default: 'SELF' })
  @IsOptional()
  @IsIn(['SELF', 'FAMILY_MEMBER', 'PET'])
  recipientType?: 'SELF' | 'FAMILY_MEMBER' | 'PET';

  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  consultationServiceId?: string;

  @ApiPropertyOptional({ enum: ['GENERAL', 'FOLLOW_UP', 'COMPLEX'], default: 'GENERAL' })
  @IsOptional()
  @IsIn(['GENERAL', 'FOLLOW_UP', 'COMPLEX'])
  visitCategory?: 'GENERAL' | 'FOLLOW_UP' | 'COMPLEX';

  @ApiPropertyOptional({ description: 'Explicit patient confirmation for senior-citizen policy eligibility' })
  @IsOptional()
  @IsBoolean()
  seniorEligible?: boolean;

  @ApiPropertyOptional({ description: 'Explicit request for approved accessibility accommodation' })
  @IsOptional()
  @IsBoolean()
  accessibilityFlag?: boolean;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @MaxLength(500)
  reason?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @MaxLength(1000)
  notes?: string;

  @ApiPropertyOptional({ description: 'Client idempotency key to prevent duplicate bookings on retry' })
  @IsOptional()
  @IsString()
  @MaxLength(128)
  idempotencyKey?: string;
}

export class UpdateQueueDelayDto {
  @ApiProperty({ example: 15, description: 'Delay offset in minutes (0-180)' })
  @IsInt()
  @Min(0)
  @Max(180)
  delayMinutes!: number;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @MaxLength(300)
  reason?: string;
}

export class UpdateQueueStateDto {
  @ApiProperty({ enum: ['NOT_STARTED', 'ACTIVE', 'PAUSED', 'COMPLETED'] })
  @IsIn(['NOT_STARTED', 'ACTIVE', 'PAUSED', 'COMPLETED'])
  queueStatus!: 'NOT_STARTED' | 'ACTIVE' | 'PAUSED' | 'COMPLETED';

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @MaxLength(300)
  reason?: string;
}

export class ReorderQueueEntryDto {
  @ApiProperty({ example: 2, description: 'Target 1-based queue position' })
  @IsInt()
  @Min(1)
  newPosition!: number;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @MaxLength(300)
  reason?: string;
}

export class LockQueueEntryDto {
  @ApiProperty()
  @IsBoolean()
  isLocked!: boolean;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @MaxLength(300)
  reason?: string;
}

export class SetQueuePriorityDto {
  @ApiProperty({ enum: ['ROUTINE', 'DOCTOR_PRIORITY'] })
  @IsIn(['ROUTINE', 'DOCTOR_PRIORITY'])
  priorityLevel!: 'ROUTINE' | 'DOCTOR_PRIORITY';

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @MaxLength(300)
  reason?: string;
}

export class WalkInQueueDto {
  @ApiProperty()
  @IsNotEmpty()
  @IsUUID()
  patientProfileId!: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  familyMemberId?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  petId?: string;

  @ApiPropertyOptional({ enum: ['SELF', 'FAMILY_MEMBER', 'PET'], default: 'SELF' })
  @IsOptional()
  @IsIn(['SELF', 'FAMILY_MEMBER', 'PET'])
  recipientType?: 'SELF' | 'FAMILY_MEMBER' | 'PET';

  @ApiPropertyOptional({ enum: ['ROUTINE', 'DOCTOR_PRIORITY'], default: 'ROUTINE' })
  @IsOptional()
  @IsIn(['ROUTINE', 'DOCTOR_PRIORITY'])
  priorityLevel?: 'ROUTINE' | 'DOCTOR_PRIORITY';

  @ApiPropertyOptional({ enum: ['GENERAL', 'FOLLOW_UP', 'COMPLEX'], default: 'GENERAL' })
  @IsOptional()
  @IsIn(['GENERAL', 'FOLLOW_UP', 'COMPLEX'])
  visitCategory?: 'GENERAL' | 'FOLLOW_UP' | 'COMPLEX';

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  seniorEligible?: boolean;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  accessibilityFlag?: boolean;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @MaxLength(500)
  reason?: string;
}

export class QueueEntryViewDto {
  @ApiProperty() appointmentId!: string;
  @ApiProperty() appointmentNumber!: string;
  @ApiPropertyOptional() queueNumber?: number | null;
  @ApiPropertyOptional() currentPosition?: number | null;
  @ApiProperty() patientsAhead!: number;
  @ApiProperty() isPositionLocked!: boolean;
  @ApiProperty() priorityLevel!: string;
  @ApiProperty() status!: string;
  @ApiPropertyOptional() etaStartUtc?: string | null;
  @ApiPropertyOptional() etaEndUtc?: string | null;
  @ApiProperty() extendsBeyondWindow!: boolean;
  @ApiPropertyOptional() checkedInAt?: string | null;
  @ApiPropertyOptional() consultationStartAt?: string | null;
  @ApiPropertyOptional() consultationEndAt?: string | null;
  @ApiProperty() queueVersion!: number;
  @ApiPropertyOptional() recipientType?: string;
  @ApiPropertyOptional() patientName?: string | null;
  @ApiPropertyOptional() reason?: string | null;
  @ApiPropertyOptional() visitCategory?: string;
  @ApiPropertyOptional() seniorEligible?: boolean;
  @ApiPropertyOptional() accessibilityFlag?: boolean;
  @ApiPropertyOptional() etaConfidenceMinutes?: number;
  @ApiPropertyOptional() displacedCount?: number;
}

export class UpdateQueuePolicyDto {
  @ApiPropertyOptional({ enum: ['MANUAL', 'AUTONOMOUS'] })
  @IsOptional()
  @IsIn(['MANUAL', 'AUTONOMOUS'])
  queueMode?: 'MANUAL' | 'AUTONOMOUS';

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  enableSeniorPriority?: boolean;

  @ApiPropertyOptional()
  @IsOptional()
  @IsInt()
  @Min(55)
  @Max(90)
  seniorAgeThreshold?: number;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  enableAccessibilityPriority?: boolean;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  enableFollowUpOptimization?: boolean;

  @ApiPropertyOptional()
  @IsOptional()
  @IsInt()
  @Min(1)
  @Max(5)
  maxStarvationDisplacements?: number;

  @ApiPropertyOptional({ description: 'Category duration overrides in minutes (5-90)' })
  @IsOptional()
  @IsObject()
  categoryDurations?: Record<string, number>;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @MaxLength(300)
  reason?: string;
}

export class ApplyOptimizationDto {
  @ApiProperty({ description: 'Expected queue version for optimistic concurrency protection' })
  @IsInt()
  @Min(0)
  expectedQueueVersion!: number;

  @ApiProperty({ description: 'Ordered list of unlocked appointment IDs to apply' })
  @IsArray()
  @IsUUID('all', { each: true })
  orderedAppointmentIds!: string[];

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @MaxLength(300)
  reason?: string;
}

export class QueueSessionResponseDto {
  @ApiProperty() slotId!: string;
  @ApiProperty() scheduleId!: string;
  @ApiProperty() slotDate!: string;
  @ApiProperty() startTime!: string;
  @ApiProperty() endTime!: string;
  @ApiProperty() timezone!: string;
  @ApiProperty() slotMode!: string;
  @ApiProperty() maxCapacity!: number;
  @ApiProperty() bookedCount!: number;
  @ApiProperty() remainingCapacity!: number;
  @ApiProperty() delayMinutes!: number;
  @ApiProperty() queueStatus!: string;
  @ApiProperty() queueMode!: string;
  @ApiPropertyOptional() priorityPolicy?: Record<string, any> | null;
  @ApiProperty() queueVersion!: number;
  @ApiProperty({ type: [QueueEntryViewDto] }) entries!: QueueEntryViewDto[];
}

export class PatientQueueStatusDto {
  @ApiProperty() appointmentId!: string;
  @ApiProperty() slotId!: string;
  @ApiPropertyOptional() queueNumber?: number | null;
  @ApiPropertyOptional() currentPosition?: number | null;
  @ApiProperty() patientsAhead!: number;
  @ApiProperty() status!: string;
  @ApiProperty() queueStatus!: string;
  @ApiProperty() delayMinutes!: number;
  @ApiPropertyOptional() etaStartUtc?: string | null;
  @ApiPropertyOptional() etaEndUtc?: string | null;
  @ApiPropertyOptional() etaConfidenceMinutes?: number;
  @ApiProperty() extendsBeyondWindow!: boolean;
  @ApiProperty() estimatedRangeDisclaimer!: string;
  @ApiProperty() queueVersion!: number;
}
