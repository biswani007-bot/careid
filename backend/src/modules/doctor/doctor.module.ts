import { Module } from '@nestjs/common';
import { DoctorController, DoctorPublicMasterDataController } from './presentation/controllers/doctor.controller';
import { DoctorConsultationController } from './presentation/controllers/doctor-consultation.controller';
import { PrescriptionController } from './presentation/controllers/prescription.controller';
import { DoctorService } from './application/use-cases/doctor.service';
import { DoctorConsultationService } from './application/use-cases/doctor-consultation.service';
import { DoctorPatientAccessService } from './application/services/doctor-patient-access.service';
import { DoctorRepository } from './infrastructure/database/doctor.repository';
import { DatabaseModule } from '@database/database.module';
import { QrModule } from '@modules/qr/qr.module';

@Module({
  imports: [DatabaseModule, QrModule],

  controllers: [DoctorPublicMasterDataController, DoctorController, DoctorConsultationController, PrescriptionController],
  providers: [
    DoctorService,
    DoctorConsultationService,
    DoctorPatientAccessService,
    {
      provide: 'IDoctorRepository',
      useClass: DoctorRepository,
    },
  ],
  exports: [DoctorService, DoctorConsultationService, DoctorPatientAccessService],
})
export class DoctorModule {}
