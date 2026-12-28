import {
  DoctorProfileEntity,
  DoctorQualificationEntity,
  DoctorCertificationEntity,
  DoctorExperienceEntity,
  DoctorDocumentEntity,
  DoctorScheduleSlotEntity,
  DoctorHistoryEntity,
  DoctorAuditLogEntity,
} from '../entities/doctor.entity';
import {
  DoctorPatientsQueryDto,
  CreateDoctorPrescriptionDto,
  CreateDoctorVitalsDto,
  UpdatePrescriptionDto,
  CreateHospitalAdmissionDto,
} from '../../presentation/dto/doctor-patient-management.dto';
import { DoctorRegisterPatientDto } from '../../presentation/dto/doctor-register-patient.dto';

export interface IDoctorRepository {
  findProfileByUserId(userId: string): Promise<DoctorProfileEntity | null>;

  createDoctor(data: any): Promise<DoctorProfileEntity>;
  findDoctorById(id: string, includeDeleted?: boolean): Promise<DoctorProfileEntity | null>;
  findDoctorByRegistrationNumber(registrationNumber: string): Promise<DoctorProfileEntity | null>;
  findDoctorByLicenseNumber(licenseNumber: string): Promise<DoctorProfileEntity | null>;
  findDoctorByProviderIdentifier(providerIdentifier: string): Promise<DoctorProfileEntity | null>;
  findDoctors(includeDeleted?: boolean, page?: number, limit?: number, filterVerified?: boolean, practiceType?: string): Promise<DoctorProfileEntity[]>;
  findPendingDoctors(): Promise<DoctorProfileEntity[]>;
  updateDoctor(id: string, data: any): Promise<DoctorProfileEntity>;
  updateProfessionalCredentials?(
    id: string,
    data: {
      deaLicense?: string | null;
      educationCredit?: string | null;
      certificationsText?: string | null;
      npdbLetters?: string | null;
      personalNpi?: string | null;
      groupNpi?: string | null;
      einNumber?: string | null;
    },
  ): Promise<DoctorProfileEntity>;
  softDeleteDoctor(id: string): Promise<void>;
  searchDoctors(query: string, filterVerified?: boolean, practiceType?: string): Promise<DoctorProfileEntity[]>;
  getVerifiedCategoryCounts(): Promise<{
    all: number;
    medical: number;
    veterinary: number;
    dental: number;
    vision: number;
    byPracticeType: Record<string, number>;
  }>;

  addQualification(doctorProfileId: string, data: any): Promise<DoctorQualificationEntity>;
  addCertification(doctorProfileId: string, data: any): Promise<DoctorCertificationEntity>;
  addExperience(doctorProfileId: string, data: any): Promise<DoctorExperienceEntity>;
  attachDocument(doctorProfileId: string, data: any): Promise<DoctorDocumentEntity>;
  findDocumentsByDoctorId(doctorProfileId: string): Promise<DoctorDocumentEntity[]>;
  findDocumentById?(docId: string): Promise<DoctorDocumentEntity | null>;
  deleteDocument?(docId: string): Promise<void>;

  findSlotsByDoctorId(doctorProfileId: string): Promise<DoctorScheduleSlotEntity[]>;

  createHistory(doctorProfileId: string, data: {
    action: string;
    previousStatus?: string;
    newStatus: string;
    reason?: string;
    performedBy?: string;
  }): Promise<DoctorHistoryEntity>;

  findHistoryByDoctorId(doctorProfileId: string): Promise<DoctorHistoryEntity[]>;

  createAuditLog(data: {
    doctorProfileId: string;
    action: string;
    performedBy?: string;
    details?: string;
  }): Promise<DoctorAuditLogEntity>;

  getSpecialties?(activeOnly?: boolean, search?: string, practiceType?: string): Promise<any[]>;
  addSpecialty?(name: string, description?: string): Promise<any>;
  updateSpecialty?(id: string, data: any): Promise<any>;
  deleteSpecialty?(id: string): Promise<any>;

  getStatistics(): Promise<{
    totalDoctors: number;
    verifiedDoctors: number;
    pendingDoctors: number;
    suspendedDoctors: number;
  }>;

