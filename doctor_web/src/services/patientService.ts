/**
 * CareID Doctor Web - Patient Module Backend API Service
 * 
 * Source of Truth: Postman Collection (CareID-Staging.postman_collection.json)
 * - 04. Admin Portal:
 *   - GET /api/v1/admin/patients
 *   - GET /api/v1/admin/patients/:patientId
 *   - GET /api/v1/admin/patients/:patientId/medical-records
 *   - GET /api/v1/admin/patients/:patientId/medical-records/timeline
 * - 05. Doctor Portal:
 *   - GET /api/v1/doctors/patients/:patientProfileId/medical-records
 *   - GET /api/v1/doctors/patients/:patientProfileId/medical-records/timeline
 *   - POST /api/v1/doctors/patients/:patientProfileId/medical-records
 *   - POST /api/v1/doctors/patients/:patientProfileId/encounters
 *   - PUT /api/v1/doctors/patients/:patientProfileId/medical-records/:recordId
 * - 10. Appointments:
 *   - GET /api/v1/appointments/doctor/me
 *   - GET /api/v1/appointments
 * - 19. Insurance:
 *   - GET /api/v1/patients/:patientId/insurance-cards
 * - 20. Reports:
 *   - GET /api/v1/reports
 */

import { apiClient, ApiResponse, ApiError } from './apiClient';
import { authService } from './authService';
import {
  buildMedicalRecordsUrl,
  buildPatientProfileUrl,
  buildTimelineUrl,
  buildVitalsUrl,
  extractFamilyMemberIdFromTarget,
  getSubjectCompositeKey,
  stripFamilyPrefix,
} from '@/utils/clinicalSubject';
import patientAvatarHero from '@/assets/avatars/patient-avatar-hero.png';
import patientAvatarMale from '@/assets/avatars/patient-avatar-male.png';

// --- Patient Photo Resolution & Authenticated Streaming ---

const photoBlobCache = new Map<string, string>();

/**
 * Returns default patient avatar asset based on gender.
 */
export function getDefaultPatientAvatar(gender?: string | null): string {
  return gender?.toLowerCase() === 'female' ? patientAvatarHero : patientAvatarMale;
}

/**
 * Resolves a raw patient photo URL from backend.
 * Handles:
 * - Relative paths (e.g. /api/v1/patients/me/photo/file/...)
 * - Prepending VITE_API_BASE_URL without duplicating path segments
 * - Filtering out non-existent placeholder hosts (like storage.healthvault360.com)
 */
export function resolvePatientPhotoUrl(rawUrl?: string | null): string | null {
  if (!rawUrl || typeof rawUrl !== 'string' || !rawUrl.trim()) return null;
  const trimmed = rawUrl.trim();
  if (trimmed.startsWith('data:') || trimmed.startsWith('blob:')) return trimmed;
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    if (trimmed.includes('storage.healthvault360.com')) return null;
    return trimmed;
  }
  const baseUrl = (typeof import.meta !== 'undefined' && import.meta.env?.VITE_API_BASE_URL) || 'https://careapi.vnvision.in';
  const cleanBase = baseUrl.replace(/\/+$/, '');
  const cleanPath = trimmed.startsWith('/') ? trimmed : `/${trimmed}`;
  return `${cleanBase}${cleanPath}`;
}

/**
 * Loads a patient photo URL with authentication if required, returning a local blob URL.
 * If public or already blob/data, returns as is. If fetch fails, returns null.
 */
export async function loadAuthenticatedPhotoUrl(
  photoUrl?: string | null,
  tokenOverride?: string
): Promise<string | null> {
  if (!photoUrl) return null;
  const resolved = resolvePatientPhotoUrl(photoUrl);
  if (!resolved) return null;

  if (resolved.startsWith('blob:') || resolved.startsWith('data:')) {
    return resolved;
  }

  const apiBase = (typeof import.meta !== 'undefined' && import.meta.env?.VITE_API_BASE_URL) || 'https://careapi.vnvision.in';
  const isBackendProtected = resolved.includes('/api/v1/') || resolved.startsWith(apiBase);

  if (!isBackendProtected) {
    return resolved;
  }

  if (photoBlobCache.has(resolved)) {
    return photoBlobCache.get(resolved)!;
  }

  try {
    const token = tokenOverride || authService.getAccessToken();
    const headers: Record<string, string> = {};
    if (token) {
      headers['Authorization'] = `Bearer ${token}`;
    }
    const res = await fetch(resolved, { headers });
    if (!res.ok) {
      return null;
    }
    const blob = await res.blob();
    if (!blob || blob.size === 0 || !blob.type.startsWith('image/')) {
      return null;
    }
    const blobUrl = URL.createObjectURL(blob);
    photoBlobCache.set(resolved, blobUrl);
    return blobUrl;
  } catch {
    return null;
  }
}

/**
 * Revokes cached blob URLs and clears the cache for a given photoUrl or all photos.
 */
export function invalidatePhotoCache(photoUrl?: string | null): void {
  if (photoUrl) {
    const resolved = resolvePatientPhotoUrl(photoUrl);
    if (resolved && photoBlobCache.has(resolved)) {
      const existing = photoBlobCache.get(resolved);
      if (existing && existing.startsWith('blob:')) {
        try {
          URL.revokeObjectURL(existing);
        } catch {
          // ignore revoke failures
        }
      }
      photoBlobCache.delete(resolved);
    }
  } else {
    for (const [, blobUrl] of photoBlobCache.entries()) {
      if (blobUrl && blobUrl.startsWith('blob:')) {
        try {
          URL.revokeObjectURL(blobUrl);
        } catch {
          // ignore revoke failures
        }
      }
    }
    photoBlobCache.clear();
  }
}

// --- Interfaces based strictly on actual Postman & live backend schemas ---

export interface CreatePatientPayload {
  firstName: string;
  lastName: string;
  dateOfBirth: string; // YYYY-MM-DD
  gender: 'MALE' | 'FEMALE' | 'OTHER' | 'Male' | 'Female' | 'Other';
  email?: string;
  phone?: string;
  postalCode?: string;
  residentialAddress?: string;
  photoUrl?: string;
  photoFile?: File;
}

export interface CreatePatientResult {
  patient: PatientProfileDetail;
  message?: string;
  photoUploaded: boolean;
  photoWarning?: string;
}

export interface EmergencyContact {
  id?: string;
  patientProfileId?: string;
  name: string;
  relationship: string;
  phone: string;
  createdAt?: string;
  updatedAt?: string;
}

export interface InsurancePolicySummary {
  id?: string;
  policyNumber: string;
  providerName: string;
  status: string;
}

export interface HealthCardSummary {
  id?: string;
  cardNumber: string;
  status: string;
}

export interface PatientListItem {
  id: string;
  userId?: string;
  subjectType?: 'PATIENT' | 'FAMILY_MEMBER';
  clinicalSubjectType?: 'SELF' | 'FAMILY_MEMBER';
  clinicalSubjectId?: string;
  patientProfileId?: string;
  bookingAccountId?: string;
  familyMemberId?: string | null;
  displayName?: string;
  bookingUserName?: string;
  relationship?: string | null;
  consentStatus?: string | null;
  userName?: string;
  patientNumber?: string;
  mrn?: string;
  firstName: string;
  lastName: string;
  fullName: string;
  dateOfBirth?: string | null;
  gender?: string | null;
  bloodGroup?: string | null;
  heightCm?: number | null;
  weightKg?: number | null;
  nationality?: string | null;
  phone?: string | null;
  email?: string | null;
  photoUrl?: string | null;
  userStatus?: string;
  profileStatus?: string;
  onboardingStep?: number;
  lastVisit?: string;
  status: 'Active' | 'Critical' | 'Waiting' | 'In Consultation' | 'Completed' | 'Draft';
  emergencyContact?: EmergencyContact | null;
  insurancePolicy?: InsurancePolicySummary | null;
  healthCard?: HealthCardSummary | null;
  createdAt?: string;
  updatedAt?: string;
}

export interface PatientPaginationMeta {
  totalItems: number;
  page: number;
  limit: number;
  totalPages: number;
  hasNextPage?: boolean;
  hasPreviousPage?: boolean;
}

export interface PatientListResponse {
  data: PatientListItem[];
  meta: PatientPaginationMeta;
}

export interface PatientAddress {
  line1?: string;
  line2?: string;
  city?: string;
  state?: string;
  district?: string;
  postalCode?: string;
  country?: string;
}

export interface PatientProfileResponse {
  id: string; // Patient Profile ID
  userId?: string;
  patientNumber: string; // Health ID / MRN
  firstName: string;
  lastName: string;
  fullName?: string;
  dateOfBirth: string;
  gender: string;
  bloodGroup?: string | null;
  phoneNumber?: string | null;
  phone?: string | null;
  email?: string | null;
  nationality?: string | null;
  occupation?: string | null;
  maritalStatus?: string | null;
  languages?: string[];
  address?: string | null;
  currentAddress?: PatientAddress | null;
  permanentAddress?: PatientAddress | null;
  photoUrl?: string | null;
  knownAllergies?: string[];
  chronicConditions?: string[];
  disabilities?: string[];
  emergencyContact?: EmergencyContact | null;
  status?: string;
  userStatus?: string;
  profileStatus?: string;
  authSource?: string;
  createdAt?: string;
  updatedAt?: string;
}

export interface PatientProfileDetail extends PatientProfileResponse {
  fullName: string;
  heightCm?: number | null;
  weightKg?: number | null;
  subjectType?: 'PATIENT' | 'FAMILY_MEMBER';
  clinicalSubjectType?: 'SELF' | 'FAMILY_MEMBER';
  clinicalSubjectId?: string;
  patientProfileId?: string;
  bookingAccountId?: string;
  familyMemberId?: string | null;
  displayName?: string;
  bookingUserName?: string;
  relationship?: string | null;
  consentStatus?: string | null;
  knownAllergies: string[];
  chronicConditions: string[];
  currentMedications?: Array<{
    name: string;
    strength?: string;
    dosage?: string;
    frequency?: string;
    timing?: string;
  }>;
  previousSurgeries?: Array<{
    name: string;
    month?: string;
    year?: string;
  }>;
  familyHealthHistory?: string[];
  userStatus?: string;
  profileStatus?: string;
  onboardingStep?: number;
  currentAddressLine1?: string | null;
  currentCity?: string | null;
  currentState?: string | null;
  currentPostalCode?: string | null;
  currentCountry?: string | null;
  insurancePolicy?: InsurancePolicySummary | null;
  healthCard?: HealthCardSummary | null;
  vitals?: {
    bp?: string;
    bpUnit?: string;
    hr?: string;
    hrUnit?: string;
    temp?: string;
    tempUnit?: string;
    spo2?: string;
    spo2Unit?: string;
    resp?: string;
    respUnit?: string;
    bmi?: string;
    lastUpdated?: string;
  };
}

export interface MedicalAttachment {
  id: string;
  medicalRecordId: string;
  patientProfileId: string;
  fileName: string;
  originalName: string;
  fileSize: number;
  mimeType: string;
  category: string;
  storageUrl?: string;
  version?: number;
  virusScanStatus?: string;
  checksum?: string;
  createdAt: string;
  updatedAt: string;
}

export interface MedicalRecord {
  id: string;
  patientProfileId: string;
  familyMemberId?: string | null;
  recipientType?: 'SELF' | 'FAMILY_MEMBER' | string;
  clinicalSubjectType?: 'SELF' | 'FAMILY_MEMBER' | string;
  clinicalSubjectId?: string;
  reportType?: 'IMAGING' | 'CLINICAL_REPORT' | 'LAB_REPORT' | string;
  title: string;
  chiefComplaint?: string;
  clinicalNotes?: string;
  treatmentPlan?: string;
  followUpInstructions?: string;
  status: 'DRAFT' | 'PRELIMINARY' | 'FINAL' | 'AMENDED' | 'ARCHIVED' | string;
  isDeleted?: boolean;
  encounters?: Array<{
    id?: string;
    encounterType?: string;
    encounterDate?: string;
    facilityName?: string;
    providerName?: string;
    notes?: string;
    [key: string]: unknown;
  }>;
  diagnoses?: Array<{
    description: string;
    code: string;
    type: string;
    status: string;
  }>;
  vitalSigns?: Array<{
    systolicBp?: number;
    diastolicBp?: number;
    pulseBpm?: number;
    respirationRate?: number;
    temperatureC?: number;
    bloodSugarMgDl?: number;
    oxygenSaturation?: number;
    recordedAt?: string;
  }>;
  procedures?: Array<{
    name: string;
    code: string;
    performedAt: string;
    notes?: string;
  }>;
  category?: string;
  subCategory?: string;
  attachments?: MedicalAttachment[];
  facility?: string;
  facilityName?: string;
  doctorName?: string;
  providerName?: string;
  isVerified?: boolean;
  verificationStatus?: string;
  encounter?: Record<string, unknown>;
  addenda?: ClinicalAddendum[];
  createdById?: string;
  createdAt: string;
  updatedAt: string;
}

