import { IsEnum, IsNumber, IsOptional, IsString, Max, Min, validateSync } from 'class-validator';
import { plainToInstance, Transform } from 'class-transformer';
import { isPrivateOrReservedIp } from '../common/utils/file-security.util';
import { validateLocalPatientOtp } from '../modules/auth/application/services/local-patient-otp';

export enum Environment {
  Development = 'development',
  Staging = 'staging',
  Test = 'test',
  Production = 'production',
}

export enum QrDeploymentMode {
  LOCAL = 'LOCAL',
  LIVE = 'LIVE',
}

const DISALLOWED_QR_HOSTS = new Set([
  'localhost',
  '127.0.0.1',
  '::1',
  '[::1]',
  '0.0.0.0',
]);

export function validateQrPublicBaseUrl(rawUrl: string, mode: QrDeploymentMode): string {
  const trimmed = String(rawUrl || '').trim();
  if (!trimmed) {
    throw new Error('Environment Validation Error: QR_PUBLIC_BASE_URL cannot be empty when configured.');
  }

  let parsed: URL;
  try {
    parsed = new URL(trimmed);
  } catch {
    throw new Error(`Environment Validation Error: QR_PUBLIC_BASE_URL='${trimmed}' is not a valid URL.`);
  }

  if (mode === QrDeploymentMode.LIVE && parsed.protocol !== 'https:') {
    throw new Error(
      `Environment Validation Error: QR_PUBLIC_BASE_URL must use https: when QR_DEPLOYMENT_MODE=LIVE (got '${parsed.protocol}').`,
    );
  }

  if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
    throw new Error(
      `Environment Validation Error: QR_PUBLIC_BASE_URL must use http: or https: protocol (got '${parsed.protocol}').`,
    );
  }

  const host = parsed.hostname.toLowerCase();
  const normalizedHost = host.replace(/^\[/, '').replace(/\]$/, '');
  if (
    DISALLOWED_QR_HOSTS.has(host) ||
    DISALLOWED_QR_HOSTS.has(normalizedHost) ||
    normalizedHost.endsWith('.localhost') ||
    normalizedHost.startsWith('127.')
  ) {
    throw new Error(
      `Environment Validation Error: QR_PUBLIC_BASE_URL cannot use loopback or unshareable host '${parsed.hostname}' in ${mode} mode.`,
    );
  }

  if (mode === QrDeploymentMode.LIVE) {
    if (
      normalizedHost.endsWith('.local') ||
      normalizedHost.endsWith('.internal') ||
      normalizedHost.endsWith('.lan') ||
      normalizedHost.endsWith('.corp') ||
      /^\d+$/.test(normalizedHost) ||
      /^0x[0-9a-fA-F]+$/.test(normalizedHost) ||
      isPrivateOrReservedIp(normalizedHost)
    ) {
      throw new Error(
        `Environment Validation Error: QR_PUBLIC_BASE_URL cannot use a private, LAN, or reserved host '${parsed.hostname}' when QR_DEPLOYMENT_MODE=LIVE.`,
      );
    }
  }

  return trimmed.replace(/\/+$/, '');
}

export class EnvironmentVariablesDto {
  @IsNumber()
  PORT!: number;

  @IsEnum(Environment)
  NODE_ENV!: Environment;

  @IsOptional()
  @IsEnum(Environment)
  APP_ENV?: Environment;

  @IsOptional()
  @IsEnum(Environment)
  DEPLOYMENT_ENV?: Environment;

  @IsOptional()
  @IsString()
  ENABLE_TEST_OTP?: string;

  @IsOptional()
  @IsString()
  DEMO_AUTH_ENABLED?: string;

  @IsOptional()
  @IsString()
  ENABLE_DEMO_TESTING?: string;

  @IsOptional()
  @IsString()
  DEMO_PHONE_PREFIXES?: string;

  @IsOptional()
  @IsString()
  TEST_PHONE_NUMBERS?: string;

  @IsOptional()
  @IsString()
  TEST_OTP_CODE?: string;

  @IsOptional()
  @IsString()
  SUPER_ADMIN_EMAIL?: string;

