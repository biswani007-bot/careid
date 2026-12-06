/**
 * CareID Doctor Web - Prescription & Clinical History Backend API Service
 *
 * Source of Truth:
 * - 05. Doctor Portal:
 *   - GET /api/v1/doctors/patients/:patientProfileId/prescriptions
 *   - GET /api/v1/doctors/clinical-subjects/family/:familyMemberId/prescriptions
 *   - POST /api/v1/doctors/patients/:patientProfileId/prescriptions
 *   - GET /api/v1/doctors/patients/:patientProfileId/admissions
 *   - POST /api/v1/doctors/patients/:patientProfileId/admissions
 *   - GET /api/v1/doctors/patients/:patientProfileId/medical-records/timeline
 *   - GET /api/v1/doctors/patients/:patientProfileId/medical-records
 *   - GET /api/v1/doctors/clinical-subjects/family/:familyMemberId/medical-records
 * - 08. Medical Records:
 *   - GET /api/v1/prescriptions/:prescriptionId
 *   - POST /api/v1/prescriptions/:prescriptionId/refill
 *   - GET /api/v1/prescriptions/:prescriptionId/export
 *   - PATCH /api/v1/prescriptions/:prescriptionId/discontinue
 */

import { apiClient, ApiResponse, ApiDownloadResult, triggerBrowserDownload } from './apiClient';
import {
  MedicalRecord,
  MedicalAttachment,
  TimelineEvent,
  unwrapMedicalRecords,
  unwrapTimelineEvents,
  resolveRecordBookingId,
} from './patientService';
import {
  convertUnifiedJsonToCsv,
  ConvertCsvResult,
  UnifiedExportData,
} from '@/utils/medicalRecordCsv';
import {
  buildMedicalRecordExportUrl,
  buildMedicalRecordsUrl,
  buildPrescriptionsUrl,
  buildTimelineUrl,
  extractFamilyMemberIdFromTarget,
  stripFamilyPrefix,
} from '@/utils/clinicalSubject';

export { triggerBrowserDownload, convertUnifiedJsonToCsv };
export type { ApiDownloadResult, ConvertCsvResult, UnifiedExportData };

export interface BackendMedication {
  name: string;
  dosage: string;
  frequency: string;
  duration?: string;
  instructions?: string;
}

export interface BackendPrescription {
  id: string;
  patientProfileId: string;
  familyMemberId?: string | null;
  recipientType?: 'SELF' | 'FAMILY_MEMBER' | string;
  clinicalSubjectType?: 'SELF' | 'FAMILY_MEMBER' | string;
  clinicalSubjectId?: string;
  bookingAccountId?: string;
  appointmentId?: string | null;
  encounterId?: string | null;
  idempotencyKey?: string | null;
  clinicalSubjectName?: string;
  clinicalSubjectRelationship?: string | null;
  title: string;
  description?: string;
  category?: string;
  diagnosis?: string;
  diagnosisCode?: string;
  status: string;
  reportDate?: string;
  prescribedAt?: string;
  prescribedBy?: string;
  doctorName?: string;
  providerName?: string;
  facilityName?: string;
  medications: BackendMedication[];
  items?: Array<{
    drugName?: string;
    dosage?: string;
    frequency?: string;
    durationDays?: number;
    instructions?: string;
  }>;
  tags?: string[];
  notes?: string;
  verificationStatus?: string;
  verifiedBy?: string;
  verifiedAt?: string;
  attachments?: MedicalAttachment[];
  pickupReminderEnabled?: boolean;
  pickupReminderHours?: number;
  collected?: boolean;
  collectedAt?: string;
  createdAt: string;
  updatedAt: string;
}

export interface HospitalAdmissionDiagnosis {
  id: string;
  medicalRecordId?: string;
  code?: string | null;
  description: string;
  type: string;
  status: string;
  createdAt: string;
}

export interface HospitalAdmission {
  id: string;
  medicalRecordId?: string;
  patientProfileId: string;
  familyMemberId?: string | null;
  title: string;
  encounterType: string;
  encounterDate: string;
  dischargeDate?: string;
  facilityName?: string;
  providerName?: string;
  chiefComplaint?: string;
  clinicalNotes?: string;
  treatmentPlan?: string;
  status: string;
  diagnoses?: HospitalAdmissionDiagnosis[];
  ward?: string;
  roomBed?: string;
  admissionType?: string;
  createdAt: string;
  updatedAt: string;
}