export interface ClinicalAddendum {
  id: string;
  medicalRecordId: string;
  authorDoctorId: string;
  authorName: string;
  addendumNotes: string;
  createdAt: string;
}

export interface TimelineEvent {
  id: string;
  eventType: 'ATTACHMENT' | 'MEDICAL_RECORD' | 'ENCOUNTER' | string;
  title: string;
  category?: string;
  status?: string;
  date: string;
  details?: {
    originalName?: string;
    fileSize?: number;
    mimeType?: string;
    category?: string;
    virusScanStatus?: string;
    encounters?: Array<{
    id?: string;
    encounterType?: string;
    encounterDate?: string;
    facilityName?: string;
    providerName?: string;
    notes?: string;
    [key: string]: unknown;
  }>;
    diagnoses?: unknown[];
  };
}

export interface CreateMedicalRecordDto {
  title: string;
  chiefComplaint?: string;
  clinicalNotes?: string;
  treatmentPlan?: string;
  followUpInstructions?: string;
  status?: 'DRAFT' | 'PRELIMINARY' | 'FINAL' | 'AMENDED' | 'ARCHIVED' | string;
  encounter?: {
    providerName?: string;
    facilityName?: string;
    encounterType?: string;
    encounterDate?: string;
  };
  diagnoses?: Array<{
    description: string;
    code?: string;
    type?: string;
    status?: string;
  }>;
  vitalSigns?: {
    heightCm?: number;
    weightKg?: number;
    systolicBp?: number;
    diastolicBp?: number;
    pulseBpm?: number;
    respirationRate?: number;
    temperatureC?: number;
    bloodSugarMgDl?: number;
    oxygenSaturation?: number;
  };
  procedures?: Array<{
    name: string;
    code?: string;
    performedAt?: string;
    notes?: string;
  }>;
  attachments?: Array<{
    fileName: string;
    originalName?: string;
    fileSize: number;
    mimeType: string;
    storageUrl?: string;
    storageKey?: string;
    category?: string;
    checksum?: string;
  }>;
}

export interface PatientFilterParams {
  q?: string;
  page?: number;
  limit?: number;
  gender?: string;
  bloodGroup?: string;
  status?: string;
  activeTab?: 'all' | 'active' | 'today';
}

const STORAGE_KEYS = {
  RECENTLY_VIEWED: 'careid_recently_viewed_patients',
  RECENT_SEARCHES: 'careid_recent_patient_searches',
};

/**
 * Checks whether two patient objects refer to the same clinical subject
 * (strictly isolating guardian vs family member subjects even when sharing patientProfileId).
 */
export function isSamePatient(
  a?: {
    id?: string;
    userId?: string;
    mrn?: string;
    patientNumber?: string;
    subjectType?: string;
    clinicalSubjectType?: string;
    patientProfileId?: string;
    bookingAccountId?: string;
    familyMemberId?: string | null;
  } | null,
  b?: {
    id?: string;
    userId?: string;
    mrn?: string;
    patientNumber?: string;
    subjectType?: string;
    clinicalSubjectType?: string;
    patientProfileId?: string;
    bookingAccountId?: string;
    familyMemberId?: string | null;
  } | null
): boolean {
  if (!a || !b) return false;
  const fmA = extractFamilyMemberIdFromTarget(a.id, a.familyMemberId);
  const fmB = extractFamilyMemberIdFromTarget(b.id, b.familyMemberId);
  const isFamA = Boolean(fmA) || a.subjectType === 'FAMILY_MEMBER' || a.clinicalSubjectType === 'FAMILY_MEMBER';
  const isFamB = Boolean(fmB) || b.subjectType === 'FAMILY_MEMBER' || b.clinicalSubjectType === 'FAMILY_MEMBER';

  if (isFamA !== isFamB) return false;
  if (isFamA && isFamB) {
    if (fmA && fmB) return fmA.toLowerCase() === fmB.toLowerCase();
    return getSubjectCompositeKey(a) === getSubjectCompositeKey(b);
  }

  if (a.id && b.id && a.id === b.id) return true;
  if (a.userId && b.userId && a.userId === b.userId) return true;
  if (a.mrn && b.mrn && a.mrn === b.mrn) return true;
  if (a.patientNumber && b.patientNumber && a.patientNumber === b.patientNumber) return true;
  if (a.mrn && b.patientNumber && a.mrn === b.patientNumber) return true;
  if (a.patientNumber && b.mrn && a.patientNumber === b.mrn) return true;
  return false;
}

/**
 * Normalizes either PatientProfileDetail or PatientListItem into a standard PatientListItem
 * for safe persistence in Recently Viewed storage without losing fresh profile data.
 */
export function normalizeToListItem(
  patient: PatientListItem | PatientProfileDetail,
  existing?: PatientListItem
): PatientListItem {
  const fullName =
    patient.fullName && patient.fullName.trim()
      ? patient.fullName.trim()
      : `${patient.firstName || ''} ${patient.lastName || ''}`.trim() ||
        existing?.fullName ||
        'Patient Record';

  const mrn =
    ('mrn' in patient && patient.mrn)
      ? patient.mrn
      : (patient.patientNumber || existing?.mrn || existing?.patientNumber || 'CAREID-PT');

  const status =
    ('status' in patient && patient.status)
      ? (patient.status as PatientListItem['status'])
      : (existing?.status || 'Active');

  const lastVisit =
    ('lastVisit' in patient && patient.lastVisit)
      ? patient.lastVisit
      : existing?.lastVisit;

  const familyMemberId = patient.familyMemberId ?? existing?.familyMemberId ?? null;
  const subjectType: 'PATIENT' | 'FAMILY_MEMBER' =
    patient.subjectType ||
    existing?.subjectType ||
    (familyMemberId ? 'FAMILY_MEMBER' : 'PATIENT');
  const clinicalSubjectType: 'SELF' | 'FAMILY_MEMBER' =
    patient.clinicalSubjectType ||
    existing?.clinicalSubjectType ||
    (subjectType === 'FAMILY_MEMBER' ? 'FAMILY_MEMBER' : 'SELF');
  const patientProfileId =
    patient.patientProfileId ||
    existing?.patientProfileId ||
    (subjectType === 'PATIENT' ? patient.id : undefined);
  const bookingAccountId =
    patient.bookingAccountId ||
    existing?.bookingAccountId ||
    patientProfileId;
  const clinicalSubjectId =
    patient.clinicalSubjectId ||
    existing?.clinicalSubjectId ||
    (familyMemberId || patient.id);

  return {
    id: patient.id,
    userId: patient.userId || existing?.userId,
    subjectType,
    clinicalSubjectType,
    clinicalSubjectId,
    patientProfileId,
    bookingAccountId,
    familyMemberId,
    displayName: patient.displayName || existing?.displayName || fullName,
    bookingUserName: patient.bookingUserName || existing?.bookingUserName,
    relationship: patient.relationship ?? existing?.relationship ?? null,
    consentStatus: patient.consentStatus ?? existing?.consentStatus ?? null,
    patientNumber: patient.patientNumber || existing?.patientNumber || mrn,
    mrn,
    firstName: patient.firstName || existing?.firstName || '',
    lastName: patient.lastName || existing?.lastName || '',
    fullName,
    dateOfBirth: patient.dateOfBirth ?? existing?.dateOfBirth,
    gender: patient.gender ?? existing?.gender,
    bloodGroup: patient.bloodGroup ?? existing?.bloodGroup,
    nationality: patient.nationality ?? existing?.nationality,
    phone: patient.phone ?? existing?.phone,
    email: patient.email ?? existing?.email,
    userStatus: patient.userStatus ?? existing?.userStatus,
    profileStatus: patient.profileStatus ?? existing?.profileStatus,
    onboardingStep: patient.onboardingStep ?? existing?.onboardingStep,
    lastVisit,
    status,
    emergencyContact: patient.emergencyContact ?? existing?.emergencyContact,
    insurancePolicy: patient.insurancePolicy ?? existing?.insurancePolicy,
    healthCard: patient.healthCard ?? existing?.healthCard,
    createdAt: patient.createdAt ?? existing?.createdAt,
    updatedAt: patient.updatedAt ?? existing?.updatedAt,
  };
}

export function formatBloodPressureValue(
  rawBp?: unknown,
  systolic?: unknown,
  diastolic?: unknown
): string | undefined {
  if (typeof rawBp === 'string') {
    const cleaned = rawBp.replace(/\s*mmhg\s*$/i, '').trim();
    const match = cleaned.match(/^(\d{2,3})\s*\/\s*(\d{2,3})$/);
    if (match) {
      const sys = Number(match[1]);
      const dia = Number(match[2]);
      if (sys > 0 && dia > 0) {
        return `${sys}/${dia}`;
      }
    }
  }
  const sysNum = Number(systolic);
  const diaNum = Number(diastolic);
  if (Number.isFinite(sysNum) && Number.isFinite(diaNum) && sysNum > 0 && diaNum > 0) {
    return `${Math.round(sysNum)}/${Math.round(diaNum)}`;
  }
  return undefined;
}

// Helper: Calculate age from ISO date of birth
export function calculateAge(dob?: string | null): number | null {
  if (!dob) return null;
  const birthDate = new Date(dob);
  if (isNaN(birthDate.getTime())) return null;
  const today = new Date();
  let age = today.getFullYear() - birthDate.getFullYear();
  const m = today.getMonth() - birthDate.getMonth();
  if (m < 0 || (m === 0 && today.getDate() < birthDate.getDate())) {
    age--;
  }
  return age >= 0 ? age : null;
}

/**
 * Extracts latest vital signs telemetry from authentic medical records
 * with strict timestamp-based prioritization across all structured and clinical note sources.
 * Adheres strictly to non-fabrication rules: Never invents fallback readings.
 */
