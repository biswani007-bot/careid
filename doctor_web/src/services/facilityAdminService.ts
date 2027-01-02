import { useState, useEffect, useCallback } from 'react';

export const FACILITY_ADMIN_TOKEN_KEY = 'careid_fa_token';
export const FACILITY_ADMIN_REFRESH_KEY = 'careid_fa_refresh';
export const FACILITY_ADMIN_USER_KEY = 'careid_fa_user';

export interface FacilityAdminSession {
  accessToken: string;
  refreshToken?: string;
  user: {
    id: string;
    email?: string;
    roles: string[];
  };
  facility?: {
    id: string;
    name: string;
    facilityCode: string;
  };
}

export interface FacilityImageItem {
  id: string;
  originalName: string;
  mimeType: string;
  sizeBytes: number;
  caption?: string | null;
  sortOrder: number;
  createdAt: string;
  url: string;
}

export interface FacilityUploadImagesResult {
  uploaded: FacilityImageItem[];
  failed: Array<{ fileName: string; reason: string }>;
}

export interface FacilitySummary {
  id: string;
  name: string;
  facilityCode: string;
  legalName?: string | null;
  registrationNumber?: string | null;
  facilityType?: string;
  ownershipType?: string;
  buildingName?: string | null;
  phone?: string;
  emergencyPhone?: string | null;
  email?: string | null;
  website?: string | null;
  streetAddress?: string;
  city?: string;
  district?: string | null;
  state?: string;
  country?: string;
  pinCode?: string | null;
  latitude?: number | null;
  longitude?: number | null;
  timezone?: string;
  billingCurrency?: string;
  profilePhotoUrl?: string | null;
  verificationStatus?: string;
  updatedAt?: string | null;
}

export type FacilityMemberRole = 'MAIN_FACILITY_ADMIN' | 'FACILITY_MANAGER';

export const FACILITY_MODULE_KEYS = [
  'DASHBOARD',
  'PATIENTS',
  'PATIENT_DETAILS',
  'HEALTH_RECORDS',
  'CONSULTATIONS',
  'PRESCRIPTIONS',
  'DOCTOR_MANAGEMENT',
  'APPOINTMENTS',
  'FACILITY_MANAGEMENT',
  'OFFICE_CHAT',
  'OPENDENTAL',
  'SUPPORT',
] as const;

export type FacilityModuleKey = (typeof FACILITY_MODULE_KEYS)[number];

export const FACILITY_MODULES_META: ReadonlyArray<{
  key: FacilityModuleKey;
  label: string;
}> = [
  { key: 'DASHBOARD', label: 'Dashboard' },
  { key: 'PATIENTS', label: 'Patients' },
  { key: 'PATIENT_DETAILS', label: 'Patient Details' },
  { key: 'HEALTH_RECORDS', label: 'Health Records' },
  { key: 'CONSULTATIONS', label: 'Consultations' },
  { key: 'PRESCRIPTIONS', label: 'Prescriptions' },
  { key: 'DOCTOR_MANAGEMENT', label: 'Doctor Management' },
  { key: 'APPOINTMENTS', label: 'Appointments' },
  { key: 'FACILITY_MANAGEMENT', label: 'Facility Management' },
  { key: 'OFFICE_CHAT', label: 'Office Chat' },
  { key: 'OPENDENTAL', label: 'OpenDental' },
  { key: 'SUPPORT', label: 'Support' },
];

export interface FacilityCustomRoleItem {
  id: string;
  facilityId: string;
  name: string;
  code: string;
  description: string;
  permissions: FacilityModuleKey[];
  isSystem: boolean;
  isProtected: boolean;
  isActive: boolean;
  memberCount: number;
  accessStatus: 'Protected' | 'Active';
  createdAt?: string;
}

export interface RbacRolesResponse {
  facilityId: string;
  facilityName: string;
  availableModules: ReadonlyArray<{ key: FacilityModuleKey; label: string }>;
  roles: FacilityCustomRoleItem[];
}

export interface RbacRoleMemberItem {
  id: string;
  userId: string;
  fullName?: string | null;
  email?: string | null;
  phone?: string | null;
  status?: string;
  isActive: boolean;
  isLegacyPrimary?: boolean;
  customRoleId: string;
  customRoleName: string;
  avatarUrl?: string | null;
}

export interface RbacRoleMembersResponse {
  role: {
    id: string;
    name: string;
    code: string;
    isProtected: boolean;
  };
  totalCount: number;
  members: RbacRoleMemberItem[];
}

export interface RbacManagerItem {
  id: string;
  facilityId: string;
  userId: string;
  facilityRole: FacilityMemberRole;
  permissions: FacilityModuleKey[];
  isActive: boolean;
  user: {
    id: string;
    fullName?: string | null;
    email?: string | null;
    phone?: string | null;
    status?: string;
  };
}

export interface RbacMembersResponse {
  facilityId: string;
  facilityName: string;
  availableModules: ReadonlyArray<{ key: FacilityModuleKey; label: string }>;
  managers: RbacManagerItem[];
}

