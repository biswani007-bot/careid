import path from 'node:path';

export const DEFAULT_BASE_URL = 'http://localhost:3001/api/v1';
export const DEFAULT_OUT_DIR = path.resolve(
  'd:\\careid\\CAREID_doctor_app\\audit_reports\\HEALTH_RECORDS_017\\evidence',
);

/**
 * Normalizes the API base URL so it always ends cleanly with `/api/v1`
 * and never contains duplicate `/api/v1/api/v1` segments or trailing slashes.
 */
export function normalizeBaseUrl(rawUrl) {
  const trimmed = String(rawUrl ?? '').trim();
  if (!trimmed) {
    return DEFAULT_BASE_URL;
  }

  if (/^https?:\/\//i.test(trimmed)) {
    try {
      const parsed = new URL(trimmed);
      let pathname = parsed.pathname.replace(/\/+$/, '');
      while (/\/api\/v1\/api\/v1$/i.test(pathname)) {
        pathname = pathname.replace(/\/api\/v1\/api\/v1$/i, '/api/v1');
      }
      if (!/\/api\/v1$/i.test(pathname)) {
        pathname = `${pathname}/api/v1`;
      }
      return `${parsed.origin}${pathname}`;
    } catch {
      // Fall through to string normalization for malformed URLs
    }
  }

  let cleaned = trimmed.split(/[?#]/)[0].replace(/\/+$/, '');
  while (/\/api\/v1\/api\/v1$/i.test(cleaned)) {
    cleaned = cleaned.replace(/\/api\/v1\/api\/v1$/i, '/api/v1');
  }

  if (/\/api\/v1$/i.test(cleaned)) {
    return cleaned;
  }
  return `${cleaned}/api/v1`;
}

/**
 * Joins `baseUrl` (`http://host:port/api/v1`) with an endpoint path or storageUrl
 * (e.g. `/api/v1/attachments/file/att-...` or `/doctors/patients`) while stripping
 * redundant `/api/v1` prefixes so `/api/v1/api/v1` can never occur.
 */
export function normalizeApiEndpoint(baseUrl, pathOrUrl) {
  const normalizedBase = normalizeBaseUrl(baseUrl);
  const raw = String(pathOrUrl ?? '').trim();

  if (!raw) {
    return normalizedBase;
  }

  if (/^https?:\/\//i.test(raw)) {
    const parsed = new URL(raw);
    parsed.pathname = parsed.pathname.replace(/(\/api\/v1)+(?=\/|$)/gi, '/api/v1');
    return parsed.toString();
  }

  let rel = raw.startsWith('/') ? raw : `/${raw}`;
  while (/^\/api\/v1(\/|$)/i.test(rel)) {
    rel = rel.replace(/^\/api\/v1/i, '') || '/';
  }
  if (!rel.startsWith('/')) {
    rel = `/${rel}`;
  }
  return rel === '/' ? normalizedBase : `${normalizedBase}${rel}`;
}

export function hasDoubleApiPrefix(urlStr) {
  const raw = String(urlStr ?? '').trim();
  if (!raw) {
    return false;
  }
  if (/^https?:\/\//i.test(raw)) {
    try {
      return /\/api\/v1\/api\/v1(\/|$)/i.test(new URL(raw).pathname);
    } catch {
      // Fall through to path-only check
    }
  }
  const pathOnly = raw.split(/[?#]/)[0];
  return /\/api\/v1\/api\/v1(\/|$)/i.test(pathOnly);
}

export function maskPhone(phone) {
  const s = String(phone ?? '');
  if (s.length <= 6) {
    return '***REDACTED_PHONE***';
  }
  return `${s.slice(0, 5)}***${s.slice(-4)}`;
}

export function loadPersonas(env = process.env) {
  const otp = env.CAREID_E2E_OTP || '123456';
  return {
    patientA: {
      key: 'patientA',
      phone: env.CAREID_E2E_PATIENT_A_PHONE || '+16505550004',
      role: 'PATIENT',
      otp,
    },
    patientB: {
      key: 'patientB',
      phone: env.CAREID_E2E_PATIENT_B_PHONE || '+16505559102',
      role: 'PATIENT',
      otp,
    },
    authDoctor: {
      key: 'authDoctor',
      phone: env.CAREID_E2E_AUTH_DOCTOR_PHONE || '+16505550003',
      role: 'DOCTOR',
      otp,
    },
    unauthDoctor: {
      key: 'unauthDoctor',
      phone: env.CAREID_E2E_UNAUTH_DOCTOR_PHONE || '+16505553388',
      role: 'DOCTOR',
      otp,
    },
  };
}

export function buildConfig({ baseUrl, outDir, env = process.env } = {}) {
  return {
    baseUrl: normalizeBaseUrl(baseUrl || env.CAREID_API_BASE_URL || DEFAULT_BASE_URL),
    outDir: path.resolve(outDir || env.CAREID_E2E_OUT_DIR || DEFAULT_OUT_DIR),
    personas: loadPersonas(env),
  };
}
