import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import { apiClient } from './apiClient';

export const FACILITY_ADMIN_TOKEN_KEY = 'careid_fa_token';
export const FACILITY_ADMIN_REFRESH_KEY = 'careid_fa_refresh';
export const FACILITY_ADMIN_USER_KEY = 'careid_fa_user';

export interface FacilityAdminSession {
  accessToken: string;
  refreshToken?: string;
  user: {
    id: string;
    email: string;
    roles: string[];
  };
  facility?: {
    id: string;
    name: string;
    facilityCode: string;
  };
}

export function getFacilityAdminToken(): string | null {
  return localStorage.getItem(FACILITY_ADMIN_TOKEN_KEY);
}

export function saveFacilityAdminSession(session: FacilityAdminSession) {
  localStorage.setItem(FACILITY_ADMIN_TOKEN_KEY, session.accessToken);
  if (session.refreshToken) {
    localStorage.setItem(FACILITY_ADMIN_REFRESH_KEY, session.refreshToken);
  }
  localStorage.setItem(FACILITY_ADMIN_USER_KEY, JSON.stringify(session.user));
}

export function clearFacilityAdminSession() {
  localStorage.removeItem(FACILITY_ADMIN_TOKEN_KEY);
  localStorage.removeItem(FACILITY_ADMIN_REFRESH_KEY);
  localStorage.removeItem(FACILITY_ADMIN_USER_KEY);
}

async function faFetch<T>(path: string, options: RequestInit = {}): Promise<T> {
  const token = getFacilityAdminToken();
  const baseUrl =
    (import.meta as any).env?.VITE_API_BASE_URL ||
    (window.location.hostname === 'localhost'
      ? 'http://localhost:3001'
      : 'https://careapi.vnvision.in');
  const cleanBase = String(baseUrl).replace(/\/api\/v1\/?$/, '').replace(/\/$/, '');
  const res = await fetch(`${cleanBase}${path}`, {
    ...options,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...(options.headers || {}),
    },
  });
  const json = await res.json().catch(() => ({}));
  if (!res.ok) {
    const msg =
      (Array.isArray(json?.message) ? json.message.join(', ') : json?.message) ||
      json?.error ||
      `Request failed (${res.status})`;
    throw new Error(msg);
  }
  return (json?.data !== undefined ? json.data : json) as T;
}

export const facilityAdminAuthApi = {
  requestEmailOtp: (email: string) =>
    apiClient.post<{ challengeId: string; message: string }>(
      '/api/v1/auth/facility-admin/email-otp/request',
      { email: email.trim().toLowerCase(), purpose: 'FACILITY_ADMIN_LOGIN' },
    ),
  resendEmailOtp: (challengeId: string, email: string) =>
    apiClient.post<{ challengeId: string; message: string }>(
      '/api/v1/auth/facility-admin/email-otp/resend',
      { challengeId, email: email.trim().toLowerCase(), purpose: 'FACILITY_ADMIN_LOGIN' },
    ),
  verifyEmailOtp: (challengeId: string, email: string, otpCode: string) =>
    apiClient.post<{
      accessToken: string;
      refreshToken?: string;
      user: { id: string; email?: string; roles: string[] };
    }>('/api/v1/auth/facility-admin/email-otp/verify', {
      challengeId,
      email: email.trim().toLowerCase(),
      otpCode,
      purpose: 'FACILITY_ADMIN_LOGIN',
    }),
};

export const useFacilityAdminMeQuery = () =>
  useQuery({
    queryKey: ['facility-admin', 'me'],
    queryFn: () => faFetch<any>('/api/v1/facility-admin/me'),
    enabled: Boolean(getFacilityAdminToken()),
  });

export const useFacilityAdminDashboardQuery = () =>
  useQuery({
    queryKey: ['facility-admin', 'dashboard'],
    queryFn: () => faFetch<any>('/api/v1/facility-admin/dashboard'),
    enabled: Boolean(getFacilityAdminToken()),
  });

export const useFacilityAdminDoctorsQuery = (search = '') =>
  useQuery({
    queryKey: ['facility-admin', 'doctors', search],
    queryFn: () =>
      faFetch<any[]>(
        `/api/v1/facility-admin/doctors${search.trim() ? `?search=${encodeURIComponent(search.trim())}` : ''}`,
      ),
    enabled: Boolean(getFacilityAdminToken()),
  });

export const useFacilityAdminDoctorDetailQuery = (doctorId?: string) =>
  useQuery({
    queryKey: ['facility-admin', 'doctor', doctorId],
    queryFn: () => faFetch<any>(`/api/v1/facility-admin/doctors/${doctorId}`),
    enabled: Boolean(getFacilityAdminToken() && doctorId),
  });

export const useFacilityAdminDoctorScheduleQuery = (
  doctorId?: string,
  view: 'day' | 'week' | 'month' = 'week',
  date = '',
) =>
  useQuery({
    queryKey: ['facility-admin', 'doctor-schedule', doctorId, view, date],
    queryFn: () =>
      faFetch<any>(
        `/api/v1/facility-admin/doctors/${doctorId}/schedule?view=${view}${date ? `&date=${date}` : ''}`,
      ),
    enabled: Boolean(getFacilityAdminToken() && doctorId),
  });