export function hasFacilityModuleAccess(
  me: FacilityAdminMe | undefined,
  required: FacilityModuleKey | FacilityModuleKey[],
): boolean {
  if (!me?.user) return false;
  if (me.user.facilityRole === 'MAIN_FACILITY_ADMIN') return true;
  const perms = Array.isArray(me.user.permissions) ? me.user.permissions : [];
  const reqList = Array.isArray(required) ? required : [required];
  return reqList.some((k) => perms.includes(k));
}

export interface FacilityMemberItem {
  id: string;
  facilityId: string;
  userId: string;
  facilityRole: FacilityMemberRole;
  isActive: boolean;
  createdAt: string;
  user: {
    id: string;
    fullName?: string | null;
    email?: string | null;
    phone?: string | null;
    status?: string;
  };
}

export interface AddFacilityMemberPayload {
  fullName: string;
  phone: string;
  email: string;
  facilityRole: FacilityMemberRole;
  customRoleId?: string | null;
}

export interface FacilityAdminMe {
  user: {
    id: string;
    fullName?: string | null;
    email?: string;
    phone?: string;
    status?: string;
    role?: string;
    facilityRole?: FacilityMemberRole;
    customRoleId?: string | null;
    customRoleName?: string | null;
    permissions?: FacilityModuleKey[];
    roles?: string[];
    avatarUrl?: string | null;
  };
  facility: FacilitySummary | null;
}

export interface FacilityAdminDashboard {
  facility: FacilitySummary & { todayDate?: string };
  stats: {
    totalMappedDoctors?: number;
    totalPatients?: number;
    todaysAppointments?: number;
    totalAppointments?: number;
    completedAppointments?: number;
    upcomingAppointments?: number;
    cancelledAppointments?: number;
    inProgressAppointments?: number;
    noShowAppointments?: number;
  };
  doctorActivity?: Array<{
    doctorId: string;
    fullName: string;
    specialty: string;
    providerIdentifier: string;
    clinicalPracticeType?: string;
    totalAppointments: number;
    completedAppointments: number;
    upcomingAppointments?: number;
    cancelledAppointments?: number;
    inProgressAppointments?: number;
    noShowAppointments?: number;
  }>;
  recentAppointments?: Array<{
    id: string;
    patientName: string;
    ownerName?: string;
    petName?: string | null;
    doctorName: string;
    doctorSpecialty?: string;
    doctorPracticeType?: string;
    appointmentDate: string;
    startTime: string;
    status: string;
    createdAt?: string;
  }>;
}

export interface FacilityDoctor {
  id: string;
  fullName: string;
  providerIdentifier: string;
  profilePhotoUrl?: string | null;
  specialty: string;
  subSpecialty?: string;
  department?: string | null;
  licenseNumber?: string;
  issuingBody?: string;
  licenseExpiryDate?: string;
  email?: string;
  phone?: string;
  yearsOfExperience?: number;
  assignmentType?: string;
  verificationStatus: string;
  facility?: { id?: string; name?: string; facilityCode?: string };
  stats?: {
    patientsAttended?: number;
    totalAppointments?: number;
    completedConsultations?: number;
    completedAppointments?: number;
    upcomingAppointments?: number;
    cancelledAppointments?: number;
  };
  consultationHistory?: Array<{
    id: string;
    patientName: string;
    appointmentDate: string;
    startTime: string;
    endTime: string;
    type: string;
    status: string;
  }>;
}

export interface WeeklyTimetablePeriod {
  id: string;
  sessionType: string;
  startTime: string;
  endTime: string;
  breakStart: string | null;
  breakEnd: string | null;
  scheduleTitle: string;
}

export interface WeeklyTimetableDay {
  dayOfWeek: number;
  dayName: string;
  isAvailable: boolean;
  periods: WeeklyTimetablePeriod[];
}

export interface FacilityDoctorSchedule {
  rangeStart?: string;
  rangeEnd?: string;
  timezone?: string;
  readOnly?: boolean;
  weeklyTimetable?: WeeklyTimetableDay[];
  slots?: Array<{
    id: string;
    slotDate?: string;
    startTime: string;
    endTime: string;
    slotMode?: string;
    bookedCount?: number;
    maxCapacity?: number;
    status: string;
  }>;
  unavailablePeriods?: Array<{
    id: string;
    label: string;
    start: string;
    end: string;
    reason?: string;
  }>;
  appointments?: Array<{
    id: string;
    patientName: string;
    appointmentDate: string;
    startTime: string;
    endTime: string;
    type: string;
    status: string;
  }>;
}

export interface FacilityAppointmentItem {
  id: string;
  patientId?: string;
  patientName: string;
  petName?: string | null;
  doctorName: string;
  doctorIdentifier?: string;
  doctorSpecialty?: string;
  doctorPracticeType?: string;
  appointmentDate: string;
  startTime: string;
  type: string;
  status: string;
}

export interface FacilityAppointmentsResponse {
  stats?: {
    totalAppointments?: number;
    todaysAppointments?: number;
    upcomingAppointments?: number;
    completedAppointments?: number;
    cancelledAppointments?: number;
    noShowAppointments?: number;
  };
  items: FacilityAppointmentItem[];
  pagination: {
    page: number;
    totalPages: number;
    total: number;
  };
}

