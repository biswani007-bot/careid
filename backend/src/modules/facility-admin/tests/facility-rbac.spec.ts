import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  NotFoundException,
} from '@nestjs/common';
import { FacilityAdminService } from '../facility-admin.service';
import { FACILITY_MODULE_KEYS } from '../facility-rbac';
import { OpenDentalService } from '@modules/opendental/opendental.service';

describe('Facility Admin Dynamic Roles & RBAC', () => {
  function makeHarness() {
    const users: any[] = [
      { id: 'u-main', fullName: 'Main Admin', email: 'main@fac1.test', phone: '+10000000001', status: 'ACTIVE' },
      { id: 'u-mgr1', fullName: 'Mgr One', email: 'mgr1@fac1.test', phone: '+10000000002', status: 'ACTIVE' },
      { id: 'u-mgr2', fullName: 'Mgr Two', email: 'mgr2@fac1.test', phone: '+10000000003', status: 'ACTIVE' },
      { id: 'u-fac2-mgr', fullName: 'Other Fac Mgr', email: 'mgr@fac2.test', phone: '+10000000004', status: 'ACTIVE' },
    ];
    const facilities: any[] = [
      { id: 'fac-1', name: 'Metro General', facilityCode: 'FAC-1', adminLoginEmail: 'legacy@fac1.test', isDeleted: false, departments: [], licenses: [], accreditations: [], documents: [] },
      { id: 'fac-2', name: 'Other Clinic', facilityCode: 'FAC-2', adminLoginEmail: 'legacy@fac2.test', isDeleted: false, departments: [], licenses: [], accreditations: [], documents: [] },
    ];
    const customRoles: any[] = [];
    const memberships: any[] = [
      { id: 'm-main', facilityId: 'fac-1', userId: 'u-main', facilityRole: 'MAIN_FACILITY_ADMIN', customRoleId: null, permissions: [], isActive: true, createdAt: new Date() },
      { id: 'm-mgr1', facilityId: 'fac-1', userId: 'u-mgr1', facilityRole: 'FACILITY_MANAGER', customRoleId: null, permissions: [], isActive: true, createdAt: new Date() },
      { id: 'm-mgr2', facilityId: 'fac-1', userId: 'u-mgr2', facilityRole: 'FACILITY_MANAGER', customRoleId: null, permissions: ['APPOINTMENTS', 'OPENDENTAL'], isActive: true, createdAt: new Date() },
      { id: 'm-fac2-mgr', facilityId: 'fac-2', userId: 'u-fac2-mgr', facilityRole: 'FACILITY_MANAGER', customRoleId: null, permissions: [], isActive: true, createdAt: new Date() },
    ];
    const auditLogs: any[] = [];

    const prisma: any = {
      user: {
        findUnique: jest.fn(async ({ where }: any) => users.find((u) => u.id === where.id) || null),
        findFirst: jest.fn(async ({ where }: any) =>
          users.find((u) => u.email.toLowerCase() === String(where.email?.equals || where.email || '').toLowerCase()) || null,
        ),
      },
      facility: {
        findFirst: jest.fn(async ({ where }: any) =>
          facilities.find(
            (f) =>
              !f.isDeleted &&
              String(where.adminLoginEmail?.equals || where.adminLoginEmail || '').toLowerCase() === f.adminLoginEmail.toLowerCase(),
          ) || null,
        ),
      },
      facilityCustomRole: {
        findFirst: jest.fn(async ({ where }: any) =>
          customRoles.find((r) => {
            if (where.id && r.id !== where.id) return false;
            if (where.facilityId && r.facilityId !== where.facilityId) return false;
            if (where.code && r.code !== where.code) return false;
            if (where.isActive !== undefined && r.isActive !== where.isActive) return false;
            if (where.OR) {
              return where.OR.some((cond: any) => {
                if (cond.code && r.code === cond.code) return true;
                if (cond.name?.equals && r.name.toLowerCase() === cond.name.equals.toLowerCase()) return true;
                return false;
              });
            }
            return true;
          }) || null,
        ),
        findMany: jest.fn(async ({ where }: any) =>
          customRoles.filter((r) => r.facilityId === where.facilityId && (where.isActive === undefined || r.isActive === where.isActive)),
        ),
        create: jest.fn(async ({ data }: any) => {
          const row = { id: `role-${customRoles.length + 1}`, createdAt: new Date(), updatedAt: new Date(), ...data };
          customRoles.push(row);
          return row;
        }),
        update: jest.fn(async ({ where, data }: any) => {
          const row = customRoles.find((r) => r.id === where.id);
          if (row) Object.assign(row, data);
          return row;
        }),
      },
      facilityMembership: {
        findFirst: jest.fn(async ({ where }: any) => {
          const m = memberships.find((row) => {
            if (where.id && row.id !== where.id) return false;
            if (where.userId && row.userId !== where.userId) return false;
            if (where.facilityId && row.facilityId !== where.facilityId) return false;
            if (where.isActive !== undefined && row.isActive !== where.isActive) return false;
            return true;
          });
          if (!m) return null;
          return {
            ...m,
            customRole: m.customRoleId ? customRoles.find((r) => r.id === m.customRoleId) || null : null,
            facility: facilities.find((f) => f.id === m.facilityId),
            user: users.find((u) => u.id === m.userId),
          };
        }),
        findMany: jest.fn(async ({ where }: any) =>
          memberships
            .filter(
              (m) =>
                m.facilityId === where.facilityId &&
                (where.isActive === undefined || m.isActive === where.isActive) &&
                (!where.facilityRole || m.facilityRole === where.facilityRole) &&
                (where.customRoleId === undefined || m.customRoleId === where.customRoleId),
            )
            .map((m) => ({ ...m, user: users.find((u) => u.id === m.userId) })),
        ),
        count: jest.fn(async ({ where }: any) =>
          memberships.filter(
            (m) =>
              m.facilityId === where.facilityId &&
              m.customRoleId === where.customRoleId &&
              m.isActive === where.isActive,
          ).length,
        ),
        update: jest.fn(async ({ where, data }: any) => {
          const m = memberships.find((row) => row.id === where.id);
          if (m) Object.assign(m, data);
          return m;
        }),
        updateMany: jest.fn(async ({ where, data }: any) => {
          for (const m of memberships) {
            if (where.facilityId && m.facilityId !== where.facilityId) continue;
            if (where.facilityRole && m.facilityRole !== where.facilityRole) continue;
            if (where.customRoleId !== undefined && m.customRoleId !== where.customRoleId) continue;
            Object.assign(m, data);
          }
          return { count: 0 };
        }),
      },
      facilityAuditLog: {
        create: jest.fn(async ({ data }: any) => auditLogs.push(data)),
      },
      doctorFacility: { findMany: jest.fn(async () => []) },
      appointment: { findMany: jest.fn(async () => []), count: jest.fn(async () => 0) },
      conversation: { findMany: jest.fn(async () => []) },
    };

    const service = new FacilityAdminService(prisma);
    const openDentalService = new OpenDentalService(
      prisma,
      { mask: () => '****', decrypt: () => '' } as any,
      {} as any,
    );
    return { service, openDentalService, memberships, customRoles, auditLogs };
  }

  it('Main Facility Admin always receives all 12 configurable module permissions even with empty array', async () => {
    const { service } = makeHarness();
    const me = await service.getMe('u-main');
    expect(me.user.facilityRole).toBe('MAIN_FACILITY_ADMIN');
    expect(me.user.permissions).toEqual([...FACILITY_MODULE_KEYS]);
    expect(me.user.permissions).toHaveLength(12);
    expect((me.user.permissions as string[])).not.toContain('PROFILE');
  });

  it('New Facility Manager has no optional module access and receives 403 on module APIs', async () => {
    const { service } = makeHarness();
    const me = await service.getMe('u-mgr1');
    expect(me.user.facilityRole).toBe('FACILITY_MANAGER');
    expect(me.user.permissions).toEqual([]);

    await expect(service.getDashboard('u-mgr1')).rejects.toThrow(ForbiddenException);
    await expect(service.getDoctors('u-mgr1')).rejects.toThrow(ForbiddenException);
    await expect(service.getAppointments('u-mgr1', {})).rejects.toThrow(ForbiddenException);
    await expect(service.getOwnFacility('u-mgr1')).rejects.toThrow(ForbiddenException);
    await expect(service.getChatConversations('u-mgr1')).rejects.toThrow(ForbiddenException);
    await expect(service.getSupportTickets('u-mgr1')).rejects.toThrow(ForbiddenException);
  });

  it('creates custom roles, prevents duplicates, updates permissions independently, and enforces safe delete', async () => {
    const { service, memberships } = makeHarness();

    const listInit = await service.getRbacRoles('u-main');
    expect(listInit.roles.map((r: any) => r.code)).toEqual(['MAIN_FACILITY_ADMIN', 'FACILITY_MANAGER']);
    expect(listInit.availableModules).toHaveLength(12);
    expect(listInit.availableModules.some((m: any) => m.key === 'PROFILE')).toBe(false);

    const mgrRole = listInit.roles.find((r: any) => r.code === 'FACILITY_MANAGER');
    expect(mgrRole.isSystem).toBe(false);
    expect(mgrRole.isProtected).toBe(false);
    // Orphan legacy memberships were linked to dynamic FACILITY_MANAGER role
    expect(mgrRole.memberCount).toBe(2);
    // Cannot delete while assigned to active members
    await expect(service.deleteRbacRole('u-main', mgrRole.id)).rejects.toThrow(ConflictException);

    const mainRole = listInit.roles.find((r: any) => r.code === 'MAIN_FACILITY_ADMIN');
    expect(mainRole.isSystem).toBe(true);
    expect(mainRole.isProtected).toBe(true);
    await expect(service.updateRbacRolePermissions('u-main', mainRole.id, [])).rejects.toThrow(ForbiddenException);
    await expect(service.deleteRbacRole('u-main', mainRole.id)).rejects.toThrow(ForbiddenException);

    // Non-main admin cannot create or edit roles
    await expect(service.createRbacRole('u-mgr1', { name: 'Hacker' })).rejects.toThrow(ForbiddenException);

    // Create two independent custom roles
    const receptionist = await service.createRbacRole('u-main', { name: 'Receptionist', description: 'Front desk' });
    const accountant = await service.createRbacRole('u-main', { name: 'Accountant', description: 'Billing' });
    await expect(service.createRbacRole('u-main', { name: 'receptionist' })).rejects.toThrow(ConflictException);

    await service.updateRbacRolePermissions('u-main', receptionist.id, ['APPOINTMENTS', 'SUPPORT']);
    await service.updateRbacRolePermissions('u-main', accountant.id, ['DASHBOARD']);

    // Assign mgr1 to Receptionist custom role
    memberships.find((m) => m.id === 'm-mgr1')!.customRoleId = receptionist.id;
    const me1 = await service.getMe('u-mgr1');
    expect(me1.user.customRoleName).toBe('Receptionist');
    expect(me1.user.permissions).toEqual(['APPOINTMENTS', 'SUPPORT']);

    // Cannot delete role while assigned to active member
    await expect(service.deleteRbacRole('u-main', receptionist.id)).rejects.toThrow(ConflictException);

    // Unused custom role can be safely soft-deleted
    const deleted = await service.deleteRbacRole('u-main', accountant.id);
    expect(deleted.deleted).toBe(true);
  });

  it('rejects restricting Main Admin, cross-facility targets, and invalid keys', async () => {
    const { service } = makeHarness();
    await expect(service.updateRbacMemberPermissions('u-main', 'm-main', [])).rejects.toThrow(ForbiddenException);
    await expect(service.updateRbacMemberPermissions('u-main', 'm-fac2-mgr', ['DASHBOARD'])).rejects.toThrow(NotFoundException);
    await expect(service.updateRbacMemberPermissions('u-main', 'm-mgr1', ['INVALID_KEY'])).rejects.toThrow(BadRequestException);
  });

  it('OpenDental allows membership MAIN_FACILITY_ADMIN and permitted role, blocks unpermitted role', async () => {
    const { openDentalService } = makeHarness();

    const mainCtx = await openDentalService.resolveAuthorizedFacility('u-main', ['FACILITY_ADMIN']);
    expect(mainCtx.facilityId).toBe('fac-1');

    const mgr2Ctx = await openDentalService.resolveAuthorizedFacility('u-mgr2', ['FACILITY_ADMIN']);
    expect(mgr2Ctx.facilityId).toBe('fac-1');

    await expect(openDentalService.resolveAuthorizedFacility('u-mgr1', ['FACILITY_ADMIN'])).rejects.toThrow(ForbiddenException);
  });

  it('blocks Facility Manager, Receptionist, and custom roles containing "Admin" in name from all RBAC APIs', async () => {
    const { service, memberships } = makeHarness();
    const rolesInit = await service.getRbacRoles('u-main');
    const receptionist = await service.createRbacRole('u-main', { name: 'Receptionist' });
    const subAdmin = await service.createRbacRole('u-main', { name: 'Sub Admin' });

    // Assign mgr1 -> Receptionist, mgr2 -> Sub Admin (even with inconsistent facilityRole)
    memberships.find((m) => m.id === 'm-mgr1')!.customRoleId = receptionist.id;
    const m2 = memberships.find((m) => m.id === 'm-mgr2')!;
    m2.customRoleId = subAdmin.id;
    m2.facilityRole = 'MAIN_FACILITY_ADMIN';

    const meRec = await service.getMe('u-mgr1');
    const meSub = await service.getMe('u-mgr2');
    expect(meRec.user.facilityRole).toBe('FACILITY_MANAGER');
    expect(meSub.user.facilityRole).toBe('FACILITY_MANAGER');

    const anyRoleId = rolesInit.roles.find((r: any) => r.code === 'FACILITY_MANAGER').id;
    for (const uid of ['u-mgr1', 'u-mgr2']) {
      await expect(service.getRbacRoles(uid)).rejects.toThrow(ForbiddenException);
      await expect(service.createRbacRole(uid, { name: 'Unauthorized Role' })).rejects.toThrow(ForbiddenException);
      await expect(service.updateRbacRolePermissions(uid, anyRoleId, ['DASHBOARD'])).rejects.toThrow(ForbiddenException);
      await expect(service.deleteRbacRole(uid, anyRoleId)).rejects.toThrow(ForbiddenException);
      await expect(service.listMyFacilityMembers(uid)).rejects.toThrow(ForbiddenException);
      await expect(
        service.addMyFacilityMember(uid, {
          fullName: 'X',
          phone: '+15550009999',
          email: 'x@fac1.test',
          facilityRole: 'FACILITY_MANAGER',
        }),
      ).rejects.toThrow(ForbiddenException);
      await expect(service.getRbacRoleMembers(uid, anyRoleId)).rejects.toThrow(ForbiddenException);
    }
  });

  it('getRbacRoleMembers returns role-filtered members, includes legacy MAIN_FACILITY_ADMIN, and rejects cross-facility/missing roles', async () => {
    const { service, memberships } = makeHarness();
    const rolesInit = await service.getRbacRoles('u-main');
    const mainRole = rolesInit.roles.find((r: any) => r.code === 'MAIN_FACILITY_ADMIN');
    const receptionist = await service.createRbacRole('u-main', { name: 'Receptionist' });
    const accountant = await service.createRbacRole('u-main', { name: 'Accountant' });

    memberships.find((m) => m.id === 'm-mgr1')!.customRoleId = receptionist.id;

    // Receptionist returns only mgr1
    const recRes = await service.getRbacRoleMembers('u-main', receptionist.id);
    expect(recRes.totalCount).toBe(1);
    expect(recRes.members[0].email).toBe('mgr1@fac1.test');
    expect(recRes.members[0].customRoleName).toBe('Receptionist');

    // Accountant (zero members) returns empty array
    const accRes = await service.getRbacRoleMembers('u-main', accountant.id);
    expect(accRes.totalCount).toBe(0);
    expect(accRes.members).toEqual([]);

    // Main Facility Admin includes m-main even with customRoleId = null
    const mainRes = await service.getRbacRoleMembers('u-main', mainRole.id);
    expect(mainRes.members.some((m: any) => m.email === 'main@fac1.test')).toBe(true);

    // Invalid / cross-facility role ID rejected with NotFoundException
    await expect(service.getRbacRoleMembers('u-main', 'role-does-not-exist')).rejects.toThrow(NotFoundException);
  });

  it('keeps own Profile accessible regardless of role permissions and ignores legacy PROFILE key safely', async () => {
    const { service, memberships } = makeHarness();
    const accountant = await service.createRbacRole('u-main', { name: 'Accountant' });

    // Legacy DB row containing PROFILE alongside DASHBOARD keeps DASHBOARD without error
    const updated = await service.updateRbacRolePermissions('u-main', accountant.id, ['DASHBOARD', 'PROFILE']);
    expect(updated.permissions).toEqual(['DASHBOARD']);

    // Facility Manager with zero configurable permissions can still access own profile
    memberships.find((m) => m.id === 'm-mgr1')!.permissions = [];
    const meMgr = await service.getMe('u-mgr1');
    expect(meMgr.user.id).toBe('u-mgr1');
    expect(meMgr.user.permissions).toEqual([]);
  });
});
