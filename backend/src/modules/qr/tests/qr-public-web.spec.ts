import { Test, TestingModule } from '@nestjs/testing';
import { INestApplication, RequestMethod, ValidationPipe, VersioningType } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import helmet from 'helmet';
import * as crypto from 'crypto';

import { QrPublicController } from '../presentation/controllers/qr-public.controller';
import { QrPublicWebController } from '../presentation/controllers/qr-public-web.controller';
import { QrIdentityService } from '../application/use-cases/qr-identity.service';
import { QrPublicRateLimiterService } from '../infrastructure/security/qr-public-rate-limiter.service';
import { DatabaseService } from '@database/database.service';
import {
  buildTokenPreview,
  encryptQrToken,
  generateOpaqueQrToken,
  hashQrToken,
} from '../infrastructure/security/qr-crypto.util';
import { ResponseTransformInterceptor } from '@common/interceptors/response-transform.interceptor';
import { GlobalExceptionFilter } from '@common/filters/global-exception.filter';
import { Logger } from 'nestjs-pino';

describe('M1 Public CareID Web `/q/:token` — Public Web Acceptance Tests (1–6)', () => {
  jest.setTimeout(30000);

  const TEST_PEPPER = 'public_web_test_qr_pepper_32_characters_minimum_999';
  const TEST_ENC_KEY = 'abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789';
  const PROFILE_ID = 'cccccccc-cccc-cccc-cccc-cccccccccccc';

  let app: INestApplication;
  let rootUrl: string;
  let rateLimiter: QrPublicRateLimiterService;

  let runtimeMode: 'LOCAL' | 'LIVE' = 'LOCAL';
  let runtimeBaseUrl = 'http://192.168.10.110:3001';
  let throwDbError = false;
  let profile: any;
  let qrRecord: any;

  function seedToken(env: 'LOCAL' | 'LIVE', status = 'ACTIVE', expiresOffsetMs = 3600_000): string {
    const rawToken = generateOpaqueQrToken();
    const tokenHash = hashQrToken(rawToken, TEST_PEPPER);
    qrRecord = {
      id: crypto.randomUUID(),
      entityId: PROFILE_ID,
      entityType: 'PATIENT_IDENTITY',
      ownerId: PROFILE_ID,
      token: `sha256:${tokenHash}`,
      tokenHash,
      encryptedToken: encryptQrToken(rawToken, TEST_ENC_KEY, PROFILE_ID, env),
      tokenPreview: buildTokenPreview(rawToken),
      environment: env,
      signature: `sha256:${tokenHash}`,
      status,
      version: 1,
      nonce: 'nonce',
      issuedAt: new Date(),
      expiresAt: new Date(Date.now() + expiresOffsetMs),
      isDeleted: false,
      createdAt: new Date(),
      updatedAt: new Date(),
    };
    return rawToken;
  }

  beforeAll(async () => {
    profile = {
      id: PROFILE_ID,
      userId: 'user-web-1',
      patientNumber: 'CID-WEB-42',
      firstName: 'Priya',
      lastName: 'Nair',
      dateOfBirth: new Date('1991-08-20T00:00:00.000Z'),
      gender: 'FEMALE',
      bloodGroup: 'A+',
      address: '88 Residency Rd, Kochi',
      photoUrl: null,
      photoKey: null,
      qrSharingEnabled: true,
      qrSharedFields: {
        fullName: true,
        careIdNumber: true,
        dateOfBirth: false,
        bloodGroup: true,
        gender: false,
        profilePhoto: false,
        mobileNumber: false,
        emailAddress: false,
        residentialAddress: false,
      },
      user: {
        phone: '+919876543210',
        email: 'priya@example.test',
      },
    };

    const mockRepo: any = {
      findQrByTokenHash: jest.fn(async (hash: string) => {
        if (throwDbError) {
          throw new Error('Simulated PostgreSQL outage');
        }
        return qrRecord && qrRecord.tokenHash === hash ? qrRecord : null;
      }),
      findPatientIdentityProfileById: jest.fn(async (id: string) => {
        if (throwDbError) {
          throw new Error('Simulated PostgreSQL outage');
        }
        return id === PROFILE_ID ? profile : null;
      }),
      updateQr: jest.fn(async (_id: string, data: any) => {
        Object.assign(qrRecord, data);
        return qrRecord;
      }),
      createScanLog: jest.fn(async (data: any) => ({ id: 'scan-1', ...data, scannedAt: new Date() })),
    };

    const dynamicConfigService = {
      get: (key: string) => {
        if (key === 'QR_DEPLOYMENT_MODE') return runtimeMode;
        if (key === 'QR_PUBLIC_BASE_URL') return runtimeBaseUrl;
        if (key === 'QR_TOKEN_PEPPER') return TEST_PEPPER;
        if (key === 'QR_TOKEN_ENC_KEY') return TEST_ENC_KEY;
        if (key === 'QR_DEFAULT_TTL_HOURS') return 24;
        if (key === 'NODE_ENV') return 'test';
        return undefined;
      },
    };

    let appointmentStatus = 'CONFIRMED';
    const appointmentUpdatedAt = new Date('2026-12-03T10:00:00.000Z');
    const mockDb: any = {
      appointment: {
        findUnique: jest.fn(async ({ where }: any) => {
          if (where?.id === '11111111-1111-4111-8111-111111111111') {
            return {
              id: where.id,
              appointmentNumber: 'APT-2026-001',
              appointmentDate: new Date('2026-12-10T00:00:00.000Z'),
              startTime: '10:00',
              endTime: '10:30',
              status: appointmentStatus,
              isDeleted: false,
              updatedAt: appointmentUpdatedAt,
              facility: { name: 'CareID Central Clinic', city: 'Bengaluru' },
            };
          }
          if (where?.id === '22222222-2222-4222-8222-222222222222') {
            return {
              id: where.id,
              appointmentNumber: 'APT-2026-002',
              appointmentDate: new Date('2026-12-11T00:00:00.000Z'),
              startTime: '11:00',
              endTime: '11:30',
              status: 'CANCELLED',
              isDeleted: false,
              updatedAt: appointmentUpdatedAt,
              facility: { name: 'CareID Central Clinic', city: 'Bengaluru' },
            };
          }
          if (where?.id === '33333333-3333-4333-8333-333333333333') {
            return {
              id: where.id,
              appointmentNumber: 'APT-2026-003',
              appointmentDate: new Date('2026-12-12T00:00:00.000Z'),
              startTime: '12:00',
              endTime: '12:30',
              status: 'RESCHEDULED',
              isDeleted: false,
              updatedAt: appointmentUpdatedAt,
              facility: { name: 'CareID Central Clinic', city: 'Bengaluru' },
            };
          }
          return null;
        }),
      },
    };

    const moduleFixture: TestingModule = await Test.createTestingModule({
      controllers: [QrPublicController, QrPublicWebController],
      providers: [
        QrIdentityService,
        QrPublicRateLimiterService,
        { provide: 'IQrRepository', useValue: mockRepo },
        { provide: DatabaseService, useValue: mockDb },
        { provide: ConfigService, useValue: dynamicConfigService },
        { provide: Logger, useValue: { log: jest.fn(), warn: jest.fn(), error: jest.fn() } },
      ],
    }).compile();

    app = moduleFixture.createNestApplication();
    app.use(
      helmet({
        contentSecurityPolicy: {
          useDefaults: true,
          directives: {
            'upgrade-insecure-requests': null,
          },
        },
      }),
    );
    app.setGlobalPrefix('api', {
      exclude: [
        { path: 'q', method: RequestMethod.GET },
        { path: 'q/:token', method: RequestMethod.GET },
      ],
    });
    app.enableVersioning({ type: VersioningType.URI, defaultVersion: '1' });
    app.useGlobalPipes(new ValidationPipe({ whitelist: true, transform: true, forbidNonWhitelisted: true }));
    app.useGlobalInterceptors(new ResponseTransformInterceptor());
    app.useGlobalFilters(new GlobalExceptionFilter(app.get(Logger)));

    await app.init();
    await app.listen(0);
    const addr: any = app.getHttpServer().address();
    rootUrl = `http://127.0.0.1:${addr.port}`;
    rateLimiter = app.get(QrPublicRateLimiterService);
  });

  beforeEach(() => {
    runtimeMode = 'LOCAL';
    runtimeBaseUrl = 'http://192.168.10.110:3001';
    throwDbError = false;
    profile.qrSharingEnabled = true;
    profile.firstName = 'Priya';
    profile.lastName = 'Nair';
    profile.bloodGroup = 'A+';
    profile.qrSharedFields = {
      fullName: true,
      careIdNumber: true,
      dateOfBirth: false,
      bloodGroup: true,
      gender: false,
      profilePhoto: false,
      mobileNumber: false,
      emailAddress: false,
      residentialAddress: false,
    };
    rateLimiter.reset();
  });

  afterAll(async () => {
    if (app) {
      await app.close();
    }
  });

  it('Web Test 1: valid QR blocks patient PII in BOTH LOCAL and LIVE mode without /api prefix', async () => {
    const localToken = seedToken('LOCAL');
    const localRes = await fetch(`${rootUrl}/q/${localToken}`);
    expect(localRes.status).toBe(200);
    expect(localRes.headers.get('content-type')).toContain('text/html');
    expect(localRes.headers.get('cache-control')).toBe('no-store, private');
    const localCsp = localRes.headers.get('content-security-policy') || '';
    expect(localCsp).toContain("script-src 'none'");
    expect(localCsp).not.toContain('upgrade-insecure-requests');

    const localHtml = await localRes.text();
    expect(localHtml).toContain('QR Scanning Blocked — Patient details are available only in the live environment.');
    expect(localHtml).not.toContain('Priya');
    expect(localHtml).not.toContain('CID-WEB-42');

    // Switch to LIVE mode: public web must STILL never expose patient PII
    runtimeMode = 'LIVE';
    runtimeBaseUrl = 'https://qr.vnvision.in';
    const liveToken = seedToken('LIVE');
    const liveRes = await fetch(`${rootUrl}/q/${liveToken}`);
    expect(liveRes.status).toBe(403);
    expect(liveRes.headers.get('content-type')).toContain('text/html');
    const liveHtml = await liveRes.text();
    expect(liveHtml).toContain('Authenticated CareID Doctor App verification is required.');
    expect(liveHtml).not.toContain('Priya');
    expect(liveHtml).not.toContain('CID-WEB-42');
    expect(liveHtml).not.toContain('A+');
  });

  it('Web Test 2: no patient PII or XSS payloads are rendered even when profile contains script tags', async () => {
    runtimeMode = 'LIVE';
    runtimeBaseUrl = 'https://qr.vnvision.in';
    profile.firstName = '<script>alert("xss")</script>';
    profile.lastName = '';
    profile.bloodGroup = null;
    const token = seedToken('LIVE');

    const res = await fetch(`${rootUrl}/q/${token}`);
    expect(res.status).toBe(403);
    const html = await res.text();
    expect(html).not.toContain('<script>alert("xss")</script>');
    expect(html).toContain('Authenticated CareID Doctor App verification is required.');
  });

  it('Web Test 3: query-param bypass attempts are rejected and public photo endpoint returns 403 in LIVE mode', async () => {
    runtimeMode = 'LIVE';
    runtimeBaseUrl = 'https://qr.vnvision.in';
    const token = seedToken('LIVE');

    const bypassRes = await fetch(`${rootUrl}/q/${token}?fields=dateOfBirth,mobileNumber`);
    expect(bypassRes.status).toBe(400);
    const bypassHtml = await bypassRes.text();
    expect(bypassHtml).not.toContain('Priya Nair');
    expect(bypassHtml).not.toContain('+919876543210');

    const photoRes = await fetch(`${rootUrl}/api/v1/qr/public/${token}/photo`);
    expect(photoRes.status).toBe(403);
  });

  it('Web Test 4: expired, revoked, active-blocked, invalid, and backend-unavailable states show safe messages with zero PII', async () => {
    runtimeMode = 'LIVE';
    runtimeBaseUrl = 'https://qr.vnvision.in';

    const expiredToken = seedToken('LIVE', 'ACTIVE', -10_000);
    const expiredRes = await fetch(`${rootUrl}/q/${expiredToken}`);
    expect(expiredRes.status).toBe(410);
    expect(await expiredRes.text()).toContain('This CareID QR code has expired.');

    const revokedToken = seedToken('LIVE', 'REVOKED');
    const revokedRes = await fetch(`${rootUrl}/q/${revokedToken}`);
    expect(revokedRes.status).toBe(410);
    expect(await revokedRes.text()).toContain('This CareID QR code is no longer available.');

    const activeToken = seedToken('LIVE', 'ACTIVE');
    profile.qrSharingEnabled = false;
    const disabledRes = await fetch(`${rootUrl}/q/${activeToken}`);
    expect(disabledRes.status).toBe(403);
    expect(await disabledRes.text()).toContain('Authenticated CareID Doctor App verification is required.');

    const invalidRes = await fetch(`${rootUrl}/q/invalid_unknown_token_1234567890`);
    expect(invalidRes.status).toBe(404);
    expect(await invalidRes.text()).toContain('Invalid CareID QR code.');

    throwDbError = true;
    const unavailableRes = await fetch(`${rootUrl}/q/${activeToken}`);
    expect(unavailableRes.status).toBe(503);
    expect(unavailableRes.headers.get('content-type')).toContain('text/html');
    expect(await unavailableRes.text()).toContain('Unable to load CareID information. Please try again.');
  });

  it('Web Test 5: mobile-responsive viewport and CSS without external script/CDN dependencies', async () => {
    runtimeMode = 'LIVE';
    runtimeBaseUrl = 'https://qr.vnvision.in';
    const token = seedToken('LIVE');

    const res = await fetch(`${rootUrl}/q/${token}`);
    const html = await res.text();
    expect(html).toContain('<meta name="viewport" content="width=device-width, initial-scale=1.0" />');
    expect(html).toContain('max-width: 480px');
    expect(html).toContain('word-break: break-word');
    expect(html).not.toMatch(/<script\b/i);
  });

  it('Web Test 6: public appointment endpoint remains preserved with zero patient PII', async () => {
    const apptId = '11111111-1111-4111-8111-111111111111';
    const expiresAtMs = Date.now() + 3600_000;
    const secret =
      process.env.QR_TOKEN_PEPPER ||
      process.env.QR_PEPPER ||
      process.env.JWT_SECRET ||
      'careid_appointment_qr_secure_pepper_2026';
    const sig = crypto
      .createHmac('sha256', secret)
      .update(`v1:${apptId}:${expiresAtMs}`)
      .digest('hex')
      .substring(0, 32);
    const apptToken = `appt_v1_${apptId}_${expiresAtMs}_${sig}`;

    const res = await fetch(`${rootUrl}/api/v1/qr/public/appointment/${apptToken}`);
    expect(res.status).toBe(200);
    const json: any = await res.json();
    expect(json.data.valid).toBe(true);
    expect(json.data.appointmentNumber).toBe('APT-2026-001');
    expect(json.data.facilityName).toBe('CareID Central Clinic');
    expect(JSON.stringify(json)).not.toContain('Priya');
  });

  it('Web Test 7: public appointment endpoint strips CAREID-APPT-QR-V1 prefix and rejects CANCELLED/RESCHEDULED', async () => {
    const secret =
      process.env.QR_TOKEN_PEPPER ||
      process.env.QR_PEPPER ||
      process.env.JWT_SECRET ||
      'careid_appointment_qr_secure_pepper_2026';
    const expiresAtMs = Date.now() + 3600_000;
    const confirmedId = '11111111-1111-4111-8111-111111111111';
    const v1Sig = crypto
      .createHmac('sha256', secret)
      .update(`v1:${confirmedId}:${expiresAtMs}`)
      .digest('hex')
      .substring(0, 32);
    const prefixedToken = `CAREID-APPT-QR-V1:appt_v1_${confirmedId}_${expiresAtMs}_${v1Sig}`;
    const okRes = await fetch(`${rootUrl}/api/v1/qr/public/appointment/${encodeURIComponent(prefixedToken)}`);
    const okJson: any = await okRes.json();
    expect(okJson.data.valid).toBe(true);

    for (const invalidId of [
      '22222222-2222-4222-8222-222222222222', // CANCELLED
      '33333333-3333-4333-8333-333333333333', // RESCHEDULED
    ]) {
      const sig = crypto
        .createHmac('sha256', secret)
        .update(`v1:${invalidId}:${expiresAtMs}`)
        .digest('hex')
        .substring(0, 32);
      const res = await fetch(`${rootUrl}/api/v1/qr/public/appointment/appt_v1_${invalidId}_${expiresAtMs}_${sig}`);
      const json: any = await res.json();
      expect(json.data.valid).toBe(false);
    }
  });

  it('Web Test 8: public appointment endpoint validates appt_v2 reschedule version and rejects tampered/expired tokens with zero PII', async () => {
    const secret =
      process.env.QR_TOKEN_PEPPER ||
      process.env.QR_PEPPER ||
      process.env.JWT_SECRET ||
      'careid_appointment_qr_secure_pepper_2026';
    const confirmedId = '11111111-1111-4111-8111-111111111111';
    const exactUpdatedAtMs = new Date('2026-12-03T10:00:00.000Z').getTime();
    const expiresAtMs = Date.now() + 3600_000;

    const v2Sig = crypto
      .createHmac('sha256', secret)
      .update(`v2:${confirmedId}:${exactUpdatedAtMs}:${expiresAtMs}`)
      .digest('hex')
      .substring(0, 32);
    const validV2Token = `CAREID-APPT-QR-V1:appt_v2_${confirmedId}_${exactUpdatedAtMs}_${expiresAtMs}_${v2Sig}`;
    const validRes = await fetch(`${rootUrl}/api/v1/qr/public/appointment/${encodeURIComponent(validV2Token)}`);
    const validJson: any = await validRes.json();
    expect(validJson.data.valid).toBe(true);
    expect(validJson.data.appointmentNumber).toBe('APT-2026-001');
    expect(JSON.stringify(validJson)).not.toContain('Priya');

    // Rescheduled/stale updatedAtMs must be rejected
    const staleUpdatedAtMs = exactUpdatedAtMs - 1000;
    const staleSig = crypto
      .createHmac('sha256', secret)
      .update(`v2:${confirmedId}:${staleUpdatedAtMs}:${expiresAtMs}`)
      .digest('hex')
      .substring(0, 32);
    const staleRes = await fetch(
      `${rootUrl}/api/v1/qr/public/appointment/appt_v2_${confirmedId}_${staleUpdatedAtMs}_${expiresAtMs}_${staleSig}`,
    );
    const staleJson: any = await staleRes.json();
    expect(staleJson.data.valid).toBe(false);

    // Tampered signature must be rejected
    const tamperedSig = '0'.repeat(32);
    const tamperedRes = await fetch(
      `${rootUrl}/api/v1/qr/public/appointment/appt_v2_${confirmedId}_${exactUpdatedAtMs}_${expiresAtMs}_${tamperedSig}`,
    );
    const tamperedJson: any = await tamperedRes.json();
    expect(tamperedJson.data.valid).toBe(false);

    // Expired pass must be rejected
    const expiredMs = Date.now() - 10_000;
    const expiredSig = crypto
      .createHmac('sha256', secret)
      .update(`v2:${confirmedId}:${exactUpdatedAtMs}:${expiredMs}`)
      .digest('hex')
      .substring(0, 32);
    const expiredRes = await fetch(
      `${rootUrl}/api/v1/qr/public/appointment/appt_v2_${confirmedId}_${exactUpdatedAtMs}_${expiredMs}_${expiredSig}`,
    );
    const expiredJson: any = await expiredRes.json();
    expect(expiredJson.data.valid).toBe(false);
  });
});