export type SubjectType = 'MAIN_PATIENT' | 'FAMILY_MEMBER' | 'PET';

export interface FacilityPatientFamilySummary {
  id: string;
  fullName: string;
  relationship: string;
  relationshipLabel: string;
  phone?: string | null;
  dateOfBirth?: string | null;
  photoUrl?: string | null;
  status?: string;
}

export interface FacilityPatientPetSummary {
  id: string;
  name: string;
  species: string;
  breed?: string | null;
  gender?: string | null;
  age?: number | null;
  dob?: string | null;
  photoUrl?: string | null;
  relationshipLabel: string;
}

export interface FacilityPatientSubject {
  key: string;
  subjectType: SubjectType;
  id: string;
  displayName: string;
  identifier: string;
  relationshipLabel: string;
  relationship?: string | null;
  mainPatientId: string;
  mainPatientName: string;
  photoUrl?: string | null;
  species?: string | null;
}

export interface FacilityPatientDetail {
  id: string;
  entityType: SubjectType;
  relationshipLabel: string;
  relationship?: string | null;
  patientNumber?: string | null;
  fullName: string;
  gender?: string | null;
  bloodGroup?: string | null;
  email?: string | null;
  phone?: string | null;
  address?: string | null;
  photoUrl?: string | null;
  dateOfBirth?: string | null;
  age?: number | null;
  species?: string | null;
  breed?: string | null;
  weight?: number | null;
  weightKg?: number | null;
  heightCm?: number | null;
  microchipId?: string | null;
  notes?: string | null;
  status?: string | null;
  knownAllergies?: string[];
  chronicConditions?: string[];
  mainPatient?: {
    id: string;
    fullName: string;
    patientNumber?: string | null;
  } | null;
  familyMembers?: FacilityPatientFamilySummary[];
  pets?: FacilityPatientPetSummary[];
  appointments?: Array<{
    id: string;
    appointmentNumber?: string;
    doctorName: string;
    doctorSpecialty?: string;
    appointmentDate: string;
    startTime: string;
    status: string;
  }>;
}

export interface FacilityHealthRecordAttachment {
  id: string;
  fileName: string;
  mimeType: string;
  url: string;
}

export interface FacilityHealthRecordDetail {
  id: string;
  title: string;
  category: 'MEDICAL' | 'DENTAL' | 'VISION';
  subcategory: 'LAB_REPORT' | 'PRESCRIPTION' | 'IMMUNIZATION' | null;
  status: string;
  recordDate: string;
  sourceType: string;
  attachments: FacilityHealthRecordAttachment[];
  ocrText: string | null;
  structuredContent: Record<string, unknown> | null;
}

export type HealthRecordCategory = 'ALL' | 'MEDICAL' | 'DENTAL' | 'VISION';
export type HealthRecordSubcategory = 'ALL' | 'LAB_REPORT' | 'PRESCRIPTION' | 'IMMUNIZATION';

export interface FacilityListRow {
  id: string;
  patientNumber?: string | null;
  fullName?: string;
  title?: string;
  patientName?: string;
  prescriptionNumber?: string;
  gender?: string;
  dateOfBirth?: string;
  bloodGroup?: string;
  email?: string | null;
  phone?: string | null;
  photoUrl?: string | null;
  category?: 'MEDICAL' | 'DENTAL' | 'VISION';
  subcategory?: 'LAB_REPORT' | 'PRESCRIPTION' | 'IMMUNIZATION' | null;
  recordType?: string;
  sourceType?: string;
  recordDate?: string;
  doctorName?: string;
  specialty?: string;
  date?: string;
  startTime?: string;
  diagnosis?: string;
  status?: string;
  familyMembersCount?: number;
  petsCount?: number;
  familyMembers?: FacilityPatientFamilySummary[];
  pets?: FacilityPatientPetSummary[];
}

export interface FacilityChatConversation {
  id: string;
  patientName: string;
  doctorName: string;
  unreadCount?: number;
  lastMessage?: { content: string };
}

export interface FacilityChatMessage {
  id: string;
  senderRole: string;
  content: string;
  isMine: boolean;
  createdAt: string;
}

export interface FacilityChatMessagesResponse {
  conversation?: { patientName?: string; doctorName?: string };
  messages: FacilityChatMessage[];
}

export interface FacilitySupportTicketReply {
  id: string;
  senderRole: string;
  message: string;
  createdAt?: string;
}

export interface FacilitySupportTicket {
  id: string;
  ticketNumber: string;
  subject: string;
  description: string;
  status: string;
  createdAt: string;
  replies?: FacilitySupportTicketReply[];
}

export function getFacilityAdminToken(): string | null {
  try {
    return localStorage.getItem(FACILITY_ADMIN_TOKEN_KEY);
  } catch {
    return null;
  }
}

export function getFacilityAdminRefreshToken(): string | null {
  try {
    return localStorage.getItem(FACILITY_ADMIN_REFRESH_KEY);
  } catch {
    return null;
  }
}

export function saveFacilityAdminSession(session: FacilityAdminSession): void {
  localStorage.setItem(FACILITY_ADMIN_TOKEN_KEY, session.accessToken);
  if (session.refreshToken) {
    localStorage.setItem(FACILITY_ADMIN_REFRESH_KEY, session.refreshToken);
  }
  localStorage.setItem(FACILITY_ADMIN_USER_KEY, JSON.stringify(session.user));
}

