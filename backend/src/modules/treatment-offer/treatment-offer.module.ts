import { Module } from '@nestjs/common';
import { DatabaseModule } from '@database/database.module';
import { ClearanceModule } from '@modules/clearance/clearance.module';
import { NotificationsModule } from '@modules/notifications/notifications.module';
import { TreatmentOfferController } from './presentation/controllers/treatment-offer.controller';
import { DoctorTreatmentOfferController } from './presentation/controllers/doctor-treatment-offer.controller';
import { PatientTreatmentOfferController } from './presentation/controllers/patient-treatment-offer.controller';
import { TreatmentOfferService } from './application/use-cases/treatment-offer.service';
import { TreatmentOfferRepository } from './infrastructure/database/treatment-offer.repository';

@Module({
  imports: [DatabaseModule, ClearanceModule, NotificationsModule],
  controllers: [
    TreatmentOfferController,
    DoctorTreatmentOfferController,
    PatientTreatmentOfferController,
  ],
  providers: [
    TreatmentOfferService,
    {
      provide: 'ITreatmentOfferRepository',
      useClass: TreatmentOfferRepository,
    },
  ],
  exports: [TreatmentOfferService, 'ITreatmentOfferRepository'],
})
export class TreatmentOfferModule {}

