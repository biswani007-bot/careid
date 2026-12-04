export interface EnvironmentVariables {
  PORT: number;
  NODE_ENV: 'development' | 'staging' | 'production' | 'test';
  GLOBAL_PREFIX: string;
  SWAGGER_PATH: string;
  DATABASE_URL: string;
  JWT_SECRET: string;
  JWT_EXPIRATION: string;
  REFRESH_TOKEN_EXPIRATION: string;
  LOG_LEVEL: string;
  FINANCING_ENCRYPTION_KEY?: string;
  QR_DEPLOYMENT_MODE: 'LOCAL' | 'LIVE';
  QR_PUBLIC_BASE_URL: string;
  QR_TOKEN_PEPPER: string;
  QR_TOKEN_ENC_KEY: string;
  QR_DEFAULT_TTL_HOURS: number;
}

export const configuration = (): EnvironmentVariables => {
  const qrMode =
    String(process.env.QR_DEPLOYMENT_MODE || 'LOCAL')
      .trim()
      .toUpperCase() === 'LIVE'
      ? 'LIVE'
      : 'LOCAL';
  const defaultQrBaseUrl =
    qrMode === 'LIVE' ? 'https://qr.vnvision.in' : 'http://192.168.10.110:3001';
  const rawTtlHours = parseInt(process.env.QR_DEFAULT_TTL_HOURS || '24', 10);

  return {
    PORT: parseInt(process.env.PORT || '3000', 10),
    NODE_ENV: (process.env.NODE_ENV as any) || 'development',
    GLOBAL_PREFIX: process.env.GLOBAL_PREFIX || 'api',
    SWAGGER_PATH: process.env.SWAGGER_PATH || 'docs',
    DATABASE_URL: process.env.DATABASE_URL || 'postgresql://postgres:postgres@localhost:5432/hvapi_db?schema=public',
    JWT_SECRET: process.env.JWT_SECRET || 'hvapi_default_secret_key',
    JWT_EXPIRATION: process.env.JWT_EXPIRATION || '15m',
    REFRESH_TOKEN_EXPIRATION: process.env.REFRESH_TOKEN_EXPIRATION || '7d',
    LOG_LEVEL: process.env.LOG_LEVEL || 'info',
    FINANCING_ENCRYPTION_KEY: process.env.FINANCING_ENCRYPTION_KEY || '',
    QR_DEPLOYMENT_MODE: qrMode,
    QR_PUBLIC_BASE_URL: (process.env.QR_PUBLIC_BASE_URL || defaultQrBaseUrl).trim().replace(/\/+$/, ''),
    QR_TOKEN_PEPPER: process.env.QR_TOKEN_PEPPER || '',
    QR_TOKEN_ENC_KEY: process.env.QR_TOKEN_ENC_KEY || '',
    QR_DEFAULT_TTL_HOURS: Number.isFinite(rawTtlHours) && rawTtlHours >= 1 ? rawTtlHours : 24,
  };
};
