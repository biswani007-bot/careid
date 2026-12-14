import { InternalServerErrorException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import * as crypto from 'crypto';

const CIPHER_VERSION = 'v1';
const CIPHER_ALGO = 'aes-256-gcm';
const IV_BYTES = 12;
const TAG_BYTES = 16;

const KNOWN_WEAK_PEPPERS = new Set([
  'replace_with_a_secure_random_qr_pepper_minimum_32_chars',
  'local_qr_pepper_placeholder',
  'changeme',
  'secret',
]);

export type QrRuntimeMode = 'LOCAL' | 'LIVE';

export interface QrRuntimeConfig {
  mode: QrRuntimeMode;
  publicBaseUrl: string;
  pepper: string;
  encryptionKeyHex: string;
  defaultTtlHours: number;
}

export const CANONICAL_QR_PREFIX = 'CAREID-QR-V1:';
export const DEPENDENT_QR_PREFIX = 'CAREID-DEP-QR-V1:';
export const PET_QR_PREFIX = 'CAREID-PET-QR-V1:';
export const APPOINTMENT_QR_PREFIX = 'CAREID-APPT-QR-V1:';

export const ALLOWLISTED_LEGACY_ORIGINS: ReadonlyArray<string> = [
  'https://qr.vnvision.in',
  'https://360api.vnvision.in',
  'http://localhost:3001',
  'http://127.0.0.1:3001',
  'http://10.0.2.2:3001',
  'http://192.168.10.110:3001',
];

export type ParsedVerifyQrInput =
  | { kind: 'CANONICAL_V1'; rawToken: string }
  | { kind: 'DEPENDENT_V1'; rawToken: string }
  | { kind: 'PET_V1'; rawToken: string }
  | { kind: 'LEGACY_CAREID_URL'; rawToken: string }
  | { kind: 'LEGACY_ENTITY'; token: string }
  | { kind: 'APPOINTMENT_QR'; errorCode: 'QR_TYPE_MISMATCH_APPOINTMENT'; reason: string }
  | { kind: 'MALFORMED'; errorCode: 'QR_MALFORMED'; reason: string }
  | { kind: 'UNSUPPORTED_FORMAT'; errorCode: 'QR_UNSUPPORTED_FORMAT'; reason: string };

export function buildCanonicalQrPayload(rawToken: string): string {
  return `${CANONICAL_QR_PREFIX}${rawToken}`;
}

export function buildDependentQrPayload(rawToken: string): string {
  return `${DEPENDENT_QR_PREFIX}${rawToken}`;
}

export function buildPetQrPayload(rawToken: string): string {
  return `${PET_QR_PREFIX}${rawToken}`;
}

export function constantTimeEqual(a: string, b: string): boolean {
  if (typeof a !== 'string' || typeof b !== 'string') {
    return false;
  }
  const bufA = Buffer.from(a, 'utf8');
  const bufB = Buffer.from(b, 'utf8');
  if (bufA.length !== bufB.length) {
    return false;
  }
  return crypto.timingSafeEqual(bufA, bufB);
}

export function generateOpaqueQrToken(): string {
  return crypto.randomBytes(32).toString('base64url');
}

export function isValidOpaqueQrTokenFormat(token: string): boolean {
  return typeof token === 'string' && /^[A-Za-z0-9_-]{16,128}$/.test(token);
}

export function parseVerifyQrInput(
  rawInput: string,
  cfg?: Pick<QrRuntimeConfig, 'publicBaseUrl'>,
): ParsedVerifyQrInput {
  if (typeof rawInput !== 'string') {
    return { kind: 'MALFORMED', errorCode: 'QR_MALFORMED', reason: 'QR payload must be a string' };
  }

  const trimmed = rawInput.trim();
  if (!trimmed) {
    return { kind: 'MALFORMED', errorCode: 'QR_MALFORMED', reason: 'QR payload cannot be empty' };
  }
  if (trimmed.length > 2048) {
    return { kind: 'MALFORMED', errorCode: 'QR_MALFORMED', reason: 'QR payload exceeds maximum length' };
  }

  if (/^sha256:/i.test(trimmed)) {
    return {
      kind: 'MALFORMED',
      errorCode: 'QR_MALFORMED',
      reason: 'Database token digests cannot be verified directly',
    };
  }

  if (trimmed.startsWith(CANONICAL_QR_PREFIX)) {
    const rawToken = trimmed.slice(CANONICAL_QR_PREFIX.length);
    if (!isValidOpaqueQrTokenFormat(rawToken)) {
      return {
        kind: 'MALFORMED',
        errorCode: 'QR_MALFORMED',
        reason: 'Malformed CareID canonical QR token',
      };
    }
    return { kind: 'CANONICAL_V1', rawToken };
  }

  if (trimmed.startsWith(DEPENDENT_QR_PREFIX)) {
    const rawToken = trimmed.slice(DEPENDENT_QR_PREFIX.length);
    if (!isValidOpaqueQrTokenFormat(rawToken)) {
      return {
        kind: 'MALFORMED',
        errorCode: 'QR_MALFORMED',
        reason: 'Malformed CareID dependent QR token',
      };
    }
    return { kind: 'DEPENDENT_V1', rawToken };
  }

  if (trimmed.startsWith(PET_QR_PREFIX)) {
    const rawToken = trimmed.slice(PET_QR_PREFIX.length);
    if (!isValidOpaqueQrTokenFormat(rawToken)) {
      return {
        kind: 'MALFORMED',
        errorCode: 'QR_MALFORMED',
        reason: 'Malformed CareID pet QR token',
      };
    }
    return { kind: 'PET_V1', rawToken };
  }

  if (trimmed.startsWith(APPOINTMENT_QR_PREFIX) || /^appt_v[12]_/i.test(trimmed)) {
    return {
      kind: 'APPOINTMENT_QR',
      errorCode: 'QR_TYPE_MISMATCH_APPOINTMENT',
      reason: 'Appointment QR codes must be verified via /api/v1/appointments/qr/verify',
    };
  }

  if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
    return {
      kind: 'UNSUPPORTED_FORMAT',
      errorCode: 'QR_UNSUPPORTED_FORMAT',
      reason: 'Raw JSON payloads are not supported',
    };
  }

  if (/^(?:careid|javascript|data|file|vbscript|ftp):/i.test(trimmed)) {
    return {
      kind: 'UNSUPPORTED_FORMAT',
      errorCode: 'QR_UNSUPPORTED_FORMAT',
      reason: 'Unsupported URI scheme in QR payload',
    };
  }

  if (/^(?:HC|HV360|CID|PT-CAREID|PT)-/i.test(trimmed)) {
    return {
      kind: 'UNSUPPORTED_FORMAT',
      errorCode: 'QR_UNSUPPORTED_FORMAT',
      reason: 'Card numbers and patient numbers are not valid identity QR tokens',
    };
  }

  if (/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(trimmed)) {
    return {
      kind: 'UNSUPPORTED_FORMAT',
      errorCode: 'QR_UNSUPPORTED_FORMAT',
      reason: 'Raw UUIDs are not valid identity QR tokens',
    };
  }

  if (/^https?:\/\//i.test(trimmed)) {
    let parsedUrl: URL;
    try {
      parsedUrl = new URL(trimmed);
    } catch {
      return {
        kind: 'MALFORMED',
        errorCode: 'QR_MALFORMED',
        reason: 'Malformed URL in QR payload',
      };
    }

    if (parsedUrl.username !== '' || parsedUrl.password !== '') {
      return {
        kind: 'UNSUPPORTED_FORMAT',
        errorCode: 'QR_UNSUPPORTED_FORMAT',
        reason: 'URLs containing credentials are not permitted',
      };
    }

    if (parsedUrl.pathname.includes('/qr/public/appointment/')) {
      return {
        kind: 'APPOINTMENT_QR',
        errorCode: 'QR_TYPE_MISMATCH_APPOINTMENT',
        reason: 'Appointment QR codes must be verified via /api/v1/appointments/qr/verify',
      };
    }

    const allowedOrigins = new Set<string>(ALLOWLISTED_LEGACY_ORIGINS);
    if (cfg?.publicBaseUrl) {
      try {
        allowedOrigins.add(new URL(cfg.publicBaseUrl).origin);
      } catch {
        // Ignore invalid configured publicBaseUrl
      }
    }

    if (!allowedOrigins.has(parsedUrl.origin)) {
      return {
        kind: 'UNSUPPORTED_FORMAT',
        errorCode: 'QR_UNSUPPORTED_FORMAT',
        reason: 'URL origin is not an allowlisted CareID origin',
      };
    }

    if (parsedUrl.search && parsedUrl.search.length > 0) {
      return {
        kind: 'UNSUPPORTED_FORMAT',
        errorCode: 'QR_UNSUPPORTED_FORMAT',
        reason: 'Query parameters are not permitted in legacy CareID QR URLs',
      };
    }

    const pathMatch = parsedUrl.pathname.match(/^\/q\/([A-Za-z0-9_-]{16,128})\/?$/);
    if (!pathMatch) {
      return {
        kind: 'UNSUPPORTED_FORMAT',
        errorCode: 'QR_UNSUPPORTED_FORMAT',
        reason: 'URL path does not match an allowlisted CareID QR route',
      };
    }

    return { kind: 'LEGACY_CAREID_URL', rawToken: pathMatch[1] };
  }

  if (/^HVQR-[A-Za-z0-9_-]{4,64}$/.test(trimmed)) {
    return { kind: 'LEGACY_ENTITY', token: trimmed };
  }

  return {
    kind: 'UNSUPPORTED_FORMAT',
    errorCode: 'QR_UNSUPPORTED_FORMAT',
    reason: 'Unsupported QR payload format',
  };
}

