import { ConflictException, NotFoundException, BadRequestException } from '@nestjs/common';
import { FacilityService } from '../application/use-cases/facility.service';

describe('FacilityService — Add Facility Admin / Facility Manager (Super Admin)', () => {
  function makeHarness() {
    const users: any[] = [
      { id: 'u-super', fullName: 'Super', email: 'superadmin@careid.test', phone: '+15550000000', status: 'ACTIVE', roles: ['SUPER_ADMIN'] },
      { id: 'u-other-fa', fullName: 'Other Admin', email: 'other@facb.test', phone: '+15559990000', status: 'ACTIVE', roles: ['FACILITY_ADMIN'] },
    ];
    const roles: any[] = [{ id: 'r-fa', name: 'FACILITY_ADMIN' }];
    const userRoles: any[] = [
      { userId: 'u-super', roleId: 'r-super', role: { name: 'SUPER_ADMIN' } },
      { userId: 'u-other-fa', roleId: 'r-fa', role: { name: 'FACILITY_ADMIN' } },
    ];
    const facilities: any[] = [
      { id: 'fac-1', name: 'Metro General', facilityCode: 'FAC-1', adminLoginEmail: 'first@metro.test', isDeleted: false },
      { id: 'fac-2', name: 'Beta Clinic', facilityCode: 'FAC-2', adminLoginEmail: 'other@facb.test', isDeleted: false },
    ];
    const memberships: any[] = [];
    const auditLogs: any[] = [];

    const prisma: any = {
      $transaction: async (fn: any) => fn(prisma),
      facility: {
        findFirst: jest.fn(async ({ where }: any) => {
          return (
            facilities.find((f) => {
              if (where.id && typeof where.id === 'string' && f.id !== where.id) return false;
              if (where.id?.not && f.id === where.id.not) return false;
              if (where.isDeleted === false && f.isDeleted) return false;
              if (where.adminLoginEmail?.equals) {
                return (f.adminLoginEmail || '').toLowerCase() === where.adminLoginEmail.equals.toLowerCase();
              }
              return true;
            }) || null
          );
        }),
      },
      user: {
        findFirst: jest.fn(async ({ where }: any) =>
          users.find((u) => (u.email || '').toLowerCase() === where.email.equals.toLowerCase()) || null,
        ),
        findUnique: jest.fn(async ({ where }: any) =>
          users.find((u) => u.phone === where.phone) || null,
        ),
        create: jest.fn(async ({ data }: any) => {
          const u = { id: `u-${users.length + 1}`, ...data };
          users.push(u);
          return u;
        }),
        update: jest.fn(async ({ where, data }: any) => {
          const u = users.find((x) => x.id === where.id);
          if (u) Object.assign(u, data);
          return u;
        }),
      },
      role: {
        findFirst: jest.fn(async ({ where }: any) => roles.find((r) => r.name === where.name) || null),
        create: jest.fn(async ({ data }: any) => {
          const r = { id: `r-${roles.length + 1}`, ...data };
          roles.push(r);
          return r;
        }),
      },
      userRole: {
        findMany: jest.fn(async ({ where }: any) =>
          userRoles.filter((ur) => ur.userId === where.userId),
        ),
        findFirst: jest.fn(async ({ where }: any) =>
          userRoles.find((ur) => ur.userId === where.userId && ur.roleId === where.roleId) || null,
        ),
        create: jest.fn(async ({ data }: any) => {
          const ur = { ...data, role: { name: 'FACILITY_ADMIN' } };
          userRoles.push(ur);
          return ur;
        }),
      },
      facilityMembership: {
        findFirst: jest.fn(async ({ where }: any) =>
          memberships.find((m) => {
            if (where.userId && m.userId !== where.userId) return false;
            if (where.isActive !== undefined && m.isActive !== where.isActive) return false;
            if (typeof where.facilityId === 'string' && m.facilityId !== where.facilityId) return false;
            if (where.facilityId?.not && m.facilityId === where.facilityId.not) return false;
            return true;
          }) || null,
        ),
        upsert: jest.fn(async ({ where, create, update }: any) => {
          const idx = memberships.findIndex(
            (m) =>
              m.facilityId === where.facilityId_userId.facilityId &&
              m.userId === where.facilityId_userId.userId,
          );
          if (idx >= 0) {
            memberships[idx] = { ...memberships[idx], ...update, updatedAt: new Date() };
            return memberships[idx];
          }
          const row = { id: `m-${memberships.length + 1}`, ...create, createdAt: new Date(), updatedAt: new Date() };
          memberships.push(row);
          return row;
        }),
        findMany: jest.fn(async ({ where }: any) =>
          memberships
            .filter((m) => m.facilityId === where.facilityId && m.isActive)
            .map((m) => ({ ...m, user: users.find((u) => u.id === m.userId) })),
        ),
      },
    };

    const repo: any = {
      db: prisma,
      createAuditLog: jest.fn(async (d: any) => auditLogs.push(d)),
    };
    const service = new FacilityService(repo, {} as any, { info: jest.fn(), warn: jest.fn(), error: jest.fn() } as any);
    return { service, facilities, users, memberships, auditLogs };
  }

  it('adds Main Facility Admin and Facility Manager without overwriting Facility.adminLoginEmail', async () => {
    const { service, facilities, memberships } = makeHarness();

    const mainAdmin = await service.addFacilityMember(
      'fac-1',
      { fullName: 'Second Main Admin', phone: '+15551112222', email: 'main2@metro.test', facilityRole: 'MAIN_FACILITY_ADMIN' },
      'u-super',
    );
    const manager = await service.addFacilityMember(
      'fac-1',
      { fullName: 'Jane Manager', phone: '+15553334444', email: 'mgr@metro.test', facilityRole: 'FACILITY_MANAGER' },
      'u-super',
    );

    expect(mainAdmin.facilityRole).toBe('MAIN_FACILITY_ADMIN');
    expect(manager.facilityRole).toBe('FACILITY_MANAGER');
    expect(memberships).toHaveLength(2);
    // Original first admin email must stay untouched!
    expect(facilities[0].adminLoginEmail).toBe('first@metro.test');
  });

  it('rejects duplicate membership, cross-facility admin email, Super Admin account, invalid role, and missing facility', async () => {
    const { service } = makeHarness();

    await service.addFacilityMember(
      'fac-1',
      { fullName: 'Dup User', phone: '+15551110000', email: 'dup@metro.test', facilityRole: 'FACILITY_MANAGER' },
      'u-super',
    );

    await expect(
      service.addFacilityMember(
        'fac-1',
        { fullName: 'Dup User', phone: '+15551110001', email: 'dup@metro.test', facilityRole: 'MAIN_FACILITY_ADMIN' },
        'u-super',
      ),
    ).rejects.toThrow(ConflictException);

    // Cross-facility primary admin email rejected
    await expect(
      service.addFacilityMember(
        'fac-1',
        { fullName: 'Other Admin', phone: '+15559990000', email: 'other@facb.test', facilityRole: 'FACILITY_MANAGER' },
        'u-super',
      ),
    ).rejects.toThrow(ConflictException);

    // Super Admin account protected
    await expect(
      service.addFacilityMember(
        'fac-1',
        { fullName: 'Super', phone: '+15550000000', email: 'superadmin@careid.test', facilityRole: 'MAIN_FACILITY_ADMIN' },
        'u-super',
      ),
    ).rejects.toThrow(ConflictException);

    // Invalid role rejected
    await expect(
      service.addFacilityMember(
        'fac-1',
        { fullName: 'X', phone: '+15552223333', email: 'x@metro.test', facilityRole: 'SUPER_ADMIN' as any },
        'u-super',
      ),
    ).rejects.toThrow(BadRequestException);

    // Non-existent facility rejected
    await expect(
      service.addFacilityMember(
        'fac-missing',
        { fullName: 'Y', phone: '+15554445555', email: 'y@metro.test', facilityRole: 'FACILITY_MANAGER' },
        'u-super',
      ),
    ).rejects.toThrow(NotFoundException);
  });

  it('listFacilityMembers includes active members with avatarUrl and legacy first admin without duplicates', async () => {
    const { service, users, memberships } = makeHarness();

    // Legacy first admin exists in users table without a FacilityMembership row
    users.push({
      id: 'u-legacy',
      fullName: 'First Admin',
      email: 'first@metro.test',
      phone: '+15550001111',
      status: 'ACTIVE',
      avatarKey: 'legacy.png',
      avatarUrl: null,
    });

    await service.addFacilityMember(
      'fac-1',
      { fullName: 'Jane Manager', phone: '+15553334444', email: 'mgr@metro.test', facilityRole: 'FACILITY_MANAGER' },
      'u-super',
    );
    const mgrUser = users.find((u) => u.email === 'mgr@metro.test');
    mgrUser.avatarKey = 'mgr.jpg';

    const result1 = await service.listFacilityMembers('fac-1');
    expect(result1.members).toHaveLength(2);
    expect(result1.members[0]).toMatchObject({
      userId: 'u-legacy',
      facilityRole: 'MAIN_FACILITY_ADMIN',
      isLegacyPrimary: true,
      user: {
        email: 'first@metro.test',
        avatarUrl: '/api/v1/facilities/fac-1/members/u-legacy/photo',
      },
    });
    expect(result1.members[1]).toMatchObject({
      userId: mgrUser.id,
      facilityRole: 'FACILITY_MANAGER',
      isLegacyPrimary: false,
      user: {
        email: 'mgr@metro.test',
        avatarUrl: `/api/v1/facilities/fac-1/members/${mgrUser.id}/photo`,
      },
    });

    // When legacy admin also has an active FacilityMembership row, do NOT duplicate
    memberships.push({
      id: 'm-legacy',
      facilityId: 'fac-1',
      userId: 'u-legacy',
      facilityRole: 'MAIN_FACILITY_ADMIN',
      isActive: true,
      createdAt: new Date(),
      updatedAt: new Date(),
    });
    const result2 = await service.listFacilityMembers('fac-1');
    const legacyEntries = result2.members.filter((m: any) => m.user.email === 'first@metro.test');
    expect(legacyEntries).toHaveLength(1);
    expect(legacyEntries[0].isLegacyPrimary).toBe(false);
  });

  it('getFacilityMemberAvatarFile rejects unrelated or cross-facility users', async () => {
    const { service } = makeHarness();

    await expect(service.getFacilityMemberAvatarFile('fac-1', 'u-other-fa')).rejects.toThrow(NotFoundException);
    await expect(service.getFacilityMemberAvatarFile('fac-missing', 'u-other-fa')).rejects.toThrow(NotFoundException);
  });

  it('listFacilityRoles returns only active roles for the requested facility and ensures protected MAIN_FACILITY_ADMIN', async () => {
    const customRoles: any[] = [
      { id: 'r-rec', facilityId: 'fac-1', name: 'Receptionist', code: 'RECEPTIONIST', description: 'Front desk', permissions: ['APPOINTMENTS'], isSystem: false, isProtected: false, isActive: true },
      { id: 'r-old', facilityId: 'fac-1', name: 'Old Role', code: 'OLD_ROLE', description: 'Inactive', permissions: [], isSystem: false, isProtected: false, isActive: false },
      { id: 'r-fac2', facilityId: 'fac-2', name: 'Clinic Cashier', code: 'CLINIC_CASHIER', description: 'Other fac', permissions: [], isSystem: false, isProtected: false, isActive: true },
    ];
    const prisma: any = {
      facility: {
        findFirst: jest.fn(async ({ where }: any) => (where.id === 'fac-1' ? { id: 'fac-1', name: 'Metro General', facilityCode: 'FAC-1' } : null)),
      },
      facilityCustomRole: {
        findFirst: jest.fn(async ({ where }: any) =>
          customRoles.find((r) => r.facilityId === where.facilityId && r.code === where.code) || null,
        ),
        create: jest.fn(async ({ data }: any) => {
          const row = { id: `r-${customRoles.length + 1}`, ...data };
          customRoles.unshift(row);
          return row;
        }),
        findMany: jest.fn(async ({ where }: any) =>
          customRoles.filter((r) => r.facilityId === where.facilityId && r.isActive === where.isActive),
        ),
      },
    };
    const svc = new FacilityService({ db: prisma } as any, {} as any, { info: jest.fn(), warn: jest.fn(), error: jest.fn() } as any);
    const res = await svc.listFacilityRoles('fac-1');
    expect(res.roles.map((r: any) => r.code)).toEqual(['MAIN_FACILITY_ADMIN', 'RECEPTIONIST']);
    expect(res.roles.find((r: any) => r.code === 'MAIN_FACILITY_ADMIN')?.isProtected).toBe(true);
    await expect(svc.listFacilityRoles('fac-missing')).rejects.toThrow(NotFoundException);
  });
});
