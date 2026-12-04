import { Module } from '@nestjs/common';
import { DatabaseModule } from '@database/database.module';
import { GoogleWalletController } from './google-wallet.controller';
import { GoogleWalletService } from './google-wallet.service';

@Module({
  imports: [DatabaseModule],
  controllers: [GoogleWalletController],
  providers: [GoogleWalletService],
  exports: [GoogleWalletService],
})
export class GoogleWalletModule {}
