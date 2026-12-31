import { Module } from '@nestjs/common';
import { DatabaseModule } from '@database/database.module';
import { OpenDentalController } from './opendental.controller';
import { OpenDentalService } from './opendental.service';
import { OpenDentalCryptoService } from './opendental-crypto.service';
import { OpenDentalClientService } from './opendental-client.service';

@Module({
  imports: [DatabaseModule],
  controllers: [OpenDentalController],
  providers: [OpenDentalService, OpenDentalCryptoService, OpenDentalClientService],
  exports: [OpenDentalService],
})
export class OpenDentalModule {}
