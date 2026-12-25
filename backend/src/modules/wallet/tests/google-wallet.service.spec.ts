import {
  BadRequestException,
  ForbiddenException,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import * as crypto from 'crypto';
import { GoogleWalletService } from '../google-wallet.service';
import { GoogleWalletController } from '../google-wallet.controller';

const mockExistsSync = jest.fn();
const mockReadFileSync = jest.fn();

jest.mock('fs', () => {
  const actual = jest.requireActual('fs');
  return {
    ...actual,
    existsSync: (...args: any[]) => mockExistsSync(...args),
    readFileSync: (...args: any[]) => mockReadFileSync(...args),
  };
});

describe('GoogleWalletService & Controller (R3)', () => {
  const originalEnv = { ...process.env };
  const originalFetch = global.fetch;
  const fakeCredPath = '/app/secrets/test-wallet-service.json';
  let fakeCredJson: string;
  let mockPrisma: any;
  let service: GoogleWalletService;

  beforeAll(() => {
    const { privateKey } = crypto.generateKeyPairSync('rsa', {
      modulusLength: 2048,
      privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
      publicKeyEncoding: { type: 'spki', format: 'pem' },
    });
    fakeCredJson = JSON.stringify({
      type: 'service_account',
      project_id: 'careid-test',
      client_email: 'wallet-test@careid-test.iam.gserviceaccount.com',
      private_key: privateKey,
      token_uri: 'https://oauth2.googleapis.com/token',
    });
  });

  afterAll(() => {
    process.env = originalEnv;
    global.fetch = originalFetch;
    jest.restoreAllMocks();
  });

  beforeEach(() => {
    jest.clearAllMocks();
    process.env = { ...originalEnv };
    process.env.GOOGLE_WALLET_CREDENTIALS_PATH = fakeCredPath;
    process.env.GOOGLE_WALLET_ISSUER_ID = '3388000000023253229';
    process.env.GOOGLE_WALLET_ENVIRONMENT = 'TEST';
    delete process.env.GOOGLE_WALLET_VERIFY_IN_TEST;
    delete process.env.GOOGLE_WALLET_LOGO_URL;
    global.fetch = originalFetch;

    mockExistsSync.mockImplementation((p: any) => p === fakeCredPath);
    mockReadFileSync.mockImplementation((p: any) => {
      if (p === fakeCredPath) return fakeCredJson;
      throw new Error('ENOENT');
    });

    mockPrisma = {
      patientProfile: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'pat-prof-1',
          status: 'ACTIVE',
          firstName: 'Aarav',
          lastName: 'Sharma',
          patientNumber: 'CID-10001',
        }),
      },
      familyMember: {
        findUnique: jest.fn(),
      },
      appointment: {
        findFirst: jest.fn(),
      },
    };
    service = new GoogleWalletService(mockPrisma);
  });

  it('throws ServiceUnavailableException when credentials file is missing without leaking secrets', async () => {
    mockExistsSync.mockReturnValue(false);
    await expect(service.createSaveLink('user-1', {})).rejects.toThrow(ServiceUnavailableException);
    expect(mockReadFileSync).not.toHaveBeenCalled();
  });

  it('generates SELF signed save link with shared classId, real non-PHI identity, and no clinical data', async () => {
    const res = await service.createSaveLink('user-1', {});
    expect(res.success).toBe(true);
    expect(res.subjectType).toBe('SELF');
    expect(res.classId).toBe('3388000000023253229.careid_health_id_test_v1');
    expect(res.objectId).toBe('3388000000023253229.careid_self_pat-prof-1');
    expect(res.saveUrl.startsWith('https://pay.google.com/gp/v/save/')).toBe(true);

    const jwt = res.saveUrl.replace('https://pay.google.com/gp/v/save/', '');
    const payloadJson = JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url').toString('utf8'));
    expect(payloadJson.iss).toBe('wallet-test@careid-test.iam.gserviceaccount.com');
    expect(payloadJson.typ).toBe('savetowallet');
    expect(payloadJson.payload.genericClasses).toHaveLength(1);
    expect(payloadJson.payload.genericObjects).toHaveLength(1);
    const obj = payloadJson.payload.genericObjects[0];
    const cls = payloadJson.payload.genericClasses[0];
    expect(obj.classId).toBe(res.classId);
    expect(obj.cardTitle.defaultValue.value).toBe('CareID Digital Health ID');
    expect(obj.cardTitle.defaultValue.value).not.toContain('TEST MODE');
    expect(obj.header.defaultValue.value).toBe('Aarav Sharma');
    expect(obj.subheader.defaultValue.value).toBe('CID-10001');
    expect(obj.subheader.defaultValue.value).not.toContain('TEST MODE');
    expect(obj.hexBackgroundColor).toBe('#5B14B8');
    expect(obj.logo).toBeUndefined();
    expect(obj.textModulesData).toEqual([
      { id: 'subject_scope', header: 'SCOPE', body: 'SELF' },
    ]);
    expect(obj.textModulesData.find((m: any) => m.header === 'MODE')).toBeUndefined();
    expect(obj.barcode).toEqual({ type: 'QR_CODE', value: 'CID-10001' });
    expect(cls.classTemplateInfo.cardTemplateOverride.cardRowTemplateInfos[0]).toEqual({
      oneItem: {
        item: {
          firstValue: {
            fields: [{ fieldPath: "object.textModulesData['subject_scope']" }],
          },
        },
      },
    });
    expect(JSON.stringify(payloadJson)).not.toContain('Test Patient');
    expect(JSON.stringify(payloadJson)).not.toContain('CAREID-TEST-001');
    expect(JSON.stringify(payloadJson)).not.toContain('private_key');
    expect(JSON.stringify(payloadJson)).not.toContain('diagnosis');
  });

  it('includes logo when GOOGLE_WALLET_LOGO_URL is a valid HTTPS URL and omits it for non-HTTPS URLs', async () => {
    process.env.GOOGLE_WALLET_LOGO_URL = 'https://cdn.example.com/careid-logo.png';
    const resWithLogo = await service.createSaveLink('user-1', {});
    const jwtWithLogo = resWithLogo.saveUrl.replace('https://pay.google.com/gp/v/save/', '');
    const payloadWithLogo = JSON.parse(
      Buffer.from(jwtWithLogo.split('.')[1], 'base64url').toString('utf8'),
    );
    const objWithLogo = payloadWithLogo.payload.genericObjects[0];
    expect(objWithLogo.logo).toEqual({
      sourceUri: { uri: 'https://cdn.example.com/careid-logo.png' },
      contentDescription: {
        defaultValue: { language: 'en-US', value: 'CareID Logo' },
      },
    });
    expect(objWithLogo.hexBackgroundColor).toBe('#5B14B8');

    process.env.GOOGLE_WALLET_LOGO_URL = 'http://cdn.example.com/careid-logo.png';
    const resHttpLogo = await service.createSaveLink('user-1', {});
    const jwtHttpLogo = resHttpLogo.saveUrl.replace('https://pay.google.com/gp/v/save/', '');
    const payloadHttpLogo = JSON.parse(
      Buffer.from(jwtHttpLogo.split('.')[1], 'base64url').toString('utf8'),
    );
    expect(payloadHttpLogo.payload.genericObjects[0].logo).toBeUndefined();
  });

  it('normalizes GOOGLE_WALLET_ENVIRONMENT safely without changing classId or objectId', async () => {
    process.env.GOOGLE_WALLET_ENVIRONMENT = 'Production';
    const resProd = await service.createSaveLink('user-1', {});
    expect(resProd.environment).toBe('PRODUCTION');
    expect(resProd.classId).toBe('3388000000023253229.careid_health_id_test_v1');
    expect(resProd.objectId).toBe('3388000000023253229.careid_self_pat-prof-1');

    process.env.GOOGLE_WALLET_ENVIRONMENT = 'invalid-value';
    const resInvalid = await service.createSaveLink('user-1', {});
    expect(resInvalid.environment).toBe('TEST');
    expect(resInvalid.classId).toBe('3388000000023253229.careid_health_id_test_v1');
  });

  it('generates shared classId and distinct FAMILY_MEMBER objectId with dependent name for owned active member', async () => {
    mockPrisma.familyMember.findUnique.mockResolvedValue({
      id: 'fm-active-1',
      patientProfileId: 'pat-prof-1',
      fullName: 'Riya Sharma',
      relationship: 'DAUGHTER',
      status: 'ACTIVE',
      archivedAt: null,
    });

    const res = await service.createSaveLink('user-1', {
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: 'fm-active-1',
    });

    expect(res.subjectType).toBe('FAMILY_MEMBER');
    expect(res.classId).toBe('3388000000023253229.careid_health_id_test_v1');
    expect(res.objectId).toBe('3388000000023253229.careid_fm_fm-active-1');

    const jwt = res.saveUrl.replace('https://pay.google.com/gp/v/save/', '');
    const payloadJson = JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url').toString('utf8'));
    const obj = payloadJson.payload.genericObjects[0];
    expect(obj.cardTitle.defaultValue.value).toBe('CareID Digital Health ID');
    expect(obj.header.defaultValue.value).toBe('Riya Sharma');
    expect(obj.subheader.defaultValue.value).toContain('CID-10001-FM-');
    expect(obj.subheader.defaultValue.value).not.toContain('TEST MODE');
    expect(obj.hexBackgroundColor).toBe('#5B14B8');
    expect(obj.textModulesData).toEqual([
      { id: 'subject_scope', header: 'SCOPE', body: 'FAMILY_MEMBER (DAUGHTER)' },
    ]);
    expect(obj.barcode).toEqual({
      type: 'QR_CODE',
      value: obj.subheader.defaultValue.value,
    });
  });

  it('rejects foreign familyMemberId with ForbiddenException and inactive with BadRequestException', async () => {
    mockPrisma.familyMember.findUnique.mockResolvedValue({
      id: 'fm-foreign-1',
      patientProfileId: 'other-patient-profile',
      fullName: 'Other Child',
      relationship: 'SON',
      status: 'ACTIVE',
      archivedAt: null,
    });

    await expect(
      service.createSaveLink('user-1', { familyMemberId: 'fm-foreign-1' }),
    ).rejects.toThrow(ForbiddenException);

    mockPrisma.familyMember.findUnique.mockResolvedValue({
      id: 'fm-inactive-1',
      patientProfileId: 'pat-prof-1',
      fullName: 'Inactive Member',
      relationship: 'OTHER',
      status: 'INACTIVE',
      archivedAt: null,
    });

    await expect(
      service.createSaveLink('user-1', { familyMemberId: 'fm-inactive-1' }),
    ).rejects.toThrow(BadRequestException);
  });

  it('rejects archived or missing familyMemberId with NotFoundException', async () => {
    mockPrisma.familyMember.findUnique.mockResolvedValue({
      id: 'fm-archived-1',
      patientProfileId: 'pat-prof-1',
      fullName: 'Archived Member',
      relationship: 'SON',
      status: 'ARCHIVED',
      archivedAt: new Date(),
    });

    await expect(
      service.createSaveLink('user-1', { familyMemberId: 'fm-archived-1' }),
    ).rejects.toThrow(NotFoundException);

    mockPrisma.familyMember.findUnique.mockResolvedValue(null);
    await expect(
      service.createSaveLink('user-1', { familyMemberId: 'fm-missing' }),
    ).rejects.toThrow(NotFoundException);
  });

  it('rejects inconsistent recipientType and familyMemberId including FAMILY_MEMBER with SELF sentinel', async () => {
    await expect(
      service.createSaveLink('user-1', { recipientType: 'FAMILY_MEMBER' }),
    ).rejects.toThrow(BadRequestException);

    await expect(
      service.createSaveLink('user-1', { recipientType: 'FAMILY_MEMBER', familyMemberId: 'SELF' }),
    ).rejects.toThrow(BadRequestException);

    await expect(
      service.createSaveLink('user-1', { recipientType: 'SELF', familyMemberId: 'fm-1' }),
    ).rejects.toThrow(BadRequestException);
  });

  it('syncs genericClass and existing genericObject via PATCH when already present in Google Wallet API', async () => {
    process.env.GOOGLE_WALLET_VERIFY_IN_TEST = 'true';
    const fetchMock = jest.fn(async (url: string, init?: any) => {
      if (url.includes('oauth2.googleapis.com/token')) {
        return { ok: true, status: 200, json: async () => ({ access_token: 'fake-access-token' }) } as any;
      }
      if (url.includes('/genericClass/') && init?.method === 'GET') {
        return { ok: true, status: 200 } as any;
      }
      if (url.includes('/genericObject/') && init?.method === 'GET') {
        return { ok: true, status: 200 } as any;
      }
      if (url.includes('/genericObject/') && init?.method === 'PATCH') {
        return { ok: true, status: 200 } as any;
      }
      return { ok: false, status: 500 } as any;
    });
    global.fetch = fetchMock as any;

    const res = await service.createSaveLink('user-1', {});
    expect(res.walletApiVerified).toBe(true);
    expect(fetchMock).toHaveBeenCalledWith(
      expect.stringContaining('/genericObject/3388000000023253229.careid_self_pat-prof-1'),
      expect.objectContaining({ method: 'PATCH' }),
    );
  });

  it('handles 409 Conflict race cleanly during genericClass and genericObject creation', async () => {
    process.env.GOOGLE_WALLET_VERIFY_IN_TEST = 'true';
    const fetchMock = jest.fn(async (url: string, init?: any) => {
      if (url.includes('oauth2.googleapis.com/token')) {
        return { ok: true, status: 200, json: async () => ({ access_token: 'fake-access-token' }) } as any;
      }
      if (url.includes('/genericClass/') && init?.method === 'GET') {
        return { ok: false, status: 404 } as any;
      }
      if (url.endsWith('/genericClass') && init?.method === 'POST') {
        return { ok: false, status: 409 } as any;
      }
      if (url.includes('/genericObject/') && init?.method === 'GET') {
        return { ok: false, status: 404 } as any;
      }
      if (url.endsWith('/genericObject') && init?.method === 'POST') {
        return { ok: false, status: 409 } as any;
      }
      return { ok: false, status: 500 } as any;
    });
    global.fetch = fetchMock as any;

    const res = await service.createSaveLink('user-1', {});
    expect(res.walletApiVerified).toBe(true);
  });

  it('enforces @Roles(PATIENT) and RolesGuard on GoogleWalletController and supports req.user.sub', async () => {
    const roles = Reflect.getMetadata('roles', GoogleWalletController.prototype.createSaveLink);
    expect(roles).toEqual(['PATIENT']);

    const mockService = { createSaveLink: jest.fn().mockResolvedValue({ success: true }) };
    const controller = new GoogleWalletController(mockService as any);
    await controller.createSaveLink({ user: { sub: 'sub-user-1' } }, {});
    expect(mockService.createSaveLink).toHaveBeenCalledWith('sub-user-1', {});
  });

  describe('createAppointmentPassSaveLink', () => {
    const baseAppointment = {
      id: '11111111-1111-4111-8111-111111111111',
      appointmentNumber: 'APT-2026-0009',
      patientProfileId: 'pat-prof-1',
      recipientType: 'SELF',
      familyMemberId: null,
      petId: null,
      appointmentDate: new Date('2026-12-29T00:00:00.000Z'),
      startTime: '15:00',
      endTime: '16:00',
      status: 'CONFIRMED',
      patientProfile: {
        id: 'pat-prof-1',
        firstName: 'Aarav',
        lastName: 'Sharma',
        patientNumber: 'CID-10001',
      },
      familyMember: null,
      pet: null,
      doctorProfile: { fullName: 'Dr. Victor Van Doom' },
      facility: { name: 'CareID Central Clinic' },
    };

    it('generates signed appointment pass for SELF with deterministic objectId and kiosk QR payload', async () => {
      process.env.PUBLIC_API_URL = 'https://careapi.vnvision.in/api/v1';
      mockPrisma.appointment.findFirst.mockResolvedValue(baseAppointment);

      const res = await service.createAppointmentPassSaveLink('user-1', {
        appointmentId: baseAppointment.id,
      });

      expect(res.success).toBe(true);
      expect(res.subjectType).toBe('SELF');
      expect(res.classId).toBe('3388000000023253229.careid_appointment_pass_v1');
      expect(res.objectId).toBe(`3388000000023253229.careid_appt_${baseAppointment.id}`);
      expect(res.saveUrl.startsWith('https://pay.google.com/gp/v/save/')).toBe(true);

      const jwt = res.saveUrl.replace('https://pay.google.com/gp/v/save/', '');
      const payloadJson = JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url').toString('utf8'));
      const obj = payloadJson.payload.genericObjects[0];
      expect(obj.cardTitle.defaultValue.value).toBe('CareID Kiosk Pass');
      expect(obj.header.defaultValue.value).toBe('Aarav Sharma');
      expect(obj.subheader.defaultValue.value).toBe('CareID Central Clinic');
      expect(obj.barcode.type).toBe('QR_CODE');
      expect(obj.barcode.value).toContain(
        `https://careapi.vnvision.in/api/v1/qr/public/appointment/appt_v1_${baseAppointment.id}_`,
      );
      expect(JSON.stringify(obj)).not.toContain('diagnosis');
      expect(JSON.stringify(obj)).not.toContain('prescription');
      expect(JSON.stringify(obj)).not.toContain('private_key');
    });

    it('uses FAMILY_MEMBER identity strictly and never substitutes booking account holder name', async () => {
      mockPrisma.appointment.findFirst.mockResolvedValue({
        ...baseAppointment,
        recipientType: 'FAMILY_MEMBER',
        familyMemberId: 'fm-99',
        familyMember: { id: 'fm-99', fullName: 'Riya Sharma', relationship: 'DAUGHTER' },
      });

      const res = await service.createAppointmentPassSaveLink('user-1', {
        appointmentId: baseAppointment.id,
      });

      expect(res.subjectType).toBe('FAMILY_MEMBER');
      const jwt = res.saveUrl.replace('https://pay.google.com/gp/v/save/', '');
      const payloadJson = JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url').toString('utf8'));
      const obj = payloadJson.payload.genericObjects[0];
      expect(obj.header.defaultValue.value).toBe('Riya Sharma');
      expect(JSON.stringify(obj)).not.toContain('Aarav Sharma');
      expect(JSON.stringify(obj)).not.toContain('CID-10001');
    });

    it('uses safe Family Member fallback when familyMember record has no fullName (never account holder)', async () => {
      mockPrisma.appointment.findFirst.mockResolvedValue({
        ...baseAppointment,
        recipientType: 'FAMILY_MEMBER',
        familyMemberId: 'fm-missing-name',
        familyMember: null,
      });

      const res = await service.createAppointmentPassSaveLink('user-1', {
        appointmentId: baseAppointment.id,
      });

      expect(res.subjectType).toBe('FAMILY_MEMBER');
      const jwt = res.saveUrl.replace('https://pay.google.com/gp/v/save/', '');
      const payloadJson = JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url').toString('utf8'));
      expect(payloadJson.payload.genericObjects[0].header.defaultValue.value).toBe('Family Member');
      expect(JSON.stringify(payloadJson)).not.toContain('Aarav Sharma');
    });

    it('rejects cross-account appointment with ForbiddenException', async () => {
      mockPrisma.appointment.findFirst.mockResolvedValue({
        ...baseAppointment,
        patientProfileId: 'other-patient-profile',
      });

      await expect(
        service.createAppointmentPassSaveLink('user-1', { appointmentId: baseAppointment.id }),
      ).rejects.toThrow(ForbiddenException);
    });

    it('rejects CANCELLED and NO_SHOW appointments with BadRequestException', async () => {
      mockPrisma.appointment.findFirst.mockResolvedValue({
        ...baseAppointment,
        status: 'CANCELLED',
      });
      await expect(
        service.createAppointmentPassSaveLink('user-1', { appointmentId: baseAppointment.id }),
      ).rejects.toThrow(BadRequestException);

      mockPrisma.appointment.findFirst.mockResolvedValue({
        ...baseAppointment,
        status: 'NO_SHOW',
      });
      await expect(
        service.createAppointmentPassSaveLink('user-1', { appointmentId: baseAppointment.id }),
      ).rejects.toThrow(BadRequestException);
    });

    it('rejects missing/deleted appointment with NotFoundException and missing credentials with ServiceUnavailableException', async () => {
      mockPrisma.appointment.findFirst.mockResolvedValue(null);
      await expect(
        service.createAppointmentPassSaveLink('user-1', { appointmentId: baseAppointment.id }),
      ).rejects.toThrow(NotFoundException);

      mockPrisma.appointment.findFirst.mockResolvedValue(baseAppointment);
      mockExistsSync.mockReturnValue(false);
      await expect(
        service.createAppointmentPassSaveLink('user-1', { appointmentId: baseAppointment.id }),
      ).rejects.toThrow(ServiceUnavailableException);
    });

    it('enforces @Roles(PATIENT) on createAppointmentPassSaveLink controller endpoint', async () => {
      const roles = Reflect.getMetadata(
        'roles',
        GoogleWalletController.prototype.createAppointmentPassSaveLink,
      );
      expect(roles).toEqual(['PATIENT']);

      const mockService = {
        createAppointmentPassSaveLink: jest.fn().mockResolvedValue({ success: true }),
      };
      const controller = new GoogleWalletController(mockService as any);
      await controller.createAppointmentPassSaveLink(
        { user: { sub: 'sub-user-1' } },
        { appointmentId: baseAppointment.id },
      );
      expect(mockService.createAppointmentPassSaveLink).toHaveBeenCalledWith('sub-user-1', {
        appointmentId: baseAppointment.id,
      });
    });
  });
});