export function extractLatestVitalsFromRecords(records: MedicalRecord[]): PatientProfileDetail['vitals'] | undefined {
  if (!records || records.length === 0) return undefined;

  let latestBp: string | undefined = undefined;
  let latestBpDate = 0;
  let latestHr: string | undefined = undefined;
  let latestHrDate = 0;
  let latestSpo2: string | undefined = undefined;
  let latestSpo2Date = 0;
  let latestTemp: string | undefined = undefined;
  let latestTempDate = 0;
  let latestResp: string | undefined = undefined;
  let latestRespDate = 0;
  let mostRecentTimestamp = 0;

  for (const rec of records) {
    const recObj = rec as unknown as Record<string, unknown>;
    const recTime = new Date(rec.updatedAt || rec.createdAt || 0).getTime();

    // 1. Gather all potential structured vital sources within this record
    const vsSources: Array<{ vs: Record<string, unknown>; fallbackTime: number }> = [];

    const rawVs =
      recObj.vitalSigns ||
      recObj.vitals ||
      (recObj.encounter as Record<string, unknown> | undefined)?.vitalSigns;

    if (Array.isArray(rawVs)) {
      rawVs.forEach((item) => {
        if (item && typeof item === 'object') {
          vsSources.push({ vs: item as Record<string, unknown>, fallbackTime: recTime });
        }
      });
    } else if (rawVs && typeof rawVs === 'object') {
      vsSources.push({ vs: rawVs as Record<string, unknown>, fallbackTime: recTime });
    }

    if (Array.isArray(rec.encounters)) {
      rec.encounters.forEach((enc) => {
        const encObj = enc as Record<string, unknown>;
        if (encObj && typeof encObj === 'object' && encObj.vitalSigns) {
          const encTime = new Date(
            (encObj.encounterDate as string) || (encObj.createdAt as string) || recTime
          ).getTime();
          if (Array.isArray(encObj.vitalSigns)) {
            encObj.vitalSigns.forEach((item) => {
              if (item && typeof item === 'object') {
                vsSources.push({ vs: item as Record<string, unknown>, fallbackTime: encTime });
              }
            });
          } else if (typeof encObj.vitalSigns === 'object') {
            vsSources.push({ vs: encObj.vitalSigns as Record<string, unknown>, fallbackTime: encTime });
          }
        }
      });
    }

    // Process all structured vital entries
    for (const { vs, fallbackTime } of vsSources) {
      const vTime = vs.recordedAt || vs.recorded_at || vs.timestamp || vs.date
        ? new Date(String(vs.recordedAt || vs.recorded_at || vs.timestamp || vs.date)).getTime()
        : fallbackTime;

      if (!isNaN(vTime) && vTime > mostRecentTimestamp) {
        mostRecentTimestamp = vTime;
      }

      // Blood Pressure
      const systolic =
        vs.systolicBp ?? vs.systolic ?? vs.systolic_bp ?? vs.systolicBP;
      const diastolic =
        vs.diastolicBp ?? vs.diastolic ?? vs.diastolic_bp ?? vs.diastolicBP;
      const bpStr = formatBloodPressureValue(vs.bp ?? vs.bloodPressure, systolic, diastolic);

      if (bpStr && vTime >= latestBpDate) {
        latestBp = bpStr;
        latestBpDate = vTime;
      }

      // Heart Rate / Pulse
      const pulse =
        vs.pulseBpm ?? vs.pulse ?? vs.pulse_bpm ?? vs.heartRate ?? vs.heart_rate ?? vs.hr;
      if (pulse !== undefined && pulse !== null && pulse !== '' && vTime >= latestHrDate) {
        latestHr = String(pulse);
        latestHrDate = vTime;
      }

      // SpO2 / Oxygen Saturation
      const spo2 =
        vs.oxygenSaturation ?? vs.oxygen_saturation ?? vs.spo2 ?? vs.spo2_percentage ?? vs.o2Sat ?? vs.o2;
      if (spo2 !== undefined && spo2 !== null && spo2 !== '' && vTime >= latestSpo2Date) {
        latestSpo2 = String(spo2);
        latestSpo2Date = vTime;
      }

      // Temperature
      const temp =
        vs.temperatureC ?? vs.temperature_c ?? vs.temperature ?? vs.temp;
      if (temp !== undefined && temp !== null && temp !== '' && vTime >= latestTempDate) {
        latestTemp = String(temp);
        latestTempDate = vTime;
      }

      // Respiration Rate
      const resp =
        vs.respirationRate ?? vs.respiration_rate ?? vs.respiration ?? vs.resp ?? vs.rr;
      if (resp !== undefined && resp !== null && resp !== '' && vTime >= latestRespDate) {
        latestResp = String(resp);
        latestRespDate = vTime;
      }
    }

    // 2. Parse clinical notes for documented measurements if structured fields are absent or older
    if (rec.clinicalNotes) {
      const bpMatch = rec.clinicalNotes.match(/BP\s*[:=]?\s*(\d{2,3}\/\d{2,3})/i);
      const hrMatch = rec.clinicalNotes.match(/(?:HR|Pulse)\s*[:=]?\s*(\d{2,3})\s*(?:bpm)?/i);
      const spo2Match = rec.clinicalNotes.match(/SpO2\s*[:=]?\s*(\d{2,3})%?/i);
      const tempMatch = rec.clinicalNotes.match(/Temp(?:erature)?\s*[:=]?\s*(\d{2}(?:\.\d)?)\s*(?:°?C)?/i);
      const respMatch = rec.clinicalNotes.match(/(?:RR|Resp(?:iration)?)\s*[:=]?\s*(\d{1,2})\s*(?:bpm)?/i);

      if (bpMatch && recTime >= latestBpDate) {
        latestBp = bpMatch[1];
        latestBpDate = recTime;
        if (recTime > mostRecentTimestamp) mostRecentTimestamp = recTime;
      }
      if (hrMatch && recTime >= latestHrDate) {
        latestHr = hrMatch[1];
        latestHrDate = recTime;
        if (recTime > mostRecentTimestamp) mostRecentTimestamp = recTime;
      }
      if (spo2Match && recTime >= latestSpo2Date) {
        latestSpo2 = spo2Match[1];
        latestSpo2Date = recTime;
        if (recTime > mostRecentTimestamp) mostRecentTimestamp = recTime;
      }
      if (tempMatch && recTime >= latestTempDate) {
        latestTemp = tempMatch[1];
        latestTempDate = recTime;
        if (recTime > mostRecentTimestamp) mostRecentTimestamp = recTime;
      }
      if (respMatch && recTime >= latestRespDate) {
        latestResp = respMatch[1];
        latestRespDate = recTime;
        if (recTime > mostRecentTimestamp) mostRecentTimestamp = recTime;
      }
    }
  }

  // If no readings found at all across any source, return undefined
  if (!latestBp && !latestHr && !latestSpo2 && !latestTemp && !latestResp) {
    return undefined;
  }

  const lastUpdated =
    mostRecentTimestamp > 0
      ? new Date(mostRecentTimestamp).toLocaleDateString(undefined, {
          month: 'short',
          day: 'numeric',
          year: 'numeric',
        })
      : 'Recent';

  return {
    bp: latestBp,
    bpUnit: 'mmHg',
    hr: latestHr,
    hrUnit: 'bpm',
    spo2: latestSpo2,
    spo2Unit: '%',
    temp: latestTemp,
    tempUnit: '°C',
    resp: latestResp,
    respUnit: 'bpm',
    lastUpdated,
  };
}

/**
 * Extracts latest vital signs telemetry from authentic VitalSignsDTO list
 * with strict timestamp-based prioritization.
 */
export function extractLatestVitalsFromVitalsList(vitalsList: VitalSignsDTO[]): PatientProfileDetail['vitals'] | undefined {
  if (!vitalsList || vitalsList.length === 0) return undefined;

  let latestBp: string | undefined;
  let latestBpDate = 0;
  let latestHr: string | undefined;
  let latestHrDate = 0;
  let latestSpo2: string | undefined;
  let latestSpo2Date = 0;
  let latestTemp: string | undefined;
  let latestTempDate = 0;
  let latestResp: string | undefined;
  let latestRespDate = 0;
  let mostRecentTimestamp = 0;

  for (const v of vitalsList) {
    const vTime = new Date(v.recordedAt || v.createdAt || 0).getTime();
    if (!isNaN(vTime) && vTime > mostRecentTimestamp) {
      mostRecentTimestamp = vTime;
    }

    // Blood Pressure
    const bpStr = formatBloodPressureValue(v.bloodPressure, v.systolicBp, v.diastolicBp);
    if (bpStr && vTime >= latestBpDate) {
      latestBp = bpStr;
      latestBpDate = vTime;
    }

    // Heart Rate
    if (v.pulseBpm !== undefined && v.pulseBpm !== null && vTime >= latestHrDate) {
      latestHr = String(v.pulseBpm);
      latestHrDate = vTime;
    }

    // SpO2
    if (v.oxygenSaturation !== undefined && v.oxygenSaturation !== null && vTime >= latestSpo2Date) {
      latestSpo2 = String(v.oxygenSaturation);
      latestSpo2Date = vTime;
    }

    // Temperature
    if (v.temperatureC !== undefined && v.temperatureC !== null && vTime >= latestTempDate) {
      latestTemp = String(v.temperatureC);
      latestTempDate = vTime;
    }

    // Respiration Rate
    if (v.respirationRate !== undefined && v.respirationRate !== null && vTime >= latestRespDate) {
      latestResp = String(v.respirationRate);
      latestRespDate = vTime;
    }
  }

  if (!latestBp && !latestHr && !latestSpo2 && !latestTemp && !latestResp) {
    return undefined;
  }

  const lastUpdated =
    mostRecentTimestamp > 0
      ? new Date(mostRecentTimestamp).toLocaleDateString(undefined, {
          month: 'short',
          day: 'numeric',
          year: 'numeric',
        })
      : 'Recent';

  return {
    bp: latestBp,
    bpUnit: 'mmHg',
    hr: latestHr,
    hrUnit: 'bpm',
    spo2: latestSpo2,
    spo2Unit: '%',
    temp: latestTemp,
    tempUnit: '°C',
    resp: latestResp,
    respUnit: 'bpm',
    lastUpdated,
  };
}

/**
 * Universal safe unwrapper for MedicalRecord arrays regardless of backend envelope nesting
 */
export function unwrapMedicalRecords(rawData: unknown): MedicalRecord[] {
  if (!rawData) return [];
  if (Array.isArray(rawData)) return rawData as MedicalRecord[];
  if (typeof rawData === 'object') {
    const obj = rawData as Record<string, unknown>;
    if (Array.isArray(obj.data)) return obj.data as MedicalRecord[];
    if (Array.isArray(obj.records)) return obj.records as MedicalRecord[];
    if (Array.isArray(obj.items)) return obj.items as MedicalRecord[];
  }
  return [];
}

/**
 * Universal safe unwrapper for TimelineEvent arrays regardless of backend envelope nesting
 */
export function unwrapTimelineEvents(rawData: unknown): TimelineEvent[] {
  if (!rawData) return [];
  if (Array.isArray(rawData)) return rawData as TimelineEvent[];
  if (typeof rawData === 'object') {
    const obj = rawData as Record<string, unknown>;
    if (Array.isArray(obj.data)) return obj.data as TimelineEvent[];
    if (Array.isArray(obj.timeline)) return obj.timeline as TimelineEvent[];
    if (Array.isArray(obj.items)) return obj.items as TimelineEvent[];
  }
  return [];
}

/**
 * Converts a backend TimelineEvent into a full MedicalRecord entity for consistent cross-app display
 */
export function timelineEventToMedicalRecord(
  e: TimelineEvent,
  patientId: string,
  familyMemberId?: string | null
): MedicalRecord {
  const d = (e.details as Record<string, unknown>) || {};
  const resolvedFmId =
    familyMemberId ||
    (typeof d.familyMemberId === 'string' && d.familyMemberId.trim() ? d.familyMemberId.trim() : null);
  return {
    id: e.id,
    patientProfileId: patientId,
    familyMemberId: resolvedFmId,
    recipientType: resolvedFmId ? 'FAMILY_MEMBER' : 'SELF',
    clinicalSubjectType: resolvedFmId ? 'FAMILY_MEMBER' : 'SELF',
    clinicalSubjectId: resolvedFmId || patientId,
    title: e.title || 'Medical Record',
    status: (e.status as MedicalRecord['status']) || 'FINAL',
    createdAt: e.date || new Date().toISOString(),
    updatedAt: e.date || new Date().toISOString(),
    chiefComplaint: (d.chiefComplaint as string) || undefined,
    clinicalNotes: (d.clinicalNotes as string) || undefined,
    treatmentPlan: (d.treatmentPlan as string) || undefined,
    vitalSigns: (d.vitalSigns as MedicalRecord['vitalSigns']) || undefined,
    attachments: (d.attachments as MedicalRecord['attachments']) || undefined,
    facilityName: (d.facilityName as string) || undefined,
    doctorName: (d.providerName as string) || (d.doctorName as string) || undefined,
  };
}

/** Resolve a family-only route through the authorized profile endpoint, never through the guardian fallback. */
export async function resolveRecordBookingId(patientId: string, familyMemberId?: string | null): Promise<string> {
  const id = stripFamilyPrefix(patientId);
  if (!familyMemberId) {
    if (!id || patientId.startsWith('family:')) throw new ApiError(400, 'Clinical subject is missing.', 'BadRequestException');
    return id;
  }
  if (id && id !== familyMemberId && !patientId.startsWith('family:')) return id;
  const response = await apiClient.get<unknown>(buildPatientProfileUrl(`family:${familyMemberId}`));
  const payload = response.data as { data?: Record<string, unknown> } | Record<string, unknown>;
  const profile = (payload?.data || payload) as Record<string, unknown>;
  if (profile?.id !== familyMemberId || profile.familyMemberId !== familyMemberId || profile.recipientType !== 'FAMILY_MEMBER' ||
      typeof profile.patientProfileId !== 'string' || !profile.patientProfileId || profile.patientProfileId === familyMemberId) {
    throw new ApiError(403, 'Clinical subject could not be verified.', 'ForbiddenException');
  }
  return profile.patientProfileId;
}

