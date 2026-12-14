import { PetRecord, PetVaccination, PetClinicalRecord } from '../entities/pet.entity';

export interface PetSpeciesRecord {
  id: string;
  name: string;
  label: string;
  isActive: boolean;
  createdAt: Date;
  updatedAt: Date;
}

export interface PetFilterOptions {
  ownerUserId?: string;
  veterinarianId?: string;
  facilityIds?: string[];
  species?: string;
  search?: string;
  page?: number;
  limit?: number;
}

export interface VeterinaryPetOwner {
  id: string;
  name: string | null;
  phone: string | null;
  email: string | null;
  animals: { id: string; name: string; species: string }[];
}

export interface VeterinaryPetOwnerPage {
  items: VeterinaryPetOwner[];
  hasMore: boolean;
}

export interface PetDocumentAttachmentRecord {
  id: string;
  fileName: string;
  originalName?: string | null;
  mimeType: string;
  fileSize?: number | null;
  category?: string | null;
  virusScanStatus?: string | null;
}

export interface PetDocumentRecord {
  id: string;
  petId: string;
  title: string;
  category: 'CLINICAL_RECORD' | 'MEDICAL_RECORD' | 'VACCINATION';
  recordType: string;
  documentType?: string | null;
  documentDate?: string | null;
  sourceType?: string | null;
  status?: string | null;
  isVerified?: boolean | null;
  description?: string | null;
  notes?: string | null;
  clinicalNotes?: string | null;
  chiefComplaint?: string | null;
  treatmentPlan?: string | null;
  followUpInstructions?: string | null;
  recordDate?: string | null;
  facilityName?: string | null;
  doctorName?: string | null;
  extractedData?: Record<string, any> | null;
  createdAt: Date;
  attachments: PetDocumentAttachmentRecord[];
}

export interface PetDocumentAttachmentFileRecord {
  id: string;
  medicalRecordId: string;
  petId: string;
  fileName: string;
  originalName: string;
  mimeType: string;
  fileSize: number;
  storageKey: string;
}

export interface IPetRepository {
  findVeterinaryPetOwners(doctorUserId: string, page: number, limit: number): Promise<VeterinaryPetOwnerPage>;
  createPet(pet: Omit<PetRecord, 'id' | 'createdAt' | 'updatedAt' | 'vaccinations' | 'clinicalRecords'>): Promise<PetRecord>;
  getPetDocuments?(petId: string, category?: string): Promise<PetDocumentRecord[]>;
  findPetDocumentAttachment?(
    petId: string,
    documentId: string,
    attachmentId: string,
  ): Promise<PetDocumentAttachmentFileRecord | null>;
  findPets(filters: PetFilterOptions): Promise<{ data: PetRecord[]; total: number; page: number; limit: number }>;
  findPetsForVeterinarian(
    doctorUserId: string,
    filters?: Omit<PetFilterOptions, 'veterinarianId' | 'facilityIds'>,
  ): Promise<{ data: PetRecord[]; total: number; page: number; limit: number }>;
  hasVeterinaryPetAccess(doctorUserId: string, petId: string): Promise<boolean>;
  findPetById(id: string): Promise<PetRecord | null>;
  updatePet(id: string, updates: Partial<PetRecord>): Promise<PetRecord | null>;
  deletePet(id: string): Promise<boolean>;
  addVaccination(petId: string, vaccination: Omit<PetVaccination, 'id' | 'createdAt'>): Promise<PetVaccination | null>;
  getVaccinations(petId: string): Promise<PetVaccination[]>;
  addClinicalRecord(petId: string, record: Omit<PetClinicalRecord, 'id' | 'createdAt'>): Promise<PetClinicalRecord | null>;
  getClinicalRecords(petId: string): Promise<PetClinicalRecord[]>;

  // Dynamic Species methods
  findSpecies(activeOnly?: boolean): Promise<PetSpeciesRecord[]>;
  findSpeciesByName(name: string): Promise<PetSpeciesRecord | null>;
  createSpecies(data: { name: string; label: string; isActive?: boolean }): Promise<PetSpeciesRecord>;
  updateSpecies(id: string, updates: { label?: string; isActive?: boolean }): Promise<PetSpeciesRecord | null>;
}

