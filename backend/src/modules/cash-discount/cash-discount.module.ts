import { Module } from '@nestjs/common';
import { DatabaseModule } from '@database/database.module';
import { FacilityModule } from '@modules/facility/facility.module';
import { NotificationsModule } from '@modules/notifications/notifications.module';
import { CashDiscountService } from './application/use-cases/cash-discount.service';
import { CashDiscountController } from './presentation/controllers/cash-discount.controller';

@Module({
  imports: [DatabaseModule, FacilityModule, NotificationsModule],
  controllers: [CashDiscountController],
  providers: [CashDiscountService],
  exports: [CashDiscountService],
})
export class CashDiscountModule {}