export interface CreateHospitalAdmissionPayload {
  title: string;
  admissionDate: string;
  dischargeDate?: string;
  admissionType?: string;
  reasonForAdmission: string;
  admittingDiagnosis: string;
  ward?: string;
  roomBed?: string;
  facilityName?: string;
  attendingDoctorName?: string;
  clinicalNotes?: string;
  treatmentPlan?: string;
}

export interface PrescriptionItem {
  id: string;
  prescriptionId: string;
  recordId?: string;
  patientProfileId?: string;
  familyMemberId?: string | null;
  recipientType?: string;
  clinicalSubjectType?: string;
  clinicalSubjectId?: string;
  bookingAccountId?: string;
  appointmentId?: string | null;
  encounterId?: string | null;
  patientName?: string;
  isElectronicRx: boolean;
  medicine: string;
  dose: string;
  frequency: string;
  duration: string;
  status: string;
  statusType: 'active' | 'completed';
  prescriber: string;
  date?: string;
  notes?: string;
  instructions?: string;
  facilityName?: string;
  refillCount?: number;
  pickupReminderEnabled?: boolean;
  pickupReminderHours?: number;
  collected?: boolean;
  collectedAt?: string;
}

export interface CreatePrescriptionPayload {
  title?: string;
  medicationName: string;
  dosage: string;
  frequency: string;
  duration?: string;
  indication: string;
  instructions?: string;
  status?: string;
  providerName?: string;
  facilityName?: string;
  pickupReminderEnabled?: boolean;
  pickupReminderHours?: number;
  collected?: boolean;
  collectedAt?: string;
  encounterId?: string | null;
  appointmentId?: string | null;
  recipientType?: 'SELF' | 'FAMILY_MEMBER';
  familyMemberId?: string | null;
  clinicalSubjectType?: 'SELF' | 'FAMILY_MEMBER';
  clinicalSubjectId?: string;
  bookingAccountId?: string;
  idempotencyKey?: string;
}

export interface PrescriptionExportData {
  prescriptionId: string;
  rxNumber?: string;
  issuedAt?: string;
  patient?: {
    fullName: string;
    mrn: string;
  };
  prescriber?: {
    fullName: string;
    specialization?: string;
  };
  facilityName?: string;
  medications?: BackendMedication[];
  status?: string;
  disclaimer?: string;
  instructions?: Record<string, unknown> | string;
}

export interface ParsedPrescriptionDetails {
  medicine: string;
  dose: string;
  frequency: string;
  duration: string;
}

function omitUndefined<T extends Record<string, unknown>>(obj: T): Partial<T> {
  const result: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(obj)) {
    if (v !== undefined) {
      result[k] = v;
    }
  }
  return result as Partial<T>;
}

/**
 * Intelligent regex parser to extract dosage, frequency, and duration from
 * treatment plans and clinical orders when converting unstructured notes.
 */
