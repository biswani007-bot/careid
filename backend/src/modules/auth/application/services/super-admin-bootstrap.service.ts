import { Injectable, Logger, OnModuleInit } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { RoleName, UserStatus } from '@prisma/client';
import * as bcrypt from 'bcrypt';
import { DatabaseService } from '@database/database.service';

@Injectable()
export class SuperAdminBootstrapService implements OnModuleInit {
  private readonly logger = new Logger(SuperAdminBootstrapService.name);

  constructor(
    private readonly configService: ConfigService,
    private readonly db: DatabaseService,
  ) {}

  async onModuleInit(): Promise<void> {
    await this.bootstrapIfEnabled();
  }

  private isProductionEnvironment(): boolean {
    const rawAppEnv = this.configService.get<string>('APP_ENV')?.trim().toLowerCase();
    const rawDepEnv = this.configService.get<string>('DEPLOYMENT_ENV')?.trim().toLowerCase();
    const rawNodeEnv = (this.configService.get<string>('NODE_ENV') || 'development')
      .trim()
      .toLowerCase();

    const eitherIsProduction = rawAppEnv === 'production' || rawDepEnv === 'production';
    const resolvedAppEnv = rawAppEnv || rawDepEnv;
    const isExplicitStagingOrTest =
      !eitherIsProduction && (resolvedAppEnv === 'staging' || resolvedAppEnv === 'test');

    return (
      eitherIsProduction || (!isExplicitStagingOrTest && rawNodeEnv === 'production')
    );
  }

  async bootstrapIfEnabled(): Promise<void> {
    if (this.isProductionEnvironment()) {
      this.logger.log(
        'Super Admin env bootstrap skipped: disabled in production environment.',
      );
      return;
    }

    const rawEmail = this.configService.get<string>('SUPER_ADMIN_EMAIL')?.trim();
    const rawPassword = this.configService.get<string>('SUPER_ADMIN_PASSWORD');

    if (!rawEmail || !rawPassword || rawPassword.trim().length === 0) {
      return;
    }

    const email = rawEmail.toLowerCase();

    try {
      const superAdminRole = await this.db.role.upsert({
        where: { name: RoleName.SUPER_ADMIN },
        update: {},
        create: {
          name: RoleName.SUPER_ADMIN,
          description: 'Super Administrator with full platform access',
        },
      });

      const passwordHash = await bcrypt.hash(rawPassword, 10);

      let user = await this.db.user.findUnique({
        where: { email },
      });

      if (!user) {
        const candidatePhone = '+16505550001';
        const phoneOwner = await this.db.user.findUnique({
          where: { phone: candidatePhone },
        });
        const assignedPhone = phoneOwner ? `superadmin:${email}` : candidatePhone;

        user = await this.db.user.create({
          data: {
            email,
            phone: assignedPhone,
            passwordHash,
            status: UserStatus.ACTIVE,
          },
        });
        this.logger.log(`Created demo/testing SUPER_ADMIN account for ${email}.`);
      } else {
        user = await this.db.user.update({
          where: { id: user.id },
          data: {
            passwordHash,
            status: UserStatus.ACTIVE,
          },
        });
        this.logger.log(`Initialized demo/testing SUPER_ADMIN credentials for ${email}.`);
      }

      const existingRole = await this.db.userRole.findFirst({
        where: {
          userId: user.id,
          roleId: superAdminRole.id,
        },
      });

      if (!existingRole) {
        await this.db.userRole.create({
          data: {
            userId: user.id,
            roleId: superAdminRole.id,
          },
        });
      }
    } catch (error: any) {
      this.logger.warn(
        `Super Admin bootstrap skipped or failed: ${error?.message || 'unknown error'}`,
      );
    }
  }
}
