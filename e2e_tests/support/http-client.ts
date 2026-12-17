import assert from 'node:assert/strict';
import { BASE_URL, assertSafeEnvironment } from './env-guard.ts';

export interface ApiEnvelope<T = unknown> {
  success?: boolean;
  statusCode?: number;
  message?: string | string[];
  data?: T;
  meta?: Record<string, unknown>;
  error?: string;
}

export interface HttpResponse<T = unknown> {
  ok: boolean;
  status: number;
  data: T;
  raw: unknown;
  headers: Headers;
}

export interface RequestOptions {
  token?: string;
  body?: unknown;
  query?: Record<string, string | number | boolean | undefined | null>;
  headers?: Record<string, string>;
  timeoutMs?: number;
}

export function redactSecrets(input: string): string {
  return input
    .replace(/Bearer\s+[A-Za-z0-9\-_]+\.[A-Za-z0-9\-_]+\.[A-Za-z0-9\-_]+/gi, 'Bearer [REDACTED_JWT]')
    .replace(/-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z ]*PRIVATE KEY-----/g, '[REDACTED_PRIVATE_KEY]')
    .replace(/"private_key"\s*:\s*"[^"]*"/gi, '"private_key":"[REDACTED]"')
    .replace(/"private_key_id"\s*:\s*"[^"]*"/gi, '"private_key_id":"[REDACTED]"');
}

export function unwrapEnvelope<T = unknown>(raw: unknown): T {
  if (raw && typeof raw === 'object' && !Array.isArray(raw)) {
    const obj = raw as Record<string, unknown>;
    if ('success' in obj && 'statusCode' in obj && 'data' in obj) {
      return obj.data as T;
    }
  }
  return raw as T;
}

export function unwrapArray<T = Record<string, unknown>>(data: unknown): T[] {
  if (Array.isArray(data)) return data as T[];
  if (data && typeof data === 'object') {
    const obj = data as Record<string, unknown>;
    if (Array.isArray(obj.data)) return obj.data as T[];
    if (Array.isArray(obj.items)) return obj.items as T[];
    if (Array.isArray(obj.records)) return obj.records as T[];
    if (Array.isArray(obj.prescriptions)) return obj.prescriptions as T[];
    if (Array.isArray(obj.reports)) return obj.reports as T[];
    if (Array.isArray(obj.results)) return obj.results as T[];
  }
  return [];
}

function buildUrl(path: string, query?: RequestOptions['query']): string {
  assertSafeEnvironment();
  const normalizedPath = path.startsWith('/') ? path : `/${path}`;
  const url = new URL(`${BASE_URL}${normalizedPath}`);
  if (query) {
    for (const [key, val] of Object.entries(query)) {
      if (val !== undefined && val !== null) {
        url.searchParams.set(key, String(val));
      }
    }
  }
  return url.toString();
}

async function parseResponseBody(res: Response): Promise<unknown> {
  const contentType = res.headers.get('content-type') || '';
  if (contentType.includes('application/json')) {
    const text = await res.text();
    if (!text) return null;
    try {
      return JSON.parse(text);
    } catch {
      return text;
    }
  }
  const text = await res.text();
  if (!text) return null;
  try {
    return JSON.parse(text);
  } catch {
    return text;
  }
}

export async function apiRequest<T = unknown>(
  method: string,
  path: string,
  opts: RequestOptions = {},
): Promise<HttpResponse<T>> {
  const url = buildUrl(path, opts.query);
  const headers: Record<string, string> = {
    Accept: 'application/json',
    ...opts.headers,
  };
  if (opts.token) {
    headers.Authorization = `Bearer ${opts.token}`;
  }
  let body: BodyInit | undefined;
  if (opts.body !== undefined) {
    headers['Content-Type'] = 'application/json';
    body = JSON.stringify(opts.body);
  }

  const res = await fetch(url, {
    method,
    headers,
    body,
    signal: AbortSignal.timeout(opts.timeoutMs ?? 15000),
  });

  const raw = await parseResponseBody(res);
  const data = unwrapEnvelope<T>(raw);
  return {
    ok: res.ok,
    status: res.status,
    data,
    raw,
    headers: res.headers,
  };
}

export async function apiUpload<T = unknown>(
  path: string,
  formData: FormData,
  opts: Omit<RequestOptions, 'body'> = {},
): Promise<HttpResponse<T>> {
  const url = buildUrl(path, opts.query);
  const headers: Record<string, string> = {
    Accept: 'application/json',
    ...opts.headers,
  };
  if (opts.token) {
    headers.Authorization = `Bearer ${opts.token}`;
  }

  const res = await fetch(url, {
    method: 'POST',
    headers,
    body: formData,
    signal: AbortSignal.timeout(opts.timeoutMs ?? 20000),
  });

  const raw = await parseResponseBody(res);
  const data = unwrapEnvelope<T>(raw);
  return {
    ok: res.ok,
    status: res.status,
    data,
    raw,
    headers: res.headers,
  };
}

export async function apiGetRawUrl(url: string, timeoutMs = 10000): Promise<{ status: number; text: string; headers: Headers }> {
  const lower = url.toLowerCase();
  if (lower.includes('360api.vnvision.in') || lower.includes('vnvision.in')) {
    throw new Error(`SAFETY ABORT: Refusing to fetch non-local URL: ${url}`);
  }
  const res = await fetch(url, {
    method: 'GET',
    signal: AbortSignal.timeout(timeoutMs),
  });
  const text = await res.text();
  return { status: res.status, text, headers: res.headers };
}

export const http = {
  get: <T = unknown>(path: string, opts?: RequestOptions) => apiRequest<T>('GET', path, opts),
  post: <T = unknown>(path: string, body?: unknown, opts?: Omit<RequestOptions, 'body'>) =>
    apiRequest<T>('POST', path, { ...opts, body }),
  put: <T = unknown>(path: string, body?: unknown, opts?: Omit<RequestOptions, 'body'>) =>
    apiRequest<T>('PUT', path, { ...opts, body }),
  patch: <T = unknown>(path: string, body?: unknown, opts?: Omit<RequestOptions, 'body'>) =>
    apiRequest<T>('PATCH', path, { ...opts, body }),
  del: <T = unknown>(path: string, opts?: RequestOptions) => apiRequest<T>('DELETE', path, opts),
  upload: <T = unknown>(path: string, formData: FormData, opts?: Omit<RequestOptions, 'body'>) =>
    apiUpload<T>(path, formData, opts),
};

export function formatRawError(raw: unknown): string {
  try {
    return redactSecrets(typeof raw === 'string' ? raw : JSON.stringify(raw));
  } catch {
    return '[unserializable response]';
  }
}

export function assertStatus(
  res: HttpResponse<unknown>,
  expected: number | number[],
  context: string,
): void {
  const allowed = Array.isArray(expected) ? expected : [expected];
  assert.ok(
    allowed.includes(res.status),
    `${context}: expected HTTP [${allowed.join(' | ')}], got ${res.status}. Body: ${formatRawError(res.raw)}`,
  );
}
