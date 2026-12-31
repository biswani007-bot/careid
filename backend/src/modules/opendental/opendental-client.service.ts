import { Injectable } from '@nestjs/common';

export interface OpenDentalCredentials {
  baseUrl: string;
  developerKey: string;
  customerKey: string;
}

export interface OpenDentalConnectionTestResult {
  success: boolean;
  statusCode?: number;
  message: string;
  latencyMs: number;
}

export interface OpenDentalProviderRecord {
  ProvNum: number | string;
  Abbr?: string;
  FName?: string;
  LName?: string;
  IsHidden?: string | boolean;
  Specialty?: string;
}

export interface OpenDentalPatientRecord {
  PatNum: number | string;
  FName?: string;
  LName?: string;
  Birthdate?: string;
  Gender?: string;
  PatStatus?: string;
  Email?: string;
  HmPhone?: string;
  WirelessPhone?: string;
  PriProv?: number | string;
}

export interface OpenDentalAppointmentRecord {
  AptNum: number | string;
  PatNum?: number | string;
  ProvNum?: number | string;
  AptDateTime?: string;
  AptStatus?: string;
  ClinicNum?: number | string;
  Note?: string;
}

const DEFAULT_TIMEOUT_MS = 15_000;
const PAGE_LIMIT = 100;
const MAX_PAGES_PER_SYNC = 5; // Safe ceiling (500 records/resource per manual sync)

/**
 * Official OpenDental REST API v1 client.
 * Docs: https://www.opendental.com/site/apispecification.html
 * Auth header: Authorization: ODFHIR {DeveloperKey}/{CustomerKey}
 * Never logs credentials, authorization headers, or patient PHI.
 */
@Injectable()
export class OpenDentalClientService {
  normalizeBaseUrl(raw?: string): string {
    const fallback = 'https://api.opendental.com/api/v1';
    const trimmed = String(raw || '').trim().replace(/\/+$/, '');
    if (!trimmed) return fallback;

    let parsed: URL;
    try {
      parsed = new URL(trimmed);
    } catch {
      throw new Error('OpenDental API Base URL must be a valid HTTPS URL.');
    }
    if (parsed.protocol !== 'https:') {
      throw new Error('OpenDental API Base URL must use HTTPS.');
    }
    return trimmed;
  }

  private buildAuthHeader(creds: OpenDentalCredentials): string {
    return `ODFHIR ${creds.developerKey.trim()}/${creds.customerKey.trim()}`;
  }

  private translateHttpError(status: number, bodyText: string): string {
    const cleanSnippet = bodyText
      .replace(/ODFHIR\s+[^\s"']+/gi, '[REDACTED]')
      .replace(/\s+/g, ' ')
      .trim()
      .slice(0, 180);

    if (status === 400) {
      return `OpenDental rejected the request (HTTP 400). Verify query parameters and API version.${cleanSnippet ? ` Detail: ${cleanSnippet}` : ''}`;
    }
    if (status === 401) {
      return 'Authentication failed (HTTP 401). Verify your Developer API Key and Customer API Key match the office configured in OpenDental.';
    }
    if (status === 403) {
      return 'Access forbidden (HTTP 403). Confirm the API is enabled in OpenDental (Setup → Advanced Setup → API) and the Customer Key has permission for this endpoint.';
    }
    if (status === 404) {
      return 'Endpoint not found (HTTP 404). Verify the OpenDental API Base URL (expected: https://api.opendental.com/api/v1).';
    }
    if (status === 429) {
      return 'OpenDental API rate limit exceeded (HTTP 429). Please wait a moment and try again.';
    }
    if (status === 502 || status === 503 || status === 504) {
      return `OpenDental service unavailable (HTTP ${status}). Verify the customer eConnector service is installed, running, and online.`;
    }
    return `OpenDental API returned HTTP ${status}.${cleanSnippet ? ` Detail: ${cleanSnippet}` : ''}`;
  }

  private async requestJson<T>(
    creds: OpenDentalCredentials,
    endpointPath: string,
  ): Promise<{ ok: boolean; status: number; data?: T; errorMessage?: string }> {
    const baseUrl = this.normalizeBaseUrl(creds.baseUrl);
    const url = `${baseUrl}${endpointPath.startsWith('/') ? endpointPath : `/${endpointPath}`}`;
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), DEFAULT_TIMEOUT_MS);

    try {
      const res = await fetch(url, {
        method: 'GET',
        headers: {
          Authorization: this.buildAuthHeader(creds),
          Accept: 'application/json',
        },
        signal: controller.signal,
      });

      if (!res.ok) {
        const bodyText = await res.text().catch(() => '');
        return {
          ok: false,
          status: res.status,
          errorMessage: this.translateHttpError(res.status, bodyText),
        };
      }

      const data = (await res.json()) as T;
      return { ok: true, status: res.status, data };
    } catch (err: unknown) {
      const isAbort = err instanceof Error && err.name === 'AbortError';
      return {
        ok: false,
        status: 0,
        errorMessage: isAbort
          ? 'OpenDental API request timed out after 15 seconds. Confirm the customer eConnector is online and reachable.'
          : 'Unable to reach OpenDental API. Check network connectivity and the configured Base URL.',
      };
    } finally {
      clearTimeout(timer);
    }
  }

  /**
   * Real read-only connection test against official OpenDental `/preferences` endpoint.
   */
  async testConnection(creds: OpenDentalCredentials): Promise<OpenDentalConnectionTestResult> {
    const start = Date.now();
    const res = await this.requestJson<unknown>(creds, '/preferences?Limit=1');
    const latencyMs = Date.now() - start;

    if (!res.ok) {
      return {
        success: false,
        statusCode: res.status || undefined,
        message: res.errorMessage || 'Connection test failed.',
        latencyMs,
      };
    }

    return {
      success: true,
      statusCode: res.status,
      message: `Connected to OpenDental API successfully (${latencyMs}ms).`,
      latencyMs,
    };
  }

  private async fetchPaginated<T>(
    creds: OpenDentalCredentials,
    resourcePath: string,
  ): Promise<{ ok: boolean; items: T[]; errorMessage?: string }> {
    const items: T[] = [];
    for (let page = 0; page < MAX_PAGES_PER_SYNC; page++) {
      const offset = page * PAGE_LIMIT;
      const sep = resourcePath.includes('?') ? '&' : '?';
      const res = await this.requestJson<unknown>(
        creds,
        `${resourcePath}${sep}Limit=${PAGE_LIMIT}&Offset=${offset}`,
      );
      if (!res.ok) {
        return { ok: false, items, errorMessage: res.errorMessage };
      }
      const batch = Array.isArray(res.data) ? (res.data as T[]) : [];
      items.push(...batch);
      if (batch.length < PAGE_LIMIT) {
        break;
      }
    }
    return { ok: true, items };
  }

  fetchProviders(creds: OpenDentalCredentials) {
    return this.fetchPaginated<OpenDentalProviderRecord>(creds, '/providers');
  }

  fetchPatients(creds: OpenDentalCredentials) {
    return this.fetchPaginated<OpenDentalPatientRecord>(creds, '/patients');
  }

  fetchAppointments(creds: OpenDentalCredentials) {
    return this.fetchPaginated<OpenDentalAppointmentRecord>(creds, '/appointments');
  }
}
