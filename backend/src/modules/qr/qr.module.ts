import { Module } from '@nestjs/common';
import { QrController } from './presentation/controllers/qr.controller';
import { QrPublicController } from './presentation/controllers/qr-public.controller';
import { QrPublicWebController } from './presentation/controllers/qr-public-web.controller';
import { QrService } from './application/use-cases/qr.service';
import { QrIdentityService } from './application/use-cases/qr-identity.service';
import { QrRepository } from './infrastructure/database/qr.repository';
import { QrPublicRateLimiterService } from './infrastructure/security/qr-public-rate-limiter.service';
import { DatabaseModule } from '@database/database.module';

@Module({
  imports: [DatabaseModule],
  controllers: [QrController, QrPublicController, QrPublicWebController],
  providers: [
    QrService,
    QrIdentityService,
    QrPublicRateLimiterService,
    {
      provide: 'IQrRepository',
      useClass: QrRepository,
    },
  ],
  exports: [QrService, QrIdentityService, QrPublicRateLimiterService],
})
export class QrModule {}