export function clearFacilityAdminSession(): void {
  try {
    localStorage.removeItem(FACILITY_ADMIN_TOKEN_KEY);
    localStorage.removeItem(FACILITY_ADMIN_REFRESH_KEY);
    localStorage.removeItem(FACILITY_ADMIN_USER_KEY);
  } catch {
    // ignore storage errors
  }
}

function redirectToFacilityAdminLogin(): void {
  if (typeof window === 'undefined') return;
  const path = window.location.pathname;
  if (path !== '/auth/login' && path !== '/facility-admin/login') {
    window.location.replace('/auth/login');
  }
}

let activeRefreshPromise: Promise<string | null> | null = null;

/**
 * Checks whether a JWT access token is expired or within `skewMs` (default 30s) of expiry.
 * Used ONLY as a refresh-timing hint — never trusted for authorization decisions.
 */
function isFacilityAdminTokenExpiringSoon(token: string, skewMs = 30_000): boolean {
  try {
    const parts = token.split('.');
    if (parts.length !== 3 || !parts[1]) return true;
    const base64 = parts[1].replace(/-/g, '+').replace(/_/g, '/');
    const padded = base64.padEnd(base64.length + ((4 - (base64.length % 4)) % 4), '=');
    const payload = JSON.parse(atob(padded)) as { exp?: unknown };
    if (typeof payload?.exp !== 'number' || !Number.isFinite(payload.exp)) {
      return true;
    }
    return Date.now() >= payload.exp * 1000 - skewMs;
  } catch {
    return true;
  }
}

/**
 * Single-flight refresh for the Facility Admin access token.
 * Reads `careid_fa_refresh`, calls POST /api/v1/auth/token/refresh,
 * rotates stored tokens under `careid_fa_token` / `careid_fa_refresh`,
 * and preserves `careid_fa_user` and all Doctor authentication keys.
 *
 * Returns the new accessToken on success, `null` when the refresh token is
 * missing/expired/invalid/revoked, and throws on ordinary network failures.
 */
export async function refreshFacilityAdminAccessToken(): Promise<string | null> {
  if (activeRefreshPromise) {
    return activeRefreshPromise;
  }

  activeRefreshPromise = (async () => {
    const refreshToken = getFacilityAdminRefreshToken();
    if (!refreshToken) {
      return null;
    }

    const res = await fetch(`${getApiBaseUrl()}/api/v1/auth/token/refresh`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ refreshToken }),
    });

    if (!res.ok) {
      return null;
    }

    const json = (await res.json().catch(() => ({}))) as {
      data?: { accessToken?: string; refreshToken?: string };
      accessToken?: string;
      refreshToken?: string;
    };
    const payload = json?.data !== undefined ? json.data : json;
    const newAccessToken = payload?.accessToken;
    if (!newAccessToken || typeof newAccessToken !== 'string') {
      return null;
    }

    try {
      localStorage.setItem(FACILITY_ADMIN_TOKEN_KEY, newAccessToken);
      if (payload?.refreshToken && typeof payload.refreshToken === 'string') {
        localStorage.setItem(FACILITY_ADMIN_REFRESH_KEY, payload.refreshToken);
      }
    } catch {
      // ignore storage quota errors
    }

    return newAccessToken;
  })();

  try {
    return await activeRefreshPromise;
  } finally {
    activeRefreshPromise = null;
  }
}

function getApiBaseUrl(): string {
  const envBase = (import.meta as unknown as { env?: { VITE_API_BASE_URL?: string } }).env
    ?.VITE_API_BASE_URL;
  const baseUrl =
    envBase ||
    (window.location.hostname === 'localhost' || window.location.hostname === '127.0.0.1'
      ? 'http://localhost:3001'
      : 'https://careapi.vnvision.in');
  return String(baseUrl).replace(/\/api\/v1\/?$/, '').replace(/\/$/, '');
}

/**
 * Resolves a stored profile photo URL/path against the active CareID API base URL.
 * Returns null for missing/invalid values so the UI displays a neutral avatar.
 */
