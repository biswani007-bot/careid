import { ForbiddenException } from '@nestjs/common';
import * as bcrypt from 'bcrypt';
import { SuperAdminBootstrapService } from '../application/services/super-admin-bootstrap.service';
import { AuthService } from '../application/use-cases/auth.service';
import { JwtService } from '@nestjs/jwt';

describe('Super Admin Bootstrap & OTP Isolation', () => {
  it('creates missing SUPER_ADMIN account with bcrypt password hash in demo/staging mode', async () => {
    const configService: any = {
      get: jest.fn((key: string) => {
        if (key === 'NODE_ENV') return 'staging';
        if (key === 'SUPER_ADMIN_EMAIL') return 'superadmin@careid.test';
        if (key === 'SUPER_ADMIN_PASSWORD') return 'Admin123';
        return undefined;
      }),
    };

    const createdUser = { id: 'sa-1', email: 'superadmin@careid.test', status: 'ACTIVE' };
    const db: any = {
      role: { upsert: jest.fn().mockResolvedValue({ id: 'role-sa', name: 'SUPER_ADMIN' }) },
      user: {
        findUnique: jest.fn().mockResolvedValue(null),
        create: jest.fn().mockResolvedValue(createdUser),
      },
      userRole: {
        findFirst: jest.fn().mockResolvedValue(null),
        create: jest.fn().mockResolvedValue({ id: 'ur-1' }),
      },
    };

    const bootstrap = new SuperAdminBootstrapService(configService, db);
    await bootstrap.bootstrapIfEnabled();

    expect(db.user.create).toHaveBeenCalledTimes(1);
    const createData = db.user.create.mock.calls[0][0].data;
    expect(createData.email).toBe('superadmin@careid.test');
    expect(await bcrypt.compare('Admin123', createData.passwordHash)).toBe(true);
    expect(db.userRole.create).toHaveBeenCalledWith({
      data: { userId: 'sa-1', roleId: 'role-sa' },
    });
  });

  it('updates existing SUPER_ADMIN passwordHash with bcrypt in demo/staging mode', async () => {
    const configService: any = {
      get: jest.fn((key: string) => {
        if (key === 'NODE_ENV') return 'development';
        if (key === 'SUPER_ADMIN_EMAIL') return 'superadmin@careid.test';
        if (key === 'SUPER_ADMIN_PASSWORD') return 'Admin123';
        return undefined;
      }),
    };

    const existing = { id: 'sa-existing', email: 'superadmin@careid.test', status: 'ACTIVE' };
    const db: any = {
      role: { upsert: jest.fn().mockResolvedValue({ id: 'role-sa', name: 'SUPER_ADMIN' }) },
      user: {
        findUnique: jest.fn().mockResolvedValue(existing),
        update: jest.fn().mockResolvedValue(existing),
      },
      userRole: {
        findFirst: jest.fn().mockResolvedValue({ id: 'ur-1' }),
      },
    };

    const bootstrap = new SuperAdminBootstrapService(configService, db);
    await bootstrap.bootstrapIfEnabled();

    expect(db.user.update).toHaveBeenCalledTimes(1);
    const updateData = db.user.update.mock.calls[0][0].data;
    expect(await bcrypt.compare('Admin123', updateData.passwordHash)).toBe(true);
  });

  it('disables bootstrap completely in production mode', async () => {
    const configService: any = {
      get: jest.fn((key: string) => {
        if (key === 'NODE_ENV') return 'production';
        if (key === 'APP_ENV') return 'production';
        if (key === 'SUPER_ADMIN_EMAIL') return 'superadmin@careid.test';
        if (key === 'SUPER_ADMIN_PASSWORD') return 'Admin123';
        return undefined;
      }),
    };

    const db: any = {
      role: { upsert: jest.fn() },
      user: { findUnique: jest.fn(), create: jest.fn(), update: jest.fn() },
      userRole: { findFirst: jest.fn(), create: jest.fn() },
    };

    const bootstrap = new SuperAdminBootstrapService(configService, db);
    await bootstrap.bootstrapIfEnabled();

    expect(db.role.upsert).not.toHaveBeenCalled();
    expect(db.user.create).not.toHaveBeenCalled();
    expect(db.user.update).not.toHaveBeenCalled();
  });

  it('blocks ADMIN and SUPER_ADMIN accounts from demo OTP login while allowing passwordLogin', async () => {
    const passwordHash = await bcrypt.hash('Admin123', 10);
    const saUser = {
      id: 'sa-1',
      email: 'superadmin@careid.test',
      phone: '+16505550001',
      passwordHash,
      status: 'ACTIVE',
      userRoles: [{ roleId: 'role-sa', role: { id: 'role-sa', name: 'SUPER_ADMIN' } }],
    };

    const repo: any = {
      findUserWithProfiles: jest.fn().mockResolvedValue(saUser),
      findUserByIdentifier: jest.fn().mockResolvedValue(saUser),
      findUserRoles: jest.fn().mockResolvedValue(['SUPER_ADMIN']),
      createAuditLog: jest.fn().mockResolvedValue(undefined),
      createSession: jest.fn().mockResolvedValue({ id: 'sess-1' }),
      createRefreshToken: jest.fn().mockResolvedValue(undefined),
    };
    const jwtService = { sign: jest.fn().mockReturnValue('mock.jwt') } as unknown as JwtService;
    const configService: any = {
      get: jest.fn((key: string) => {
        if (key === 'DEMO_AUTH_ENABLED') return 'true';
        if (key === 'TEST_OTP_CODE') return '123456';
        if (key === 'JWT_SECRET') return 'test-secret';
        return null;
      }),
    };
    const rateLimiter: any = {
      checkRequestOtpLimit: jest.fn(),
      checkVerifyOtpLimit: jest.fn(),
    };

    const authService = new AuthService(repo, jwtService, configService, rateLimiter);

    await expect(
      authService.requestOtp({ phone: '+16505550001', role: 'PATIENT' }),
    ).rejects.toThrow(ForbiddenException);

    const loginRes = await authService.passwordLogin({
      identifier: 'superadmin@careid.test',
      password: 'Admin123',
    });
    expect(loginRes.data.access_token).toBe('mock.jwt');
    expect(loginRes.data.user.roles).toContain('SUPER_ADMIN');
  });
});
