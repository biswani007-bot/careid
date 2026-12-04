import { Module } from '@nestjs/common';
import { DatabaseService } from './database.service';
import { ClinicalSubjectScopeService } from '@common/services/clinical-subject-scope.service';

@Module({
  providers: [DatabaseService, ClinicalSubjectScopeService],
  exports: [DatabaseService, ClinicalSubjectScopeService],
})
export class DatabaseModule {}