export function resolveFacilityAssetUrl(raw?: string | null): string | null {
  if (!raw || typeof raw !== 'string') return null;
  const trimmed = raw.trim();
  if (!trimmed) return null;
  if (/^https?:\/\//i.test(trimmed)) return trimmed;
  if (trimmed.startsWith('/')) return `${getApiBaseUrl()}${trimmed}`;
  if (trimmed.includes('/')) return `${getApiBaseUrl()}/${trimmed.replace(/^\/+/, '')}`;
  return null;
}

export async function fetchProtectedFacilityFileBlob(
  rawUrl: string,
  hasRetried = false,
): Promise<{ url: string; mimeType: string } | null> {
  const resolved = resolveFacilityAssetUrl(rawUrl);
  if (!resolved) return null;
  const token = getFacilityAdminToken();
  if (!token) return null;

  const res = await fetch(resolved, {
    headers: { Authorization: `Bearer ${token}` },
  });

  if (res.status === 401 && !hasRetried) {
    const newAccessToken = await refreshFacilityAdminAccessToken();
    if (newAccessToken) {
      return fetchProtectedFacilityFileBlob(rawUrl, true);
    }
    clearFacilityAdminSession();
    redirectToFacilityAdminLogin();
    return null;
  }

  if (!res.ok) return null;
  const blob = await res.blob();
  if (!blob || blob.size === 0) return null;
  return {
    url: URL.createObjectURL(blob),
    mimeType: blob.type || res.headers.get('content-type') || 'application/octet-stream',
  };
}

/**
 * Fetches a protected Facility Admin image URL with the isolated Bearer token
 * and returns a Blob object URL. Caller must revoke the URL on cleanup.
 * Attempts at most one single-flight token refresh on HTTP 401.
 */
export async function fetchProtectedFacilityImage(
  rawUrl: string,
  hasRetried = false,
): Promise<string | null> {
  const resolved = resolveFacilityAssetUrl(rawUrl);
  if (!resolved) return null;
  const token = getFacilityAdminToken();
  if (!token) return null;

  const res = await fetch(resolved, {
    headers: { Authorization: `Bearer ${token}` },
  });

  if (res.status === 401 && !hasRetried) {
    const newAccessToken = await refreshFacilityAdminAccessToken();
    if (newAccessToken) {
      return fetchProtectedFacilityImage(rawUrl, true);
    }
    clearFacilityAdminSession();
    redirectToFacilityAdminLogin();
    return null;
  }

  if (!res.ok) return null;
  const blob = await res.blob();
  if (!blob || blob.size === 0) return null;
  return URL.createObjectURL(blob);
}

export async function faFetch<T>(
  path: string,
  options: RequestInit = {},
  useAuth = true,
  hasRetried = false,
): Promise<T> {
  let token = useAuth ? getFacilityAdminToken() : null;

  // Proactively refresh access token if missing or within 30s of expiry
  // so concurrent requests share one refresh without triggering initial 401s.
  if (useAuth && !hasRetried && (!token || isFacilityAdminTokenExpiringSoon(token))) {
    try {
      const refreshed = await refreshFacilityAdminAccessToken();
      if (refreshed) {
        token = refreshed;
      } else {
        clearFacilityAdminSession();
        redirectToFacilityAdminLogin();
        throw new Error('Session expired. Please sign in again.');
      }
    } catch (err) {
      // Preserve session on temporary network errors; only rethrow session-expired errors.
      if (err instanceof Error && err.message === 'Session expired. Please sign in again.') {
        throw err;
      }
    }
  }

  const res = await fetch(`${getApiBaseUrl()}${path}`, {
    ...options,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...(options.headers || {}),
    },
  });

  if (res.status === 401 && useAuth && !hasRetried) {
    const newAccessToken = await refreshFacilityAdminAccessToken();
    if (newAccessToken) {
      return faFetch<T>(path, options, true, true);
    }
    clearFacilityAdminSession();
    redirectToFacilityAdminLogin();
    throw new Error('Session expired. Please sign in again.');
  }

  const json = (await res.json().catch(() => ({}))) as {
    data?: unknown;
    message?: string | string[];
    error?: string;
  };
  if (!res.ok) {
    const msg =
      (Array.isArray(json?.message) ? json.message.join(', ') : json?.message) ||
      json?.error ||
      `Request failed (${res.status})`;
    throw new Error(msg);
  }
  return (json?.data !== undefined ? json.data : json) as T;
}

