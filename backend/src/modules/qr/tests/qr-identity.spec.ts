import { Test, TestingModule } from '@nestjs/testing';
import { INestApplication, RequestMethod, ValidationPipe, VersioningType } from '@nestjs/common';
import { JwtModule, JwtService } from '@nestjs/jwt';
import { PassportModule } from '@nestjs/passport';
import { ConfigService } from '@nestjs/config';
import { Logger, LoggerModule as PinoLoggerModule } from 'nestjs-pino';
import { Writable } from 'stream';
import * as fs from 'fs';
import * as path from 'path';
import * as crypto from 'crypto';

import { QrController } from '../presentation/controllers/qr.controller';
import { QrPublicController } from '../presentation/controllers/qr-public.controller';
import { QrPublicWebController } from '../presentation/controllers/qr-public-web.controller';
import { QrService } from '../application/use-cases/qr.service';
import { QrIdentityService } from '../application/use-cases/qr-identity.service';
import { QrPublicRateLimiterService } from '../infrastructure/security/qr-public-rate-limiter.service';
import {
  APPOINTMENT_QR_PREFIX,
  CANONICAL_QR_PREFIX,
  DEPENDENT_QR_PREFIX,
  resolveQrRuntimeConfig,
} from '../infrastructure/security/qr-crypto.util';
import { DatabaseService } from '@database/database.service';
import { JwtStrategy } from '@modules/auth/infrastructure/validators/jwt.strategy';
import { RolesGuard } from '@modules/auth/infrastructure/guards/roles.guard';
import { ResponseTransformInterceptor } from '@common/interceptors/response-transform.interceptor';
import { GlobalExceptionFilter } from '@common/filters/global-exception.filter';
import { ClinicalSubjectScopeService } from '@common/services/clinical-subject-scope.service';
import { redactSensitiveUrl } from '@common/utils/log-redaction.util';
import {
  QrDeploymentMode,
  validateEnvironment,
  validateQrPublicBaseUrl,
} from '@config/env.validation';

