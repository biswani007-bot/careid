export type QrE2eMode = 'contract' | 'live';
export type QrDeploymentMode = 'LOCAL' | 'LIVE';

export interface ValidatedE2eConfig {
  mode: QrE2eMode;
  apiBaseUrl: string;
  publicBaseUrl: string;
  publicFetchUrl?: string;
  adminJwt?: string;
  doctorJwt?: string;
  allowExpiredTest: boolean;
}

const FORBIDDEN_DB_PORTS = new Set(['5432']);
const FORBIDDEN_EXTERNAL_LIVE_HOSTS = new Set(['qr.vnvision.in']);
const FORBIDDEN_PRODUCTION_HOST_PATTERNS = [
  /(^|\.)prod\./i,
  /(^|\.)production\./i,
  /api\.careid\./i,
  /\.careid\.in$/i,
  /\.vnvision\.in$/i,
];
const FORBIDDEN_SEEDED_PHONES = new Set(['+16505550004']);

const DISALLOWED_QR_BASE_HOSTS = new Set([
  'localhost',
  '127.0.0.1',
  '::1',
  '[::1]',
  '0.0.0.0',
]);

const WEAK_PEPPERS = new Set([
  'replace_with_a_secure_random_qr_pepper_minimum_32_chars',
  'local_qr_pepper_placeholder',
  'changeme',
  'secret',
]);

export function assertSafeDatabaseUrl(dbUrl: string | undefined): void {
  if (!dbUrl || !dbUrl.trim()) return;
  let parsed: URL;
  try {
    parsed = new URL(dbUrl);
  } catch {
    return;
  }
  const port = parsed.port || '5432';
  if (FORBIDDEN_DB_PORTS.has(port)) {
    throw new Error(
      `SAFETY ABORT: DATABASE_URL points to forbidden port ${port} (dev/prod DB protection). Only port 5433 (careid_integration_db) is permitted.`,
    );
  }
  for (const pattern of FORBIDDEN_PRODUCTION_HOST_PATTERNS) {
    if (pattern.test(parsed.hostname)) {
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
  if (FORBIDDEN_EXTERNAL_LIVE_HOSTS.has(host) || host.endsWith('.vnvision.in')) {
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
  const normalized = phone.trim();
  if (FORBIDDEN_SEEDED_PHONES.has(normalized)) {
    throw new Error(
      `SAFETY ABORT: Phone '${normalized}' is reserved seeded historical patient (+16505550004) and must NEVER be mutated or queried.`,
    );
  }
  if (!/^\+1\d{3}5559\d{3}$/.test(normalized)) {
    throw new Error(
      `SAFETY ABORT: Synthetic test phone '${normalized}' must match +1XXX5559XXX to isolate from seeded records.`,
    );
  }
}

export function getValidatedE2eConfig(): ValidatedE2eConfig {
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
    doctorJwt: process.env.QR_E2E_DOCTOR_JWT?.trim() || undefined,
    allowExpiredTest: process.env.QR_E2E_ALLOW_EXPIRED_TEST === 'true',
  };
}

/**
 * Requirement-driven config contract validator mirroring R3/R6 & PROJECT.md F2 rules.
 */
export function validateQrPublicBaseUrlContract(rawUrl: string, mode: QrDeploymentMode): string {
  const trimmed = String(rawUrl || '').trim();
  if (!trimmed) {
    throw new Error('QR_PUBLIC_BASE_URL cannot be empty');
  }
  let parsed: URL;
  try {
    parsed = new URL(trimmed);
  } catch {
    throw new Error(`QR_PUBLIC_BASE_URL='${trimmed}' is not a valid URL`);
  }
  if (mode === 'LIVE' && parsed.protocol !== 'https:') {
    throw new Error(`QR_PUBLIC_BASE_URL must use https: in LIVE mode (got '${parsed.protocol}')`);
  }
  if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
    throw new Error(`QR_PUBLIC_BASE_URL must use http: or https: (got '${parsed.protocol}')`);
  }
  const host = parsed.hostname.toLowerCase();
  const normalizedHost = host.replace(/^\[/, '').replace(/\]$/, '');
  if (
    DISALLOWED_QR_BASE_HOSTS.has(host) ||
    DISALLOWED_QR_BASE_HOSTS.has(normalizedHost) ||
    normalizedHost.endsWith('.localhost') ||
    normalizedHost.startsWith('127.')
  ) {
    throw new Error(`QR_PUBLIC_BASE_URL cannot use loopback/unshareable host '${parsed.hostname}'`);
  }
  return trimmed.replace(/\/+$/, '');
}

export function validateQrDeploymentConfigContract(cfg: {
  mode: QrDeploymentMode;
  publicBaseUrl: string;
  pepper: string;
  encKey: string;
  defaultTtlHours?: number;
}): { mode: QrDeploymentMode; publicBaseUrl: string; defaultTtlHours: number } {
  const publicBaseUrl = validateQrPublicBaseUrlContract(cfg.publicBaseUrl, cfg.mode);
  const pepper = String(cfg.pepper || '').trim();
  if (!pepper || pepper.length < 32 || WEAK_PEPPERS.has(pepper.toLowerCase())) {
    throw new Error('QR_TOKEN_PEPPER must be >=32 chars and not a known placeholder');
  }
  const encKey = String(cfg.encKey || '').trim();
  if (!/^[0-9a-fA-F]{64}$/.test(encKey)) {
    throw new Error('QR_TOKEN_ENC_KEY must be a 64-character hex string');
  }
  const ttl = cfg.defaultTtlHours ?? 24;
  if (!Number.isFinite(ttl) || ttl < 1 || ttl > 8760) {
    throw new Error('QR_DEFAULT_TTL_HOURS must be between 1 and 8760');
  }
  return { mode: cfg.mode, publicBaseUrl, defaultTtlHours: ttl };
}