export const facilityAdminApi = {
  // Authentication (Facility Admin OTP endpoints ONLY — never Doctor endpoints)
  requestEmailOtp: (email: string) =>
    faFetch<{ challengeId: string; message: string }>(
      '/api/v1/auth/facility-admin/email-otp/request',
      {
        method: 'POST',
        body: JSON.stringify({
          email: email.trim().toLowerCase(),
          purpose: 'FACILITY_ADMIN_LOGIN',
        }),
      },
      false,
    ),

  resendEmailOtp: (challengeId: string, email: string) =>
    faFetch<{ challengeId: string; message: string }>(
      '/api/v1/auth/facility-admin/email-otp/resend',
      {
        method: 'POST',
        body: JSON.stringify({
          challengeId,
          email: email.trim().toLowerCase(),
          purpose: 'FACILITY_ADMIN_LOGIN',
        }),
      },
      false,
    ),

  verifyEmailOtp: (challengeId: string, email: string, otpCode: string) =>
    faFetch<{
      accessToken: string;
      refreshToken?: string;
      user: { id: string; email?: string; roles: string[] };
    }>(
      '/api/v1/auth/facility-admin/email-otp/verify',
      {
        method: 'POST',
        body: JSON.stringify({
          challengeId,
          email: email.trim().toLowerCase(),
          otpCode,
          purpose: 'FACILITY_ADMIN_LOGIN',
        }),
      },
      false,
    ),

  // Facility-scoped data
  getMe: () => faFetch<FacilityAdminMe>('/api/v1/facility-admin/me'),
  updateMe: (payload: { fullName?: string; phone?: string }) =>
    faFetch<FacilityAdminMe>('/api/v1/facility-admin/me', {
      method: 'PUT',
      body: JSON.stringify(payload),
    }),
  uploadMyAvatar: async (file: File, hasRetried = false): Promise<{ avatarUrl: string }> => {
    let token = getFacilityAdminToken();
    if (!token || isFacilityAdminTokenExpiringSoon(token)) {
      const refreshed = await refreshFacilityAdminAccessToken().catch(() => null);
      if (refreshed) token = refreshed;
      else if (!token) {
        clearFacilityAdminSession();
        redirectToFacilityAdminLogin();
        throw new Error('Session expired. Please sign in again.');
      }
    }
    const fd = new FormData();
    fd.append('file', file);
    const res = await fetch(`${getApiBaseUrl()}/api/v1/facility-admin/me/photo`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: fd,
    });
    if (res.status === 401 && !hasRetried) {
      const next = await refreshFacilityAdminAccessToken();
      if (next) return facilityAdminApi.uploadMyAvatar(file, true);
      clearFacilityAdminSession();
      redirectToFacilityAdminLogin();
      throw new Error('Session expired. Please sign in again.');
    }
    const raw = (await res.json().catch(() => null)) as {
      data?: { avatarUrl?: string };
      avatarUrl?: string;
      message?: string | string[];
      error?: string;
    } | null;
    if (!res.ok) {
      const msg = (raw && (raw.message || raw.error)) || `Upload failed (HTTP ${res.status})`;
      throw new Error(Array.isArray(msg) ? msg.join(', ') : String(msg));
    }
    const payload = raw?.data !== undefined ? raw.data : raw;
    return { avatarUrl: String(payload?.avatarUrl || '/api/v1/facility-admin/me/photo') };
  },
  uploadFacilityLogo: async (file: File, hasRetried = false): Promise<{ profilePhotoUrl: string }> => {
    let token = getFacilityAdminToken();
    if (!token || isFacilityAdminTokenExpiringSoon(token)) {
      const refreshed = await refreshFacilityAdminAccessToken().catch(() => null);
      if (refreshed) token = refreshed;
      else if (!token) {
        clearFacilityAdminSession();
        redirectToFacilityAdminLogin();
        throw new Error('Session expired. Please sign in again.');
      }
    }
    const fd = new FormData();
    fd.append('file', file);
    const res = await fetch(`${getApiBaseUrl()}/api/v1/facility-admin/facility/logo`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: fd,
    });
    if (res.status === 401 && !hasRetried) {
      const next = await refreshFacilityAdminAccessToken();
      if (next) return facilityAdminApi.uploadFacilityLogo(file, true);
      clearFacilityAdminSession();
      redirectToFacilityAdminLogin();
      throw new Error('Session expired. Please sign in again.');
    }
    const raw = (await res.json().catch(() => null)) as {
      data?: { profilePhotoUrl?: string };
      profilePhotoUrl?: string;
      message?: string | string[];
      error?: string;
    } | null;
    if (!res.ok) {
      const msg = (raw && (raw.message || raw.error)) || `Upload failed (HTTP ${res.status})`;
      throw new Error(Array.isArray(msg) ? msg.join(', ') : String(msg));
    }
    const payload = raw?.data !== undefined ? raw.data : raw;
    return { profilePhotoUrl: String(payload?.profilePhotoUrl || '/api/v1/facility-admin/facility/logo') };
  },
  getDashboard: () => faFetch<FacilityAdminDashboard>('/api/v1/facility-admin/dashboard'),
  getDoctors: (search = '') =>
    faFetch<FacilityDoctor[]>(
      `/api/v1/facility-admin/doctors${search.trim() ? `?search=${encodeURIComponent(search.trim())}` : ''}`,
    ),
  getDoctorDetail: (doctorId: string) =>
    faFetch<FacilityDoctor>(`/api/v1/facility-admin/doctors/${doctorId}`),
  getDoctorSchedule: (doctorId: string, view: 'day' | 'week' | 'month', date: string) =>
    faFetch<FacilityDoctorSchedule>(
      `/api/v1/facility-admin/doctors/${doctorId}/schedule?view=${view}${date ? `&date=${date}` : ''}`,
    ),
  getAppointments: (filters: {
    doctorId?: string;
    patientId?: string;
    startDate?: string;
    endDate?: string;
    status?: string;
    search?: string;
    page?: number;
    limit?: number;
  }) => {
    const qs = new URLSearchParams();
    Object.entries(filters).forEach(([k, v]) => {
      if (v !== undefined && v !== '' && v !== 'ALL') qs.set(k, String(v));
    });
    return faFetch<FacilityAppointmentsResponse>(
      `/api/v1/facility-admin/appointments?${qs.toString()}`,
    );
  },
  getPatients: (search = '') =>
    faFetch<FacilityListRow[]>(
      `/api/v1/facility-admin/patients${search.trim() ? `?search=${encodeURIComponent(search.trim())}` : ''}`,
    ),
  getPatientSubjects: (search = '') =>
    faFetch<FacilityPatientSubject[]>(
      `/api/v1/facility-admin/patients/subjects${search.trim() ? `?search=${encodeURIComponent(search.trim())}` : ''}`,
    ),
  getPatientDetail: (patientId: string, subjectType: SubjectType = 'MAIN_PATIENT') =>
    faFetch<FacilityPatientDetail>(
      `/api/v1/facility-admin/patients/${encodeURIComponent(patientId)}?subjectType=${encodeURIComponent(subjectType)}`,
    ),
  getHealthRecords: (subjectType?: SubjectType, subjectId?: string) => {
    const qs = new URLSearchParams();
    if (subjectType && subjectId) {
      qs.set('subjectType', subjectType);
      qs.set('subjectId', subjectId);
    }
    const suffix = qs.toString() ? `?${qs.toString()}` : '';
    return faFetch<FacilityListRow[]>(`/api/v1/facility-admin/health-records${suffix}`);
  },
  getHealthRecordDetail: (
    recordId: string,
    subjectType: SubjectType,
    subjectId: string,
  ) =>
    faFetch<FacilityHealthRecordDetail>(
      `/api/v1/facility-admin/health-records/${encodeURIComponent(recordId)}/detail?subjectType=${encodeURIComponent(subjectType)}&subjectId=${encodeURIComponent(subjectId)}`,
    ),
  getConsultations: () => faFetch<FacilityListRow[]>('/api/v1/facility-admin/consultations'),
  getPrescriptions: () => faFetch<FacilityListRow[]>('/api/v1/facility-admin/prescriptions'),
  getOwnFacility: () => faFetch<FacilitySummary>('/api/v1/facility-admin/facility'),
  updateOwnFacility: (payload: Record<string, string>) =>
    faFetch<FacilitySummary>('/api/v1/facility-admin/facility', {
      method: 'PUT',
      body: JSON.stringify(payload),
    }),
  getFacilityImages: async (): Promise<FacilityImageItem[]> => {
    const res = await faFetch<unknown>('/api/v1/facility-admin/facility/images');
    return Array.isArray(res) ? (res as FacilityImageItem[]) : [];
  },
  uploadFacilityImages: async (
    files: File[],
    caption?: string,
    hasRetried = false,
  ): Promise<FacilityUploadImagesResult> => {
    const token = getFacilityAdminToken();
    if (!token) {
      clearFacilityAdminSession();
      redirectToFacilityAdminLogin();
      throw new Error('Unauthorized');
    }
    const formData = new FormData();
    for (const file of files) {
      formData.append('files', file);
    }
    if (caption && caption.trim()) {
      formData.append('caption', caption.trim());
    }
    const res = await fetch(`${getApiBaseUrl()}/api/v1/facility-admin/facility/images`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: formData,
    });
    if (res.status === 401 && !hasRetried) {
      const next = await refreshFacilityAdminAccessToken();
      if (next) {
        return facilityAdminApi.uploadFacilityImages(files, caption, true);
      }
      clearFacilityAdminSession();
      redirectToFacilityAdminLogin();
      throw new Error('Unauthorized');
    }
    const raw = (await res.json().catch(() => null)) as {
      data?: Partial<FacilityUploadImagesResult>;
      uploaded?: FacilityImageItem[];
      failed?: Array<{ fileName: string; reason: string }>;
      message?: string | string[];
      error?: string;
    } | null;
    if (!res.ok) {
      const msg =
        (raw && (raw.message || raw.error)) ||
        `Upload failed (HTTP ${res.status})`;
      throw new Error(Array.isArray(msg) ? msg.join(', ') : String(msg));
    }
    const payload = raw?.data !== undefined ? raw.data : raw;
    return {
      uploaded: Array.isArray(payload?.uploaded) ? payload.uploaded : [],
      failed: Array.isArray(payload?.failed) ? payload.failed : [],
    };
  },
  deleteFacilityImage: (imageId: string) =>
    faFetch<{ success: boolean; id: string }>(
      `/api/v1/facility-admin/facility/images/${encodeURIComponent(imageId)}`,
      { method: 'DELETE' },
    ),
  getFacilityMembers: () =>
    faFetch<{ facilityId: string; members: FacilityMemberItem[] }>(
      '/api/v1/facility-admin/facility/members',
    ),
  addFacilityMember: async (
    payload: AddFacilityMemberPayload,
    file?: File | null,
    hasRetried = false,
  ): Promise<FacilityMemberItem> => {
    if (!file) {
      return faFetch<FacilityMemberItem>('/api/v1/facility-admin/facility/members', {
        method: 'POST',
        body: JSON.stringify(payload),
      });
    }
    let token = getFacilityAdminToken();
    if (!token || isFacilityAdminTokenExpiringSoon(token)) {
      const refreshed = await refreshFacilityAdminAccessToken().catch(() => null);
      if (refreshed) token = refreshed;
      else if (!token) {
        clearFacilityAdminSession();
        redirectToFacilityAdminLogin();
        throw new Error('Session expired. Please sign in again.');
      }
    }
    const fd = new FormData();
    fd.append('fullName', payload.fullName);
    fd.append('phone', payload.phone);
    fd.append('email', payload.email);
    fd.append('facilityRole', payload.facilityRole);
    if (payload.customRoleId) {
      fd.append('customRoleId', payload.customRoleId);
    }
    fd.append('file', file);
    const res = await fetch(`${getApiBaseUrl()}/api/v1/facility-admin/facility/members`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: fd,
    });
    if (res.status === 401 && !hasRetried) {
      const next = await refreshFacilityAdminAccessToken();
      if (next) return facilityAdminApi.addFacilityMember(payload, file, true);
      clearFacilityAdminSession();
      redirectToFacilityAdminLogin();
      throw new Error('Session expired. Please sign in again.');
    }
    const raw = (await res.json().catch(() => null)) as {
      data?: FacilityMemberItem;
      message?: string | string[];
      error?: string;
    } | null;
    if (!res.ok) {
      const msg = (raw && (raw.message || raw.error)) || `Request failed (HTTP ${res.status})`;
      throw new Error(Array.isArray(msg) ? msg.join(', ') : String(msg));
    }
    return (raw?.data !== undefined ? raw.data : raw) as FacilityMemberItem;
  },

  // Office Chat
  getChatConversations: () =>
    faFetch<FacilityChatConversation[]>('/api/v1/facility-admin/chat/conversations'),
  getChatMessages: (conversationId: string) =>
    faFetch<FacilityChatMessagesResponse>(
      `/api/v1/facility-admin/chat/conversations/${conversationId}/messages`,
    ),
  sendChatMessage: (conversationId: string, content: string) =>
    faFetch<FacilityChatMessage>(
      `/api/v1/facility-admin/chat/conversations/${conversationId}/messages`,
      {
        method: 'POST',
        body: JSON.stringify({ content }),
      },
    ),

  // Support Tickets
  getSupportTickets: () =>
    faFetch<FacilitySupportTicket[]>('/api/v1/facility-admin/support/tickets'),
  createSupportTicket: (payload: {
    subject: string;
    description: string;
    category?: string;
    priority?: string;
  }) =>
    faFetch<FacilitySupportTicket>('/api/v1/facility-admin/support/tickets', {
      method: 'POST',
      body: JSON.stringify(payload),
    }),
  replySupportTicket: (ticketId: string, message: string) =>
    faFetch<FacilitySupportTicketReply>(
      `/api/v1/facility-admin/support/tickets/${ticketId}/reply`,
      {
        method: 'POST',
        body: JSON.stringify({ message }),
      },
    ),

  getRbacMembers: () =>
    faFetch<RbacMembersResponse>('/api/v1/facility-admin/rbac/members'),

  updateRbacMemberPermissions: (memberId: string, permissions: FacilityModuleKey[]) =>
    faFetch<RbacManagerItem>(
      `/api/v1/facility-admin/rbac/members/${encodeURIComponent(memberId)}/permissions`,
      {
        method: 'PUT',
        body: JSON.stringify({ permissions }),
      },
    ),

  getRbacRoles: () =>
    faFetch<RbacRolesResponse>('/api/v1/facility-admin/rbac/roles'),

  createRbacRole: (payload: { name: string; description?: string }) =>
    faFetch<FacilityCustomRoleItem>('/api/v1/facility-admin/rbac/roles', {
      method: 'POST',
      body: JSON.stringify(payload),
    }),

  updateRbacRolePermissions: (roleId: string, permissions: FacilityModuleKey[]) =>
    faFetch<FacilityCustomRoleItem>(
      `/api/v1/facility-admin/rbac/roles/${encodeURIComponent(roleId)}/permissions`,
      {
        method: 'PUT',
        body: JSON.stringify({ permissions }),
      },
    ),

  deleteRbacRole: (roleId: string) =>
    faFetch<{ deleted: boolean; id: string }>(
      `/api/v1/facility-admin/rbac/roles/${encodeURIComponent(roleId)}`,
      {
        method: 'DELETE',
      },
    ),

  getRbacRoleMembers: (roleId: string) =>
    faFetch<RbacRoleMembersResponse>(
      `/api/v1/facility-admin/rbac/roles/${encodeURIComponent(roleId)}/members`,
    ),
};

