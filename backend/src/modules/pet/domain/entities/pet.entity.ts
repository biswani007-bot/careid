export interface PetVaccination {
  id: string;
  petId: string;
  vaccineName: string;
  administeredDate: string;
  dueDate?: string | null;
  dose?: string | null;
  batchNumber?: string | null;
  veterinarian?: string | null;
  clinicName?: string | null;
  notes?: string | null;
  doctorId?: string | null;
  appointmentId?: string | null;
  clinicalRecordId?: string | null;
  source?: string | null;
  createdAt: Date;
  updatedAt?: Date;
}

export interface PetClinicalRecord {
  id: string;
  petId: string;
  doctorId: string;
  doctorName?: string;
  appointmentId?: string | null;
  diagnosis: string;
  treatmentPlan?: string | null;
  notes?: string | null;
  weightKg?: number | null;
  temperatureC?: number | null;
  createdAt: Date;
  updatedAt?: Date;
}

export interface PetRecord {
  id: string;
  ownerUserId: string;
  name: string;
  species: string;
  breed?: string | null;
  age?: number | null;
  dob?: string | null;
  gender?: string | null;
  weight?: number | null;
  microchipId?: string | null;
  notes?: string | null;
  photoKey?: string | null;
  photoUrl?: string | null;
  isDeleted?: boolean;
  deletedAt?: Date | null;
  ownerName?: string | null;
  ownerPhone?: string | null;
  ownerEmail?: string | null;
  vaccinations: PetVaccination[];
  clinicalRecords?: PetClinicalRecord[];
  createdAt: Date;
  updatedAt: Date;
}