export function parseTreatmentPlan(treatmentPlan: string, fallbackTitle: string): ParsedPrescriptionDetails {
  if (!treatmentPlan || !treatmentPlan.trim()) {
    return {
      medicine: fallbackTitle || 'Clinical Regimen',
      dose: '—',
      frequency: 'As directed',
      duration: '—',
    };
  }

  const cleanPlan = treatmentPlan.trim();

  const parts = cleanPlan.split(/\s*[•|;]\s*/);
  if (parts.length >= 2) {
    const medPart = parts[0].trim();
    const doseMatch = medPart.match(/(\d+(?:\.\d+)?\s*(?:mg|mcg|g|ml|units?|tablets?|capsules?))/i);
    const dose = doseMatch
      ? doseMatch[1]
      : parts[1] && parts[1].match(/\d+\s*(?:mg|mcg|g|ml)/i)
        ? parts[1].trim()
        : '—';
    const medicine = doseMatch ? medPart.replace(doseMatch[0], '').trim() : medPart;

    return {
      medicine: medicine || medPart,
      dose,
      frequency: parts[1] || 'As directed',
      duration: parts[2] || '—',
    };
  }

  const doseRegex = /(\d+(?:\.\d+)?\s*(?:mg|mcg|g|ml|units?|tablets?|capsules?))/i;
  const doseMatch = cleanPlan.match(doseRegex);
  const dose = doseMatch ? doseMatch[1].trim() : '—';

  const freqRegex =
    /(once\s+daily|twice\s+daily|thrice\s+daily|three\s+times\s+daily|every\s+\d+\s+hours?|daily|bid|tid|qid|prn|as\s+needed|at\s+bedtime|q\d+h|weekly)/i;
  const freqMatch = cleanPlan.match(freqRegex);
  const frequency = freqMatch ? freqMatch[1].trim() : 'As directed';

  const durRegex = /(?:for\s+)?(\d+\s+(?:days?|weeks?|months?)|ongoing)/i;
  const durMatch = cleanPlan.match(durRegex);
  const duration = durMatch ? durMatch[1].trim() : '—';

  const firstSentence = cleanPlan.split(/[.;\n]/)[0].trim();
  let medicine = firstSentence;
  if (doseMatch) medicine = medicine.replace(doseMatch[0], '').trim();
  if (freqMatch) medicine = medicine.replace(freqMatch[0], '').trim();
  medicine = medicine.replace(/^prescribe(?:d)?\s+/i, '').replace(/^[•\s-]+/, '').trim();

  return {
    medicine: medicine || fallbackTitle || 'Prescription Order',
    dose,
    frequency,
    duration,
  };
}

/**
 * Universal safe unwrapper for BackendPrescription arrays regardless of backend envelope nesting
 */
export function unwrapPrescriptions(rawData: unknown): BackendPrescription[] {
  if (!rawData) return [];
  if (Array.isArray(rawData)) return rawData as BackendPrescription[];
  if (typeof rawData === 'object') {
    const obj = rawData as Record<string, unknown>;
    if (Array.isArray(obj.data)) return obj.data as BackendPrescription[];
    if (Array.isArray(obj.prescriptions)) return obj.prescriptions as BackendPrescription[];
    if (Array.isArray(obj.items)) return obj.items as BackendPrescription[];
    if (obj.data && typeof obj.data === 'object') {
      const nested = obj.data as Record<string, unknown>;
      if (Array.isArray(nested.data)) return nested.data as BackendPrescription[];
      if (Array.isArray(nested.items)) return nested.items as BackendPrescription[];
      if (Array.isArray(nested.prescriptions)) return nested.prescriptions as BackendPrescription[];
    }
  }
  return [];
}

/**
 * Universal safe unwrapper for HospitalAdmission arrays regardless of backend envelope nesting
 */
export function unwrapAdmissions(rawData: unknown): HospitalAdmission[] {
  if (!rawData) return [];
  if (Array.isArray(rawData)) return rawData as HospitalAdmission[];
  if (typeof rawData === 'object') {
    const obj = rawData as Record<string, unknown>;
    if (Array.isArray(obj.data)) return obj.data as HospitalAdmission[];
    if (Array.isArray(obj.admissions)) return obj.admissions as HospitalAdmission[];
    if (Array.isArray(obj.items)) return obj.items as HospitalAdmission[];
    if (obj.data && typeof obj.data === 'object') {
      const nested = obj.data as Record<string, unknown>;
      if (Array.isArray(nested.data)) return nested.data as HospitalAdmission[];
      if (Array.isArray(nested.items)) return nested.items as HospitalAdmission[];
      if (Array.isArray(nested.admissions)) return nested.admissions as HospitalAdmission[];
    }
  }
  return [];
}

