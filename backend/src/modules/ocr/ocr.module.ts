import { Module } from '@nestjs/common';
import { OCRController } from './presentation/controllers/ocr.controller';
import { OCRJobService } from './application/use-cases/ocr.service';
import { PrismaOcrRepository } from './infrastructure/database/ocr.repository';
import { OcrWorkerClient } from './infrastructure/clients/ocr-worker.client';
import { GeminiOcrClient } from './infrastructure/clients/gemini-ocr.client';
import { DatabaseModule } from '@database/database.module';
import { StorageModule } from '@modules/storage/storage.module';

@Module({
  imports: [DatabaseModule, StorageModule],
  controllers: [OCRController],
  providers: [
    OCRJobService,
    OcrWorkerClient,
    GeminiOcrClient,
    {
      provide: 'IOcrRepository',
      useClass: PrismaOcrRepository,
    },
  ],
  exports: [OCRJobService, OcrWorkerClient, GeminiOcrClient],
})
export class OcrModule {}