export const patientService = {
  /**
   * Search and list patients with live server-side integration.
   * Priority 1: GET /api/v1/admin/patients (with server-side filters & pagination)
   * Priority 2: Fallback for Doctor role via GET /api/v1/appointments/doctor/me (extracts assigned patients)
   */
  async listPatients(params: PatientFilterParams = {}): Promise<PatientListResponse> {
    const page = params.page || 1;
    const limit = params.limit || 20;

    // Route to Admin endpoint ONLY if session is explicitly authenticated as Administrator
    if (authService.isUserAdmin()) {
      const queryParts: string[] = [`page=${page}`, `limit=${limit}`];
      if (params.q && params.q.trim()) {
        queryParts.push(`q=${encodeURIComponent(params.q.trim())}`);
      }
      if (params.gender && params.gender !== 'All') {
        queryParts.push(`gender=${encodeURIComponent(params.gender)}`);
      }
      if (params.bloodGroup && params.bloodGroup !== 'All') {
        queryParts.push(`bloodGroup=${encodeURIComponent(params.bloodGroup)}`);
      }
      if (params.status && params.status !== 'All') {
        queryParts.push(`status=${encodeURIComponent(params.status)}`);
      }

      try {
        const response: ApiResponse<unknown> = await apiClient.get<unknown>(
          `/api/v1/admin/patients?${queryParts.join('&')}`
        );

        const rawData = response.data;
        let patientItems: PatientListItem[] = [];
        let meta: PatientPaginationMeta = {
          totalItems: 0,
          page,
          limit,
          totalPages: 1,
          hasNextPage: false,
          hasPreviousPage: false,
        };

        if (Array.isArray(rawData)) {
          patientItems = rawData.map(mapRawPatientToListItem);
          const rawMeta = response.meta as Record<string, unknown> | undefined;
          meta = {
            totalItems: (rawMeta?.totalItems as number) || patientItems.length,
            page: (rawMeta?.page as number) || page,
            limit: (rawMeta?.limit as number) || limit,
            totalPages: (rawMeta?.totalPages as number) || 1,
            hasNextPage: (rawMeta?.hasNextPage as boolean) || false,
            hasPreviousPage: (rawMeta?.hasPreviousPage as boolean) || false,
          };
        } else if (rawData && typeof rawData === 'object') {
          const obj = rawData as Record<string, unknown>;
          if (Array.isArray(obj.data)) {
            patientItems = obj.data.map(mapRawPatientToListItem);
          } else if (Array.isArray(obj.patients)) {
            patientItems = obj.patients.map(mapRawPatientToListItem);
          }
          const objMeta = obj.meta as Record<string, unknown> | undefined;
          if (objMeta) {
            meta = {
              totalItems: (objMeta.totalItems as number) || patientItems.length,
              page: (objMeta.page as number) || page,
              limit: (objMeta.limit as number) || limit,
              totalPages: (objMeta.totalPages as number) || 1,
              hasNextPage: (objMeta.hasNextPage as boolean) || false,
              hasPreviousPage: (objMeta.hasPreviousPage as boolean) || false,
            };
          }
        }

        if (params.activeTab === 'active') {
          patientItems = patientItems.filter((p) => p.status === 'Active' || p.status === 'Completed');
        }

        return { data: patientItems, meta };
      } catch (err: unknown) {
        if (!(err instanceof ApiError && err.statusCode === 403)) {
          throw err;
        }
      }
    }

    // Canonical Doctor Route: Queries doctor's assigned patient panel via /api/v1/appointments/doctor/me
    return await patientService.getDoctorAssignedPatients(params);
  },

  /**
   * Doctor-authorized patient listing: Combines authorized patient panel from /api/v1/doctors/patients
   * with scheduled patient appointments from /api/v1/appointments/doctor/me.
   */
  async getDoctorAssignedPatients(params: PatientFilterParams = {}): Promise<PatientListResponse> {
    const page = params.page || 1;
    const limit = params.limit || 20;

    const patientsMap = new Map<string, PatientListItem>();

    // 1. Fetch authorized patients panel via GET /api/v1/doctors/patients
    try {
      const docPatientsRes = await apiClient.get<Record<string, unknown> | Array<Record<string, unknown>>>('/api/v1/doctors/patients');
      const rawOuter = docPatientsRes.data;
      const docData =
        rawOuter && typeof rawOuter === 'object' && !Array.isArray(rawOuter) && 'data' in rawOuter
          ? (rawOuter as { data: unknown }).data
          : rawOuter;
      const rawList = Array.isArray(docData)
        ? (docData as Array<Record<string, unknown>>)
        : docData && typeof docData === 'object' && Array.isArray((docData as { items?: unknown[] }).items)
          ? ((docData as { items: Array<Record<string, unknown>> }).items)
          : [];

      for (const p of rawList) {
        const familyMemberId = p.familyMemberId ? String(p.familyMemberId).trim() : null;
        const subjectType: 'PATIENT' | 'FAMILY_MEMBER' =
          String(p.subjectType || p.clinicalSubjectType || '').toUpperCase() === 'FAMILY_MEMBER' || familyMemberId
            ? 'FAMILY_MEMBER'
            : 'PATIENT';
        const clinicalSubjectType: 'SELF' | 'FAMILY_MEMBER' =
          subjectType === 'FAMILY_MEMBER' ? 'FAMILY_MEMBER' : 'SELF';
        const patientProfileId = String(p.patientProfileId || p.bookingAccountId || p.id || '');
        const patientId = String(p.id || patientProfileId || familyMemberId || '');
        if (!patientId && !familyMemberId) continue;

        const firstName = String(p.firstName || '');
        const lastName = String(p.lastName || '');
        const rawDisplayName = p.displayName ? String(p.displayName).trim() : '';
        const rawFullName = p.fullName ? String(p.fullName).trim() : '';
        const fullName = rawFullName || rawDisplayName || `${firstName} ${lastName}`.trim() || 'Patient Record';
        const mrn = String(p.patientNumber || p.mrn || 'CAREID-PT');
        const gender = (p.gender as string) || null;
        const phone = (p.phone as string) || null;
        const photoUrl = (p.photoUrl as string) || null;
        const bookingUserName = p.bookingUserName ? String(p.bookingUserName) : (p.guardianName ? String(p.guardianName) : undefined);
        const relationship = p.relationship ? String(p.relationship) : null;
        const consentStatus = p.consentStatus ? String(p.consentStatus) : null;
        const compositeKey = `${subjectType}:${patientProfileId || patientId}:${familyMemberId || 'SELF'}`;

        patientsMap.set(compositeKey, {
          id: patientProfileId || patientId,
          userId: p.userId ? String(p.userId) : undefined,
          subjectType,
          clinicalSubjectType,
          clinicalSubjectId: String(p.clinicalSubjectId || (familyMemberId || patientProfileId || patientId)),
          patientProfileId: patientProfileId || patientId,
          bookingAccountId: String(p.bookingAccountId || patientProfileId || patientId),
          familyMemberId,
          displayName: rawDisplayName || fullName,
          bookingUserName,
          relationship,
          consentStatus,
          patientNumber: mrn,
          mrn,
          firstName,
          lastName,
          fullName,
          dateOfBirth: p.dateOfBirth ? String(p.dateOfBirth) : null,
          gender,
          phone,
          email: p.email ? String(p.email) : null,
          photoUrl: resolvePatientPhotoUrl(photoUrl),
          lastVisit: 'Recent',
          status: p.status === 'ACTIVE' ? 'Active' : 'Completed',
          profileStatus: 'COMPLETED',
        });
      }
    } catch (docErr) {
      console.warn('[patientService] Could not fetch doctor authorized patients list:', docErr);
    }

    // 2. Fetch appointments via GET /api/v1/appointments/doctor/me to update visit info and include any scheduled patients
    try {
      const response = await apiClient.get<unknown>('/api/v1/appointments/doctor/me');
      const outer = response.data;
      const rawAppointments = Array.isArray(outer)
        ? outer
        : outer && typeof outer === 'object' && Array.isArray((outer as { data?: unknown[] }).data)
          ? (outer as { data: unknown[] }).data
          : [];

      for (const appt of rawAppointments as Record<string, unknown>[]) {
        const p = appt.patient as Record<string, unknown> | undefined;
        const fm = appt.familyMember as Record<string, unknown> | undefined;
        const patientProfileId = String(
          appt.bookingAccountId || p?.id || appt.patientProfileId || appt.patientId || ''
        );
        const familyMemberId = appt.familyMemberId
          ? String(appt.familyMemberId).trim()
          : fm?.id
            ? String(fm.id).trim()
            : null;
        const isFamily =
          String(appt.recipientType || appt.clinicalSubjectType || '').toUpperCase() === 'FAMILY_MEMBER' ||
          Boolean(familyMemberId);
        const subjectType: 'PATIENT' | 'FAMILY_MEMBER' = isFamily ? 'FAMILY_MEMBER' : 'PATIENT';

        if (!patientProfileId && !familyMemberId) continue;

        const lastVisit = String(appt.appointmentDate || 'Recent');
        const apptStatus = String(appt.status || 'Active');
        const compositeKey = `${subjectType}:${patientProfileId || familyMemberId}:${familyMemberId || 'SELF'}`;

        if (patientsMap.has(compositeKey)) {
          const existing = patientsMap.get(compositeKey)!;
          existing.lastVisit = lastVisit;
          if (apptStatus === 'CONFIRMED' || apptStatus === 'SCHEDULED' || apptStatus === 'IN_PROGRESS') {
            existing.status = 'Active';
          }
        } else {
          const guardianName =
            (p?.fullName as string) ||
            `${String(p?.firstName || '')} ${String(p?.lastName || '')}`.trim() ||
            undefined;
          const firstName = isFamily
            ? String(fm?.firstName || (fm?.fullName ? String(fm.fullName).split(' ')[0] : '') || '')
            : String(p?.firstName || '');
          const lastName = isFamily
            ? String(fm?.lastName || (fm?.fullName ? String(fm.fullName).split(' ').slice(1).join(' ') : '') || '')
            : String(p?.lastName || '');
          const displayName = isFamily
            ? String(fm?.fullName || appt.patientDisplayName || `${firstName} ${lastName}`.trim() || 'Family Member')
            : String(appt.patientDisplayName || p?.fullName || `${firstName} ${lastName}`.trim() || 'Patient Record');
          const mrn = String(
            (isFamily ? fm?.careIdNumber || fm?.patientNumber : undefined) ||
              p?.mrn ||
              p?.patientNumber ||
              'CAREID-PT'
          );
          const gender = (isFamily ? (fm?.gender as string) : (p?.gender as string)) || null;
          const phone = (isFamily ? (fm?.phone as string) : (p?.phone as string)) || null;
          const photoUrl = (p?.photoUrl as string) || null;

          patientsMap.set(compositeKey, {
            id: patientProfileId || familyMemberId || '',
            subjectType,
            clinicalSubjectType: isFamily ? 'FAMILY_MEMBER' : 'SELF',
            clinicalSubjectId: String(appt.clinicalSubjectId || (familyMemberId || patientProfileId)),
            patientProfileId: patientProfileId || undefined,
            bookingAccountId: patientProfileId || undefined,
            familyMemberId,
            displayName,
            bookingUserName: isFamily ? guardianName : undefined,
            relationship: fm?.relationship ? String(fm.relationship) : null,
            patientNumber: mrn,
            mrn,
            firstName,
            lastName,
            fullName: displayName,
            dateOfBirth: (isFamily ? (fm?.dateOfBirth as string) : (p?.dateOfBirth as string)) || null,
            gender,
            phone,
            photoUrl: isFamily ? null : resolvePatientPhotoUrl(photoUrl),
            lastVisit,
            status:
              apptStatus === 'CONFIRMED' || apptStatus === 'SCHEDULED' || apptStatus === 'IN_PROGRESS'
                ? 'Active'
                : 'Completed',
            profileStatus: 'COMPLETED',
          });
        }
      }
    } catch (apptErr) {
      console.warn('[patientService] Could not fetch doctor appointments:', apptErr);
    }

    let items = Array.from(patientsMap.values());

    // Apply search filter
    if (params.q && params.q.trim()) {
      const qLower = params.q.trim().toLowerCase();
      items = items.filter(
        (p) =>
          p.fullName.toLowerCase().includes(qLower) ||
          (p.mrn && p.mrn.toLowerCase().includes(qLower)) ||
          (p.patientNumber && p.patientNumber.toLowerCase().includes(qLower)) ||
          (p.phone && p.phone.toLowerCase().includes(qLower))
      );
    }

    // Apply gender filter
    if (params.gender && params.gender !== 'All') {
      items = items.filter((p) => p.gender?.toLowerCase() === params.gender?.toLowerCase());
    }

    // Apply status filter
    if (params.status && params.status !== 'All') {
      items = items.filter((p) => p.status.toLowerCase() === params.status?.toLowerCase());
    }

    const totalItems = items.length;
    const totalPages = Math.max(1, Math.ceil(totalItems / limit));
    const startIdx = (page - 1) * limit;
    const paginatedItems = items.slice(startIdx, startIdx + limit);

    return {
      data: paginatedItems,
      meta: {
        totalItems,
        page,
        limit,
        totalPages,
        hasNextPage: page < totalPages,
        hasPreviousPage: page > 1,
      },
    };
  },

  /**
   * Get complete patient profile details by ID
   * Primary route: GET /api/v1/doctors/patients/:patientProfileId
   */
  async getPatientById(patientId: string): Promise<PatientProfileDetail> {
    if (!patientId || !patientId.trim()) {
      throw new ApiError(400, 'A valid patientId is required.', 'BadRequestException');
    }
    return await patientService.getDoctorPatientProfile(patientId.trim());
  },

  /**
   * Doctor-authorized profile resolution for an authorized patient or family member.
   * Endpoint: GET /api/v1/doctors/patients/:patientProfileId
   *           or GET /api/v1/doctors/clinical-subjects/family/:familyMemberId/profile
   */
  async getDoctorPatientProfile(patientProfileId: string): Promise<PatientProfileDetail> {
    if (!patientProfileId || !patientProfileId.trim()) {
      throw new ApiError(400, 'A valid patientProfileId is required.', 'BadRequestException');
    }

    const cleanId = patientProfileId.trim();
    const requestedFmId = extractFamilyMemberIdFromTarget(cleanId, null);
    const isFamilyRequest = Boolean(requestedFmId);

    // 1. Authoritative Doctor Endpoint
    let rawProfile: Record<string, unknown>;
    try {
      const profileUrl = buildPatientProfileUrl(cleanId);
      const response = await apiClient.get<PatientProfileResponse | { data: PatientProfileResponse }>(
        profileUrl
      );

      const payload = response.data;
      if (payload && typeof payload === 'object' && 'data' in payload && (payload as { data: PatientProfileResponse }).data) {
        rawProfile = (payload as { data: PatientProfileResponse }).data as unknown as Record<string, unknown>;
      } else if (payload && typeof payload === 'object') {
        rawProfile = payload as Record<string, unknown>;
      } else {
        throw new ApiError(404, `Patient profile #${cleanId} returned an invalid or empty response.`, 'NotFoundException');
      }

      if (!rawProfile.id && !rawProfile.patientNumber && !rawProfile.firstName && !rawProfile.fullName) {
        throw new ApiError(404, `Patient record #${cleanId} was not found in CareID registry.`, 'NotFoundException');
      }
    } catch (err: unknown) {
      if (isFamilyRequest) throw err;
      if (err instanceof ApiError) {
        if (err.statusCode === 404) {
          throw new ApiError(
            404,
            `Patient record #${cleanId} was not found in the CareID registry.`,
            'NotFoundException'
          );
        }
        if (err.statusCode === 403) {
          throw new ApiError(
            403,
            `Access denied: You are not authorized to access patient records for #${cleanId}.`,
            'ForbiddenException'
          );
        }
      }

      console.warn(
        `[patientService] Profile fetch for ${cleanId} failed with server error (${(err as ApiError)?.statusCode || 500}). Attempting fallback resolution...`
      );

      let fallbackPatient: PatientListItem | undefined;
      const targetIdLower = stripFamilyPrefix(cleanId).toLowerCase();

      const matchesFallback = (p: PatientListItem) => {
        if (isFamilyRequest) {
          return (
            p.familyMemberId?.toLowerCase() === targetIdLower ||
            p.clinicalSubjectId?.toLowerCase() === targetIdLower
          );
        }
        return (
          !p.familyMemberId &&
          (p.id?.toLowerCase() === targetIdLower ||
            p.mrn?.toLowerCase() === targetIdLower ||
            p.patientNumber?.toLowerCase() === targetIdLower)
        );
      };

      const recent = patientService.getRecentlyViewed();
      fallbackPatient = recent.find(matchesFallback);

      if (!fallbackPatient) {
        try {
          const assigned = await patientService.getDoctorAssignedPatients({ limit: 100 });
          fallbackPatient = assigned.data.find(matchesFallback);
        } catch (fallbackErr) {
          console.warn('[patientService] Fallback to appointments also failed:', fallbackErr);
        }
      }

      if (fallbackPatient) {
        rawProfile = {
          id: isFamilyRequest ? fallbackPatient.familyMemberId || fallbackPatient.id : fallbackPatient.id,
          userId: fallbackPatient.userId,
          subjectType: fallbackPatient.subjectType,
          clinicalSubjectType: fallbackPatient.clinicalSubjectType,
          clinicalSubjectId: fallbackPatient.clinicalSubjectId,
          patientProfileId: fallbackPatient.patientProfileId,
          bookingAccountId: fallbackPatient.bookingAccountId,
          familyMemberId: fallbackPatient.familyMemberId,
          bookingUserName: fallbackPatient.bookingUserName,
          relationship: fallbackPatient.relationship,
          consentStatus: fallbackPatient.consentStatus,
          patientNumber: fallbackPatient.patientNumber || fallbackPatient.mrn || 'CAREID-PT',
          mrn: fallbackPatient.mrn || fallbackPatient.patientNumber,
          firstName: fallbackPatient.firstName,
          lastName: fallbackPatient.lastName,
          fullName: fallbackPatient.fullName,
          gender: fallbackPatient.gender || 'Unknown',
          dateOfBirth: fallbackPatient.dateOfBirth || '',
          bloodGroup: fallbackPatient.bloodGroup || null,
          phone: fallbackPatient.phone || null,
          email: fallbackPatient.email || null,
          status: fallbackPatient.status || 'Active',
          emergencyContact: fallbackPatient.emergencyContact || null,
          insurancePolicy: fallbackPatient.insurancePolicy || null,
          healthCard: fallbackPatient.healthCard || null,
        };
      } else {
        if (err instanceof ApiError) {
          throw err;
        }
        const msg = err instanceof Error ? err.message : 'Failed to retrieve patient profile from server';
        throw new ApiError(500, msg, 'InternalServerError');
      }
    }

    // 2. Map authentic demographics into canonical PatientProfileDetail
    if (requestedFmId && (rawProfile.id !== requestedFmId || rawProfile.familyMemberId !== requestedFmId ||
        rawProfile.recipientType !== 'FAMILY_MEMBER' || !rawProfile.patientProfileId || rawProfile.patientProfileId === requestedFmId)) {
      throw new ApiError(403, 'Clinical subject could not be verified.', 'ForbiddenException');
    }
    const detail = mapRawToProfileDetail(rawProfile);

    // Seed vitals/conditions from embedded medicalRecords if returned on family profile
    const embeddedRecords = Array.isArray(rawProfile.medicalRecords)
      ? (rawProfile.medicalRecords as MedicalRecord[]).filter(r => requestedFmId ? r.familyMemberId === requestedFmId : !r.familyMemberId)
      : [];
    if (embeddedRecords.length > 0) {
      detail.vitals = extractLatestVitalsFromRecords(embeddedRecords);
      if (detail.chronicConditions.length === 0) {
        detail.chronicConditions = embeddedRecords.flatMap((r) =>
          Array.isArray(r.diagnoses) ? r.diagnoses.map((d) => d.description) : []
        );
      }
    }

    // 3. Enrich with authentic clinical telemetry (records, vitals, insurance) non-blockingly
    try {
      const fmId = detail.familyMemberId || requestedFmId;
      const guardianId =
        detail.bookingAccountId ||
        detail.patientProfileId ||
        (!fmId ? stripFamilyPrefix(cleanId) : '');

      const shouldFetchInsurance = Boolean(
        guardianId && !fmId
      );

      const recordsPromise = fmId
        ? patientService.getPatientMedicalRecords(guardianId || fmId, {
            familyMemberId: fmId,
            recipientType: 'FAMILY_MEMBER',
          })
        : patientService.getPatientMedicalRecords(stripFamilyPrefix(cleanId));

      const vitalsPromise = fmId
        ? patientService.getPatientVitals(guardianId || fmId, {
            familyMemberId: fmId,
            recipientType: 'FAMILY_MEMBER',
          })
        : patientService.getPatientVitals(stripFamilyPrefix(cleanId));

      const insurancePromise = shouldFetchInsurance
        ? apiClient.get<Array<Record<string, unknown>>>(
            `/api/v1/patients/${encodeURIComponent(guardianId)}/insurance-cards`
          )
        : Promise.resolve(null);

      const [recordsResult, vitalsResult, insuranceResult] = await Promise.allSettled([
        recordsPromise,
        vitalsPromise,
        insurancePromise,
      ]);

      if (recordsResult.status === 'fulfilled' && recordsResult.value.length > 0) {
        const fromRecords = extractLatestVitalsFromRecords(recordsResult.value);
        if (fromRecords) {
          detail.vitals = fromRecords;
        }
        if (detail.chronicConditions.length === 0) {
          detail.chronicConditions = recordsResult.value.flatMap((r) =>
            Array.isArray(r.diagnoses) ? r.diagnoses.map((d) => d.description) : []
          );
        }
      }

      if (vitalsResult.status === 'fulfilled' && vitalsResult.value.length > 0) {
        const fromVitals = extractLatestVitalsFromVitalsList(vitalsResult.value);
        if (fromVitals) {
          detail.vitals = fromVitals;
        }
      }

      if (insuranceResult.status === 'fulfilled' && insuranceResult.value) {
        const insPayload = insuranceResult.value.data;
        const cards = Array.isArray(insPayload) ? insPayload : [];
        if (cards.length > 0) {
          const primaryCard = cards[0];
          detail.insurancePolicy = {
            id: String(primaryCard.id || ''),
            policyNumber: String(primaryCard.policyNumber || primaryCard.cardNumber || 'POL-UNSPECIFIED'),
            providerName: String(primaryCard.providerName || 'Healthcare Provider'),
            status: String(primaryCard.status || 'ACTIVE'),
          };
          detail.healthCard = {
            id: String(primaryCard.id || ''),
            cardNumber: String(primaryCard.policyNumber || primaryCard.cardNumber || primaryCard.groupNumber || primaryCard.id || ''),
            status: String(primaryCard.status || 'ACTIVE'),
          };
        }
      }
    } catch {
      // Non-blocking enrichment failure does NOT affect resolved demographics
    }

    // 4. Preload authenticated photo if present so components can directly render it
    if (detail.photoUrl) {
      try {
        const authBlob = await loadAuthenticatedPhotoUrl(detail.photoUrl);
        if (authBlob) {
          detail.photoUrl = authBlob;
        }
      } catch {
        // Fall back to resolved URL
      }
    }

    return detail;
  },

  /**
   * Get authorized patient or family-member medical records
   */
  async getPatientMedicalRecords(
    patientId: string,
    params?: {
      page?: number;
      limit?: number;
      status?: string;
      startDate?: string;
      endDate?: string;
      includeArchived?: boolean;
      familyMemberId?: string | null;
      recipientType?: 'SELF' | 'FAMILY_MEMBER';
    }
  ): Promise<MedicalRecord[]> {
    const fmId = extractFamilyMemberIdFromTarget(patientId, params?.familyMemberId);
    if ((params?.recipientType === 'FAMILY_MEMBER' && !fmId) || (params?.recipientType === 'SELF' && fmId)) throw new ApiError(400, 'Conflicting clinical subject.', 'BadRequestException');
    const bookingId = await resolveRecordBookingId(patientId, fmId);
    const baseUrl = buildMedicalRecordsUrl(bookingId, {
      familyMemberId: fmId,
      recipientType: params?.recipientType || (fmId ? 'FAMILY_MEMBER' : undefined),
      page: params?.page ?? 1,
      limit: params?.limit ?? 100,
    });
    const [pathOnly, existingQs] = baseUrl.split('?');
    const query = new URLSearchParams(existingQs || '');
    query.set('includeArchived', String(params?.includeArchived ?? true));
    if (params?.status) query.set('status', params.status);
    if (params?.startDate) query.set('startDate', params.startDate);
    if (params?.endDate) query.set('endDate', params.endDate);
    const url = `${pathOnly}?${query.toString()}`;

    try {
      const response = await apiClient.get<unknown>(url);
      const records = unwrapMedicalRecords(response.data).filter(
        (r) => r.isDeleted !== true && String(r.status || '').toUpperCase() !== 'DELETED'
      );
      if (fmId) {
        return records.filter(r => r.familyMemberId === fmId);
      }
      return records.filter(r => !r.familyMemberId);
    } catch (err: unknown) {
      if (err instanceof ApiError && (err.statusCode === 404 || err.statusCode === 204)) {
        return [];
      }
      throw err;
    }
  },

  /**
   * Create a new medical record for an authorized patient
   * Endpoint: POST /api/v1/doctors/patients/:patientProfileId/medical-records
   */
  async createMedicalRecord(
    patientProfileId: string,
    payload: CreateMedicalRecordDto
  ): Promise<MedicalRecord> {
    const response = await apiClient.post<MedicalRecord>(
      `/api/v1/doctors/patients/${encodeURIComponent(patientProfileId)}/medical-records`,
      payload
    );
    return response.data;
  },

  /**
   * Document a clinical encounter, diagnoses, vitals, procedures for an authorized patient
   * Endpoint: POST /api/v1/doctors/patients/:patientProfileId/encounters
   */
  async documentEncounter(
    patientProfileId: string,
    payload: CreateMedicalRecordDto
  ): Promise<MedicalRecord> {
    const response = await apiClient.post<MedicalRecord>(
      `/api/v1/doctors/patients/${encodeURIComponent(patientProfileId)}/encounters`,
      payload
    );
    return response.data;
  },

  /**
   * Update clinical notes/record documented by doctor
   * Endpoint: PUT /api/v1/doctors/patients/:patientProfileId/medical-records/:recordId
   */
  async updateMedicalRecord(
    patientProfileId: string,
    recordId: string,
    payload: Partial<CreateMedicalRecordDto>
  ): Promise<MedicalRecord> {
    const response = await apiClient.put<MedicalRecord>(
      `/api/v1/doctors/patients/${encodeURIComponent(patientProfileId)}/medical-records/${encodeURIComponent(recordId)}`,
      payload
    );
    return response.data;
  },

  /**
   * Append clinical addendum without mutating finalized record
   * Endpoint: POST /api/v1/medical-records/:id/addenda
   */
  async appendMedicalRecordAddendum(
    medicalRecordId: string,
    addendumNotes: string
  ): Promise<ClinicalAddendum> {
    const response = await apiClient.post<ClinicalAddendum | { data: ClinicalAddendum }>(
      `/api/v1/medical-records/${encodeURIComponent(medicalRecordId)}/addenda`,
      { addendumNotes }
    );
    const data = response.data;
    return (data && typeof data === 'object' && 'data' in data
      ? (data as { data: ClinicalAddendum }).data
      : data) as ClinicalAddendum;
  },

  /**
   * List all clinical addenda appended to a medical record
   * Endpoint: GET /api/v1/medical-records/:id/addenda
   */
  async getMedicalRecordAddenda(medicalRecordId: string): Promise<ClinicalAddendum[]> {
    const response = await apiClient.get<ClinicalAddendum[] | { data: ClinicalAddendum[] }>(
      `/api/v1/medical-records/${encodeURIComponent(medicalRecordId)}/addenda`
    );
    const data = response.data;
    const list =
      data && typeof data === 'object' && 'data' in data
        ? (data as { data: ClinicalAddendum[] }).data
        : data;
    return Array.isArray(list) ? list : [];
  },

  /**
   * Get unified patient clinical timeline
   * Endpoint: GET /api/v1/doctors/patients/:patientProfileId/medical-records/timeline
   */
  async getPatientTimeline(
    patientId: string,
    options?: string | null | { familyMemberId?: string | null; recipientType?: 'SELF' | 'FAMILY_MEMBER' }
  ): Promise<TimelineEvent[]> {
    const explicitFmId = typeof options === 'string' ? options : options?.familyMemberId;
    const fmId = extractFamilyMemberIdFromTarget(patientId, explicitFmId);
    const cleanPatientId = await resolveRecordBookingId(patientId, fmId);

    const timelineUrl = buildTimelineUrl(cleanPatientId, {
      familyMemberId: fmId,
      recipientType:
        typeof options === 'object' && options?.recipientType
          ? options.recipientType
          : fmId
            ? 'FAMILY_MEMBER'
            : undefined,
      page: 1,
      limit: 100,
    });

    if (authService.isUserAdmin() && !fmId) {
      try {
        const adminRes = await apiClient.get<unknown>(
          `/api/v1/admin/patients/${encodeURIComponent(cleanPatientId)}/medical-records/timeline?page=1&limit=100`
        );
        const list = unwrapTimelineEvents(adminRes.data);
        if (list.length > 0) return list;
      } catch (err: unknown) {
        if (!(err instanceof ApiError && err.statusCode === 403)) {
          throw err;
        }
      }
    }

    try {
      const response = await apiClient.get<unknown>(timelineUrl);
      return unwrapTimelineEvents(response.data);
    } catch (err: unknown) {
      if (err instanceof ApiError && (err.statusCode === 404 || err.statusCode === 204)) {
        return [];
      }
      throw err;
    }
  },

  /**
   * Get single medical record clinical details by recordId
   * Doctor-authorized: Queries doctor's authorized records
   */
  async getMedicalRecordById(
    recordId: string,
    patientId?: string,
    options?: string | null | { familyMemberId?: string | null; recipientType?: 'SELF' | 'FAMILY_MEMBER' }
  ): Promise<MedicalRecord> {
    const explicitFmId = typeof options === 'string' ? options : options?.familyMemberId;
    const fmId = extractFamilyMemberIdFromTarget(patientId, explicitFmId);
    const findRecordInPatient = async (pId: string, targetFmId?: string | null): Promise<MedicalRecord | undefined> => {
      const pageLimit = 100;
      const maxPages = 5;
      for (let page = 1; page <= maxPages; page++) {
        const records = await patientService.getPatientMedicalRecords(pId, {
          page,
          limit: pageLimit,
          includeArchived: true,
          familyMemberId: targetFmId,
          recipientType: targetFmId ? 'FAMILY_MEMBER' : undefined,
        });
        const match = records.find((r) => r.id === recordId);
        if (match) return match;
        if (records.length < pageLimit) break;
      }
      return undefined;
    };

    // 1. If patientId or familyMemberId is provided, query doctor-authorized records directly
    //    Enforce strict patient identity isolation: never fall back to scanning other patients
    //    when an explicit clinical subject was requested.
    if (patientId || fmId) {
      try {
        const match = await findRecordInPatient(patientId || (fmId ? `family:${fmId}` : ''), fmId);
        if (match) return match;
      } catch (err: unknown) {
        if (
          err instanceof ApiError &&
          (err.statusCode === 401 || err.statusCode === 403 || err.statusCode >= 500)
        ) {
          throw err;
        }
      }
      throw new ApiError(
        404,
        `Medical record #${recordId} could not be located for this clinical subject.`,
        'NotFoundException'
      );
    }

    // 2. Try admin endpoint ONLY if authenticated user is Administrator
    if (authService.isUserAdmin()) {
      try {
        const response = await apiClient.get<unknown>(`/api/v1/admin/medical-records/${encodeURIComponent(recordId)}`);
        const payload = response.data as Record<string, unknown>;
        const record = (payload.data as MedicalRecord) || (payload as unknown as MedicalRecord);
        if (record && record.id) return record;
      } catch {
        // Fall through
      }
    }

    // 3. For doctor session where patientId was not provided (or record wasn't under that ID):
    // Resolve candidate patient profiles from Postman Folder 05 GET /api/v1/doctors/patients first,
    // then appointments & recently viewed cache without duplicate requests.
    const candidatePatientIds = new Set<string>();

    try {
      const docPatientsRes = await apiClient.get<unknown>('/api/v1/doctors/patients?page=1&limit=50');
      const raw = docPatientsRes.data;
      const items = Array.isArray(raw)
        ? raw
        : Array.isArray((raw as { data?: unknown })?.data)
        ? (raw as { data: unknown[] }).data
        : [];
      for (const item of items) {
        if (item && typeof item === 'object') {
          const rec = item as Record<string, unknown>;
          const id = rec.id || rec.patientProfileId;
          if (id) candidatePatientIds.add(String(id));
        }
      }
    } catch {
      // Fall through to appointments discovery
    }

    if (candidatePatientIds.size === 0) {
      try {
        const apptRes = await apiClient.get<unknown>('/api/v1/appointments/doctor/me');
        const appts = Array.isArray(apptRes.data)
          ? apptRes.data
          : Array.isArray((apptRes.data as { data?: unknown })?.data)
          ? (apptRes.data as { data: unknown[] }).data
          : [];
        for (const a of appts) {
          const rec = a as Record<string, unknown>;
          const p = rec.patient as Record<string, unknown> | undefined;
          if (p?.id) candidatePatientIds.add(String(p.id));
          if (rec.patientProfileId) candidatePatientIds.add(String(rec.patientProfileId));
          if (rec.patientId) candidatePatientIds.add(String(rec.patientId));
        }
      } catch {
        // Continue
      }
    }

    for (const recent of patientService.getRecentlyViewed()) {
      if (recent.id) candidatePatientIds.add(recent.id);
    }

    if (patientId) {
      candidatePatientIds.delete(patientId);
    }

    let lastServerError: ApiError | null = null;
    for (const pId of candidatePatientIds) {
      try {
        const match = await findRecordInPatient(pId);
        if (match) return match;
      } catch (err: unknown) {
        if (err instanceof ApiError && err.statusCode >= 500) {
          lastServerError = err;
        }
        // Check subsequent patients
      }
    }

    if (lastServerError) {
      throw lastServerError;
    }

    throw new ApiError(
      404,
      `Medical record #${recordId} could not be located in the authorized clinical repository.`,
      'NotFoundException'
    );
  },

  // --- Recently Viewed Patients (Legitimately persisted in localStorage & synchronized with backend) ---

  getRecentlyViewed(): PatientListItem[] {
    try {
      const raw = localStorage.getItem(STORAGE_KEYS.RECENTLY_VIEWED);
      if (!raw) return [];
      const parsed = JSON.parse(raw);
      if (!Array.isArray(parsed)) return [];

      const seen = new Set<string>();
      const deduplicated: PatientListItem[] = [];
      for (const item of parsed) {
        if (!item || typeof item !== 'object' || !item.id) continue;
        const key = String(item.id);
        if (!seen.has(key)) {
          seen.add(key);
          deduplicated.push(item);
        }
      }
      return deduplicated.slice(0, 5);
    } catch {
      return [];
    }
  },

  recordRecentlyViewed(patient: PatientListItem | PatientProfileDetail): void {
    try {
      const current = patientService.getRecentlyViewed();
      const existing = current.find((p) => isSamePatient(p, patient));
      const normalized = normalizeToListItem(patient, existing);
      const filtered = current.filter((p) => !isSamePatient(p, patient));
      const updated = [normalized, ...filtered].slice(0, 5);
      localStorage.setItem(STORAGE_KEYS.RECENTLY_VIEWED, JSON.stringify(updated));
      if (typeof window !== 'undefined') {
        window.dispatchEvent(new CustomEvent('careid_recently_viewed_updated', { detail: updated }));
      }
    } catch {
      // Ignore storage quota errors
    }
  },

  updateRecentlyViewedPatient(
    patient: PatientListItem | PatientProfileDetail,
    options: { addIfMissing?: boolean } = {}
  ): void {
    try {
      const current = patientService.getRecentlyViewed();
      const index = current.findIndex((p) => isSamePatient(p, patient));
      if (index === -1) {
        if (options.addIfMissing) {
          patientService.recordRecentlyViewed(patient);
        }
        return;
      }
      const existing = current[index];
      const updatedPatient = normalizeToListItem(patient, existing);

      const hasChanged =
        existing.fullName !== updatedPatient.fullName ||
        existing.firstName !== updatedPatient.firstName ||
        existing.lastName !== updatedPatient.lastName ||
        existing.phone !== updatedPatient.phone ||
        existing.status !== updatedPatient.status ||
        existing.mrn !== updatedPatient.mrn;

      if (!hasChanged) return;

      const copy = [...current];
      copy[index] = updatedPatient;
      localStorage.setItem(STORAGE_KEYS.RECENTLY_VIEWED, JSON.stringify(copy));
      if (typeof window !== 'undefined') {
        window.dispatchEvent(new CustomEvent('careid_recently_viewed_updated', { detail: copy }));
      }
    } catch {
      // Ignore storage errors
    }
  },

  syncRecentlyViewed(freshPatients: Array<PatientListItem | PatientProfileDetail>): PatientListItem[] {
    try {
      const current = patientService.getRecentlyViewed();
      if (current.length === 0 || !freshPatients || freshPatients.length === 0) {
        return current;
      }

      let modified = false;
      const synchronized = current.map((item) => {
        const match = freshPatients.find((p) => isSamePatient(item, p));
        if (!match) return item;

        const updated = normalizeToListItem(match, item);
        if (
          item.fullName !== updated.fullName ||
          item.firstName !== updated.firstName ||
          item.lastName !== updated.lastName ||
          item.phone !== updated.phone ||
          item.status !== updated.status ||
          item.mrn !== updated.mrn
        ) {
          modified = true;
          return updated;
        }
        return item;
      });

      if (modified) {
        localStorage.setItem(STORAGE_KEYS.RECENTLY_VIEWED, JSON.stringify(synchronized));
        if (typeof window !== 'undefined') {
          window.dispatchEvent(new CustomEvent('careid_recently_viewed_updated', { detail: synchronized }));
        }
      }

      return synchronized;
    } catch {
      return patientService.getRecentlyViewed();
    }
  },

  async refreshRecentlyViewed(): Promise<PatientListItem[]> {
    try {
      const current = patientService.getRecentlyViewed();
      if (current.length === 0) return [];

      const results = await Promise.allSettled(
        current.map((item) => {
          const isFamilyItem =
            item.clinicalSubjectType === 'FAMILY_MEMBER' ||
            item.subjectType === 'FAMILY_MEMBER' ||
            Boolean(item.familyMemberId);
          const lookupId = isFamilyItem
            ? `family:${item.familyMemberId || item.id}`
            : item.id;
          return patientService.getPatientById(lookupId);
        })
      );

      const freshProfiles: PatientProfileDetail[] = [];
      results.forEach((res) => {
        if (res.status === 'fulfilled' && res.value) {
          freshProfiles.push(res.value);
        }
      });

      if (freshProfiles.length > 0) {
        return patientService.syncRecentlyViewed(freshProfiles);
      }
      return current;
    } catch {
      return patientService.getRecentlyViewed();
    }
  },

  // --- Recent Searches (Legitimately persisted in localStorage) ---

  getRecentSearches(): string[] {
    try {
      const raw = localStorage.getItem(STORAGE_KEYS.RECENT_SEARCHES);
      if (!raw) return [];
      const parsed = JSON.parse(raw);
      return Array.isArray(parsed) ? parsed.slice(0, 8) : [];
    } catch {
      return [];
    }
  },

  recordRecentSearch(query: string): void {
    const q = query.trim();
    if (!q) return;
    try {
      const current = patientService.getRecentSearches();
      const filtered = current.filter((item) => item.toLowerCase() !== q.toLowerCase());
      const updated = [q, ...filtered].slice(0, 8);
      localStorage.setItem(STORAGE_KEYS.RECENT_SEARCHES, JSON.stringify(updated));
    } catch {
      // Ignore storage errors
    }
  },

  /**
   * List authorized healthcare facilities from backend API
   * Endpoint: GET /api/v1/facilities with appointment fallback
   */
  async getFacilities(): Promise<string[]> {
    try {
      const response = await apiClient.get<Array<{ id?: string; name?: string }>>('/api/v1/facilities');
      const list = Array.isArray(response.data) ? response.data : [];
      const names = list.map((f) => f.name).filter((n): n is string => Boolean(n));
      if (names.length > 0) return Array.from(new Set(names));
    } catch {
      // Fall through to appointments
    }

    try {
      const apptRes = await apiClient.get<unknown>('/api/v1/appointments/doctor/me');
      const appts = Array.isArray(apptRes.data) ? apptRes.data : [];
      const names = appts
        .map((a: Record<string, unknown>) => (a.facility as Record<string, unknown> | undefined)?.name)
        .filter((n): n is string => Boolean(n));
      if (names.length > 0) return Array.from(new Set(names));
    } catch {
      // Fall through
    }

    return [];
  },

  /**
   * List vital signs records for an authorized patient or family member
   */
  async getPatientVitals(
    patientProfileId: string,
    params?: {
      page?: number;
      limit?: number;
      familyMemberId?: string | null;
      recipientType?: 'SELF' | 'FAMILY_MEMBER';
    }
  ): Promise<VitalSignsDTO[]> {
    const fmId = extractFamilyMemberIdFromTarget(patientProfileId, params?.familyMemberId);
    if ((params?.recipientType === 'FAMILY_MEMBER' && !fmId) || (params?.recipientType === 'SELF' && fmId)) throw new ApiError(400, 'Conflicting clinical subject.', 'BadRequestException');
    const bookingId = await resolveRecordBookingId(patientProfileId, fmId);
    const baseUrl = buildVitalsUrl(bookingId, {
      familyMemberId: fmId,
      recipientType: params?.recipientType || (fmId ? 'FAMILY_MEMBER' : undefined),
      limit: params?.limit,
    });
    const [pathOnly, existingQs] = baseUrl.split('?');
    const query = new URLSearchParams(existingQs || '');
    if (params?.page) query.set('page', params.page.toString());
    const qs = query.toString();
    const endpoint = `${pathOnly}${qs ? `?${qs}` : ''}`;
    try {
      const res = await apiClient.get<VitalSignsDTO[] | { data: VitalSignsDTO[] }>(endpoint);
      if (Array.isArray(res.data)) return res.data;
      if (res.data && typeof res.data === 'object' && Array.isArray((res.data as { data: VitalSignsDTO[] }).data)) {
        return (res.data as { data: VitalSignsDTO[] }).data;
      }
      return [];
    } catch (err: unknown) {
      if (err instanceof ApiError && (err.statusCode === 404 || err.statusCode === 204)) {
        return [];
      }
      throw err;
    }
  },

  /**
   * Record vital signs for an authorized patient
   * Endpoint: POST /api/v1/doctors/patients/:patientProfileId/vitals
   */
  async recordPatientVitals(patientProfileId: string, payload: RecordVitalSignsPayload): Promise<VitalSignsDTO> {
    const cleanId = patientProfileId.trim().toLowerCase();
    const res = await apiClient.post<VitalSignsDTO | { data: VitalSignsDTO }>(
      `/api/v1/doctors/patients/${encodeURIComponent(cleanId)}/vitals`,
      payload
    );
    if (res.data && typeof res.data === 'object') {
      if ('data' in res.data && (res.data as { data: VitalSignsDTO }).data) {
        return (res.data as { data: VitalSignsDTO }).data;
      }
      return res.data as VitalSignsDTO;
    }
    throw new Error('Malformed vital signs response');
  },

  /**
   * Register a new patient through authoritative doctor registration API.
   * Endpoint: POST /api/v1/doctors/patients
   */
  async registerPatient(payload: CreatePatientPayload): Promise<CreatePatientResult> {
    const cleanFirstName = payload.firstName.trim();
    const cleanLastName = payload.lastName.trim();
    const fullName = `${cleanFirstName} ${cleanLastName}`;

    // Normalize phone number to E.164
    let cleanPhone = (payload.phone || '').trim().replace(/[\s\-()]/g, '');
    if (cleanPhone && !cleanPhone.startsWith('+')) {
      cleanPhone = `+${cleanPhone}`;
    }
    if (!cleanPhone || cleanPhone.length < 8) {
      throw new ApiError(400, 'Valid patient phone number with country code is required.', 'BadRequestException');
    }

    const regPayload = {
      firstName: cleanFirstName,
      lastName: cleanLastName,
      phone: cleanPhone,
      email: payload.email?.trim() || undefined,
      dateOfBirth: payload.dateOfBirth,
      gender: payload.gender ? payload.gender.toUpperCase() : 'OTHER',
      postalCode: payload.postalCode?.trim() || undefined,
      address: payload.residentialAddress?.trim() || undefined,
    };

    let createdId: string;
    let initialPatientProfile: { id?: string; patientNumber?: string } | null = null;

    try {
      const regRes = await apiClient.post<Record<string, unknown>>('/api/v1/doctors/patients', regPayload);
      const outer = regRes.data as { data?: { patientProfile?: { id?: string; patientNumber?: string } }; patientProfile?: { id?: string; patientNumber?: string } };
      const resData = outer?.data || outer;
      initialPatientProfile = resData?.patientProfile || null;
      createdId = initialPatientProfile?.id || '';
      if (!createdId) {
        throw new Error('Doctor patient registration completed but no patientProfile ID was returned.');
      }
    } catch (err: unknown) {
      if (err instanceof ApiError) {
        throw err;
      }
      const msg = err instanceof Error ? err.message : 'Failed to register patient with server.';
      throw new ApiError(500, msg, 'RegistrationFailed');
    }

    let photoUploaded = false;
    let photoWarning: string | undefined = undefined;

    // Handle Profile Photo Upload if photoFile provided
    if (payload.photoFile) {
      try {
        const uploadRes = await patientService.uploadPatientPhoto(createdId, payload.photoFile);
        if (uploadRes && (uploadRes.photoUrl || uploadRes.success)) {
          photoUploaded = true;
        }
      } catch (photoErr: unknown) {
        console.warn('[patientService] Profile picture upload error:', photoErr);
        photoWarning = 'Patient registered successfully, but photo upload could not be attached.';
      }
    }

    // Invalidate local recently viewed / cached lists
    invalidatePhotoCache();

    // Resolve profile details
    let profileData: PatientProfileDetail;
    try {
      profileData = await patientService.getPatientById(createdId);
    } catch {
      profileData = {
        id: createdId,
        patientNumber: initialPatientProfile?.patientNumber || `PT-${Date.now().toString().slice(-6)}`,
        firstName: cleanFirstName,
        lastName: cleanLastName,
        fullName,
        dateOfBirth: payload.dateOfBirth,
        gender: payload.gender ? payload.gender.toUpperCase() : 'OTHER',
        phone: cleanPhone,
        email: payload.email?.trim() || null,
        address: payload.residentialAddress?.trim() || null,
        currentPostalCode: payload.postalCode?.trim() || null,
        status: 'Active',
        userStatus: 'ACTIVE',
        profileStatus: 'COMPLETED',
        chronicConditions: [],
        disabilities: [],
        knownAllergies: [],
        languages: ['English'],
        maritalStatus: null,
        nationality: null,
        occupation: null,
        authSource: 'CONSENT',
        emergencyContact: null,
        insurancePolicy: null,
        healthCard: null,
      };
    }

    patientService.recordRecentlyViewed(profileData);

    return {
      patient: profileData,
      message: 'Patient registered successfully',
      photoUploaded,
      photoWarning,
    };
  },

  /**
   * Upload or replace an authorized patient's profile photo.
   * Endpoint: POST /api/v1/doctors/patients/:patientProfileId/photo
   */
  async uploadPatientPhoto(
    patientProfileId: string,
    file: File
  ): Promise<{ success: boolean; photoUrl?: string }> {
    const formData = new FormData();
    formData.append('file', file, file.name);
    const res = await apiClient.postFormData<
      { success: boolean; photoUrl?: string } | { data: { success: boolean; photoUrl?: string } }
    >(
      `/api/v1/doctors/patients/${encodeURIComponent(patientProfileId.trim())}/photo`,
      formData
    );
    invalidatePhotoCache();
    const payload = res.data;
    if (payload && typeof payload === 'object' && 'data' in payload && payload.data) {
      return payload.data;
    }
    return payload as { success: boolean; photoUrl?: string };
  },

  /**
   * Delete an authorized patient's profile photo.
   * Endpoint: DELETE /api/v1/doctors/patients/:patientProfileId/photo
   */
  async deletePatientPhoto(patientProfileId: string): Promise<{ success: boolean }> {
    const res = await apiClient.delete<{ success: boolean } | { data: { success: boolean } }>(
      `/api/v1/doctors/patients/${encodeURIComponent(patientProfileId.trim())}/photo`
    );
    invalidatePhotoCache();
    const payload = res.data;
    if (payload && typeof payload === 'object' && 'data' in payload && payload.data) {
      return payload.data;
    }
    return payload as { success: boolean };
  },

  /**
   * Update clinical alerts (known allergies, chronic conditions, disabilities) for an authorized patient.
   * Route: PATCH /api/v1/doctors/patients/:patientProfileId/clinical-alerts
   */
  async updateClinicalAlerts(
    patientProfileId: string,
    data: { knownAllergies?: string[]; chronicConditions?: string[]; disabilities?: string[] }
  ): Promise<PatientProfileDetail> {
    if (!patientProfileId || !patientProfileId.trim()) {
      throw new ApiError(400, 'A valid patientProfileId is required.', 'BadRequestException');
    }
    const cleanId = patientProfileId.trim();
    const response = await apiClient.patch<PatientProfileResponse | { data: PatientProfileResponse }>(
      `/api/v1/doctors/patients/${encodeURIComponent(cleanId)}/clinical-alerts`,
      data
    );

    const payload = response.data;
    let raw: Record<string, unknown>;
    if (payload && typeof payload === 'object' && 'data' in payload && (payload as { data: PatientProfileResponse }).data) {
      raw = (payload as { data: PatientProfileResponse }).data as unknown as Record<string, unknown>;
    } else if (payload && typeof payload === 'object') {
      raw = payload as Record<string, unknown>;
    } else {
      throw new ApiError(500, 'Failed to update patient clinical alerts: empty response received.');
    }

    return mapRawToProfileDetail(raw);
  },

  resolvePatientPhotoUrl,
  loadAuthenticatedPhotoUrl,
  getDefaultPatientAvatar,
};

