import { Module } from '@nestjs/common';
import { MedicalRecordController, AttachmentController, ShareController } from './presentation/controllers/medical-record.controller';
import { EncounterController } from './presentation/controllers/encounter.controller';
import { DirectReportController } from './presentation/controllers/direct-report.controller';
import { MedicalRecordService } from './application/use-cases/medical-record.service';
import { DirectReportService } from './application/use-cases/direct-report.service';
import { MedicalRecordRepository } from './infrastructure/database/medical-record.repository';
import { DatabaseModule } from '@database/database.module';
import { QrModule } from '@modules/qr/qr.module';
import { DoctorModule } from '@modules/doctor/doctor.module';

@Module({
  imports: [DatabaseModule, QrModule, DoctorModule],

  controllers: [MedicalRecordController, AttachmentController, EncounterController, ShareController, DirectReportController],
  providers: [
    MedicalRecordService,
    DirectReportService,
    {
      provide: 'IMedicalRecordRepository',
      useClass: MedicalRecordRepository,
    },
  ],
  exports: [MedicalRecordService, DirectReportService],
})
export class MedicalRecordModule {}
