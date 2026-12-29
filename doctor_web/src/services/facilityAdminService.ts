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

export interface FacilitySummary {
  id: string;
  name: string;
  facilityCode: string;
  legalName?: string;
  facilityType?: string;
  phone?: string;
  emergencyPhone?: string;
  email?: string;
  website?: string;
  streetAddress?: string;
  city?: string;
  state?: string;
  country?: string;
  pinCode?: string;
  timezone?: string;
  billingCurrency?: string;
  verificationStatus?: string;
}

export interface FacilityAdminMe {
  user: {
    id: string;
    email?: string;
    roles: string[];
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
  doctorName: string;
  doctorIdentifier?: string;
  doctorSpecialty?: string;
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

export type HealthRecordCategory = 'ALL' | 'MEDICAL' | 'DENTAL' | 'VISION' | 'OTHER';
export type HealthRecordSubcategory = 'ALL' | 'LAB_REPORT' | 'PRESCRIPTION' | 'IMMUNIZATION' | 'GENERAL';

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
  category?: 'MEDICAL' | 'DENTAL' | 'VISION' | 'OTHER';
  subcategory?: 'LAB_REPORT' | 'PRESCRIPTION' | 'IMMUNIZATION' | 'GENERAL';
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

async function faFetch<T>(
  path: string,
  options: RequestInit = {},
  useAuth = true,
  hasRetried = false,
): Promise<T> {
  const token = useAuth ? getFacilityAdminToken() : null;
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
  getConsultations: () => faFetch<FacilityListRow[]>('/api/v1/facility-admin/consultations'),
  getPrescriptions: () => faFetch<FacilityListRow[]>('/api/v1/facility-admin/prescriptions'),
  getOwnFacility: () => faFetch<FacilitySummary>('/api/v1/facility-admin/facility'),
  updateOwnFacility: (payload: Record<string, string>) =>
    faFetch<FacilitySummary>('/api/v1/facility-admin/facility', {
      method: 'PUT',
      body: JSON.stringify(payload),
    }),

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
