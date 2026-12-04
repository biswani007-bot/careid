import { Module } from '@nestjs/common';
import { DatabaseModule } from '@database/database.module';
import { DoctorModule } from '@modules/doctor/doctor.module';
import { LaboratoryController } from './laboratory.controller';
import { LaboratoryService } from './laboratory.service';
import { LaboratoryRepository } from './laboratory.repository';

@Module({
  imports: [DatabaseModule, DoctorModule],
  controllers: [LaboratoryController],
  providers: [LaboratoryService, LaboratoryRepository],
  exports: [LaboratoryService, LaboratoryRepository],
})
export class LaboratoryModule {}