export function hashQrToken(rawToken: string, pepper: string): string {
  return crypto.createHash('sha256').update(rawToken + pepper).digest('hex');
}

export function buildTokenPreview(rawToken: string): string {
  if (!rawToken || rawToken.length < 10) {
    return '***';
  }
  return `${rawToken.slice(0, 6)}...${rawToken.slice(-4)}`;
}

export function encryptQrToken(
  rawToken: string,
  keyHex: string,
  ownerId: string,
  environment: string,
): string {
  if (!rawToken) {
    throw new InternalServerErrorException('Cannot encrypt empty QR token');
  }
  if (!/^[0-9a-fA-F]{64}$/.test(keyHex)) {
    throw new InternalServerErrorException('Invalid QR encryption key configuration');
  }

  const key = Buffer.from(keyHex, 'hex');
  const iv = crypto.randomBytes(IV_BYTES);
  const cipher = crypto.createCipheriv(CIPHER_ALGO, key, iv);
  cipher.setAAD(Buffer.from(`${ownerId}:${environment}`, 'utf8'));

  let encrypted = cipher.update(rawToken, 'utf8', 'hex');
  encrypted += cipher.final('hex');
  const authTag = cipher.getAuthTag();

  return `${CIPHER_VERSION}:${iv.toString('hex')}:${authTag.toString('hex')}:${encrypted}`;
}

