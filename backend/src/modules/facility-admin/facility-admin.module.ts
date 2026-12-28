import { Module } from '@nestjs/common';
import { DatabaseModule } from '@database/database.module';
import { SupportModule } from '@modules/support/support.module';
import { FacilityAdminController } from './facility-admin.controller';
import { FacilityAdminService } from './facility-admin.service';

@Module({
  imports: [DatabaseModule, SupportModule],
  controllers: [FacilityAdminController],
  providers: [FacilityAdminService],
  exports: [FacilityAdminService],
})
export class FacilityAdminModule {}