export interface VitalSignsDTO {
  id: string;
  medicalRecordId?: string;
  heightCm?: number;
  weightKg?: number;
  bmi?: number;
  systolicBp?: number;
  diastolicBp?: number;
  bloodPressure?: string;
  pulseBpm?: number;
  respirationRate?: number;
  temperatureC?: number;
  bloodSugarMgDl?: number;
  oxygenSaturation?: number;
  recordedAt: string;
  recordedBy?: {
    fullName?: string;
  };
  createdAt?: string;
  updatedAt?: string;
}

export interface RecordVitalSignsPayload {
  heightCm?: number;
  weightKg?: number;
  systolicBp?: number;
  diastolicBp?: number;
  pulseBpm?: number;
  respirationRate?: number;
  temperatureC?: number;
  bloodSugarMgDl?: number;
  oxygenSaturation?: number;
  medicalRecordId?: string;
  recordedAt?: string;
}

// --- Data Mappers ---

function mapRawPatientToListItem(raw: unknown): PatientListItem {
  const item = (raw as Record<string, unknown>) || {};
  const firstName = String(item.firstName || '');
  const lastName = String(item.lastName || '');
  const fullName = `${firstName} ${lastName}`.trim() || 'Anonymous Patient';
  const mrn = String(item.patientNumber || item.mrn || item.healthVaultId || 'CAREID-PT');
  const userStatus = String(item.userStatus || item.status || 'Active');
  const profileStatus = String(item.profileStatus || 'COMPLETED');

  let normalizedStatus: PatientListItem['status'] = 'Active';
  if (profileStatus === 'DRAFT') {
    normalizedStatus = 'Draft';
  } else if (userStatus.toUpperCase() === 'CRITICAL') {
    normalizedStatus = 'Critical';
  } else if (userStatus.toUpperCase() === 'WAITING') {
    normalizedStatus = 'Waiting';
  } else if (userStatus.toUpperCase() === 'IN_CONSULTATION') {
    normalizedStatus = 'In Consultation';
  } else if (profileStatus === 'COMPLETED') {
    normalizedStatus = 'Active';
  }

  return {
    id: String(item.id || ''),
    userId: item.userId ? String(item.userId) : undefined,
    patientNumber: mrn,
    mrn,
    firstName,
    lastName,
    fullName,
    dateOfBirth: item.dateOfBirth ? String(item.dateOfBirth) : null,
    gender: item.gender ? String(item.gender) : null,
    bloodGroup: item.bloodGroup ? String(item.bloodGroup) : null,
    nationality: item.nationality ? String(item.nationality) : null,
    phone: item.phone ? String(item.phone) : null,
    email: item.email ? String(item.email) : null,
    userStatus,
    profileStatus,
    onboardingStep: typeof item.onboardingStep === 'number' ? item.onboardingStep : undefined,
    lastVisit: item.lastVisit ? String(item.lastVisit) : (item.updatedAt ? new Date(String(item.updatedAt)).toLocaleDateString() : 'N/A'),
    status: normalizedStatus,
    emergencyContact: item.emergencyContact as EmergencyContact | null,
    insurancePolicy: item.insurancePolicy as InsurancePolicySummary | null,
    healthCard: item.healthCard as HealthCardSummary | null,
    createdAt: item.createdAt ? String(item.createdAt) : undefined,
    updatedAt: item.updatedAt ? String(item.updatedAt) : undefined,
  };
}