  findPatientProfileById(patientProfileId: string): Promise<any | null>;
  findPatientProfileByUserId?(userId: string): Promise<any | null>;
  getDoctorRatingSummary?(doctorProfileId: string, patientProfileId?: string | null): Promise<{
    doctorProfileId: string;
    averageRating: number | null;
    totalRatings: number;
    myRating: number | null;
  }>;
  upsertDoctorRating?(doctorProfileId: string, patientProfileId: string, rating: number): Promise<{
    doctorProfileId: string;
    averageRating: number | null;
    totalRatings: number;
    myRating: number | null;
  }>;
  getDoctorActiveFacilityIds(doctorId: string): Promise<string[]>;
  getUserFacilityIds(userId: string): Promise<string[]>;
  verifyDoctorPatientAccess(
    doctorId: string,
    doctorUserId: string,
    patientProfileId: string,
    activeFacilityIds: string[],
    options?: {
      includeAppointment?: boolean;
      recordId?: string;
      familyMemberId?: string | null;
    },
  ): Promise<{
    isAuthorized: boolean;
    authSource?: string;
    scopeRecordId?: string;
    scopedRecordIds?: string[];
    reason?: string;
  }>;
  findPatientMedicalRecords(
    patientProfileId: string,
    options: {
      page?: number;
      limit?: number;
      status?: string;
      startDate?: Date;
      endDate?: Date;
      includeArchived?: boolean;
      scopedRecordId?: string;
      scopedRecordIds?: string[];
      skipPagination?: boolean;
      excludePet?: boolean;
      familyMemberId?: string | null;
    },
  ): Promise<{ items: any[]; total: number }>;
  getPatientTimeline(
    patientProfileId: string,
    options: {
      page?: number;
      limit?: number;
      scopedRecordId?: string;
      scopedRecordIds?: string[];
      excludePet?: boolean;
      familyMemberId?: string | null;
    },
  ): Promise<{ items: any[]; total: number }>;
  createMedicalRecordAuditLog(data: {
    action: string;
    performedBy: string;
    details: string;
    ipAddress?: string;
    medicalRecordId?: string;
  }): Promise<any>;
  createMedicalRecord(patientProfileId: string, data: any): Promise<any>;
  findMedicalRecordById(recordId: string): Promise<any | null>;
  updateMedicalRecord(recordId: string, data: any): Promise<any>;
  createSecurityAuditLog(data: {
    userId?: string;
    action: string;
    resource: string;
    resourceId?: string;
    result: string;
    details?: string;
    ipAddress?: string;
  }): Promise<any>;

  findAuthorizedPatients(
    doctorId: string,
    doctorUserId: string,
    activeFacilityIds: string[],
    query: DoctorPatientsQueryDto,
  ): Promise<{ items: any[]; total: number }>;

  findPatientDetailsForDoctor(patientProfileId: string): Promise<any | null>;

  findPatientPrescriptions(
    patientProfileId: string,
    options: { page?: number; limit?: number; familyMemberId?: string | null },
  ): Promise<{ items: any[]; total: number }>;

  createPatientPrescription(
    patientProfileId: string,
    doctor: any,
    data: CreateDoctorPrescriptionDto,
  ): Promise<any>;

  findPatientVitals(
    patientProfileId: string,
    options: { page?: number; limit?: number; familyMemberId?: string | null },
  ): Promise<{ items: any[]; total: number }>;

  createPatientVitals(
    patientProfileId: string,
    doctor: any,
    data: CreateDoctorVitalsDto,
  ): Promise<any>;

  findPrescriptionById(prescriptionId: string): Promise<any | null>;

  updatePrescription(prescriptionId: string, data: any): Promise<any>;

  refillPrescriptionAtomic(prescriptionId: string, newNotes: string, auditData: any): Promise<any>;

  sendPrescriptionNotification(params: {
    prescriptionId: string;
    recipientUserId: string;
    title: string;
    message: string;
    metadata: string;
  }): Promise<{ notificationId: string; alreadySent: boolean; status: string }>;

  savePrescriptionToMedicalRecord(params: {
    prescriptionId: string;
    patientProfileId: string;
    familyMemberId?: string | null;
    sourceType?: string;
    isVerified?: boolean;
    title: string;
    chiefComplaint?: string;
    clinicalNotes: string;
    treatmentPlan?: string;
    createdById: string;
  }): Promise<{ medicalRecordId: string; alreadySaved: boolean }>;

  findPatientAdmissions(
    patientProfileId: string,
    options: { page?: number; limit?: number; familyMemberId?: string | null },
  ): Promise<{ items: any[]; total: number }>;

  createPatientAdmission(
    patientProfileId: string,
    doctor: any,
    data: CreateHospitalAdmissionDto,
  ): Promise<any>;

  registerPatientByDoctor(
    doctor: any,
    dto: DoctorRegisterPatientDto,
  ): Promise<any>;

  updatePatientPhoto(
    patientProfileId: string,
    photoUrl: string | null,
    photoKey: string | null,
  ): Promise<any>;

  updatePatientClinicalAlerts(
    patientProfileId: string,
    data: { knownAllergies?: string[]; chronicConditions?: string[]; disabilities?: string[] },
  ): Promise<any>;
}
