import { Module } from '@nestjs/common';
import { PatientController } from './presentation/controllers/patient.controller';
import { PatientService } from './application/use-cases/patient.service';
import { NearbyHospitalsService } from './application/services/nearby-hospitals.service';
import { PatientRepository } from './infrastructure/database/patient.repository';
import { DatabaseModule } from '@database/database.module';
import { DoctorModule } from '@modules/doctor/doctor.module';

@Module({
  imports: [DatabaseModule, DoctorModule],
  controllers: [PatientController],
  providers: [
    PatientService,
    NearbyHospitalsService,
    {
      provide: 'IPatientRepository',
      useClass: PatientRepository,
    },
  ],
  exports: [PatientService],
})
export class PatientModule {}
