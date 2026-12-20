import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { ScheduleController } from './presentation/controllers/schedule.controller';
import { ShiftController } from './presentation/controllers/shift.controller';
import { HolidayController } from './presentation/controllers/holiday.controller';
import { QueueController } from './presentation/controllers/queue.controller';
import { ScheduleService } from './application/use-cases/schedule.service';
import { SlotEngineService } from './application/use-cases/slot-engine.service';
import { QueueEngineService } from './application/use-cases/queue-engine.service';
import { QueueAdvisoryService } from './application/use-cases/queue-advisory.service';
import { QueueGateway } from './application/use-cases/queue.gateway';
import { QueueNotificationService } from './application/use-cases/queue-notification.service';
import { GeminiDurationPredictionService } from './application/use-cases/gemini-duration-prediction.service';
import { GeminiEvaluationWorkerService } from './application/use-cases/gemini-evaluation-worker.service';
import { ScheduleRepository } from './infrastructure/database/schedule.repository';
import { DatabaseModule } from '@database/database.module';

@Module({
  imports: [DatabaseModule, JwtModule.register({})],
  controllers: [ScheduleController, ShiftController, HolidayController, QueueController],
  providers: [
    ScheduleService,
    SlotEngineService,
    QueueEngineService,
    QueueAdvisoryService,
    QueueGateway,
    QueueNotificationService,
    GeminiDurationPredictionService,
    GeminiEvaluationWorkerService,
    {
      provide: 'IScheduleRepository',
      useClass: ScheduleRepository,
    },
  ],
  exports: [
    ScheduleService,
    SlotEngineService,
    QueueEngineService,
    QueueAdvisoryService,
    QueueGateway,
    QueueNotificationService,
    GeminiDurationPredictionService,
    GeminiEvaluationWorkerService,
  ],
})
export class ScheduleModule {}
