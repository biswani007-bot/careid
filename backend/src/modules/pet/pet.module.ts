import { Module } from '@nestjs/common';
import { PetController } from './presentation/controllers/pet.controller';
import { PetService } from './application/use-cases/pet.service';
import { PetPhotoService } from './application/use-cases/pet-photo.service';
import { PetRepository } from './infrastructure/database/pet.repository';
import { DatabaseModule } from '../../database/database.module';

@Module({
  imports: [DatabaseModule],
  controllers: [PetController],
  providers: [
    PetService,
    PetPhotoService,
    {
      provide: 'IPetRepository',
      useClass: PetRepository,
    },
  ],
  exports: [PetService, PetPhotoService, 'IPetRepository'],
})
export class PetModule {}

