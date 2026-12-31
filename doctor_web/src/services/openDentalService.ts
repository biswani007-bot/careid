/**
 * CareID — Shared OpenDental EHR Integration Service
 * Connects both Doctor Panel and Facility Admin Panel to the SAME facility-level
 * backend configuration under `/api/v1/ehr/opendental`.
 *
 * Security: API credentials are NEVER stored in localStorage or sessionStorage.
 */

import { apiClient } from '@/services/apiClient';
import { faFetch } from '@/services/facilityAdminService';

export type OpenDentalPanelMode = 'doctor' | 'facility-admin';

export interface OpenDentalFacilityOption {
  id: string;
  name: string;
  facilityCode: string;
  assignmentType: string;
}

export interface OpenDentalSyncCounts {
  providers?: number;
  patients?: number;
  appointments?: number;
}

export interface OpenDentalConfig {
  configured: boolean;
  id: string | null;
  facilityId: string;
  facilityName: string;
  facilityCode: string;
  availableFacilities: OpenDentalFacilityOption[];
  provider: string;
  baseUrl: string;
  developerKeyMasked: string;
  customerKeyMasked: string;
  hasDeveloperKey: boolean;
  hasCustomerKey: boolean;
  isActive: boolean;
  connectionStatus: 'NOT_CONFIGURED' | 'DISCONNECTED' | 'CONNECTED' | 'ERROR' | string;
  lastTestAt: string | null;
  lastTestStatus: 'SUCCESS' | 'FAILED' | null | string;
  lastTestMessage: string | null;
  lastSyncAt: string | null;
  lastSyncStatus: 'SUCCESS' | 'PARTIAL' | 'FAILED' | null | string;
  lastSyncError: string | null;
  syncCounts: OpenDentalSyncCounts | null;
  updatedAt: string | null;
}

export interface OpenDentalTestResponse {
  test: {
    success: boolean;
    statusCode?: number;
    message: string;
    latencyMs: number;
  };
  config: OpenDentalConfig;
}

export interface OpenDentalSyncResponse {
  status: 'SUCCESS' | 'PARTIAL' | 'FAILED' | string;
  counts: OpenDentalSyncCounts;
  errors: string[];
  config: OpenDentalConfig;
}

export interface OpenDentalSyncRecord {
  id: string;
  resourceType: 'PROVIDER' | 'PATIENT' | 'APPOINTMENT' | string;
  externalId: string;
  metadata?: Record<string, unknown> | null;
  lastSyncedAt: string;
}

async function request<T>(
  mode: OpenDentalPanelMode,
  method: 'GET' | 'PUT' | 'POST' | 'DELETE',
  path: string,
  body?: unknown,
): Promise<T> {
  if (mode === 'facility-admin') {
    return faFetch<T>(path, {
      method,
      ...(body !== undefined ? { body: JSON.stringify(body) } : {}),
    });
  }

  if (method === 'GET') {
    const res = await apiClient.get<T>(path);
    return res.data;
  }
  if (method === 'PUT') {
    const res = await apiClient.put<T>(path, body);
    return res.data;
  }
  if (method === 'POST') {
    const res = await apiClient.post<T>(path, body);
    return res.data;
  }
  const res = await apiClient.delete<T>(path);
  return res.data;
}

function withFacilityQuery(basePath: string, facilityId?: string, extra?: Record<string, string>) {
  const params = new URLSearchParams();
  if (facilityId) params.set('facilityId', facilityId);
  if (extra) {
    for (const [k, v] of Object.entries(extra)) {
      if (v) params.set(k, v);
    }
  }
  const qs = params.toString();
  return qs ? `${basePath}?${qs}` : basePath;
}

export const openDentalApi = {
  getConfig: (mode: OpenDentalPanelMode, facilityId?: string) =>
    request<OpenDentalConfig>(
      mode,
      'GET',
      withFacilityQuery('/api/v1/ehr/opendental', facilityId),
    ),

  upsertConfig: (
    mode: OpenDentalPanelMode,
    payload: {
      facilityId?: string;
      baseUrl?: string;
      developerKey?: string;
      customerKey?: string;
    },
  ) => request<OpenDentalConfig>(mode, 'PUT', '/api/v1/ehr/opendental', payload),

  testConnection: (mode: OpenDentalPanelMode, facilityId?: string) =>
    request<OpenDentalTestResponse>(
      mode,
      'POST',
      '/api/v1/ehr/opendental/test',
      facilityId ? { facilityId } : {},
    ),

  activate: (mode: OpenDentalPanelMode, facilityId?: string) =>
    request<OpenDentalConfig>(
      mode,
      'POST',
      '/api/v1/ehr/opendental/activate',
      facilityId ? { facilityId } : {},
    ),

  disconnect: (mode: OpenDentalPanelMode, facilityId?: string) =>
    request<OpenDentalConfig>(
      mode,
      'POST',
      '/api/v1/ehr/opendental/disconnect',
      facilityId ? { facilityId } : {},
    ),

  deleteConfig: (mode: OpenDentalPanelMode, facilityId?: string) =>
    request<{ deleted: boolean; facilityId: string; config: OpenDentalConfig }>(
      mode,
      'DELETE',
      withFacilityQuery('/api/v1/ehr/opendental', facilityId),
    ),

  syncNow: (
    mode: OpenDentalPanelMode,
    payload: {
      facilityId?: string;
      resources?: Array<'PROVIDER' | 'PATIENT' | 'APPOINTMENT'>;
    } = {},
  ) => request<OpenDentalSyncResponse>(mode, 'POST', '/api/v1/ehr/opendental/sync', payload),

  getSyncRecords: (
    mode: OpenDentalPanelMode,
    facilityId?: string,
    resourceType?: string,
  ) =>
    request<OpenDentalSyncRecord[]>(
      mode,
      'GET',
      withFacilityQuery(
        '/api/v1/ehr/opendental/sync-records',
        facilityId,
        resourceType ? { resourceType } : undefined,
      ),
    ),
};
