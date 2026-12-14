export enum AppointmentStatus {
  SCHEDULED = 'SCHEDULED',
  CONFIRMED = 'CONFIRMED',
  IN_PROGRESS = 'IN_PROGRESS',
  COMPLETED = 'COMPLETED',
  CANCELLED = 'CANCELLED',
  RESCHEDULED = 'RESCHEDULED',
  NO_SHOW = 'NO_SHOW',
}

export enum AppointmentType {
  IN_PERSON = 'IN_PERSON',
  TELECONSULTATION = 'TELECONSULTATION',
  HOME_VISIT = 'HOME_VISIT',
}

export class AppointmentEntity {
  id!: string;
  appointmentNumber!: string;
  patientProfileId!: string;
  doctorProfileId!: string;
  facilityId?: string | null;
  scheduleId?: string | null;
  slotId?: string | null;
  appointmentDate!: Date;
  startTime!: string;
  endTime!: string;
  durationMinutes!: number;
  type!: AppointmentType;
  status!: AppointmentStatus;
  reason?: string | null;
  notes?: string | null;
  bookedBy?: string | null;
  cancelledAt?: Date | null;
  cancellationReason?: string | null;
  cancelledBy?: string | null;
  rescheduledFromId?: string | null;
  petId?: string | null;
  timezone?: string | null;
  isDeleted!: boolean;
  createdAt!: Date;
  updatedAt!: Date;

  pet?: {
    id: string;
    name: string;
    species: string;
    breed?: string | null;
    gender?: string | null;
    age?: number | null;
    dob?: string | null;
    weight?: number | null;
    microchipId?: string | null;
    ownerUserId?: string | null;
  };

  patientProfile?: {
    id: string;
    firstName: string;
    lastName: string;
    mrn?: string | null;
    gender?: string | null;
    dateOfBirth?: Date | null;
    user?: {
      phone?: string | null;
      email?: string | null;
    };
  };

  doctorProfile?: {
    id: string;
    firstName: string;
    lastName: string;
    fullName?: string | null;
    specialization?: string | null;
    registrationNumber?: string | null;
    clinicalPracticeType?: string | null;
    profilePhotoUrl?: string | null;
    user?: {
      phone?: string | null;
      email?: string | null;
    };
  };

  facility?: {
    id: string;
    name: string;
    address?: string | null;
    streetAddress?: string | null;
    city?: string | null;
    state?: string | null;
    country?: string | null;
    pinCode?: string | null;
    phone?: string | null;
    emergencyPhone?: string | null;
    timezone?: string | null;
    latitude?: number | null;
    longitude?: number | null;
  };

  slot?: {
    id: string;
    slotDate: Date;
    startTime: string;
    endTime: string;
    status: string;
  };
}
