export type ApptE2eMode = 'contract' | 'live';

export interface ValidatedApptE2eConfig {
  mode: ApptE2eMode;
  apiBaseUrl: string;
  adminJwt?: string;
  adminEmail?: string;
  adminPassword?: string;
}

const FORBIDDEN_DB_PORTS = new Set(['5432']);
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
  for (const pattern of FORBIDDEN_PRODUCTION_HOST_PATTERNS) {
    if (pattern.test(parsed.hostname)) {
      throw new Error(
        `SAFETY ABORT: DATABASE_URL targets forbidden production host '${parsed.hostname}'.`,
      );
    }
  }
}

export function assertSafePort5433DatabaseUrl(dbUrl: string | undefined): string {
  if (!dbUrl || !dbUrl.trim()) {
    throw new Error(
      'SAFETY ABORT: Port-5433 DATABASE_URL is required for live-mode DB fixture seeding (e.g. LEGACY_UNKNOWN). Never fall back to existing/seeded appointments.',
    );
  }
  assertSafeDatabaseUrl(dbUrl);
  const parsed = new URL(dbUrl);
  if (parsed.port !== '5433') {
    throw new Error(
      `SAFETY ABORT: DATABASE_URL must explicitly target integration port 5433 (got '${parsed.port || 'default'}').`,
    );
  }
  return dbUrl.trim();
}

export function assertSafeOutboundUrl(rawUrl: string, label = 'targetUrl'): URL {
  let parsed: URL;
  try {
    parsed = new URL(rawUrl);
  } catch {
    throw new Error(`Invalid ${label}: '${rawUrl}'`);
  }

  const host = parsed.hostname.toLowerCase();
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
      `SAFETY ABORT: Phone '${normalized}' is a reserved seeded account (+16505550003 / +16505550004) and must NEVER be mutated or queried.`,
    );
  }
  if (!/^\+1\d{3}5559\d{3}$/.test(normalized)) {
    throw new Error(
      `SAFETY ABORT: Synthetic test phone '${normalized}' must match +1XXX5559XXX to isolate from seeded records.`,
    );
  }
}

export function getValidatedApptE2eConfig(): ValidatedApptE2eConfig {
  const rawMode = (process.env.APPT_E2E_MODE || '').trim().toLowerCase();
  if (rawMode !== 'contract' && rawMode !== 'live') {
    throw new Error(
      `APPT_E2E_MODE must be explicitly set to 'contract' or 'live' (got '${process.env.APPT_E2E_MODE ?? ''}'). Refusing to run with implicit mode.`,
    );
  }

  assertSafeDatabaseUrl(process.env.DATABASE_URL);

  const mode: ApptE2eMode = rawMode;
  const apiBaseUrl = (
    process.env.APPT_E2E_API_BASE_URL || 'http://localhost:3001/api/v1'
  ).replace(/\/+$/, '');

  if (mode === 'live') {
    assertSafeOutboundUrl(apiBaseUrl, 'APPT_E2E_API_BASE_URL');
  }

  return {
    mode,
    apiBaseUrl,
    adminJwt: process.env.APPT_E2E_ADMIN_JWT?.trim() || undefined,
    adminEmail: process.env.APPT_E2E_ADMIN_EMAIL?.trim() || undefined,
    adminPassword: process.env.APPT_E2E_ADMIN_PASSWORD?.trim() || undefined,
  };
}