describe('M1 CareID QR Identity Sharing — Backend Acceptance Tests (1–15)', () => {
  jest.setTimeout(30000);

  const JWT_SECRET = 'test_jwt_secret_key_for_careid_qr_identity_tests_32chars';
  const TEST_PEPPER = 'test_qr_pepper_at_least_32_characters_long_123456';
  const TEST_ENC_KEY = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

  const USER_A = '11111111-1111-1111-1111-111111111111';
  const PROFILE_A = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
  const FM_A1 = '11111111-aaaa-4111-8111-111111111101';
  const FM_A2 = '11111111-aaaa-4111-8111-111111111102';
  const FM_A_INACTIVE = '11111111-aaaa-4111-8111-111111111103';
  const FM_A_ARCHIVED = '11111111-aaaa-4111-8111-111111111104';
  const USER_B = '22222222-2222-2222-2222-222222222222';
  const PROFILE_B = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';
  const FM_B1 = '22222222-bbbb-4222-8222-222222222201';
  const DOCTOR_USER = '33333333-3333-3333-3333-333333333333';
  const DOCTOR_PROFILE = 'dddddddd-dddd-dddd-dddd-dddddddddddd';
  const FACILITY_ACTIVE = 'ffffffff-ffff-ffff-ffff-ffffffffffff';
  const VET_USER = '44444444-4444-4444-4444-444444444444';
  const UNVERIFIED_DOCTOR_USER = '55555555-5555-5555-5555-555555555555';
  const NO_FACILITY_DOCTOR_USER = '66666666-6666-6666-6666-666666666666';
  const ADMIN_USER = '99999999-9999-9999-9999-999999999999';

  let app: INestApplication;
  let apiUrl: string;
  let rootUrl: string;
  let jwtService: JwtService;
  let rateLimiter: QrPublicRateLimiterService;
  let tokenA: string;
  let tokenB: string;
  let doctorToken: string;
  let vetToken: string;
  let unverifiedDoctorToken: string;
  let noFacilityDoctorToken: string;
  let adminToken: string;

  let runtimeMode: 'LOCAL' | 'LIVE' = 'LOCAL';
  let runtimeBaseUrl = 'http://192.168.10.110:3001';

  const capturedLogLines: string[] = [];
  let profilesStore: Record<string, any>;
  let familyMembersStore: Record<string, any>;
  let usersStore: Record<string, any>;
  let doctorsStore: Record<string, any>;
  let consentsStore: any[];
  let fmConsentsStore: any[];
  let referralsStore: any[];
  let shareGrantsStore: any[];
  let appointmentsStore: any[];
  let qrCodesStore: any[];
  let qrHistoryStore: any[];
  let qrScanLogsStore: any[];
  let qrAuditLogsStore: any[];
  let tempPhotoPath: string | null = null;

  function resetInMemoryStores() {
    usersStore = {
      [USER_A]: { id: USER_A, status: 'ACTIVE' },
      [USER_B]: { id: USER_B, status: 'ACTIVE' },
      [DOCTOR_USER]: { id: DOCTOR_USER, status: 'ACTIVE' },
      [VET_USER]: { id: VET_USER, status: 'ACTIVE' },
      [UNVERIFIED_DOCTOR_USER]: { id: UNVERIFIED_DOCTOR_USER, status: 'ACTIVE' },
      [NO_FACILITY_DOCTOR_USER]: { id: NO_FACILITY_DOCTOR_USER, status: 'ACTIVE' },
      [ADMIN_USER]: { id: ADMIN_USER, status: 'ACTIVE' },
    };

    doctorsStore = {
      [DOCTOR_USER]: {
        id: DOCTOR_PROFILE,
        userId: DOCTOR_USER,
        fullName: 'Vikram Rao',
        verificationStatus: 'VERIFIED',
        clinicalPracticeType: 'HUMAN_HEALTHCARE',
        primarySpecialization: 'General Medicine',
        secondarySpecializations: [],
        subSpecializations: [],
        department: 'Medicine',
        isDeleted: false,
        facilities: [
          {
            facilityId: FACILITY_ACTIVE,
            isActive: true,
            facility: { id: FACILITY_ACTIVE, isDeleted: false, verificationStatus: 'VERIFIED' },
          },
        ],
      },
      [VET_USER]: {
        id: 'dddddddd-0000-0000-0000-000000000002',
        userId: VET_USER,
        fullName: 'Vet Practitioner',
        verificationStatus: 'VERIFIED',
        clinicalPracticeType: 'VETERINARY_MEDICINE',
        primarySpecialization: 'Veterinary Surgery',
        secondarySpecializations: [],
        subSpecializations: [],
        department: 'Veterinary',
        isDeleted: false,
        facilities: [
          {
            facilityId: FACILITY_ACTIVE,
            isActive: true,
            facility: { id: FACILITY_ACTIVE, isDeleted: false, verificationStatus: 'VERIFIED' },
          },
        ],
      },
      [UNVERIFIED_DOCTOR_USER]: {
        id: 'dddddddd-0000-0000-0000-000000000003',
        userId: UNVERIFIED_DOCTOR_USER,
        fullName: 'Pending Doctor',
        verificationStatus: 'PENDING',
        clinicalPracticeType: 'HUMAN_HEALTHCARE',
        primarySpecialization: 'Cardiology',
        secondarySpecializations: [],
        subSpecializations: [],
        department: 'Cardiology',
        isDeleted: false,
        facilities: [
          {
            facilityId: FACILITY_ACTIVE,
            isActive: true,
            facility: { id: FACILITY_ACTIVE, isDeleted: false, verificationStatus: 'VERIFIED' },
          },
        ],
      },
      [NO_FACILITY_DOCTOR_USER]: {
        id: 'dddddddd-0000-0000-0000-000000000004',
        userId: NO_FACILITY_DOCTOR_USER,
        fullName: 'No Facility Doctor',
        verificationStatus: 'VERIFIED',
        clinicalPracticeType: 'HUMAN_HEALTHCARE',
        primarySpecialization: 'Cardiology',
        secondarySpecializations: [],
        subSpecializations: [],
        department: 'Cardiology',
        isDeleted: false,
        facilities: [],
      },
    };

    consentsStore = [];
    fmConsentsStore = [];
    referralsStore = [];
    shareGrantsStore = [];
    appointmentsStore = [];

    familyMembersStore = {
      [FM_A1]: {
        id: FM_A1,
        patientProfileId: PROFILE_A,
        fullName: 'Riya Sharma',
        relationship: 'Daughter',
        relationshipType: 'CHILD',
        phone: '+16505550004',
        status: 'ACTIVE',
        archivedAt: null,
      },
      [FM_A2]: {
        id: FM_A2,
        patientProfileId: PROFILE_A,
        fullName: 'Kabir Sharma',
        relationship: 'Son',
        relationshipType: 'CHILD',
        phone: '+16505550004',
        status: 'ACTIVE',
        archivedAt: null,
      },
      [FM_A_INACTIVE]: {
        id: FM_A_INACTIVE,
        patientProfileId: PROFILE_A,
        fullName: 'Inactive Dependent',
        relationship: 'Other',
        relationshipType: 'OTHER',
        phone: '+16505550004',
        status: 'INACTIVE',
        archivedAt: null,
      },
      [FM_A_ARCHIVED]: {
        id: FM_A_ARCHIVED,
        patientProfileId: PROFILE_A,
        fullName: 'Archived Dependent',
        relationship: 'Other',
        relationshipType: 'OTHER',
        phone: '+16505550004',
        status: 'ARCHIVED',
        archivedAt: new Date('2026-11-01T00:00:00.000Z'),
      },
      [FM_B1]: {
        id: FM_B1,
        patientProfileId: PROFILE_B,
        fullName: 'Ananya Rao',
        relationship: 'Mother',
        relationshipType: 'PARENT',
        phone: '+16505550099',
        status: 'ACTIVE',
        archivedAt: null,
      },
    };

    profilesStore = {
      [PROFILE_A]: {
        id: PROFILE_A,
        userId: USER_A,
        patientNumber: 'CID-10001',
        firstName: 'Aarav',
        lastName: 'Sharma',
        dateOfBirth: new Date('1994-05-14T00:00:00.000Z'),
        gender: 'MALE',
        bloodGroup: 'O+',
        address: '12 MG Road, Bengaluru',
        currentAddressLine1: '12 MG Road',
        currentAddressLine2: null,
        currentCity: 'Bengaluru',
        currentDistrict: null,
        currentState: 'KA',
        currentPostalCode: '560001',
        currentCountry: 'India',
        photoUrl: null,
        photoKey: null,
        qrSharingEnabled: false,
        qrSharedFields: null,
        qrPreferencesUpdatedAt: null,
        user: {
          phone: '+16505550004',
          email: 'aarav.sharma@example.test',
          status: 'ACTIVE',
        },
        // Sensitive clinical data that must NEVER leak
        medicalReports: [{ id: 'rep-1', title: 'Confidential Report' }],
        prescriptions: [{ id: 'rx-1', drug: 'SecretMed' }],
        insurancePolicy: { policyNumber: 'POL-SECRET-99' },
      },
      [PROFILE_B]: {
        id: PROFILE_B,
        userId: USER_B,
        patientNumber: 'CID-20002',
        firstName: 'Meera',
        lastName: null,
        dateOfBirth: null,
        gender: null,
        bloodGroup: null,
        address: null,
        currentAddressLine1: null,
        currentAddressLine2: null,
        currentCity: null,
        currentDistrict: null,
        currentState: null,
        currentPostalCode: null,
        currentCountry: null,
        photoUrl: null,
        photoKey: null,
        qrSharingEnabled: true,
        qrSharedFields: {
          fullName: true,
          careIdNumber: true,
          dateOfBirth: true,
          bloodGroup: true,
          gender: false,
          profilePhoto: false,
          mobileNumber: false,
          emailAddress: true,
          residentialAddress: true,
        },
        qrPreferencesUpdatedAt: new Date(),
        user: {
          phone: null,
          email: null,
          status: 'ACTIVE',
        },
      },
    };
    qrCodesStore = [];
    qrHistoryStore = [];
    qrScanLogsStore = [];
    qrAuditLogsStore = [];
  }

  function createInMemoryRepo() {
    const repo: any = {
      runInTransaction: jest.fn(async (fn: any) => fn(repo)),
      findProfileByUserId: jest.fn(async (uid: string) => {
        const p = Object.values(profilesStore).find((item) => item.userId === uid);
        return p ? { id: p.id } : null;
      }),
      findPatientIdentityProfileByUserId: jest.fn(async (uid: string) => {
        return Object.values(profilesStore).find((item) => item.userId === uid) || null;
      }),
      findPatientIdentityProfileById: jest.fn(async (pid: string) => {
        return profilesStore[pid] || null;
      }),
      findFamilyMemberForGuardian: jest.fn(async (fmId: string) => {
        const fm = familyMembersStore[fmId];
        if (!fm) return null;
        return {
          ...fm,
          patientProfile: profilesStore[fm.patientProfileId] || null,
        };
      }),
      updatePatientQrPreferences: jest.fn(async (pid: string, data: any) => {
        const p = profilesStore[pid];
        p.qrSharingEnabled = data.qrSharingEnabled;
        p.qrSharedFields = data.qrSharedFields;
        p.qrPreferencesUpdatedAt = data.qrPreferencesUpdatedAt;
        return p;
      }),
      createQr: jest.fn(async (data: any) => {
        const now = new Date();
        const created = {
          id: crypto.randomUUID(),
          entityId: data.entityId,
          entityType: data.entityType,
          ownerId: data.ownerId,
          familyMemberId: data.familyMemberId ?? null,
          token: data.token,
          tokenHash: data.tokenHash ?? null,
          encryptedToken: data.encryptedToken ?? null,
          tokenPreview: data.tokenPreview ?? null,
          environment: data.environment ?? 'LOCAL',
          signature: data.signature,
          status: data.status || 'ACTIVE',
          version: data.version || 1,
          nonce: data.nonce,
          checksum: data.checksum || null,
          issuedAt: now,
          expiresAt: new Date(data.expiresAt),
          rotatedAt: null,
          revokedAt: null,
          revocationReason: null,
          isDeleted: false,
          deletedAt: null,
          createdAt: now,
          updatedAt: now,
        };
        qrCodesStore.push(created);
        const isIdentity =
          data.skipHistoryToken === true ||
          data.entityType === 'PATIENT_IDENTITY' ||
          data.entityType === 'DEPENDENT_IDENTITY';
        await repo.createHistory({
          qrCodeId: created.id,
          action: 'GENERATED',
          newToken: isIdentity ? data.tokenPreview || undefined : data.token,
          newStatus: 'ACTIVE',
          reason: data.historyReason || 'Initial generation',
          performedBy: data.performedBy || data.ownerId,
        });
        return created;
      }),
      findQrById: jest.fn(async (id: string, includeDeleted = false) => {
        return qrCodesStore.find((q) => q.id === id && (includeDeleted || !q.isDeleted)) || null;
      }),
      findQrByToken: jest.fn(async (token: string) => {
        return qrCodesStore.find((q) => q.token === token) || null;
      }),
      findQrByTokenHash: jest.fn(async (tokenHash: string) => {
        return qrCodesStore.find((q) => q.tokenHash === tokenHash) || null;
      }),
      findQrByEntity: jest.fn(async (entityId: string, entityType: string) => {
        return (
          qrCodesStore
            .filter((q) => q.entityId === entityId && q.entityType === entityType && !q.isDeleted)
            .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime())[0] || null
        );
      }),
      findQrsByOwner: jest.fn(async (ownerId: string, entityType?: string) => {
        return qrCodesStore
          .filter((q) => q.ownerId === ownerId && !q.isDeleted && (!entityType || q.entityType === entityType))
          .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime());
      }),
      findActiveIdentityQr: jest.fn(async (ownerId: string, environment: string) => {
        return (
          qrCodesStore
            .filter(
              (q) =>
                q.ownerId === ownerId &&
                q.entityType === 'PATIENT_IDENTITY' &&
                q.environment === environment &&
                q.status === 'ACTIVE' &&
                !q.isDeleted,
            )
            .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime())[0] || null
        );
      }),
      findLatestIdentityQr: jest.fn(async (ownerId: string, environment: string) => {
        return (
          qrCodesStore
            .filter(
              (q) =>
                q.ownerId === ownerId &&
                q.entityType === 'PATIENT_IDENTITY' &&
                q.environment === environment &&
                !q.isDeleted,
            )
            .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime())[0] || null
        );
      }),
      findActiveDependentQr: jest.fn(
        async (ownerId: string, familyMemberId: string, environment: string) => {
          return (
            qrCodesStore
              .filter(
                (q) =>
                  q.ownerId === ownerId &&
                  q.familyMemberId === familyMemberId &&
                  q.entityType === 'DEPENDENT_IDENTITY' &&
                  q.environment === environment &&
                  q.status === 'ACTIVE' &&
                  !q.isDeleted,
              )
              .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime())[0] || null
          );
        },
      ),
      findLatestDependentQr: jest.fn(
        async (ownerId: string, familyMemberId: string, environment: string) => {
          return (
            qrCodesStore
              .filter(
                (q) =>
                  q.ownerId === ownerId &&
                  q.familyMemberId === familyMemberId &&
                  q.entityType === 'DEPENDENT_IDENTITY' &&
                  q.environment === environment &&
                  !q.isDeleted,
              )
              .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime())[0] || null
          );
        },
      ),
      findQrsByDependent: jest.fn(
        async (ownerId: string, familyMemberId: string, entityType = 'DEPENDENT_IDENTITY') => {
          return qrCodesStore
            .filter(
              (q) =>
                q.ownerId === ownerId &&
                q.familyMemberId === familyMemberId &&
                q.entityType === entityType &&
                !q.isDeleted,
            )
            .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime());
        },
      ),
      updateQr: jest.fn(async (id: string, data: any) => {
        const q = qrCodesStore.find((item) => item.id === id);
        if (!q) throw new Error('Not found');
        Object.keys(data).forEach((k) => {
          if (data[k] !== undefined) q[k] = data[k];
        });
        q.updatedAt = new Date();
        return q;
      }),
      softDeleteQr: jest.fn(async (id: string) => {
        const q = qrCodesStore.find((item) => item.id === id);
        if (q) {
          q.isDeleted = true;
          q.deletedAt = new Date();
        }
      }),
      searchQrs: jest.fn(async () => qrCodesStore.filter((q) => !q.isDeleted)),
      createHistory: jest.fn(async (data: any) => {
        const h = { id: crypto.randomUUID(), ...data, createdAt: new Date() };
        qrHistoryStore.push(h);
        return h;
      }),
      findHistoryByQrId: jest.fn(async (qrCodeId: string) => {
        return qrHistoryStore.filter((h) => h.qrCodeId === qrCodeId);
      }),
      createScanLog: jest.fn(async (data: any) => {
        const log = { id: crypto.randomUUID(), ...data, scannedAt: new Date() };
        qrScanLogsStore.push(log);
        return log;
      }),
      findScanLogsByQrId: jest.fn(async (qrCodeId: string) => {
        return qrScanLogsStore.filter((l) => l.qrCodeId === qrCodeId);
      }),
      findScanLogsByVerifier: jest.fn(async (verifierUserId: string) => qrScanLogsStore.filter(l => l.verifierUserId === verifierUserId).sort((a,b) => b.scannedAt.getTime() - a.scannedAt.getTime())),
      findIdentityScanHistory: jest.fn(async (patientProfileId: string, limit = 100) => {
        const matched = qrScanLogsStore
          .filter((l) => l.entityId === patientProfileId && l.entityType === 'PATIENT_IDENTITY')
          .sort((a, b) => b.scannedAt.getTime() - a.scannedAt.getTime())
          .map((l) => {
            const qr = qrCodesStore.find((q) => q.id === l.qrCodeId);
            return {
              ...l,
              qrCode: qr ? { status: qr.status, tokenPreview: qr.tokenPreview } : null,
            };
          });
        return { items: matched.slice(0, limit), total: matched.length };
      }),
      createAuditLog: jest.fn(async (data: any) => {
        const a = { id: crypto.randomUUID(), ...data, createdAt: new Date() };
        qrAuditLogsStore.push(a);
        return a;
      }),
      getAnalytics: jest.fn(async () => ({
        totalQrs: qrCodesStore.length,
        activeQrs: qrCodesStore.filter((q) => q.status === 'ACTIVE').length,
        revokedQrs: qrCodesStore.filter((q) => q.status === 'REVOKED').length,
        totalScans: qrScanLogsStore.length,
        successfulScans: qrScanLogsStore.filter((s) => s.validationResult === 'VALID').length,
        failedScans: qrScanLogsStore.filter((s) => s.validationResult !== 'VALID').length,
        scansByEntity: {},
      })),
    };
    return repo;
  }

  beforeAll(async () => {
    resetInMemoryStores();
    const mockRepo = createInMemoryRepo();

    const logCaptureStream = new Writable({
      write(chunk, _encoding, callback) {
        capturedLogLines.push(chunk.toString());
        callback();
      },
    });

    jwtService = new JwtService({ secret: JWT_SECRET });
    tokenA = jwtService.sign({ sub: USER_A, roles: ['PATIENT'] });
    tokenB = jwtService.sign({ sub: USER_B, roles: ['PATIENT'] });
    doctorToken = jwtService.sign({ sub: DOCTOR_USER, roles: ['DOCTOR'] });
    vetToken = jwtService.sign({ sub: VET_USER, roles: ['DOCTOR'] });
    unverifiedDoctorToken = jwtService.sign({ sub: UNVERIFIED_DOCTOR_USER, roles: ['DOCTOR'] });
    noFacilityDoctorToken = jwtService.sign({ sub: NO_FACILITY_DOCTOR_USER, roles: ['DOCTOR'] });
    adminToken = jwtService.sign({ sub: ADMIN_USER, roles: ['ADMIN'] });

    const mockDb: any = {
      user: {
        findUnique: jest.fn(async ({ where }: any) => usersStore[where?.id] || null),
      },
      doctorProfile: {
        findUnique: jest.fn(async ({ where }: any) => doctorsStore[where?.userId] || null),
      },
      patientProfile: {
        findUnique: jest.fn(async ({ where }: any) => {
          if (where?.id) return profilesStore[where.id] || null;
          if (where?.userId) {
            return Object.values(profilesStore).find((p) => p.userId === where.userId) || null;
          }
          return null;
        }),
      },
      familyMember: {
        findMany: jest.fn(async ({ where }: any = {}) => {
          const pid = where?.patientProfileId;
          return Object.values(familyMembersStore).filter((fm) => !pid || fm.patientProfileId === pid);
        }),
        findUnique: jest.fn(async ({ where }: any) => familyMembersStore[where?.id] || null),
      },
      consentRecord: {
        findFirst: jest.fn(async ({ where }: any) => {
          return (
            fmConsentsStore.find(
              (c) =>
                c.patientProfileId === where?.patientProfileId &&
                c.familyMemberId === where?.familyMemberId &&
                c.isActive &&
                !c.revokedAt &&
                (!c.expiresAt || new Date(c.expiresAt) >= new Date()),
            ) || null
          );
        }),
      },
      securityConsentRecord: {
        findFirst: jest.fn(async ({ where }: any) => {
          const patientIds: string[] = where?.patientId?.in || [];
          const andClauses: any[] = Array.isArray(where?.AND) ? where.AND : [];
          let targetFmId: string | null = null;
          for (const clause of andClauses) {
            if (Array.isArray(clause?.OR)) {
              for (const opt of clause.OR) {
                if (typeof opt?.purpose === 'string' && opt.purpose.startsWith('FAMILY_MEMBER_SHARE:')) {
                  targetFmId = opt.purpose.slice('FAMILY_MEMBER_SHARE:'.length);
                }
              }
            }
          }
          const patientFmIds = Object.values(familyMembersStore)
            .filter((fm) => patientIds.includes(fm.patientProfileId))
            .map((fm) => fm.id);

          return (
            consentsStore.find((c) => {
              if (!patientIds.includes(c.patientId) || c.isDeleted || c.status !== 'GRANTED' || c.withdrawnAt) {
                return false;
              }
              if (c.expiresAt && new Date(c.expiresAt) < new Date()) return false;
              const purpose = String(c.purpose || '');
              const evRef = c.evidenceReference || null;
              if (targetFmId) {
                const isOtherFm =
                  (purpose.startsWith('FAMILY_MEMBER_SHARE:') &&
                    purpose !== `FAMILY_MEMBER_SHARE:${targetFmId}`) ||
                  (evRef && evRef !== targetFmId && patientFmIds.includes(evRef));
                if (isOtherFm) return false;
              } else {
                const isAnyFm =
                  purpose.startsWith('FAMILY_MEMBER_SHARE:') ||
                  (evRef && patientFmIds.includes(evRef));
                if (isAnyFm) return false;
              }
              return true;
            }) || null
          );
        }),
      },
      patientReferral: {
        findFirst: jest.fn(async ({ where }: any) => {
          const patientIds: string[] = where?.patientId?.in || [];
          const fmFilter = where?.familyMemberId;
          return (
            referralsStore.find(
              (r) =>
                patientIds.includes(r.patientId) &&
                !r.isDeleted &&
                ['ACCEPTED', 'IN_PROGRESS'].includes(r.status) &&
                (fmFilter === undefined
                  ? true
                  : fmFilter === null
                    ? !r.familyMemberId
                    : r.familyMemberId === fmFilter),
            ) || null
          );
        }),
      },
      recordShareGrant: {
        findMany: jest.fn(async ({ where }: any) => {
          const rawPid = where?.medicalRecord?.patientProfileId;
          const patientIds: string[] = Array.isArray(rawPid?.in)
            ? rawPid.in
            : typeof rawPid === 'string'
              ? [rawPid]
              : [];
          const fmFilter = where?.medicalRecord?.familyMemberId;
          return shareGrantsStore.filter(
            (g) =>
              patientIds.includes(g.patientProfileId) &&
              !g.isRevoked &&
              !g.revokedAt &&
              new Date(g.expiresAt) > new Date() &&
              (fmFilter === undefined
                ? true
                : fmFilter === null
                  ? !g.familyMemberId
                  : g.familyMemberId === fmFilter),
          );
        }),
        findFirst: jest.fn(async ({ where }: any) => {
          const rawPid = where?.medicalRecord?.patientProfileId;
          const patientIds: string[] = Array.isArray(rawPid?.in)
            ? rawPid.in
            : typeof rawPid === 'string'
              ? [rawPid]
              : [];
          const fmFilter = where?.medicalRecord?.familyMemberId;
          return (
            shareGrantsStore.find(
              (g) =>
                patientIds.includes(g.patientProfileId) &&
                !g.isRevoked &&
                !g.revokedAt &&
                new Date(g.expiresAt) > new Date() &&
                (fmFilter === undefined
                  ? true
                  : fmFilter === null
                    ? !g.familyMemberId
                    : g.familyMemberId === fmFilter),
            ) || null
          );
        }),
      },
      appointment: {
        findFirst: jest.fn(async ({ where }: any) => {
          const rawPid = where?.patientProfileId;
          const patientIds: string[] = Array.isArray(rawPid?.in)
            ? rawPid.in
            : typeof rawPid === 'string'
              ? [rawPid]
              : [];
          const fmFilter = where?.familyMemberId;
          return (
            appointmentsStore.find(
              (a) =>
                patientIds.includes(a.patientProfileId) &&
                !a.isDeleted &&
                ['SCHEDULED', 'CONFIRMED', 'IN_PROGRESS', 'COMPLETED', 'RESCHEDULED'].includes(a.status) &&
                (fmFilter === undefined
                  ? true
                  : fmFilter === null
                    ? !a.familyMemberId
                    : a.familyMemberId === fmFilter),
            ) || null
          );
        }),
      },
    };

    const dynamicConfigService = {
      get: (key: string) => {
        if (key === 'JWT_SECRET') return JWT_SECRET;
        if (key === 'QR_DEPLOYMENT_MODE') return runtimeMode;
        if (key === 'QR_PUBLIC_BASE_URL') return runtimeBaseUrl;
        if (key === 'QR_TOKEN_PEPPER') return TEST_PEPPER;
        if (key === 'QR_TOKEN_ENC_KEY') return TEST_ENC_KEY;
        if (key === 'QR_DEFAULT_TTL_HOURS') return 24;
        if (key === 'NODE_ENV') return 'test';
        return undefined;
      },
    };

    const moduleFixture: TestingModule = await Test.createTestingModule({
      imports: [
        PassportModule.register({ defaultStrategy: 'jwt' }),
        JwtModule.register({ secret: JWT_SECRET }),
        PinoLoggerModule.forRoot({
          pinoHttp: {
            stream: logCaptureStream,
            level: 'info',
            serializers: {
              req: (req: any) => ({
                id: req?.id,
                method: req?.method,
                url: redactSensitiveUrl(req?.url),
                headers: req?.headers,
              }),
            },
            redact: {
              paths: ['req.headers.authorization', 'req.headers.cookie', 'req.params.token'],
              censor: '[REDACTED]',
            },
          },
        }),
      ],
      controllers: [QrController, QrPublicController, QrPublicWebController],
      providers: [
        QrService,
        QrIdentityService,
        QrPublicRateLimiterService,
        ClinicalSubjectScopeService,
        JwtStrategy,
        RolesGuard,
        { provide: 'IQrRepository', useValue: mockRepo },
        { provide: DatabaseService, useValue: mockDb },
        { provide: ConfigService, useValue: dynamicConfigService },
      ],
    }).compile();

    app = moduleFixture.createNestApplication();
    const logger = app.get(Logger);
    app.useLogger(logger);
    app.setGlobalPrefix('api', {
      exclude: [
        { path: 'q', method: RequestMethod.GET },
        { path: 'q/:token', method: RequestMethod.GET },
      ],
    });
    app.enableVersioning({ type: VersioningType.URI, defaultVersion: '1' });
    app.useGlobalPipes(
      new ValidationPipe({
        whitelist: true,
        transform: true,
        forbidNonWhitelisted: true,
        transformOptions: { enableImplicitConversion: true },
      }),
    );
    app.useGlobalInterceptors(new ResponseTransformInterceptor());
    app.useGlobalFilters(new GlobalExceptionFilter(logger));

    await app.init();
    await app.listen(0);
    const address: any = app.getHttpServer().address();
    rootUrl = `http://127.0.0.1:${address.port}`;
    apiUrl = `${rootUrl}/api/v1`;
    rateLimiter = app.get(QrPublicRateLimiterService);
  });

  beforeEach(() => {
    resetInMemoryStores();
    capturedLogLines.length = 0;
    runtimeMode = 'LOCAL';
    runtimeBaseUrl = 'http://192.168.10.110:3001';
    rateLimiter.reset();
    rateLimiter.setPolicy({ windowMs: 60_000, maxRequests: 30 });
  });

  afterAll(async () => {
    if (tempPhotoPath && fs.existsSync(tempPhotoPath)) {
      fs.unlinkSync(tempPhotoPath);
    }
    if (app) {
      await app.close();
    }
  });

  async function enableSharingAndEnsure(jwt: string, mode: 'LOCAL' | 'LIVE' = 'LOCAL') {
    runtimeMode = mode;
    runtimeBaseUrl = mode === 'LIVE' ? 'https://qr.vnvision.in' : 'http://192.168.10.110:3001';
    const prefRes = await fetch(`${apiUrl}/qr/preferences`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${jwt}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ qrSharingEnabled: true }),
    });
    expect(prefRes.status).toBe(200);

    const ensureRes = await fetch(`${apiUrl}/qr/me/ensure`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${jwt}` },
    });
    expect(ensureRes.status).toBe(200);
    const body: any = await ensureRes.json();
    const rawToken = String(body.data.qrPayload).slice(CANONICAL_QR_PREFIX.length);
    return { me: body.data, rawToken };
  }

  it('Test 1: own QR retrieval returns DISABLED before opt-in and enforces RBAC on /search, /statistics & /verify', async () => {
    const meRes = await fetch(`${apiUrl}/qr/me`, {
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(meRes.status).toBe(200);
    const meJson: any = await meRes.json();
    expect(meJson.data.status).toBe('DISABLED');
    expect(meJson.data.qrPayload).toBeNull();
    expect(meJson.data.tokenFormat).toBeNull();
    expect(meJson.data.qrUrl).toBeNull();
    expect(meJson.data.qrSharingEnabled).toBe(false);
    expect(meJson.data.patientName).toBe('Aarav Sharma');
    expect(meJson.data.careIdNumber).toBe('CID-10001');

    const searchRes = await fetch(`${apiUrl}/qr/search?q=CID`, {
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(searchRes.status).toBe(403);

    const statsRes = await fetch(`${apiUrl}/qr/statistics`, {
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(statsRes.status).toBe(403);

    const verifyAsPatientRes = await fetch(`${apiUrl}/qr/verify`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ token: 'CAREID-QR-V1:opaque_token_1234567890' }),
    });
    expect(verifyAsPatientRes.status).toBe(403);
  });

  it('Test 2: active QR stability returns canonical CAREID-QR-V1 payload (qrUrl: null) and never stores raw token in qr_codes.token or qr_history', async () => {
    const { me: first, rawToken } = await enableSharingAndEnsure(tokenA, 'LOCAL');
    expect(first.regenerated).toBe(true);
    expect(first.status).toBe('ACTIVE');
    expect(first.qrPayload).toBe(`${CANONICAL_QR_PREFIX}${rawToken}`);
    expect(first.tokenFormat).toBe('CAREID-QR-V1');
    expect(first.qrUrl).toBeNull();
    expect(rawToken.length).toBeGreaterThanOrEqual(40);

    // Ensure again -> must return identical canonical payload with regenerated: false
    const ensure2Res = await fetch(`${apiUrl}/qr/me/ensure`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    const ensure2: any = await ensure2Res.json();
    expect(ensure2.data.regenerated).toBe(false);
    expect(ensure2.data.qrPayload).toBe(first.qrPayload);
    expect(ensure2.data.qrUrl).toBeNull();
    expect(ensure2.data.id).toBe(first.id);

    // GET /qr/me -> must return identical canonical payload
    const meRes = await fetch(`${apiUrl}/qr/me`, {
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    const meJson: any = await meRes.json();
    expect(meJson.data.qrPayload).toBe(first.qrPayload);
    expect(meJson.data.qrUrl).toBeNull();

    // Verify DB stores hashed token & preview, NEVER raw token
    expect(qrCodesStore).toHaveLength(1);
    expect(qrCodesStore[0].token).toMatch(/^sha256:[0-9a-f]{64}$/);
    expect(qrCodesStore[0].token).not.toContain(rawToken);
    expect(qrCodesStore[0].tokenHash).toMatch(/^[0-9a-f]{64}$/);
    expect(qrCodesStore[0].encryptedToken).toMatch(/^v1:/);
    expect(JSON.stringify(qrHistoryStore)).not.toContain(rawToken);
  });

  it('Test 3: expired, revoked, and disabled states block verification and ensure recovers expired QR; revoke on expired marks EXPIRED', async () => {
    const { rawToken } = await enableSharingAndEnsure(tokenA, 'LIVE');

    // Expire token while still ACTIVE in DB -> revoke marks EXPIRED (not REVOKED) and returns 409
    qrCodesStore[0].expiresAt = new Date(Date.now() - 60_000);
    const expiredRevokeRes = await fetch(`${apiUrl}/qr/me/revoke`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(expiredRevokeRes.status).toBe(409);
    expect(qrCodesStore[0].status).toBe('EXPIRED');

    const expiredPubRes = await fetch(`${apiUrl}/qr/public/${rawToken}`);
    const expiredPub: any = await expiredPubRes.json();
    expect(expiredPub.data.state).toBe('EXPIRED');
    expect(expiredPub.data.patient).toBeUndefined();

    // Revoking an already-EXPIRED QR also returns 409 (not 404)
    const alreadyExpiredRevokeRes = await fetch(`${apiUrl}/qr/me/revoke`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(alreadyExpiredRevokeRes.status).toBe(409);

    const expiredMeRes = await fetch(`${apiUrl}/qr/me`, {
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    const expiredMe: any = await expiredMeRes.json();
    expect(expiredMe.data.status).toBe('EXPIRED');
    expect(expiredMe.data.qrPayload).toBeNull();
    expect(expiredMe.data.qrUrl).toBeNull();

    // Re-ensure regenerates after expiration
    const renewedRes = await fetch(`${apiUrl}/qr/me/ensure`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    const renewed: any = await renewedRes.json();
    expect(renewed.data.regenerated).toBe(true);
    const renewedToken = String(renewed.data.qrPayload).slice(CANONICAL_QR_PREFIX.length);
    expect(renewedToken).not.toBe(rawToken);

    // Disable sharing
    await fetch(`${apiUrl}/qr/preferences`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${tokenA}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ qrSharingEnabled: false }),
    });
    const disabledVerifyRes = await fetch(`${apiUrl}/qr/verify`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ token: `${CANONICAL_QR_PREFIX}${renewedToken}` }),
    });
    const disabledVerify: any = await disabledVerifyRes.json();
    expect(disabledVerify.data.isValid).toBe(false);
    expect(disabledVerify.data.status).toBe('DISABLED');
    expect(disabledVerify.data.errorCode).toBe('QR_SHARING_DISABLED');

    const disabledEnsureRes = await fetch(`${apiUrl}/qr/me/ensure`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(disabledEnsureRes.status).toBe(409);

    // Re-enable and revoke
    await fetch(`${apiUrl}/qr/preferences`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${tokenA}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ qrSharingEnabled: true }),
    });
    const revokeRes = await fetch(`${apiUrl}/qr/me/revoke`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(revokeRes.status).toBe(200);

    const revokedPubRes = await fetch(`${apiUrl}/qr/public/${renewedToken}`);
    const revokedPub: any = await revokedPubRes.json();
    expect(revokedPub.data.state).toBe('REVOKED');
    expect(revokedPub.data.message).toBe('This CareID QR code is no longer available.');
  });

  it('Test 4 & Test 5: public QR endpoints NEVER disclose patient PII in LOCAL or LIVE mode and photo endpoint always returns 403', async () => {
    const photosDir = path.join(process.cwd(), 'data', 'uploads', 'photos');
    fs.mkdirSync(photosDir, { recursive: true });
    const filename = `patient-${PROFILE_A}-testphoto.jpg`;
    tempPhotoPath = path.join(photosDir, filename);
    fs.writeFileSync(tempPhotoPath, Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10]));
    profilesStore[PROFILE_A].photoKey = `uploads/photos/${filename}`;
    profilesStore[PROFILE_A].photoUrl = `/api/v1/patients/me/photo/file/${filename}`;

    const { rawToken } = await enableSharingAndEnsure(tokenA, 'LIVE');

    await fetch(`${apiUrl}/qr/preferences`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${tokenA}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        qrSharingEnabled: true,
        fields: { bloodGroup: true, profilePhoto: true },
      }),
    });

    const pubRes = await fetch(`${apiUrl}/qr/public/${rawToken}`);
    expect(pubRes.status).toBe(200);
    expect(pubRes.headers.get('cache-control')).toBe('no-store, private');
    const pubJson: any = await pubRes.json();

    expect(pubJson.data.state).toBe('DISABLED');
    expect(pubJson.data.patient).toBeUndefined();
    expect(JSON.stringify(pubJson)).not.toContain('Aarav');
    expect(JSON.stringify(pubJson)).not.toContain('CID-10001');
    expect(JSON.stringify(pubJson)).not.toContain('Confidential Report');
    expect(JSON.stringify(pubJson)).not.toContain('SecretMed');
    expect(JSON.stringify(pubJson)).not.toContain('POL-SECRET-99');

    const photoRes = await fetch(`${apiUrl}/qr/public/${rawToken}/photo`);
    expect(photoRes.status).toBe(403);
  });

  it('Test 6: invalid/malformed token is rejected in LIVE mode without leaking patient data', async () => {
    runtimeMode = 'LIVE';
    runtimeBaseUrl = 'https://qr.vnvision.in';

    const unknownRes = await fetch(`${apiUrl}/qr/public/nonexistent_opaque_token_123456789012345`);
    expect(unknownRes.status).toBe(200);
    const unknownJson: any = await unknownRes.json();
    expect(unknownJson.data.state).toBe('INVALID');
    expect(unknownJson.data.message).toBe('Invalid CareID QR code.');
    expect(unknownJson.data.patient).toBeUndefined();

    const malformedRes = await fetch(`${apiUrl}/qr/public/short`);
    const malformedJson: any = await malformedRes.json();
    expect(malformedJson.data.state).toBe('INVALID');
  });

  it('Test 7: Patient A cannot manage Patient B QR or read Patient B access history; Admin access history enforces UUID & 404', async () => {
    const { me: qrA } = await enableSharingAndEnsure(tokenA, 'LIVE');

    const crossGetRes = await fetch(`${apiUrl}/qr/${qrA.id}`, {
      headers: { Authorization: `Bearer ${tokenB}` },
    });
    expect(crossGetRes.status).toBe(403);

    const crossRevokeRes = await fetch(`${apiUrl}/qr/${qrA.id}/revoke`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenB}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ reason: 'unauthorized' }),
    });
    expect(crossRevokeRes.status).toBe(403);

    const patientAdminRouteRes = await fetch(`${apiUrl}/qr/access-history/${PROFILE_A}`, {
      headers: { Authorization: `Bearer ${tokenB}` },
    });
    expect(patientAdminRouteRes.status).toBe(403);

    const badUuidRes = await fetch(`${apiUrl}/qr/access-history/not-a-uuid`, {
      headers: { Authorization: `Bearer ${adminToken}` },
    });
    expect(badUuidRes.status).toBe(400);

    const missingProfileRes = await fetch(
      `${apiUrl}/qr/access-history/00000000-0000-0000-0000-000000000000`,
      { headers: { Authorization: `Bearer ${adminToken}` } },
    );
    expect(missingProfileRes.status).toBe(404);

    const adminOkRes = await fetch(`${apiUrl}/qr/access-history/${PROFILE_A}`, {
      headers: { Authorization: `Bearer ${adminToken}` },
    });
    expect(adminOkRes.status).toBe(200);
  });

  it('Test 8: sharing preferences defaults and unknown-field rejection', async () => {
    const defaultRes = await fetch(`${apiUrl}/qr/preferences`, {
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(defaultRes.status).toBe(200);
    const defJson: any = await defaultRes.json();
    expect(defJson.data).toEqual({
      qrSharingEnabled: false,
      fields: {
        fullName: true,
        careIdNumber: true,
        dateOfBirth: false,
        bloodGroup: false,
        gender: false,
        profilePhoto: false,
        mobileNumber: false,
        emailAddress: false,
        residentialAddress: false,
      },
      updatedAt: null,
    });

    const invalidPrefRes = await fetch(`${apiUrl}/qr/preferences`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${tokenA}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ fields: { medicalReports: true } }),
    });
    expect(invalidPrefRes.status).toBe(400);
  });

  it('Test 9: public resolver rejects query-param field-selection bypasses with 400 Bad Request', async () => {
    const { rawToken } = await enableSharingAndEnsure(tokenA, 'LIVE');

    for (const qs of ['?fields=dateOfBirth,mobileNumber', '?include=prescriptions', '?select=emailAddress']) {
      const res = await fetch(`${apiUrl}/qr/public/${rawToken}${qs}`);
      expect(res.status).toBe(400);
    }
  });

  it('Test 10: authenticated doctor verification handles null optional fields cleanly without fabrication', async () => {
    const { rawToken } = await enableSharingAndEnsure(tokenB, 'LIVE');
    const verifyRes = await fetch(`${apiUrl}/qr/verify`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ token: `${CANONICAL_QR_PREFIX}${rawToken}` }),
    });
    expect(verifyRes.status).toBe(200);
    const verifyJson: any = await verifyRes.json();

    expect(verifyJson.data.isValid).toBe(true);
    expect(verifyJson.data.valid).toBe(true);
    expect(verifyJson.data.status).toBe('VALID');
    expect(verifyJson.data.qrType).toBe('PATIENT_IDENTITY_QR');
    expect(verifyJson.data.clinicalSubjectType).toBe('SELF');
    expect(verifyJson.data.clinicalSubjectId).toBe(PROFILE_B);
    expect(verifyJson.data.familyMemberId).toBeNull();
    expect(verifyJson.data.bookingAccountId).toBe(PROFILE_B);
    expect(verifyJson.data.guardian).toBeNull();
    expect(verifyJson.data.familyMember).toBeNull();
    expect(verifyJson.data.patient).toEqual({
      id: PROFILE_B,
      patientNumber: 'CID-20002',
      careIdNumber: 'CID-20002',
      fullName: 'Meera',
      firstName: 'Meera',
      lastName: null,
      dateOfBirth: null,
      gender: null,
      bloodGroup: null,
      photoUrl: null,
    });
  });

  it('Test 11: access history records scan outcomes from doctor verify without disclosing raw tokens', async () => {
    const { rawToken } = await enableSharingAndEnsure(tokenA, 'LIVE');

    const verifyRes = await fetch(`${apiUrl}/qr/verify`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ token: `${CANONICAL_QR_PREFIX}${rawToken}` }),
    });
    expect(verifyRes.status).toBe(200);

    const histRes = await fetch(`${apiUrl}/qr/access-history`, {
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(histRes.status).toBe(200);
    const histJson: any = await histRes.json();
    expect(histJson.data.total).toBe(1);
    expect(histJson.data.items[0]).toEqual(
      expect.objectContaining({
        qrStatus: 'ACTIVE',
        accessOutcome: 'DENIED_UNAUTHORIZED',
        viewerIdentity: 'Dr. Vikram Rao',
      }),
    );
    expect(JSON.stringify(histJson)).not.toContain(rawToken);
    const doctorHistory = await fetch(`${apiUrl}/qr/history/doctor`, { headers: { Authorization: `Bearer ${doctorToken}` } });
    expect(doctorHistory.status).toBe(200);
    const doctorHistoryJson: any = await doctorHistory.json();
    expect(doctorHistoryJson.data[0]).toEqual(expect.objectContaining({ validationResult: 'VALID', accessOutcome: 'DENIED_UNAUTHORIZED' }));
    expect(doctorHistoryJson.data[0].patientName).toBeUndefined();
    expect(JSON.stringify(doctorHistoryJson)).not.toContain(rawToken);
  });

  it('Test 12: public rate limiting returns 429 Too Many Requests when threshold is exceeded', async () => {
    rateLimiter.setPolicy({ windowMs: 60_000, maxRequests: 3 });
    const { rawToken } = await enableSharingAndEnsure(tokenA, 'LIVE');

    for (let i = 0; i < 3; i++) {
      const r = await fetch(`${apiUrl}/qr/public/${rawToken}`);
      expect(r.status).toBe(200);
    }
    const blocked = await fetch(`${apiUrl}/qr/public/${rawToken}`);
    expect(blocked.status).toBe(429);
  });

  it('Test 13: raw QR tokens and bearer JWTs are redacted from Pino HTTP logs, exception logs, and audit logs', async () => {
    const { rawToken } = await enableSharingAndEnsure(tokenA, 'LIVE');
    await fetch(`${apiUrl}/qr/public/${rawToken}`);
    await fetch(`${apiUrl}/qr/public/${rawToken}?fields=bloodGroup`);
    await fetch(`${rootUrl}/q/${rawToken}`);

    await new Promise((resolve) => setTimeout(resolve, 25));
    const combinedLogs = capturedLogLines.join('\n');
    expect(combinedLogs).toContain('[REDACTED]');
    expect(combinedLogs).not.toContain(rawToken);
    expect(combinedLogs).not.toContain(tokenA);
    expect(JSON.stringify(qrAuditLogsStore)).not.toContain(rawToken);
  });

  it('Test 14: explicit token replacement revokes old token (QR_ROTATED on verify), preserves CareID number, and issues new valid token', async () => {
    const { me: initial, rawToken: oldToken } = await enableSharingAndEnsure(tokenA, 'LIVE');

    const replaceRes = await fetch(`${apiUrl}/qr/me/replace`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(replaceRes.status).toBe(200);
    const repJson: any = await replaceRes.json();
    expect(repJson.data.replaced).toBe(true);
    expect(repJson.data.careIdNumber).toBe(initial.careIdNumber);
    expect(repJson.data.qrUrl).toBeNull();
    const newToken = String(repJson.data.qrPayload).slice(CANONICAL_QR_PREFIX.length);
    expect(newToken).not.toBe(oldToken);

    const oldVerify: any = await (
      await fetch(`${apiUrl}/qr/verify`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ token: `${CANONICAL_QR_PREFIX}${oldToken}` }),
      })
    ).json();
    expect(oldVerify.data.isValid).toBe(false);
    expect(oldVerify.data.status).toBe('ROTATED');
    expect(oldVerify.data.errorCode).toBe('QR_ROTATED');

    const newVerify: any = await (
      await fetch(`${apiUrl}/qr/verify`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ token: `${CANONICAL_QR_PREFIX}${newToken}` }),
      })
    ).json();
    expect(newVerify.data.isValid).toBe(true);
    expect(newVerify.data.status).toBe('VALID');
    expect(newVerify.data.entityId).toBe(PROFILE_A);
  });

  it('Test 15: LOCAL vs LIVE token environment isolation & env validation / fail-closed crypto', async () => {
    const { rawToken: localToken } = await enableSharingAndEnsure(tokenA, 'LOCAL');

    const localRes: any = await (await fetch(`${apiUrl}/qr/public/${localToken}`)).json();
    expect(localRes.data.state).toBe('LOCAL_BLOCKED');
    expect(localRes.data.patient).toBeUndefined();

    // Verify works in LOCAL mode when runtimeMode === 'LOCAL'
    const localVerify: any = await (
      await fetch(`${apiUrl}/qr/verify`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ token: `${CANONICAL_QR_PREFIX}${localToken}` }),
      })
    ).json();
    expect(localVerify.data.isValid).toBe(true);

    // Scanning a LOCAL-minted token against LIVE mode is rejected as INVALID
    runtimeMode = 'LIVE';
    runtimeBaseUrl = 'https://qr.vnvision.in';
    const crossEnvVerify: any = await (
      await fetch(`${apiUrl}/qr/verify`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ token: `${CANONICAL_QR_PREFIX}${localToken}` }),
      })
    ).json();
    expect(crossEnvVerify.data.isValid).toBe(false);
    expect(crossEnvVerify.data.status).toBe('INVALID');
    expect(crossEnvVerify.data.errorCode).toBe('QR_INVALID');

    expect(() =>
      validateQrPublicBaseUrl('http://192.168.10.110:3001', QrDeploymentMode.LOCAL),
    ).not.toThrow();
    expect(() =>
      validateQrPublicBaseUrl('https://192.168.10.110:3001', QrDeploymentMode.LIVE),
    ).toThrow(/private, LAN, or reserved/i);
    expect(() =>
      validateQrPublicBaseUrl('https://10.0.0.5', QrDeploymentMode.LIVE),
    ).toThrow(/private, LAN, or reserved/i);
    expect(() =>
      validateQrPublicBaseUrl('http://localhost:3001', QrDeploymentMode.LOCAL),
    ).toThrow(/loopback/i);
    expect(() =>
      validateQrPublicBaseUrl('http://qr.vnvision.in', QrDeploymentMode.LIVE),
    ).toThrow(/https:/i);

    const normalizedEnv = validateEnvironment({
      PORT: 3000,
      NODE_ENV: 'development',
      GLOBAL_PREFIX: 'api',
      DATABASE_URL: 'postgresql://u:p@localhost:5432/db',
      QR_DEPLOYMENT_MODE: ' local ',
      QR_PUBLIC_BASE_URL: 'http://192.168.10.110:3001',
    });
    expect(normalizedEnv.QR_DEPLOYMENT_MODE).toBe(QrDeploymentMode.LOCAL);

    expect(() =>
      validateEnvironment({
        PORT: 3000,
        NODE_ENV: 'staging',
        GLOBAL_PREFIX: 'api',
        DATABASE_URL: 'postgresql://u:p@localhost:5432/db',
        JWT_SECRET: 'a_very_strong_jwt_secret_key_for_staging_32plus_chars',
      }),
    ).toThrow(/QR_TOKEN_PEPPER/);

    const emptyConfig = { get: (k: string) => (k === 'QR_DEPLOYMENT_MODE' ? 'LIVE' : undefined) } as any;
    expect(() => resolveQrRuntimeConfig(emptyConfig)).toThrow(/QR_TOKEN_PEPPER/);
  });

  it('Test 16: Patient A vs Patient B isolation and rejection of client-supplied patientId', async () => {
    const { rawToken: rawA } = await enableSharingAndEnsure(tokenA, 'LOCAL');
    const { rawToken: rawB } = await enableSharingAndEnsure(tokenB, 'LOCAL');
    expect(rawA).not.toBe(rawB);

    const verifyA: any = await (
      await fetch(`${apiUrl}/qr/verify`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ token: `${CANONICAL_QR_PREFIX}${rawA}` }),
      })
    ).json();
    expect(verifyA.data.isValid).toBe(true);
    expect(verifyA.data.entityId).toBe(PROFILE_A);
    expect(verifyA.data.patient.id).toBe(PROFILE_A);
    expect(verifyA.data.patient.fullName).toBe('Aarav Sharma');

    const verifyB: any = await (
      await fetch(`${apiUrl}/qr/verify`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ token: `${CANONICAL_QR_PREFIX}${rawB}` }),
      })
    ).json();
    expect(verifyB.data.isValid).toBe(true);
    expect(verifyB.data.entityId).toBe(PROFILE_B);
    expect(verifyB.data.patient.id).toBe(PROFILE_B);
    expect(verifyB.data.patient.fullName).toBe('Meera');

    // Supplying client patientId is rejected by ValidationPipe (forbidNonWhitelisted)
    const spoofRes = await fetch(`${apiUrl}/qr/verify`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ token: `${CANONICAL_QR_PREFIX}${rawA}`, patientId: PROFILE_B }),
    });
    expect(spoofRes.status).toBe(400);
  });

  it('Test 17: legacy allowlisted /q/<token> URLs verify cleanly while unsupported URLs, card numbers, UUIDs & sha256 hashes are rejected', async () => {
    const { rawToken } = await enableSharingAndEnsure(tokenA, 'LOCAL');

    for (const legacyUrl of [
      `https://qr.vnvision.in/q/${rawToken}`,
      `http://localhost:3001/q/${rawToken}`,
    ]) {
      const res = await fetch(`${apiUrl}/qr/verify`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ token: legacyUrl }),
      });
      expect(res.status).toBe(200);
      const json: any = await res.json();
      expect(json.data.isValid).toBe(true);
      expect(json.data.tokenFormat).toBe('LEGACY_CAREID_URL');
      expect(json.data.patient.id).toBe(PROFILE_A);
    }

    const unsupportedInputs = [
      `https://evil.example.com/q/${rawToken}`,
      `http://localhost:3001/q/${rawToken}?fields=mobileNumber`,
      'careid://patient/123',
      'javascript:alert(1)',
      'HC-2026-9999',
      'HV360-1234-5678-9012',
      'CID-10001',
      'PT-CAREID-2026-0004',
      PROFILE_A,
      JSON.stringify({ patientId: PROFILE_A }),
    ];
    for (const badInput of unsupportedInputs) {
      const res = await fetch(`${apiUrl}/qr/verify`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ token: badInput }),
      });
      expect(res.status).toBe(200);
      const json: any = await res.json();
      expect(json.data.isValid).toBe(false);
      expect(json.data.status).toBe('UNSUPPORTED_FORMAT');
      expect(json.data.errorCode).toBe('QR_UNSUPPORTED_FORMAT');
    }

    const malformedInputs = [
      'CAREID-QR-V1:bad',
      '   ',
      qrCodesStore[0].token, // sha256:... DB digest must never verify!
    ];
    for (const badInput of malformedInputs) {
      const res = await fetch(`${apiUrl}/qr/verify`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ token: badInput }),
      });
      expect(res.status).toBe(200);
      const json: any = await res.json();
      expect(json.data.isValid).toBe(false);
      expect(json.data.status).toBe('MALFORMED');
      expect(json.data.errorCode).toBe('QR_MALFORMED');
    }
  });

  it('Test 18: doctor authorization gates reject vet, unverified doctor, no-facility doctor, and inactive user with 403', async () => {
    const { rawToken } = await enableSharingAndEnsure(tokenA, 'LOCAL');
    const payload = { token: `${CANONICAL_QR_PREFIX}${rawToken}` };

    const unauthRes = await fetch(`${apiUrl}/qr/verify`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    });
    expect(unauthRes.status).toBe(401);

    const vetRes = await fetch(`${apiUrl}/qr/verify`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${vetToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    });
    expect(vetRes.status).toBe(403);

    const pendingRes = await fetch(`${apiUrl}/qr/verify`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${unverifiedDoctorToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    });
    expect(pendingRes.status).toBe(403);

    const noFacRes = await fetch(`${apiUrl}/qr/verify`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${noFacilityDoctorToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    });
    expect(noFacRes.status).toBe(403);

    usersStore[DOCTOR_USER].status = 'BLOCKED';
    const blockedUserRes = await fetch(`${apiUrl}/qr/verify`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    });
    expect(blockedUserRes.status).toBe(403);
  });

  it('Test 19: read-only clinicalAccess reflects consent/appointment without granting new consent', async () => {
    const { rawToken } = await enableSharingAndEnsure(tokenA, 'LOCAL');
    const payload = { token: `${CANONICAL_QR_PREFIX}${rawToken}` };

    // 1. No consent, no appointment
    const noAccessJson: any = await (
      await fetch(`${apiUrl}/qr/verify`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
        body: JSON.stringify(payload),
      })
    ).json();
    expect(noAccessJson.data.isValid).toBe(true);
    expect(noAccessJson.data.clinicalAccess).toEqual(
      expect.objectContaining({
        hasRecordAccess: false,
        hasProfileAccess: false,
        accessSource: 'NONE',
        consentStatus: 'NOT_GRANTED',
      }),
    );

    // 2. Active appointment only -> profile access true, record access still false
    appointmentsStore.push({
      id: 'appt-1',
      patientProfileId: PROFILE_A,
      doctorProfileId: DOCTOR_PROFILE,
      status: 'CONFIRMED',
      isDeleted: false,
    });
    const apptJson: any = await (
      await fetch(`${apiUrl}/qr/verify`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
        body: JSON.stringify(payload),
      })
    ).json();
    expect(apptJson.data.clinicalAccess).toEqual(
      expect.objectContaining({
        hasRecordAccess: false,
        hasProfileAccess: true,
        accessSource: 'APPOINTMENT',
        consentStatus: 'NOT_GRANTED',
      }),
    );

    // 3. Active consent -> record access true
    consentsStore.push({
      id: 'consent-1',
      patientId: PROFILE_A,
      isDeleted: false,
      status: 'GRANTED',
      consentType: 'TREATMENT',
      withdrawnAt: null,
      expiresAt: null,
    });
    const consentJson: any = await (
      await fetch(`${apiUrl}/qr/verify`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
        body: JSON.stringify(payload),
      })
    ).json();
    expect(consentJson.data.clinicalAccess).toEqual({
      hasRecordAccess: true,
      hasProfileAccess: true,
      accessSource: 'CONSENT',
      consentStatus: 'GRANTED',
      granted: true,
      accessLevel: 'FULL_RECORDS',
    });
  });

  it('Test 20: inactive patient user is rejected with PATIENT_INACTIVE', async () => {
    const { rawToken } = await enableSharingAndEnsure(tokenA, 'LOCAL');
    profilesStore[PROFILE_A].user.status = 'INACTIVE';

    const res: any = await (
      await fetch(`${apiUrl}/qr/verify`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ token: `${CANONICAL_QR_PREFIX}${rawToken}` }),
      })
    ).json();
    expect(res.data.isValid).toBe(false);
    expect(res.data.status).toBe('DISABLED');
    expect(res.data.errorCode).toBe('PATIENT_INACTIVE');
  });

  it('Test 21: QrService generic lifecycle blocks PATIENT_IDENTITY mutations on generate, rotate, and restore', async () => {
    const { me } = await enableSharingAndEnsure(tokenA, 'LOCAL');

    const genRes = await fetch(`${apiUrl}/qr/generate`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ entityId: PROFILE_A, entityType: 'PATIENT_IDENTITY' }),
    });
    expect(genRes.status).toBe(400);

    const rotRes = await fetch(`${apiUrl}/qr/${me.id}/rotate`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ reason: 'attempt' }),
    });
    expect(rotRes.status).toBe(400);

    const restoreRes = await fetch(`${apiUrl}/qr/${me.id}/restore`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(restoreRes.status).toBe(400);
  });

  it('Test 22 (R2): Contract #1 fields on /qr/me* and graceful auto-repair for undecryptable or missing encryptedToken', async () => {
    const { me: initial, rawToken } = await enableSharingAndEnsure(tokenA, 'LOCAL');
    expect(initial.qrType).toBe('PATIENT_IDENTITY_QR');
    expect(initial.tokenFormat).toBe('CAREID-QR-V1');
    expect(initial.clinicalSubjectType).toBe('SELF');
    expect(initial.clinicalSubjectId).toBe(PROFILE_A);
    expect(initial.familyMemberId).toBeNull();
    expect(initial.bookingAccountId).toBe(PROFILE_A);
    expect(initial.guardianName).toBeNull();
    expect(initial.relationship).toBeNull();

    // Corrupt encryptedToken -> GET /qr/me must return status: 'NONE' cleanly (no 500)
    qrCodesStore[0].encryptedToken = 'v1:00112233445566778899aabb:00112233445566778899aabbccddeeff:deadbeef';
    const brokenMeRes = await fetch(`${apiUrl}/qr/me`, {
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(brokenMeRes.status).toBe(200);
    const brokenMe: any = await brokenMeRes.json();
    expect(brokenMe.data.status).toBe('NONE');
    expect(brokenMe.data.qrPayload).toBeNull();

    // POST /qr/me/ensure auto-rotates broken row and issues fresh token without duplicate ACTIVE rows
    const repairedRes = await fetch(`${apiUrl}/qr/me/ensure`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(repairedRes.status).toBe(200);
    const repaired: any = await repairedRes.json();
    expect(repaired.data.status).toBe('ACTIVE');
    expect(repaired.data.regenerated).toBe(true);
    expect(repaired.data.qrPayload).toMatch(/^CAREID-QR-V1:/);
    expect(repaired.data.qrPayload).not.toBe(`${CANONICAL_QR_PREFIX}${rawToken}`);
    expect(qrCodesStore.filter((q) => q.status === 'ACTIVE')).toHaveLength(1);
    expect(qrCodesStore[0].status).toBe('ROTATED');

    // Missing encryptedToken (null) also auto-rotates cleanly
    qrCodesStore[1].encryptedToken = null;
    const repairedNullRes = await fetch(`${apiUrl}/qr/me/ensure`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(repairedNullRes.status).toBe(200);
    const repairedNull: any = await repairedNullRes.json();
    expect(repairedNull.data.regenerated).toBe(true);
    expect(qrCodesStore.filter((q) => q.status === 'ACTIVE')).toHaveLength(1);
    expect(qrCodesStore[1].status).toBe('ROTATED');
  });

  it('Test 23 (R4): Dependent QR lifecycle (/qr/family/:familyMemberId*) enforces ownership, active status, distinct tokens & Contract #1', async () => {
    // Initially NONE
    const initialGetRes = await fetch(`${apiUrl}/qr/family/${FM_A1}`, {
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(initialGetRes.status).toBe(200);
    const initialGet: any = await initialGetRes.json();
    expect(initialGet.data.status).toBe('NONE');
    expect(initialGet.data.qrType).toBe('DEPENDENT_IDENTITY_QR');
    expect(initialGet.data.clinicalSubjectType).toBe('FAMILY_MEMBER');
    expect(initialGet.data.clinicalSubjectId).toBe(FM_A1);
    expect(initialGet.data.familyMemberId).toBe(FM_A1);
    expect(initialGet.data.bookingAccountId).toBe(PROFILE_A);
    expect(initialGet.data.patientName).toBe('Riya Sharma');
    expect(initialGet.data.guardianName).toBe('Aarav Sharma');
    expect(initialGet.data.relationship).toBe('Daughter');

    // Ensure FM_A1 & FM_A2 -> distinct CAREID-DEP-QR-V1 tokens
    const ensureA1Res = await fetch(`${apiUrl}/qr/family/${FM_A1}/ensure`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(ensureA1Res.status).toBe(200);
    const ensureA1: any = await ensureA1Res.json();
    expect(ensureA1.data.status).toBe('ACTIVE');
    expect(ensureA1.data.regenerated).toBe(true);
    expect(ensureA1.data.qrType).toBe('DEPENDENT_IDENTITY_QR');
    expect(ensureA1.data.tokenFormat).toBe('CAREID-DEP-QR-V1');
    expect(ensureA1.data.qrPayload).toMatch(/^CAREID-DEP-QR-V1:/);
    expect(ensureA1.data.qrUrl).toBeNull();

    // Repeat ensure returns identical payload with regenerated: false
    const ensureA1Again: any = await (
      await fetch(`${apiUrl}/qr/family/${FM_A1}/ensure`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${tokenA}` },
      })
    ).json();
    expect(ensureA1Again.data.regenerated).toBe(false);
    expect(ensureA1Again.data.qrPayload).toBe(ensureA1.data.qrPayload);

    const ensureA2: any = await (
      await fetch(`${apiUrl}/qr/family/${FM_A2}/ensure`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${tokenA}` },
      })
    ).json();
    expect(ensureA2.data.qrPayload).toMatch(/^CAREID-DEP-QR-V1:/);
    expect(ensureA2.data.qrPayload).not.toBe(ensureA1.data.qrPayload);
    expect(ensureA2.data.clinicalSubjectId).toBe(FM_A2);

    // Ownership & status gates
    const foreignRes = await fetch(`${apiUrl}/qr/family/${FM_A1}/ensure`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenB}` },
    });
    expect(foreignRes.status).toBe(403);

    const archivedRes = await fetch(`${apiUrl}/qr/family/${FM_A_ARCHIVED}/ensure`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(archivedRes.status).toBe(404);

    const inactiveRes = await fetch(`${apiUrl}/qr/family/${FM_A_INACTIVE}/ensure`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(inactiveRes.status).toBe(400);

    const badUuidRes = await fetch(`${apiUrl}/qr/family/not-a-uuid`, {
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(badUuidRes.status).toBe(400);

    // Replace & Revoke
    const replaceRes: any = await (
      await fetch(`${apiUrl}/qr/family/${FM_A1}/replace`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${tokenA}` },
      })
    ).json();
    expect(replaceRes.data.replaced).toBe(true);
    expect(replaceRes.data.qrPayload).not.toBe(ensureA1.data.qrPayload);

    const revokeRes = await fetch(`${apiUrl}/qr/family/${FM_A1}/revoke`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(revokeRes.status).toBe(200);
    const revokeJson: any = await revokeRes.json();
    expect(revokeJson.data.status).toBe('REVOKED');
    expect(revokeJson.data.qrPayload).toBeNull();
  });

  it('Test 24 (R4 & R9): /qr/verify accepts { qrPayload } or { token }, enforces dependent-scoped consent, and isolates subjects', async () => {
    const depA1: any = await (
      await fetch(`${apiUrl}/qr/family/${FM_A1}/ensure`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${tokenA}` },
      })
    ).json();
    const depA2: any = await (
      await fetch(`${apiUrl}/qr/family/${FM_A2}/ensure`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${tokenA}` },
      })
    ).json();
    const { rawToken: selfRaw } = await enableSharingAndEnsure(tokenA, 'LOCAL');

    // Without dependent consent or appointment, doctor must get 403 Forbidden
    const deniedRes = await fetch(`${apiUrl}/qr/verify`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ qrPayload: depA1.data.qrPayload }),
    });
    expect(deniedRes.status).toBe(403);

    // SELF-only consent must NOT unlock FM_A1 without ConsentRecord for FM_A1
    consentsStore.push({
      id: 'self-consent-only',
      patientId: PROFILE_A,
      isDeleted: false,
      status: 'GRANTED',
      consentType: 'TREATMENT',
      withdrawnAt: null,
      expiresAt: null,
    });
    const selfOnlyStillDenied = await fetch(`${apiUrl}/qr/verify`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ qrPayload: depA1.data.qrPayload }),
    });
    expect(selfOnlyStillDenied.status).toBe(403);

    // Grant FM_A1-specific ConsentRecord + FAMILY_MEMBER_SHARE security consent
    fmConsentsStore.push({
      id: 'fm-consent-a1',
      patientProfileId: PROFILE_A,
      familyMemberId: FM_A1,
      isActive: true,
      revokedAt: null,
      expiresAt: null,
    });
    consentsStore.push({
      id: 'sec-fm-a1',
      patientId: PROFILE_A,
      isDeleted: false,
      status: 'GRANTED',
      consentType: 'DATA_SHARING',
      purpose: `FAMILY_MEMBER_SHARE:${FM_A1}`,
      withdrawnAt: null,
      expiresAt: null,
    });

    // Verify FM_A1 via { qrPayload } succeeds with full Contract #1 metadata
    const okA1Res = await fetch(`${apiUrl}/qr/verify`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ qrPayload: depA1.data.qrPayload }),
    });
    expect(okA1Res.status).toBe(200);
    const okA1: any = await okA1Res.json();
    expect(okA1.data.valid).toBe(true);
    expect(okA1.data.isValid).toBe(true);
    expect(okA1.data.qrType).toBe('DEPENDENT_IDENTITY_QR');
    expect(okA1.data.clinicalSubjectType).toBe('FAMILY_MEMBER');
    expect(okA1.data.clinicalSubjectId).toBe(FM_A1);
    expect(okA1.data.familyMemberId).toBe(FM_A1);
    expect(okA1.data.bookingAccountId).toBe(PROFILE_A);
    expect(okA1.data.ownerId).toBe(PROFILE_A);
    expect(okA1.data.entityId).toBe(FM_A1);
    expect(okA1.data.familyMember).toEqual(
      expect.objectContaining({
        id: FM_A1,
        fullName: 'Riya Sharma',
        relationship: 'Daughter',
        gender: null,
        dateOfBirth: null,
      }),
    );
    expect(okA1.data.guardian).toEqual({ id: PROFILE_A, fullName: 'Aarav Sharma' });
    expect(okA1.data.clinicalAccess).toEqual(
      expect.objectContaining({
        granted: true,
        hasRecordAccess: true,
        accessSource: 'CONSENT',
        accessLevel: 'FULL_RECORDS',
      }),
    );

    // Sibling FM_A2 must still be rejected with 403!
    const deniedA2Res = await fetch(`${apiUrl}/qr/verify`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ qrPayload: depA2.data.qrPayload }),
    });
    expect(deniedA2Res.status).toBe(403);

    // Cross-type token prefix tampering must be rejected as INVALID
    const depRaw = String(depA1.data.qrPayload).slice(DEPENDENT_QR_PREFIX.length);
    const crossSelfToDep: any = await (
      await fetch(`${apiUrl}/qr/verify`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ qrPayload: `${DEPENDENT_QR_PREFIX}${selfRaw}` }),
      })
    ).json();
    expect(crossSelfToDep.data.isValid).toBe(false);
    expect(crossSelfToDep.data.errorCode).toBe('QR_INVALID');

    const crossDepToSelf: any = await (
      await fetch(`${apiUrl}/qr/verify`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ qrPayload: `${CANONICAL_QR_PREFIX}${depRaw}` }),
      })
    ).json();
    expect(crossDepToSelf.data.isValid).toBe(false);
    expect(crossDepToSelf.data.errorCode).toBe('QR_INVALID');

    // Disabling/archiving dependent after QR issuance rejects verification
    familyMembersStore[FM_A1].status = 'INACTIVE';
    const inactiveVerify: any = await (
      await fetch(`${apiUrl}/qr/verify`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ qrPayload: depA1.data.qrPayload }),
      })
    ).json();
    expect(inactiveVerify.data.isValid).toBe(false);
    expect(inactiveVerify.data.status).toBe('DISABLED');
    expect(inactiveVerify.data.errorCode).toBe('DEPENDENT_INACTIVE');
  });

  it('Test 25 (R9): /qr/verify rejects APPOINTMENT_QR inputs with HTTP 400 and code QR_TYPE_MISMATCH_APPOINTMENT', async () => {
    const apptInputs = [
      `${APPOINTMENT_QR_PREFIX}appt_v1_11111111-1111-4111-8111-111111111111_1799999999999_0123456789abcdef0123456789abcdef`,
      'appt_v1_11111111-1111-4111-8111-111111111111_1799999999999_0123456789abcdef0123456789abcdef',
      'appt_v2_11111111-1111-4111-8111-111111111111_1799999000000_1799999999999_0123456789abcdef0123456789abcdef',
      'http://localhost:3001/api/v1/qr/public/appointment/appt_v1_11111111-1111-4111-8111-111111111111_1799999999999_0123456789abcdef0123456789abcdef',
    ];

    for (const apptPayload of apptInputs) {
      const res = await fetch(`${apiUrl}/qr/verify`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${doctorToken}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ qrPayload: apptPayload }),
      });
      expect(res.status).toBe(400);
      const json: any = await res.json();
      expect(json.success).toBe(false);
      expect(json.code).toBe('QR_TYPE_MISMATCH_APPOINTMENT');
      expect(json.errorCode).toBe('QR_TYPE_MISMATCH_APPOINTMENT');
    }
  });
});