export function decryptQrToken(
  ciphertext: string,
  keyHex: string,
  ownerId: string,
  environment: string,
): string {
  if (!ciphertext || typeof ciphertext !== 'string') {
    throw new InternalServerErrorException('Missing encrypted QR token');
  }
  if (!/^[0-9a-fA-F]{64}$/.test(keyHex)) {
    throw new InternalServerErrorException('Invalid QR encryption key configuration');
  }

  const parts = ciphertext.split(':');
  if (parts.length !== 4 || parts[0] !== CIPHER_VERSION) {
    throw new InternalServerErrorException('Malformed encrypted QR token');
  }

  const [, ivHex, tagHex, dataHex] = parts;
  const iv = Buffer.from(ivHex, 'hex');
  const authTag = Buffer.from(tagHex, 'hex');
  if (iv.length !== IV_BYTES || authTag.length !== TAG_BYTES) {
    throw new InternalServerErrorException('Invalid encrypted QR token parameters');
  }

  const key = Buffer.from(keyHex, 'hex');
  const decipher = crypto.createDecipheriv(CIPHER_ALGO, key, iv);
  decipher.setAuthTag(authTag);
  decipher.setAAD(Buffer.from(`${ownerId}:${environment}`, 'utf8'));

  try {
    let decrypted = decipher.update(dataHex, 'hex', 'utf8');
    decrypted += decipher.final('utf8');
    return decrypted;
  } catch {
    throw new InternalServerErrorException('Failed to decrypt QR token');
  }
}