function mapRawToProfileDetail(
  raw: Record<string, unknown>,
  options?: { requestedFamilyMemberId?: string | null }
): PatientProfileDetail {
  const firstName = String(raw.firstName || '').trim();
  const lastName = String(raw.lastName || '').trim();
  const fullName =
    raw.fullName && String(raw.fullName).trim()
      ? String(raw.fullName).trim()
      : `${firstName} ${lastName}`.trim() || 'Patient Record';

  const patientNumber = String(raw.patientNumber || raw.careIdNumber || raw.mrn || raw.healthVaultId || '');

  const rawFamilyMemberId = raw.familyMemberId
    ? String(raw.familyMemberId).trim()
    : options?.requestedFamilyMemberId || null;
  const isFamily =
    String(raw.subjectType || raw.clinicalSubjectType || raw.recipientType || '').toUpperCase() ===
      'FAMILY_MEMBER' || Boolean(rawFamilyMemberId);
  const subjectType: 'PATIENT' | 'FAMILY_MEMBER' = isFamily ? 'FAMILY_MEMBER' : 'PATIENT';
  const clinicalSubjectType: 'SELF' | 'FAMILY_MEMBER' = isFamily ? 'FAMILY_MEMBER' : 'SELF';
  const guardianObj =
    raw.guardian && typeof raw.guardian === 'object'
      ? (raw.guardian as Record<string, unknown>)
      : null;
  const patientProfileId =
    (raw.bookingAccountId ? String(raw.bookingAccountId) : '') ||
    (raw.patientProfileId ? String(raw.patientProfileId) : '') ||
    (guardianObj?.id ? String(guardianObj.id) : '') ||
    (!isFamily && raw.id ? String(raw.id) : '');
  const bookingUserName =
    (raw.bookingUserName ? String(raw.bookingUserName) : '') ||
    (raw.guardianName ? String(raw.guardianName) : '') ||
    (guardianObj?.fullName ? String(guardianObj.fullName) : '') ||
    undefined;
  const relationship = raw.relationship ? String(raw.relationship) : null;
  const consentStatus = raw.consentStatus ? String(raw.consentStatus) : null;
  const clinicalSubjectId =
    (raw.clinicalSubjectId ? String(raw.clinicalSubjectId) : '') ||
    (isFamily ? rawFamilyMemberId || String(raw.id || '') : patientProfileId || String(raw.id || ''));

  const allergies = Array.isArray(raw.knownAllergies)
    ? raw.knownAllergies.map(String)
    : [];
  const chronicConditions = Array.isArray(raw.chronicConditions)
    ? raw.chronicConditions.map(String)
    : [];
  const disabilities = Array.isArray(raw.disabilities)
    ? raw.disabilities.map(String)
    : [];
  const languages = Array.isArray(raw.languages)
    ? raw.languages.map(String)
    : [];

  let currentAddress: PatientAddress | null = null;
  if (raw.currentAddress && typeof raw.currentAddress === 'object') {
    const ca = raw.currentAddress as Record<string, unknown>;
    currentAddress = {
      line1: ca.line1 ? String(ca.line1) : undefined,
      line2: ca.line2 ? String(ca.line2) : undefined,
      city: ca.city ? String(ca.city) : undefined,
      state: ca.state ? String(ca.state) : undefined,
      district: ca.district ? String(ca.district) : undefined,
      postalCode: ca.postalCode ? String(ca.postalCode) : undefined,
      country: ca.country ? String(ca.country) : undefined,
    };
  }

  let permanentAddress: PatientAddress | null = null;
  if (raw.permanentAddress && typeof raw.permanentAddress === 'object') {
    const pa = raw.permanentAddress as Record<string, unknown>;
    permanentAddress = {
      line1: pa.line1 ? String(pa.line1) : undefined,
      line2: pa.line2 ? String(pa.line2) : undefined,
      city: pa.city ? String(pa.city) : undefined,
      state: pa.state ? String(pa.state) : undefined,
      district: pa.district ? String(pa.district) : undefined,
      postalCode: pa.postalCode ? String(pa.postalCode) : undefined,
      country: pa.country ? String(pa.country) : undefined,
    };
  }

  let addressStr: string | null = null;
  if (raw.address && typeof raw.address === 'string' && raw.address.trim()) {
    addressStr = raw.address.trim();
  } else if (currentAddress) {
    addressStr = [
      currentAddress.line1,
      currentAddress.city,
      currentAddress.state,
      currentAddress.postalCode,
      currentAddress.country,
    ]
      .filter(Boolean)
      .join(', ');
  }

  const phone = raw.phone ? String(raw.phone) : (raw.phoneNumber ? String(raw.phoneNumber) : null);
  const phoneNumber = raw.phoneNumber ? String(raw.phoneNumber) : phone;

  return {
    id: String(raw.id || ''),
    userId: raw.userId ? String(raw.userId) : undefined,
    subjectType,
    clinicalSubjectType,
    clinicalSubjectId,
    patientProfileId: patientProfileId || undefined,
    bookingAccountId: patientProfileId || undefined,
    familyMemberId: isFamily ? rawFamilyMemberId || String(raw.id || '') : null,
    displayName: raw.displayName ? String(raw.displayName) : fullName,
    bookingUserName,
    relationship,
    consentStatus,
    patientNumber,
    firstName,
    lastName,
    fullName,
    dateOfBirth: raw.dateOfBirth ? String(raw.dateOfBirth) : '',
    gender: raw.gender ? String(raw.gender) : '',
    bloodGroup: raw.bloodGroup ? String(raw.bloodGroup) : null,
    heightCm: raw.heightCm != null && !Number.isNaN(Number(raw.heightCm)) ? Number(raw.heightCm) : null,
    weightKg: raw.weightKg != null && !Number.isNaN(Number(raw.weightKg)) ? Number(raw.weightKg) : null,
    nationality: raw.nationality ? String(raw.nationality) : null,
    phone,
    phoneNumber,
    email: raw.email ? String(raw.email) : null,
    status: raw.status ? String(raw.status) : undefined,
    userStatus: raw.status ? String(raw.status) : (raw.userStatus ? String(raw.userStatus) : 'ACTIVE'),
    profileStatus: raw.profileStatus ? String(raw.profileStatus) : 'COMPLETED',
    authSource: raw.authSource ? String(raw.authSource) : undefined,
    onboardingStep: typeof raw.onboardingStep === 'number' ? raw.onboardingStep : undefined,
    occupation: raw.occupation ? String(raw.occupation) : null,
    maritalStatus: raw.maritalStatus ? String(raw.maritalStatus) : null,
    languages,
    address: addressStr,
    currentAddress,
    permanentAddress,
    currentAddressLine1: currentAddress?.line1 || (raw.currentAddressLine1 ? String(raw.currentAddressLine1) : null),
    currentCity: currentAddress?.city || (raw.currentCity ? String(raw.currentCity) : null),
    currentState: currentAddress?.state || (raw.currentState ? String(raw.currentState) : null),
    currentPostalCode: currentAddress?.postalCode || (raw.currentPostalCode ? String(raw.currentPostalCode) : null),
    currentCountry: currentAddress?.country || (raw.currentCountry ? String(raw.currentCountry) : null),
    photoUrl: resolvePatientPhotoUrl(raw.photoUrl ? String(raw.photoUrl) : null),
    knownAllergies: allergies,
    chronicConditions,
    currentMedications: Array.isArray(raw.currentMedications)
      ? (raw.currentMedications as Array<Record<string, unknown>>).map((m) => ({
          name: String(m?.name || ''),
          strength: m?.strength ? String(m.strength) : undefined,
          dosage: m?.dosage ? String(m.dosage) : undefined,
          frequency: m?.frequency ? String(m.frequency) : undefined,
          timing: m?.timing ? String(m.timing) : undefined,
        })).filter((m) => m.name.trim().length > 0)
      : [],
    previousSurgeries: Array.isArray(raw.previousSurgeries)
      ? (raw.previousSurgeries as Array<Record<string, unknown>>).map((s) => ({
          name: String(s?.name || ''),
          month: s?.month ? String(s.month) : undefined,
          year: s?.year ? String(s.year) : undefined,
        })).filter((s) => s.name.trim().length > 0)
      : [],
    familyHealthHistory: Array.isArray(raw.familyHealthHistory)
      ? (raw.familyHealthHistory as unknown[]).map((f) => String(f || '').trim()).filter(Boolean)
      : [],
    disabilities,
    emergencyContact: raw.emergencyContact as EmergencyContact | null,
    insurancePolicy: raw.insurancePolicy as InsurancePolicySummary | null,
    healthCard: raw.healthCard as HealthCardSummary | null,
    createdAt: raw.createdAt ? String(raw.createdAt) : undefined,
    updatedAt: raw.updatedAt ? String(raw.updatedAt) : undefined,
  };
}
