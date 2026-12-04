import { Module } from '@nestjs/common';
import { FacilityController, FacilityPublicController } from './presentation/controllers/facility.controller';
import { FacilityService } from './application/use-cases/facility.service';
import { FacilityRepository } from './infrastructure/database/facility.repository';
import { DatabaseModule } from '@database/database.module';
import { QrModule } from '@modules/qr/qr.module';

@Module({
  imports: [DatabaseModule, QrModule],

  controllers: [FacilityPublicController, FacilityController],
  providers: [
    FacilityService,
    {
      provide: 'IFacilityRepository',
      useClass: FacilityRepository,
    },
  ],
  exports: [FacilityService],
})
export class FacilityModule {}
