export type QrE2eMode = 'contract' | 'live';

export interface ValidatedQrScanConfig {
  mode: QrE2eMode;
  apiBaseUrl: string;
  publicBaseUrl: string;
  publicFetchUrl?: string;
  adminJwt?: string;
  adminEmail?: string;
  adminPassword?: string;
  doctorJwt?: string;
}

export const CANONICAL_QR_PREFIX = 'CAREID-QR-V1:';
export const OPAQUE_TOKEN_REGEX = /^[A-Za-z0-9_-]{16,128}$/;

export const ALLOWLISTED_LEGACY_ORIGINS: ReadonlyArray<string> = [
  'https://qr.vnvision.in',
  'https://360api.vnvision.in',
  'http://localhost:3001',
  'http://127.0.0.1:3001',
  'http://10.0.2.2:3001',
  'http://192.168.10.110:3001',
];

const FORBIDDEN_DB_PORTS = new Set(['5432']);
const FORBIDDEN_EXTERNAL_LIVE_HOSTS = new Set(['qr.vnvision.in', '360api.vnvision.in']);
const FORBIDDEN_PRODUCTION_HOST_PATTERNS = [
  /(^|\.)prod\./i,
  /(^|\.)production\./i,
  /api\.careid\./i,
  /\.careid\.in$/i,
  /\.vnvision\.in$/i,
];
const FORBIDDEN_SEEDED_PHONES = new Set(['+16505550003', '+16505550004']);

export function assertSafeDatabaseUrl(dbUrl: string | undefined): void {
  if (!dbUrl || !dbUrl.trim()) return;
  let parsed: URL;
  try {
    parsed = new URL(dbUrl);
  } catch {
    throw new Error(
      `SAFETY ABORT: DATABASE_URL is not a valid URL ('${dbUrl}'). Refusing to proceed fail-open.`,
    );
  }
  const port = parsed.port || '5432';
  if (FORBIDDEN_DB_PORTS.has(port)) {
    throw new Error(
      `SAFETY ABORT: DATABASE_URL points to forbidden port ${port} (dev/prod DB protection). Only port 5433 (careid_integration_db) is permitted.`,
    );
  }
  const host = parsed.hostname.toLowerCase();
  for (const pattern of FORBIDDEN_PRODUCTION_HOST_PATTERNS) {
    if (pattern.test(host)) {
      throw new Error(`SAFETY ABORT: DATABASE_URL targets forbidden production host '${parsed.hostname}'.`);
    }
  }
}

export function assertSafeOutboundUrl(rawUrl: string, label = 'targetUrl'): URL {
  let parsed: URL;
  try {
    parsed = new URL(rawUrl);
  } catch {
    throw new Error(`Invalid ${label}: '${rawUrl}'`);
  }

  const host = parsed.hostname.toLowerCase();
  if (FORBIDDEN_EXTERNAL_LIVE_HOSTS.has(host)) {
    throw new Error(
      `SAFETY ABORT: Outbound HTTP request to '${parsed.hostname}' is strictly forbidden (${label}).`,
    );
  }

  if (FORBIDDEN_DB_PORTS.has(parsed.port)) {
    throw new Error(`SAFETY ABORT: Target URL '${rawUrl}' uses forbidden port 5432.`);
  }

  for (const pattern of FORBIDDEN_PRODUCTION_HOST_PATTERNS) {
    if (pattern.test(host)) {
      throw new Error(`SAFETY ABORT: Target URL '${rawUrl}' references production host '${host}'.`);
    }
  }

  return parsed;
}

export function assertSafeSyntheticPhone(phone: string): void {
  const normalized = String(phone || '').trim();
  if (FORBIDDEN_SEEDED_PHONES.has(normalized)) {
    throw new Error(
      `SAFETY ABORT: Phone '${normalized}' is a reserved seeded account (+16505550003 / +16505550004) and must NEVER be mutated or queried.`,
    );
  }
  if (!/^\+1\d{3}5559\d{3}$/.test(normalized)) {
    throw new Error(
      `SAFETY ABORT: Synthetic test phone '${normalized}' must match +1XXX5559XXX to isolate from seeded records.`,
    );
  }
}

export function getValidatedQrScanConfig(): ValidatedQrScanConfig {
  const rawMode = (process.env.QR_E2E_MODE || '').trim().toLowerCase();
  if (rawMode !== 'contract' && rawMode !== 'live') {
    throw new Error(
      `QR_E2E_MODE must be explicitly set to 'contract' or 'live' (got '${process.env.QR_E2E_MODE ?? ''}'). Refusing to run with implicit mode.`,
    );
  }

  assertSafeDatabaseUrl(process.env.DATABASE_URL);

  const mode: QrE2eMode = rawMode;
  const apiBaseUrl = (process.env.QR_E2E_API_BASE_URL || 'http://localhost:3001/api/v1').replace(/\/+$/, '');
  const publicBaseUrl = (process.env.QR_E2E_PUBLIC_BASE_URL || 'http://192.168.10.110:3001').replace(/\/+$/, '');
  const publicFetchUrl = process.env.QR_E2E_PUBLIC_FETCH_URL
    ? process.env.QR_E2E_PUBLIC_FETCH_URL.replace(/\/+$/, '')
    : undefined;

  if (mode === 'live') {
    assertSafeOutboundUrl(apiBaseUrl, 'QR_E2E_API_BASE_URL');
    if (publicFetchUrl) {
      assertSafeOutboundUrl(publicFetchUrl, 'QR_E2E_PUBLIC_FETCH_URL');
    } else {
      assertSafeOutboundUrl(publicBaseUrl, 'QR_E2E_PUBLIC_BASE_URL');
    }
  }

  return {
    mode,
    apiBaseUrl,
    publicBaseUrl,
    publicFetchUrl,
    adminJwt: process.env.QR_E2E_ADMIN_JWT?.trim() || undefined,
    adminEmail: process.env.QR_E2E_ADMIN_EMAIL?.trim() || undefined,
    adminPassword: process.env.QR_E2E_ADMIN_PASSWORD?.trim() || undefined,
    doctorJwt: process.env.QR_E2E_DOCTOR_JWT?.trim() || undefined,
  };
}

export function extractOpaqueTokenFromCanonical(qrPayload: string): string {
  if (!qrPayload.startsWith(CANONICAL_QR_PREFIX)) {
    throw new Error(`Expected canonical QR payload starting with '${CANONICAL_QR_PREFIX}', got '${qrPayload}'`);
  }
  const token = qrPayload.slice(CANONICAL_QR_PREFIX.length);
  if (!OPAQUE_TOKEN_REGEX.test(token)) {
    throw new Error(`Canonical QR token does not match opaque token format: '${token}'`);
  }
  return token;
}