export const prescriptionService = {
  /**
   * Fetch authentic prescriptions from the backend with strict SELF vs FAMILY_MEMBER scoping.
   */
  async getPatientPrescriptions(
    patientProfileId: string,
    familyMemberId?: string | null,
    recipientType?: 'SELF' | 'FAMILY_MEMBER'
  ): Promise<BackendPrescription[]> {
    const fmId = extractFamilyMemberIdFromTarget(patientProfileId, familyMemberId);
    if (!patientProfileId && !fmId) return [];

    try {
      if ((recipientType === 'FAMILY_MEMBER' && !fmId) || (recipientType === 'SELF' && fmId)) throw new Error('Conflicting clinical subject.');
      const bookingId = await resolveRecordBookingId(patientProfileId, fmId);
      const endpoint = buildPrescriptionsUrl(bookingId, {
        familyMemberId: fmId,
        recipientType: recipientType || (fmId ? 'FAMILY_MEMBER' : undefined),
        page: 1,
        limit: 50,
      });
      const response = await apiClient.get<unknown>(endpoint);
      const payload = response.data !== undefined ? response.data : response;
      return unwrapPrescriptions(payload).filter(r => (r.familyMemberId ?? null) === fmId);
    } catch (err: unknown) {
      console.warn('[prescriptionService] Failed to load prescriptions:', err);
      throw err;
    }
  },

  /**
   * Submit a new authentic prescription to the live backend.
   * Omits undefined/empty optional properties to satisfy NestJS ValidationPipe(forbidNonWhitelisted).
   */
  async createPrescription(
    patientProfileId: string,
    payload: CreatePrescriptionPayload
  ): Promise<BackendPrescription> {
    const resolvedBookingId = stripFamilyPrefix(payload.bookingAccountId || patientProfileId);
    const resolvedFmId = extractFamilyMemberIdFromTarget(
      patientProfileId,
      payload.familyMemberId
    );
    const targetPathId = resolvedBookingId || resolvedFmId;
    if (!targetPathId) {
      throw new Error('Patient Profile ID is required to create a prescription.');
    }

    let durationDays = 14;
    if (payload.duration) {
      const parsedDays = parseInt(payload.duration.replace(/\D/g, ''), 10);
      if (!isNaN(parsedDays) && parsedDays > 0) durationDays = parsedDays;
    }

    const resolvedRecipientType =
      payload.recipientType ||
      payload.clinicalSubjectType ||
      (resolvedFmId ? 'FAMILY_MEMBER' : undefined);

    const requestBody = omitUndefined({
      title:
        payload.title?.trim() ||
        `Prescription for ${payload.indication?.trim() || payload.medicationName.trim()}`,
      diagnosis: payload.indication?.trim() || undefined,
      notes: payload.instructions?.trim() || undefined,
      status: payload.status?.trim() || undefined,
      facilityName: payload.facilityName?.trim() || undefined,
      pickupReminderEnabled: Boolean(payload.pickupReminderEnabled),
      pickupReminderHours: payload.pickupReminderHours ? Number(payload.pickupReminderHours) : 2,
      encounterId: payload.encounterId?.trim() || undefined,
      appointmentId: payload.appointmentId?.trim() || undefined,
      recipientType: resolvedRecipientType,
      familyMemberId: resolvedFmId || undefined,
      clinicalSubjectType: payload.clinicalSubjectType || resolvedRecipientType,
      clinicalSubjectId:
        payload.clinicalSubjectId?.trim() ||
        (resolvedFmId || resolvedBookingId || undefined),
      bookingAccountId: resolvedBookingId || undefined,
      idempotencyKey: payload.idempotencyKey?.trim() || undefined,
      medications: [
        omitUndefined({
          name: payload.medicationName.trim(),
          dosage: payload.dosage.trim(),
          frequency: payload.frequency.trim(),
          duration: payload.duration?.trim() || `${durationDays} days`,
          instructions: payload.instructions?.trim() || undefined,
        }),
      ],
    });

    const response = await apiClient.post<BackendPrescription>(
      `/api/v1/doctors/patients/${encodeURIComponent(targetPathId)}/prescriptions`,
      requestBody
    );

    const result = (response.data as unknown as { data?: BackendPrescription })?.data || response.data;
    return result;
  },

  /**
   * Authorize a prescription refill live on the backend
   * Endpoint: POST /api/v1/prescriptions/:prescriptionId/refill
   */
  async authorizeRefill(
    prescriptionId: string,
    quantity = 1,
    notes?: string
  ): Promise<Record<string, unknown>> {
    if (!prescriptionId) {
      throw new Error('Prescription ID is required to authorize a refill.');
    }

    const payload = {
      quantity,
      notes: notes || 'Standard refill authorized by attending clinician',
    };

    const response = await apiClient.post<Record<string, unknown>>(
      `/api/v1/prescriptions/${encodeURIComponent(prescriptionId)}/refill`,
      payload
    );

    return response.data;
  },

  /**
   * Discontinue an active prescription with clinical justification
   * Endpoint: PATCH /api/v1/prescriptions/:prescriptionId/discontinue
   */
  async discontinuePrescription(
    prescriptionId: string,
    reason: string,
    notes?: string
  ): Promise<Record<string, unknown>> {
    if (!prescriptionId) {
      throw new Error('Prescription ID is required to discontinue.');
    }

    const payload = omitUndefined({
      reason,
      notes: notes || undefined,
    });

    const response = await apiClient.patch<Record<string, unknown>>(
      `/api/v1/prescriptions/${encodeURIComponent(prescriptionId)}/discontinue`,
      payload
    );

    return response.data;
  },

  /**
   * Mark prescription as collected by patient/pharmacy
   * Endpoint: PATCH /api/v1/prescriptions/:prescriptionId/collect
   */
  async markPrescriptionCollected(
    patientProfileId: string,
    prescriptionId: string
  ): Promise<Record<string, unknown>> {
    if (!prescriptionId) {
      throw new Error('Prescription ID is required to mark as collected.');
    }

    try {
      const response = await apiClient.patch<
        Record<string, unknown> | { data: Record<string, unknown> }
      >(`/api/v1/prescriptions/${encodeURIComponent(prescriptionId)}/collect`);
      const payload = response.data;
      if (payload && typeof payload === 'object' && 'data' in payload && payload.data) {
        return payload.data as Record<string, unknown>;
      }
      return payload as Record<string, unknown>;
    } catch {
      const cleanPatientId = stripFamilyPrefix(patientProfileId);
      const response = await apiClient.patch<
        Record<string, unknown> | { data: Record<string, unknown> }
      >(
        `/api/v1/doctors/patients/${encodeURIComponent(cleanPatientId)}/prescriptions/${encodeURIComponent(prescriptionId)}/collect`
      );
      const payload = response.data;
      if (payload && typeof payload === 'object' && 'data' in payload && payload.data) {
        return payload.data as Record<string, unknown>;
      }
      return payload as Record<string, unknown>;
    }
  },

  /**
   * Update prescription pickup reminder configuration
   * Endpoint: PATCH /api/v1/prescriptions/:prescriptionId/reminder
   */
  async updateReminderSettings(
    prescriptionId: string,
    enabled?: boolean,
    hours?: number
  ): Promise<Record<string, unknown>> {
    if (!prescriptionId) {
      throw new Error('Prescription ID is required to update reminder settings.');
    }

    const payload: { enabled?: boolean; hours?: number } = {};
    if (enabled !== undefined) payload.enabled = enabled;
    if (hours !== undefined) payload.hours = hours;

    const response = await apiClient.patch<
      Record<string, unknown> | { data: Record<string, unknown> }
    >(`/api/v1/prescriptions/${encodeURIComponent(prescriptionId)}/reminder`, payload);
    const data = response.data;
    if (data && typeof data === 'object' && 'data' in data && data.data) {
      return data.data as Record<string, unknown>;
    }
    return data as Record<string, unknown>;
  },

  /**
   * Export complete unified clinical medical record for authorized patient or dependent
   */
  async exportPatientMedicalRecord(
    patientProfileId: string,
    format: 'PDF' | 'JSON' = 'PDF',
    options?: { familyMemberId?: string | null; recipientType?: 'SELF' | 'FAMILY_MEMBER' }
  ): Promise<ApiDownloadResult> {
    if (!patientProfileId) {
      throw new Error('Patient Profile ID is required to export medical record.');
    }

    const baseUrl = buildMedicalRecordExportUrl(patientProfileId, {
      familyMemberId: options?.familyMemberId,
      recipientType: options?.recipientType,
      format: format.toLowerCase() as 'json' | 'csv',
    });
    const endpoint = baseUrl.replace(/format=json|format=csv/i, `format=${format}`);

    return await apiClient.download(endpoint, {
      headers: {
        Accept: format === 'PDF' ? 'application/pdf, application/json, */*' : 'application/json',
      },
    });
  },

  /**
   * Export complete patient/dependent medical record as an RFC 4180 normalized CSV file
   */
  async exportPatientMedicalRecordCsv(
    patientProfileId: string,
    fallbackPatientName = '',
    options?: { familyMemberId?: string | null; recipientType?: 'SELF' | 'FAMILY_MEMBER' }
  ): Promise<ConvertCsvResult> {
    if (!patientProfileId) {
      throw new Error('Patient Profile ID is required to export medical record.');
    }

    const endpoint = buildMedicalRecordExportUrl(patientProfileId, {
      familyMemberId: options?.familyMemberId,
      recipientType: options?.recipientType,
      format: 'json',
    }).replace(/format=json/i, 'format=JSON');

    const response = await apiClient.get<UnifiedExportData>(endpoint, {
      Accept: 'application/json',
    });

    const exportData =
      (response.data as unknown as { data?: UnifiedExportData })?.data ||
      response.data ||
      (response as unknown as UnifiedExportData);
    return convertUnifiedJsonToCsv(exportData, fallbackPatientName);
  },

  /**
   * Export a clinical prescription summary
   * Endpoint: GET /api/v1/prescriptions/:prescriptionId/export
   */
  async exportPrescription(prescriptionId: string): Promise<PrescriptionExportData> {
    if (!prescriptionId) {
      throw new Error('Prescription ID is required to export.');
    }

    const response = await apiClient.get<PrescriptionExportData>(
      `/api/v1/prescriptions/${encodeURIComponent(prescriptionId)}/export`
    );

    return (response.data as unknown as { data?: PrescriptionExportData })?.data || response.data;
  },

  /**
   * Download genuine prescription PDF
   * Endpoint: GET /api/v1/prescriptions/:prescriptionId/export?format=PDF
   */
  async downloadPrescriptionPdf(prescriptionId: string): Promise<ApiDownloadResult> {
    if (!prescriptionId) {
      throw new Error('Prescription ID is required to download PDF.');
    }
    const result = await apiClient.download(
      `/api/v1/prescriptions/${encodeURIComponent(prescriptionId)}/export?format=PDF`
    );
    const filename =
      result.filename || `prescription-${prescriptionId.substring(0, 8).toUpperCase()}.pdf`;
    triggerBrowserDownload(result.blob, filename);
    return { ...result, filename };
  },

  /**
   * Check medication interactions & allergy conflicts
   * Endpoint: POST /api/v1/prescriptions/check-interactions
   */
  async checkInteractions(payload: {
    patientProfileId?: string;
    bookingAccountId?: string;
    appointmentId?: string | null;
    encounterId?: string | null;
    familyMemberId?: string | null;
    recipientType?: 'SELF' | 'FAMILY_MEMBER';
    clinicalSubjectType?: 'SELF' | 'FAMILY_MEMBER';
    clinicalSubjectId?: string;
    medications: Array<{
      drugName: string;
      dosage?: string;
      frequency?: string;
      route?: string;
    }>;
  }): Promise<{
    hasConflict: boolean;
    severity: string;
    screeningStatus: 'COMPLETE' | 'INCOMPLETE';
    missingData: string[];
    patientProfileId?: string;
    recipientType?: 'SELF' | 'FAMILY_MEMBER';
    familyMemberId?: string | null;
    clinicalSubjectId?: string;
    interactions: Array<{
      drugA: string;
      drugB: string;
      severity: string;
      clinicalDescription: string;
      recommendation: string;
    }>;
    allergyAlerts: Array<{
      drugName: string;
      allergyMatched: string;
      severity: string;
      reaction: string;
    }>;
    duplicateTherapyAlerts: Array<{
      drugA: string;
      drugB: string;
      therapeuticClass: string;
      warning: string;
    }>;
  }> {
    const cleanBody = omitUndefined({
      patientProfileId: payload.patientProfileId
        ? stripFamilyPrefix(payload.patientProfileId)
        : undefined,
      familyMemberId: payload.familyMemberId || undefined,
      recipientType:
        payload.recipientType || (payload.familyMemberId ? 'FAMILY_MEMBER' : undefined),
      clinicalSubjectType:
        payload.clinicalSubjectType || (payload.familyMemberId ? 'FAMILY_MEMBER' : undefined),
      clinicalSubjectId: payload.clinicalSubjectId || undefined,
      bookingAccountId: payload.bookingAccountId || undefined,
      appointmentId: payload.appointmentId || undefined,
      encounterId: payload.encounterId || undefined,
      medications: payload.medications,
    });
    const res = await apiClient.post<Record<string, unknown>>(
      '/api/v1/prescriptions/check-interactions',
      cleanBody
    );
    const data = res.data;
    return (
      (data && typeof data === 'object' && 'data' in data
        ? (data as { data: unknown }).data
        : data) as {
        hasConflict: boolean;
        severity: string;
        screeningStatus: 'COMPLETE' | 'INCOMPLETE';
        missingData: string[];
        patientProfileId?: string;
        recipientType?: 'SELF' | 'FAMILY_MEMBER';
        familyMemberId?: string | null;
        clinicalSubjectId?: string;
        interactions: Array<{
          drugA: string;
          drugB: string;
          severity: string;
          clinicalDescription: string;
          recommendation: string;
        }>;
        allergyAlerts: Array<{
          drugName: string;
          allergyMatched: string;
          severity: string;
          reaction: string;
        }>;
        duplicateTherapyAlerts: Array<{
          drugA: string;
          drugB: string;
          therapeuticClass: string;
          warning: string;
        }>;
      }
    );
  },

  /**
   * Create an electronic prescription order with structured items
   * Endpoint: POST /api/v1/doctors/patients/:patientProfileId/prescriptions
   */
  async createElectronicPrescription(
    patientProfileId: string,
    payload: {
      diagnosisCode?: string;
      notes?: string;
      status?: string;
      facilityName?: string;
      refillsAllowed?: number;
      encounterId?: string | null;
      appointmentId?: string | null;
      recipientType?: 'SELF' | 'FAMILY_MEMBER';
      familyMemberId?: string | null;
      clinicalSubjectType?: 'SELF' | 'FAMILY_MEMBER';
      clinicalSubjectId?: string;
      bookingAccountId?: string;
      idempotencyKey?: string;
      items: Array<{
        drugName: string;
        dosage: string;
        form: string;
        route?: string;
        frequency: string;
        durationDays: number;
        instructions?: string;
      }>;
    }
  ): Promise<BackendPrescription> {
    const resolvedBookingId = stripFamilyPrefix(payload.bookingAccountId || patientProfileId);
    const resolvedFmId = extractFamilyMemberIdFromTarget(
      patientProfileId,
      payload.familyMemberId
    );
    const targetPathId = resolvedBookingId || resolvedFmId;
    if (!targetPathId) {
      throw new Error('Patient Profile ID is required to write a prescription.');
    }

    const medicationNames = payload.items.map((m) => m.drugName.trim()).filter(Boolean);
    const resolvedRecipientType =
      payload.recipientType ||
      payload.clinicalSubjectType ||
      (resolvedFmId ? 'FAMILY_MEMBER' : undefined);

    const requestBody = omitUndefined({
      title: payload.diagnosisCode?.trim()
        ? `Prescription for ${payload.diagnosisCode.trim()}`
        : `Prescription (${medicationNames.join(', ') || 'Medication Order'})`,
      diagnosis: payload.diagnosisCode?.trim() || undefined,
      notes: payload.notes?.trim() || undefined,
      status: payload.status?.trim() || undefined,
      facilityName: payload.facilityName?.trim() || undefined,
      encounterId: payload.encounterId?.trim() || undefined,
      appointmentId: payload.appointmentId?.trim() || undefined,
      recipientType: resolvedRecipientType,
      familyMemberId: resolvedFmId || undefined,
      clinicalSubjectType: payload.clinicalSubjectType || resolvedRecipientType,
      clinicalSubjectId:
        payload.clinicalSubjectId?.trim() ||
        (resolvedFmId || resolvedBookingId || undefined),
      bookingAccountId: resolvedBookingId || undefined,
      idempotencyKey: payload.idempotencyKey?.trim() || undefined,
      medications: payload.items.map((m) => {
        const extra = [m.form?.trim(), m.route?.trim(), m.instructions?.trim()]
          .filter(Boolean)
          .join(' • ');
        return omitUndefined({
          name: m.drugName.trim(),
          dosage: m.dosage.trim(),
          frequency: m.frequency.trim(),
          duration: `${m.durationDays} days`,
          instructions: extra || undefined,
        });
      }),
    });

    const res = await apiClient.post<BackendPrescription | { data: BackendPrescription }>(
      `/api/v1/doctors/patients/${encodeURIComponent(targetPathId)}/prescriptions`,
      requestBody
    );
    const data = res.data;
    if (data && typeof data === 'object' && 'data' in data && data.data) {
      return data.data;
    }
    return data as BackendPrescription;
  },

  /**
   * Fetch authentic hospital admission records for an authorized patient
   * Endpoint: GET /api/v1/doctors/patients/:patientProfileId/admissions
   */
  async getPatientAdmissions(
    patientProfileId: string,
    familyMemberId?: string | null
  ): Promise<HospitalAdmission[]> {
    const cleanId = stripFamilyPrefix(patientProfileId);
    if (!cleanId) return [];

    try {
      const fmParam = familyMemberId
        ? `&familyMemberId=${encodeURIComponent(familyMemberId)}`
        : '';
      const response = await apiClient.get<unknown>(
        `/api/v1/doctors/patients/${encodeURIComponent(cleanId)}/admissions?page=1&limit=50${fmParam}`
      );

      const payload = response.data !== undefined ? response.data : response;
      return unwrapAdmissions(payload);
    } catch (err: unknown) {
      console.warn('[prescriptionService] Failed to load admissions:', err);
      throw err;
    }
  },

  /**
   * Record a hospital admission for an authorized patient
   * Endpoint: POST /api/v1/doctors/patients/:patientProfileId/admissions
   */
  async createAdmission(
    patientProfileId: string,
    payload: CreateHospitalAdmissionPayload
  ): Promise<HospitalAdmission> {
    const cleanId = stripFamilyPrefix(patientProfileId);
    if (!cleanId) {
      throw new Error('Patient Profile ID is required to record admission.');
    }

    const response = await apiClient.post<HospitalAdmission>(
      `/api/v1/doctors/patients/${encodeURIComponent(cleanId)}/admissions`,
      payload
    );

    return (response.data as unknown as { data?: HospitalAdmission })?.data || response.data;
  },

  /**
   * Fetch chronological patient clinical records timeline
   */
  async getPatientTimeline(
    patientProfileId: string,
    options?: { familyMemberId?: string | null; recipientType?: 'SELF' | 'FAMILY_MEMBER' }
  ): Promise<TimelineEvent[]> {
    const fmId = extractFamilyMemberIdFromTarget(patientProfileId, options?.familyMemberId);
    const cleanPatientId = stripFamilyPrefix(patientProfileId);
    if (!cleanPatientId || patientProfileId.trim().toLowerCase().startsWith('family:')) {
      return [];
    }

    try {
      const url = buildTimelineUrl(cleanPatientId, {
        familyMemberId: fmId,
        recipientType: options?.recipientType || (fmId ? 'FAMILY_MEMBER' : undefined),
        page: 1,
        limit: 50,
      });
      const response = await apiClient.get<unknown>(url);
      return unwrapTimelineEvents(response.data);
    } catch {
      return [];
    }
  },

  /**
   * Fetch medical records for patient or family member
   */
  async getPatientMedicalRecords(
    patientProfileId: string,
    options?: { familyMemberId?: string | null; recipientType?: 'SELF' | 'FAMILY_MEMBER' }
  ): Promise<MedicalRecord[]> {
    const fmId = extractFamilyMemberIdFromTarget(patientProfileId, options?.familyMemberId);
    if (!patientProfileId && !fmId) return [];

    try {
      const url = buildMedicalRecordsUrl(patientProfileId, {
        familyMemberId: fmId,
        recipientType: options?.recipientType || (fmId ? 'FAMILY_MEMBER' : undefined),
        page: 1,
        limit: 50,
      });
      const response: ApiResponse<unknown> = await apiClient.get<unknown>(url);
      return unwrapMedicalRecords(response.data);
    } catch {
      return [];
    }
  },
};

export default prescriptionService;
