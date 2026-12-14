import { timingSafeEqual } from 'node:crypto';
import { ForbiddenException } from '@nestjs/common';
import type { Request } from 'express';

export const LOCAL_PATIENT_OTP_DATABASE = 'careid_local_auth_otp';
export const LOCAL_PATIENT_OTP_HEADER = 'x-careid-local-otp-key';
export const LOCAL_PATIENT_OTP_CODE = '123456';

export function validateLocalPatientOtp(config: Record<string, unknown>): void {
  if (String(config.LOCAL_PATIENT_FIXED_OTP) !== 'true') return;
  let database: URL | undefined;
  try {
    database = new URL(String(config.DATABASE_URL ?? ''));
  } catch {
    // Invalid or absent connection strings fail the validation below.
  }
  const localDatabase = database
    && ['postgresql:', 'postgres:'].includes(database.protocol)
    && database.hostname === '127.0.0.1'
    && database.pathname === `/${LOCAL_PATIENT_OTP_DATABASE}`
    && [...database.searchParams.keys()].every((key) => key === 'schema');
  const development = ['NODE_ENV', 'APP_ENV', 'DEPLOYMENT_ENV']
    .every((key) => config[key] === 'development');
  if (
    !development || config.HOST !== '127.0.0.1' || !localDatabase
    || config.SMS_PROVIDER !== 'console'
    || String(config.ENABLE_LOCAL_SMS_INBOX) === 'true'
    || String(config.DEMO_AUTH_ENABLED) === 'true'
    || !/^[a-f0-9]{64}$/i.test(String(config.LOCAL_PATIENT_OTP_KEY ?? ''))
  ) {
    throw new Error('Local patient OTP requires a loopback-only development server, its dedicated local database, console SMS with the inbox disabled, and a private test key.');
  }
}

export function authorizeLocalPatientOtp(req: Request): boolean {
  if (process.env.LOCAL_PATIENT_FIXED_OTP !== 'true') return false;
  const key = process.env.LOCAL_PATIENT_OTP_KEY ?? '';
  const supplied = req.get(LOCAL_PATIENT_OTP_HEADER) ?? '';
  const loopback = (address?: string) => address === '127.0.0.1' || address === '::ffff:127.0.0.1';
  const forwarded = Object.keys(req.headers).some((header) =>
    header === 'forwarded' || header.startsWith('x-forwarded-') || header === 'x-real-ip');
  const directLoopback = loopback(req.socket.localAddress) && loopback(req.socket.remoteAddress)
    && /^127\.0\.0\.1(?::\d+)?$/.test(req.get('host') ?? '') && !forwarded;
  if (!directLoopback || !/^[a-f0-9]{64}$/i.test(key) || !/^[a-f0-9]{64}$/i.test(supplied)
    || !timingSafeEqual(Buffer.from(key), Buffer.from(supplied))) {
    throw new ForbiddenException('Local patient OTP requires an authorized loopback request');
  }
  return true;
}

export function isLocalFictionalPatientPhone(phone: string): boolean {
  return /^\+1\d{3}55501\d{2}$/.test(phone);
}
