import { ForbiddenException } from '@nestjs/common';
import type { Request } from 'express';
import { randomBytes } from 'node:crypto';
import {
  authorizeLocalPatientOtp,
  isLocalFictionalPatientPhone,
  LOCAL_PATIENT_OTP_HEADER,
  validateLocalPatientOtp,
} from '../application/services/local-patient-otp';

describe('isolated local patient OTP', () => {
  const key = randomBytes(32).toString('hex');
  const configuration = {
    LOCAL_PATIENT_FIXED_OTP: 'true',
    LOCAL_PATIENT_OTP_KEY: key,
    NODE_ENV: 'development',
    APP_ENV: 'development',
    DEPLOYMENT_ENV: 'development',
    HOST: '127.0.0.1',
    DATABASE_URL: 'postgresql://127.0.0.1:5432/careid_local_auth_otp?schema=public',
    SMS_PROVIDER: 'console',
  };

  afterEach(() => jest.restoreAllMocks());

  it('accepts the dedicated loopback development configuration', () => {
    expect(() => validateLocalPatientOtp(configuration)).not.toThrow();
  });

  it.each([
    { NODE_ENV: 'production' },
    { APP_ENV: 'staging' },
    { DEPLOYMENT_ENV: 'production' },
    { HOST: '0.0.0.0' },
    { DATABASE_URL: 'postgresql://127.0.0.1/careid_integration_db' },
    { DATABASE_URL: 'postgresql://127.0.0.1/careid_local_auth_otp?host=remote.invalid' },
    { DATABASE_URL: 'postgresql://remote.invalid/careid_local_auth_otp' },
    { LOCAL_PATIENT_OTP_KEY: '' },
    { ENABLE_LOCAL_SMS_INBOX: 'true' },
  ])('fails startup with an invalid isolation setting (%j)', (override) => {
    expect(() => validateLocalPatientOtp({ ...configuration, ...override }))
      .toThrow('Local patient OTP requires');
  });

  function request(headers: Record<string, string>, remoteAddress = '127.0.0.1'): Request {
    return {
      headers,
      get: (name: string) => headers[name],
      socket: { localAddress: '127.0.0.1', remoteAddress },
    } as unknown as Request;
  }

  it('requires the private key and a direct loopback request', () => {
    jest.replaceProperty(process, 'env', { ...process.env, ...configuration });
    const headers = { host: '127.0.0.1:47993', [LOCAL_PATIENT_OTP_HEADER]: key };
    expect(authorizeLocalPatientOtp(request(headers))).toBe(true);
    expect(() => authorizeLocalPatientOtp(request({ ...headers, 'x-forwarded-for': '127.0.0.1' })))
      .toThrow(ForbiddenException);
    expect(() => authorizeLocalPatientOtp(request(headers, '192.0.2.1'))).toThrow(ForbiddenException);
    expect(() => authorizeLocalPatientOtp(request({ host: headers.host }))).toThrow(ForbiddenException);
  });

  it('limits fixed codes to the reserved fictional phone range', () => {
    expect(isLocalFictionalPatientPhone('+12025550100')).toBe(true);
    expect(isLocalFictionalPatientPhone('+12025550199')).toBe(true);
    expect(isLocalFictionalPatientPhone('+12025550200')).toBe(false);
    expect(isLocalFictionalPatientPhone('+12025550004')).toBe(false);
  });
});
