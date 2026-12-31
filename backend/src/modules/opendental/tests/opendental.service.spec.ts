import { BadRequestException, ForbiddenException } from '@nestjs/common';
import { OpenDentalService } from '../opendental.service';
import { OpenDentalCryptoService } from '../opendental-crypto.service';

describe('OpenDentalService — Facility-Level Shared Integration', () => {
  const originalKey = process.env.OPENDENTAL_ENCRYPTION_KEY;

  beforeAll(() => {
    process.env.OPENDENTAL_ENCRYPTION_KEY = 'a'.repeat(64);
  });

  afterAll(() => {
    if (originalKey === undefined) delete process.env.OPENDENTAL_ENCRYPTION_KEY;
    else process.env.OPENDENTAL_ENCRYPTION_KEY = originalKey;
  });

  function makeHarness() {
    const configs = new Map<string, any>();
    const syncRows = new Map<string, any>();
    const auditLogs: any[] = [];

    const prisma: any = {
      user: {
        findUnique: jest.fn(async ({ where }: any) => {
          if (where.id === 'fa-user-a') return { id: 'fa-user-a', email: 'admin-a@careid.test' };
          if (where.id === 'fa-user-b') return { id: 'fa-user-b', email: 'admin-b@careid.test' };
          return null;
        }),
      },
      facility: {
        findFirst: jest.fn(async ({ where }: any) => {
          const email =
            typeof where.adminLoginEmail === 'string'
              ? where.adminLoginEmail.toLowerCase()
              : String(where.adminLoginEmail?.equals || '').toLowerCase();
          if (email === 'admin-a@careid.test') {
            return { id: 'fac-a', name: 'Facility A', facilityCode: 'FAC-A' };
          }
          if (email === 'admin-b@careid.test') {
            return { id: 'fac-b', name: 'Facility B', facilityCode: 'FAC-B' };
          }
          return null;
        }),
      },
      doctorProfile: {
        findFirst: jest.fn(async ({ where }: any) => {
          if (where.userId === 'doc-user-a') return { id: 'doc-a' };
          if (where.userId === 'doc-user-b') return { id: 'doc-b' };
          return null;
        }),
      },
      doctorFacility: {
        findMany: jest.fn(async ({ where }: any) => {
          if (where.doctorId === 'doc-a') {
            return [
              {
                facilityId: 'fac-a',
                assignmentType: 'PRIMARY',
                facility: { id: 'fac-a', name: 'Facility A', facilityCode: 'FAC-A' },
              },
            ];
          }
          if (where.doctorId === 'doc-b') {
            return [
              {
                facilityId: 'fac-b',
                assignmentType: 'PRIMARY',
                facility: { id: 'fac-b', name: 'Facility B', facilityCode: 'FAC-B' },
              },
            ];
          }
          return [];
        }),
      },
      facilityEhrIntegration: {
        findUnique: jest.fn(async ({ where }: any) => {
          const key = `${where.facilityId_provider.facilityId}:${where.facilityId_provider.provider}`;
          return configs.get(key) || null;
        }),
        create: jest.fn(async ({ data }: any) => {
          const row = { id: `cfg-${data.facilityId}`, ...data, createdAt: new Date(), updatedAt: new Date() };
          configs.set(`${data.facilityId}:${data.provider}`, row);
          return row;
        }),
        update: jest.fn(async ({ where, data }: any) => {
          for (const [k, v] of configs.entries()) {
            if (v.id === where.id) {
              const updated = { ...v, ...data, updatedAt: new Date() };
              configs.set(k, updated);
              return updated;
            }
          }
          throw new Error('Not found');
        }),
        delete: jest.fn(async ({ where }: any) => {
          for (const [k, v] of configs.entries()) {
            if (v.id === where.id) {
              configs.delete(k);
              for (const [sk, sv] of syncRows.entries()) {
                if (sv.integrationId === v.id) syncRows.delete(sk);
              }
              return v;
            }
          }
          throw new Error('Not found');
        }),
      },
      ehrSyncRecord: {
        upsert: jest.fn(async ({ where, create, update }: any) => {
          const k = `${where.integrationId_resourceType_externalId.integrationId}:${where.integrationId_resourceType_externalId.resourceType}:${where.integrationId_resourceType_externalId.externalId}`;
          const existing = syncRows.get(k);
          const next = existing
            ? { ...existing, ...update, updatedAt: new Date() }
            : { id: `sync-${syncRows.size + 1}`, ...create, createdAt: new Date(), updatedAt: new Date() };
          syncRows.set(k, next);
          return next;
        }),
        findMany: jest.fn(async ({ where }: any) =>
          Array.from(syncRows.values()).filter((r) => r.facilityId === where.facilityId),
        ),
      },
      facilityAuditLog: {
        create: jest.fn(async ({ data }: any) => {
          auditLogs.push(data);
          return data;
        }),
      },
    };

    const crypto = new OpenDentalCryptoService();
    const client: any = {
      normalizeBaseUrl: jest.fn((u?: string) => (u?.trim() ? u.trim().replace(/\/+$/, '') : 'https://api.opendental.com/api/v1')),
      testConnection: jest.fn(async () => ({
        success: true,
        statusCode: 200,
        message: 'Connected to OpenDental API successfully (120ms).',
        latencyMs: 120,
      })),
      fetchProviders: jest.fn(async () => ({
        ok: true,
        items: [{ ProvNum: 1, FName: 'Ada', LName: 'Lovelace', Abbr: 'AL' }],
      })),
      fetchPatients: jest.fn(async () => ({
        ok: true,
        items: [{ PatNum: 101, FName: 'John', LName: 'Doe', PatStatus: 'Patient' }],
      })),
      fetchAppointments: jest.fn(async () => ({
        ok: true,
        items: [{ AptNum: 500, PatNum: 101, ProvNum: 1, AptDateTime: '2026-12-30 10:00:00', AptStatus: 'Scheduled' }],
      })),
    };

    const service = new OpenDentalService(prisma, crypto, client);
    return { service, prisma, crypto, client, configs, syncRows, auditLogs };
  }

  it('encrypts credentials at rest and never returns plaintext keys', async () => {
    const { service, configs } = makeHarness();
    const res = await service.upsertConfig('fa-user-a', ['FACILITY_ADMIN'], {
      developerKey: 'DEV-SECRET-KEY-1234',
      customerKey: 'CUST-SECRET-KEY-9876',
    });

    expect(res.configured).toBe(true);
    expect(res.developerKeyMasked).toContain('1234');
    expect(res.customerKeyMasked).toContain('9876');
    expect(JSON.stringify(res)).not.toContain('DEV-SECRET-KEY-1234');
    expect(JSON.stringify(res)).not.toContain('CUST-SECRET-KEY-9876');

    const rawDb = configs.get('fac-a:OPENDENTAL');
    expect(rawDb.encryptedDeveloperKey).not.toContain('DEV-SECRET-KEY-1234');
    expect(rawDb.encryptedCustomerKey).not.toContain('CUST-SECRET-KEY-9876');
  });

  it('shares ONE configuration between Facility Admin and Doctor within the same facility', async () => {
    const { service } = makeHarness();

    await service.upsertConfig('fa-user-a', ['FACILITY_ADMIN'], {
      developerKey: 'DEV-KEY-AAAA',
      customerKey: 'CUST-KEY-1111',
    });

    // Doctor sees exact same config created by Facility Admin
    const docView = await service.getConfig('doc-user-a', ['DOCTOR']);
    expect(docView.configured).toBe(true);
    expect(docView.developerKeyMasked).toContain('AAAA');
    expect(docView.customerKeyMasked).toContain('1111');

    // Doctor updates Customer Key; Facility Admin immediately sees the update
    await service.upsertConfig('doc-user-a', ['DOCTOR'], {
      customerKey: 'CUST-KEY-2222',
    });
    const faView = await service.getConfig('fa-user-a', ['FACILITY_ADMIN']);
    expect(faView.developerKeyMasked).toContain('AAAA'); // preserved!
    expect(faView.customerKeyMasked).toContain('2222'); // updated!

    // Facility Admin disconnects; Doctor reflects disconnected state
    await service.disconnect('fa-user-a', ['FACILITY_ADMIN']);
    const afterDisconnect = await service.getConfig('doc-user-a', ['DOCTOR']);
    expect(afterDisconnect.isActive).toBe(false);
    expect(afterDisconnect.connectionStatus).toBe('DISCONNECTED');

    // Doctor deletes; Facility Admin sees not configured
    await service.deleteConfig('doc-user-a', ['DOCTOR']);
    const afterDelete = await service.getConfig('fa-user-a', ['FACILITY_ADMIN']);
    expect(afterDelete.configured).toBe(false);
  });

  it('strictly rejects cross-facility access for both Facility Admin and Doctor', async () => {
    const { service } = makeHarness();
    await expect(
      service.getConfig('fa-user-a', ['FACILITY_ADMIN'], 'fac-b'),
    ).rejects.toThrow(ForbiddenException);
    await expect(
      service.getConfig('doc-user-a', ['DOCTOR'], 'fac-b'),
    ).rejects.toThrow(ForbiddenException);
  });

  it('requires successful test before activation and handles failed tests honestly', async () => {
    const { service, client } = makeHarness();
    await service.upsertConfig('doc-user-a', ['DOCTOR'], {
      developerKey: 'DEV-KEY-1234',
      customerKey: 'CUST-KEY-5678',
    });

    await expect(service.activate('doc-user-a', ['DOCTOR'])).rejects.toThrow(BadRequestException);

    // Simulate invalid credentials
    client.testConnection.mockResolvedValueOnce({
      success: false,
      statusCode: 401,
      message: 'Authentication failed (HTTP 401).',
      latencyMs: 95,
    });
    const failed = await service.testConnection('fa-user-a', ['FACILITY_ADMIN']);
    expect(failed.test.success).toBe(false);
    expect(failed.config.connectionStatus).toBe('ERROR');
    expect(failed.config.isActive).toBe(false);

    // Successful test allows activation
    const passed = await service.testConnection('doc-user-a', ['DOCTOR']);
    expect(passed.test.success).toBe(true);
    const active = await service.activate('fa-user-a', ['FACILITY_ADMIN']);
    expect(active.isActive).toBe(true);
    expect(active.connectionStatus).toBe('CONNECTED');
  });

  it('runs idempotent sync without creating duplicate records and records partial failures', async () => {
    const { service, client, syncRows } = makeHarness();
    await service.upsertConfig('fa-user-a', ['FACILITY_ADMIN'], {
      developerKey: 'DEV-KEY-1234',
      customerKey: 'CUST-KEY-5678',
    });
    await service.testConnection('fa-user-a', ['FACILITY_ADMIN']);
    await service.activate('fa-user-a', ['FACILITY_ADMIN']);

    // Run sync twice — row count must stay 3 (zero duplicates!)
    const s1 = await service.syncNow('doc-user-a', ['DOCTOR']);
    const s2 = await service.syncNow('fa-user-a', ['FACILITY_ADMIN']);
    expect(s1.status).toBe('SUCCESS');
    expect(s2.status).toBe('SUCCESS');
    expect(syncRows.size).toBe(3);

    // Simulate partial failure
    client.fetchAppointments.mockResolvedValueOnce({
      ok: false,
      items: [],
      errorMessage: 'OpenDental service unavailable (HTTP 503).',
    });
    const s3 = await service.syncNow('doc-user-a', ['DOCTOR']);
    expect(s3.status).toBe('PARTIAL');
    expect(s3.config.lastSyncError).toContain('HTTP 503');
  });
});