  @IsOptional()
  @IsString()
  SUPER_ADMIN_PASSWORD?: string;

  @IsString()
  GLOBAL_PREFIX!: string;

  @IsString()
  DATABASE_URL!: string;

  @IsOptional()
  @IsString()
  JWT_SECRET?: string;

  @IsOptional()
  @IsString()
  CORS_ALLOWED_ORIGINS?: string;

  @IsOptional()
  @IsString()
  ALLOWED_ORIGINS?: string;

  @IsOptional()
  @IsString()
  HOST?: string;

  @IsOptional()
  @IsString()
  TRUST_PROXY?: string;

  @IsOptional()
  @IsNumber()
  DB_POOL_MAX?: number;

  @IsOptional()
  @IsNumber()
  DB_CONNECTION_TIMEOUT_MS?: number;

  @IsOptional()
  @IsNumber()
  DB_IDLE_TIMEOUT_MS?: number;

  @IsOptional()
  @IsString()
  DATABASE_SSL?: string;

  @IsOptional()
  @IsString()
  DATABASE_SSL_REJECT_UNAUTHORIZED?: string;

  @IsOptional()
  @IsString()
  B2_ENDPOINT?: string;

  @IsOptional()
  @IsString()
  B2_REGION?: string;

  @IsOptional()
  @IsString()
  B2_BUCKET_NAME?: string;

  @IsOptional()
  @IsString()
  B2_KEY_ID?: string;

  @IsOptional()
  @IsString()
  B2_APPLICATION_KEY?: string;

  @IsOptional()
  @IsNumber()
  B2_DOWNLOAD_EXPIRY_SECONDS?: number;

  @IsOptional()
  @IsString()
  FINANCING_ENCRYPTION_KEY?: string;

  @IsOptional()
  @Transform(({ value }) => (typeof value === 'string' ? value.trim().toUpperCase() : value))
  @IsEnum(QrDeploymentMode)
  QR_DEPLOYMENT_MODE?: QrDeploymentMode;

  @IsOptional()
  @IsString()
  QR_PUBLIC_BASE_URL?: string;

  @IsOptional()
  @IsString()
  QR_TOKEN_PEPPER?: string;

  @IsOptional()
  @IsString()
  QR_TOKEN_ENC_KEY?: string;

  @IsOptional()
  @IsNumber()
  @Min(1)
  @Max(8760)
  QR_DEFAULT_TTL_HOURS?: number;

  @IsOptional()
  @IsString()
  GOOGLE_WALLET_CREDENTIALS_PATH?: string;

  @IsOptional()
  @IsString()
  GOOGLE_WALLET_ISSUER_ID?: string;

  @IsOptional()
  @IsString()
  GOOGLE_WALLET_ENVIRONMENT?: string;
}