export function useFacilityAdminQuery<T>(
  fetcher: () => Promise<T>,
  deps: React.DependencyList,
  options?: { enabled?: boolean; pollMs?: number },
) {
  const enabled = options?.enabled ?? Boolean(getFacilityAdminToken());
  const pollMs = options?.pollMs;
  const [data, setData] = useState<T | undefined>(undefined);
  const [isLoading, setIsLoading] = useState<boolean>(enabled);
  const [error, setError] = useState<Error | null>(null);

  const run = useCallback(
    async (showLoading = false) => {
      if (!enabled) return;
      if (showLoading) setIsLoading(true);
      try {
        const result = await fetcher();
        setData(result);
        setError(null);
      } catch (err) {
        setError(err instanceof Error ? err : new Error(String(err)));
      } finally {
        setIsLoading(false);
      }
    },
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [enabled, ...deps],
  );

  useEffect(() => {
    if (!enabled) {
      setIsLoading(false);
      return;
    }
    run(true);
  }, [enabled, run]);

  useEffect(() => {
    if (!enabled || !pollMs) return;
    const id = window.setInterval(() => {
      run(false);
    }, pollMs);
    return () => window.clearInterval(id);
  }, [enabled, pollMs, run]);

  return { data, isLoading, error, refetch: () => run(false) };
}