export const useFacilityAdminAppointmentsQuery = (filters: {
  doctorId?: string;
  patientId?: string;
  startDate?: string;
  endDate?: string;
  status?: string;
  search?: string;
  page?: number;
  limit?: number;
}) =>
  useQuery({
    queryKey: ['facility-admin', 'appointments', filters],
    queryFn: () => {
      const qs = new URLSearchParams();
      Object.entries(filters).forEach(([k, v]) => {
        if (v !== undefined && v !== '' && v !== 'ALL') qs.set(k, String(v));
      });
      return faFetch<any>(`/api/v1/facility-admin/appointments?${qs.toString()}`);
    },
    enabled: Boolean(getFacilityAdminToken()),
  });

export const useFacilityAdminPatientsQuery = (search = '') =>
  useQuery({
    queryKey: ['facility-admin', 'patients', search],
    queryFn: () =>
      faFetch<any[]>(
        `/api/v1/facility-admin/patients${search.trim() ? `?search=${encodeURIComponent(search.trim())}` : ''}`,
      ),
    enabled: Boolean(getFacilityAdminToken()),
  });

export const useFacilityAdminHealthRecordsQuery = () =>
  useQuery({
    queryKey: ['facility-admin', 'health-records'],
    queryFn: () => faFetch<any[]>('/api/v1/facility-admin/health-records'),
    enabled: Boolean(getFacilityAdminToken()),
  });

export const useFacilityAdminConsultationsQuery = () =>
  useQuery({
    queryKey: ['facility-admin', 'consultations'],
    queryFn: () => faFetch<any[]>('/api/v1/facility-admin/consultations'),
    enabled: Boolean(getFacilityAdminToken()),
  });

export const useFacilityAdminPrescriptionsQuery = () =>
  useQuery({
    queryKey: ['facility-admin', 'prescriptions'],
    queryFn: () => faFetch<any[]>('/api/v1/facility-admin/prescriptions'),
    enabled: Boolean(getFacilityAdminToken()),
  });

export const useFacilityAdminOwnFacilityQuery = () =>
  useQuery({
    queryKey: ['facility-admin', 'facility'],
    queryFn: () => faFetch<any>('/api/v1/facility-admin/facility'),
    enabled: Boolean(getFacilityAdminToken()),
  });

export const useFacilityAdminUpdateFacilityMutation = () => {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (payload: Record<string, any>) =>
      faFetch<any>('/api/v1/facility-admin/facility', {
        method: 'PUT',
        body: JSON.stringify(payload),
      }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['facility-admin', 'facility'] });
      qc.invalidateQueries({ queryKey: ['facility-admin', 'me'] });
      qc.invalidateQueries({ queryKey: ['facility-admin', 'dashboard'] });
    },
  });
};

// ─── Office Chat ─────────────────────────────────────────────────────────────

export const useFacilityAdminChatConversationsQuery = () =>
  useQuery({
    queryKey: ['facility-admin', 'chat-conversations'],
    queryFn: () => faFetch<any[]>('/api/v1/facility-admin/chat/conversations'),
    enabled: Boolean(getFacilityAdminToken()),
    refetchInterval: 15000,
  });

export const useFacilityAdminChatMessagesQuery = (conversationId?: string) =>
  useQuery({
    queryKey: ['facility-admin', 'chat-messages', conversationId],
    queryFn: () =>
      faFetch<any>(`/api/v1/facility-admin/chat/conversations/${conversationId}/messages`),
    enabled: Boolean(getFacilityAdminToken() && conversationId),
    refetchInterval: 8000,
  });

export const useFacilityAdminSendChatMessageMutation = () => {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ conversationId, content }: { conversationId: string; content: string }) =>
      faFetch<any>(`/api/v1/facility-admin/chat/conversations/${conversationId}/messages`, {
        method: 'POST',
        body: JSON.stringify({ content }),
      }),
    onSuccess: (_, vars) => {
      qc.invalidateQueries({ queryKey: ['facility-admin', 'chat-messages', vars.conversationId] });
      qc.invalidateQueries({ queryKey: ['facility-admin', 'chat-conversations'] });
    },
  });
};

// ─── Support Tickets ─────────────────────────────────────────────────────────

export const useFacilityAdminSupportTicketsQuery = () =>
  useQuery({
    queryKey: ['facility-admin', 'support-tickets'],
    queryFn: () => faFetch<any[]>('/api/v1/facility-admin/support/tickets'),
    enabled: Boolean(getFacilityAdminToken()),
  });

export const useFacilityAdminCreateSupportTicketMutation = () => {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (payload: { subject: string; description: string; category?: string; priority?: string }) =>
      faFetch<any>('/api/v1/facility-admin/support/tickets', {
        method: 'POST',
        body: JSON.stringify(payload),
      }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['facility-admin', 'support-tickets'] });
    },
  });
};

export const useFacilityAdminReplySupportTicketMutation = () => {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ ticketId, message }: { ticketId: string; message: string }) =>
      faFetch<any>(`/api/v1/facility-admin/support/tickets/${ticketId}/reply`, {
        method: 'POST',
        body: JSON.stringify({ message }),
      }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['facility-admin', 'support-tickets'] });
    },
  });
};