export function validateEnvironment(config: Record<string, unknown>) {
  validateLocalPatientOtp(config);
  const validatedConfig = plainToInstance(EnvironmentVariablesDto, config, {
    enableImplicitConversion: true,
  });
  const errors = validateSync(validatedConfig, { skipMissingProperties: false });

  if (errors.length > 0) {
    throw new Error(`Environment Validation Error: ${errors.toString()}`);
  }

  const rawNodeEnv = String(config.NODE_ENV || '').trim().toLowerCase();
  const rawAppEnv = config.APP_ENV !== undefined && config.APP_ENV !== null && String(config.APP_ENV).trim() !== ''
    ? String(config.APP_ENV).trim().toLowerCase()
    : undefined;
  const rawDepEnv = config.DEPLOYMENT_ENV !== undefined && config.DEPLOYMENT_ENV !== null && String(config.DEPLOYMENT_ENV).trim() !== ''
    ? String(config.DEPLOYMENT_ENV).trim().toLowerCase()
    : undefined;

  const validEnvs = Object.values(Environment) as string[];
  if (rawAppEnv && !validEnvs.includes(rawAppEnv)) {
    throw new Error(
      `Environment Validation Error: Invalid APP_ENV='${rawAppEnv}'. Must be one of: ${validEnvs.join(', ')}.`,
    );
  }
  if (rawDepEnv && !validEnvs.includes(rawDepEnv)) {
    throw new Error(
      `Environment Validation Error: Invalid DEPLOYMENT_ENV='${rawDepEnv}'. Must be one of: ${validEnvs.join(', ')}.`,
    );
  }

  const enableTestOtp = config.ENABLE_TEST_OTP === 'true' || config.ENABLE_TEST_OTP === true;
  const eitherIsProduction = rawAppEnv === Environment.Production || rawDepEnv === Environment.Production;

  // Reject conflicting deployment-environment declarations
  if (rawAppEnv && rawDepEnv && rawAppEnv !== rawDepEnv) {
    throw new Error(
      `Environment Validation Error: Conflicting environment declarations detected: APP_ENV='${rawAppEnv}' and DEPLOYMENT_ENV='${rawDepEnv}'. Both variables must be consistent when present.`,
    );
  }

  const resolvedAppEnv = rawAppEnv || rawDepEnv;
  const isExplicitStagingOrTest = !eitherIsProduction && [Environment.Staging, Environment.Test].includes(resolvedAppEnv as Environment);

  const isProduction = eitherIsProduction || (!isExplicitStagingOrTest && rawNodeEnv === Environment.Production);
  const isStaging = isExplicitStagingOrTest || (!eitherIsProduction && (rawNodeEnv === Environment.Staging || rawNodeEnv === Environment.Test));

  const demoAuthEnabled = config.DEMO_AUTH_ENABLED === 'true' || config.DEMO_AUTH_ENABLED === true;
  if (demoAuthEnabled && config.TEST_OTP_CODE !== undefined) {
    const rawDemoOtp = String(config.TEST_OTP_CODE || '').trim();
    if (!/^\d{6}$/.test(rawDemoOtp)) {
      throw new Error(
        'Environment Validation Error: When DEMO_AUTH_ENABLED is true, TEST_OTP_CODE must be a valid 6-digit numeric string.',
      );
    }
  }

  // Test OTP validation: disabled by default; when enabled, strictly validated across all environments
  if (enableTestOtp) {
    const rawTestOtp = String(config.TEST_OTP_CODE || '').trim();
    if (!/^\d{6}$/.test(rawTestOtp)) {
      throw new Error(
        'Environment Validation Error: When ENABLE_TEST_OTP is true, TEST_OTP_CODE must be a valid 6-digit numeric string.',
      );
    }
    const enableDemoTesting = config.ENABLE_DEMO_TESTING === 'true' || config.ENABLE_DEMO_TESTING === true;
    const rawWhitelist = String(config.TEST_PHONE_NUMBERS || '').trim();
    const numbers = rawWhitelist.split(',').map((p) => p.trim()).filter(Boolean);
    if (numbers.length === 0 && !enableDemoTesting) {
      throw new Error(
        'Environment Validation Error: When ENABLE_TEST_OTP is true, TEST_PHONE_NUMBERS must contain at least one allowlisted phone number.',
      );
    }

    // In production, test OTP is strictly restricted for controlled testing: wildcards (*) are forbidden
    if (isProduction) {
      if (numbers.includes('*')) {
        throw new Error(
          'CRITICAL SECURITY ERROR: Wildcard (*) is strictly forbidden in TEST_PHONE_NUMBERS in a production environment.',
        );
      }
    }
  }

  if (isProduction || isStaging) {
    const rawJwtSecret = (config.JWT_SECRET as string) || '';
    const knownDefaultSecrets = [
      'hvapi_default_secret_key',
      'secret',
      'secret123',
      'changeme',
      'default_secret',
      'your_jwt_secret_key_here',
      'your-jwt-secret',
    ];

    if (!rawJwtSecret || rawJwtSecret.trim() === '') {
      throw new Error(
        'Environment Validation Error: JWT_SECRET is required in production and staging environments.',
      );
    }

    if (knownDefaultSecrets.includes(rawJwtSecret.trim().toLowerCase()) || rawJwtSecret.length < 32) {
      throw new Error(
        'Environment Validation Error: Production/staging JWT_SECRET must be at least 32 characters and cannot use a known default secret.',
      );
    }
  }

  if (isProduction) {
    const rawCors = (config.CORS_ALLOWED_ORIGINS as string) || (config.ALLOWED_ORIGINS as string) || '';
    const origins = rawCors.split(',').map((o) => o.trim()).filter(Boolean);
    if (origins.length === 0) {
      throw new Error(
        'Environment Validation Error: Production requires explicitly configured CORS_ALLOWED_ORIGINS (or ALLOWED_ORIGINS). Failing safely.',
      );
    }
    if (origins.some((o) => o === '*' || o.includes('*'))) {
      throw new Error(
        'Environment Validation Error: Production CORS_ALLOWED_ORIGINS cannot contain wildcards (*). Failing safely.',
      );
    }
  }

  if (config.FINANCING_ENCRYPTION_KEY) {
    const rawKey = String(config.FINANCING_ENCRYPTION_KEY).trim();
    if (!/^[0-9a-fA-F]{64}$/.test(rawKey)) {
      throw new Error(
        'Environment Validation Error: FINANCING_ENCRYPTION_KEY must be a 64-character hexadecimal string (32 bytes).',
      );
    }
  }

  // QR Identity Sharing configuration validation
  const isTestEnv = rawNodeEnv === Environment.Test || resolvedAppEnv === Environment.Test;
  const qrMode = (
    config.QR_DEPLOYMENT_MODE !== undefined && String(config.QR_DEPLOYMENT_MODE).trim() !== ''
      ? String(config.QR_DEPLOYMENT_MODE).trim().toUpperCase()
      : QrDeploymentMode.LOCAL
  ) as QrDeploymentMode;

  if (config.QR_PUBLIC_BASE_URL !== undefined && String(config.QR_PUBLIC_BASE_URL).trim() !== '') {
    validateQrPublicBaseUrl(String(config.QR_PUBLIC_BASE_URL), qrMode);
  }

  const rawPepper = config.QR_TOKEN_PEPPER !== undefined ? String(config.QR_TOKEN_PEPPER).trim() : '';
  const rawQrEncKey = config.QR_TOKEN_ENC_KEY !== undefined ? String(config.QR_TOKEN_ENC_KEY).trim() : '';

  const knownWeakPeppers = [
    'replace_with_a_secure_random_qr_pepper_minimum_32_chars',
    'local_qr_pepper_placeholder',
    'changeme',
    'secret',
  ];

  if (rawPepper !== '') {
    if (knownWeakPeppers.includes(rawPepper.toLowerCase()) || rawPepper.length < 32) {
      throw new Error(
        'Environment Validation Error: QR_TOKEN_PEPPER must be at least 32 characters and cannot use a placeholder value.',
      );
    }
  }

  if (rawQrEncKey !== '') {
    if (!/^[0-9a-fA-F]{64}$/.test(rawQrEncKey)) {
      throw new Error(
        'Environment Validation Error: QR_TOKEN_ENC_KEY must be a 64-character hexadecimal string (32 bytes).',
      );
    }
  }

  if ((isProduction || (isStaging && !isTestEnv)) || qrMode === QrDeploymentMode.LIVE) {
    if (!rawPepper) {
      throw new Error(
        'Environment Validation Error: QR_TOKEN_PEPPER (minimum 32 characters) is required in staging, production, and LIVE QR mode.',
      );
    }
    if (!rawQrEncKey) {
      throw new Error(
        'Environment Validation Error: QR_TOKEN_ENC_KEY (64-hex AES-256-GCM key) is required in staging, production, and LIVE QR mode.',
      );
    }
    if (qrMode === QrDeploymentMode.LIVE && (!config.QR_PUBLIC_BASE_URL || String(config.QR_PUBLIC_BASE_URL).trim() === '')) {
      throw new Error(
        'Environment Validation Error: QR_PUBLIC_BASE_URL (https://...) is required when QR_DEPLOYMENT_MODE=LIVE.',
      );
    }
  }

  return validatedConfig;
}
