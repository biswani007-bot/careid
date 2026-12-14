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
import { PetModule } from '@modules/pet/pet.module';
import { DoctorPetController } from '@modules/pet/presentation/controllers/doctor-pet.controller';

@Module({
  imports: [DatabaseModule, QrModule, PetModule],

  // Register the literal /doctors/pets routes before the generic /doctors/:id profile lookup.
  controllers: [
    DoctorPublicMasterDataController,
    DoctorPetController,
    DoctorController,
    DoctorConsultationController,
    PrescriptionController,
  ],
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