export function resolveQrRuntimeConfig(configService?: ConfigService): QrRuntimeConfig {
  const getVal = (key: string): string | undefined => {
    const fromCfg = configService?.get<string | number>(key);
    if (fromCfg !== undefined && fromCfg !== null && String(fromCfg).trim() !== '') {
      return String(fromCfg);
    }
    const fromEnv = process.env[key];
    return fromEnv !== undefined && String(fromEnv).trim() !== '' ? String(fromEnv) : undefined;
  };

  const rawMode = String(getVal('QR_DEPLOYMENT_MODE') || 'LOCAL').trim().toUpperCase();
  const mode: QrRuntimeMode = rawMode === 'LIVE' ? 'LIVE' : 'LOCAL';

  const defaultBaseUrl = mode === 'LIVE' ? 'https://qr.vnvision.in' : 'http://192.168.10.110:3001';
  const publicBaseUrl = String(getVal('QR_PUBLIC_BASE_URL') || defaultBaseUrl)
    .trim()
    .replace(/\/+$/, '');

  const rawTtl = parseInt(String(getVal('QR_DEFAULT_TTL_HOURS') || '24'), 10);
  const defaultTtlHours = Number.isFinite(rawTtl) && rawTtl >= 1 && rawTtl <= 8760 ? rawTtl : 24;

  const nodeEnv = String(getVal('NODE_ENV') || process.env.NODE_ENV || 'development').trim().toLowerCase();
  const appEnv = String(getVal('APP_ENV') || process.env.APP_ENV || '').trim().toLowerCase();
  const depEnv = String(getVal('DEPLOYMENT_ENV') || process.env.DEPLOYMENT_ENV || '').trim().toLowerCase();

  const isTestEnv = nodeEnv === 'test' || appEnv === 'test' || depEnv === 'test';
  const isStrictEnv =
    mode === 'LIVE' ||
    nodeEnv === 'production' ||
    appEnv === 'production' ||
    depEnv === 'production' ||
    (!isTestEnv && (nodeEnv === 'staging' || appEnv === 'staging' || depEnv === 'staging'));

  const rawPepper = String(getVal('QR_TOKEN_PEPPER') || '').trim();
  const rawEncKey = String(getVal('QR_TOKEN_ENC_KEY') || '').trim();

  if (rawPepper) {
    if (KNOWN_WEAK_PEPPERS.has(rawPepper.toLowerCase()) || rawPepper.length < 32) {
      throw new InternalServerErrorException(
        'QR_TOKEN_PEPPER must be at least 32 characters and cannot use a placeholder value',
      );
    }
  } else if (isStrictEnv) {
    throw new InternalServerErrorException(
      'QR_TOKEN_PEPPER is required in staging, production, and LIVE QR mode',
    );
  }

  if (rawEncKey) {
    if (!/^[0-9a-fA-F]{64}$/.test(rawEncKey)) {
      throw new InternalServerErrorException(
        'QR_TOKEN_ENC_KEY must be a 64-character hexadecimal string',
      );
    }
  } else if (isStrictEnv) {
    throw new InternalServerErrorException(
      'QR_TOKEN_ENC_KEY is required in staging, production, and LIVE QR mode',
    );
  }

  const pepper =
    rawPepper ||
    crypto.createHash('sha256').update('careid-local-dev-test-qr-pepper-not-for-prod').digest('hex');
  const encryptionKeyHex =
    rawEncKey ||
    crypto.createHash('sha256').update('careid-local-dev-test-qr-enc-key-not-for-prod').digest('hex');

  return {
    mode,
    publicBaseUrl,
    pepper,
    encryptionKeyHex,
    defaultTtlHours,
  };
}
