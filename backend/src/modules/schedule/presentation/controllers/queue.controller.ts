import {
  Body,
  Controller,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  Patch,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { AuthGuard } from '@nestjs/passport';
import { RolesGuard } from '@modules/auth/infrastructure/guards/roles.guard';
import { Roles } from '@modules/auth/infrastructure/decorators/roles.decorator';
import { QueueEngineService } from '../../application/use-cases/queue-engine.service';
import { QueueAdvisoryService } from '../../application/use-cases/queue-advisory.service';
import { GeminiDurationPredictionService } from '../../application/use-cases/gemini-duration-prediction.service';
import { GeminiEvaluationWorkerService } from '../../application/use-cases/gemini-evaluation-worker.service';
import {
  ApplyOptimizationDto,
  BookWindowDto,
  LockQueueEntryDto,
  ReorderQueueEntryDto,
  SetQueuePriorityDto,
  UpdateQueueDelayDto,
  UpdateQueuePolicyDto,
  UpdateQueueStateDto,
  WalkInQueueDto,
} from '../dto/queue.dto';

@ApiTags('Smart Queue')
@Controller('queue')
@UseGuards(AuthGuard('jwt'), RolesGuard)
@ApiBearerAuth('JWT-Auth')
export class QueueController {
  constructor(
    private readonly queueEngine: QueueEngineService,
    private readonly advisoryService: QueueAdvisoryService,
    private readonly geminiPrediction: GeminiDurationPredictionService,
    private readonly geminiWorker: GeminiEvaluationWorkerService,
  ) {}

  @Post('book')
  @Roles('PATIENT', 'USER', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Book a flexible consultation window and receive a stable queue number & ETA range' })
  async bookWindow(@Req() req: any, @Body() dto: BookWindowDto) {
    return this.queueEngine.bookConsultationWindow(req.user, dto);
  }

  @Get('appointments/:appointmentId/status')
  @Roles('PATIENT', 'USER', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get privacy-safe live queue status for the authenticated patient appointment' })
  async getPatientQueueStatus(@Req() req: any, @Param('appointmentId') appointmentId: string) {
    return this.queueEngine.getPatientQueueStatus(req.user, appointmentId);
  }

  @Get('sessions/:slotId')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get full live queue session for a consultation window' })
  async getDoctorQueueSession(@Req() req: any, @Param('slotId') slotId: string) {
    return this.queueEngine.getDoctorQueueSession(req.user, slotId);
  }

  @Get('sessions/:slotId/advisory')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get optional non-PHI operational advisory for a consultation window queue' })
  async getSessionAdvisory(@Req() req: any, @Param('slotId') slotId: string) {
    const session = await this.queueEngine.getDoctorQueueSession(req.user, slotId);
    const waitingCount = session.entries.filter((e) =>
      ['SCHEDULED', 'CONFIRMED', 'CHECKED_IN', 'RESCHEDULED'].includes(e.status),
    ).length;
    const completedCount = session.entries.filter((e) => e.status === 'COMPLETED').length;
    const extendsBeyondWindow = session.entries.some((e) => e.extendsBeyondWindow);
    return this.advisoryService.getOperationalAdvisory({
      waitingCount,
      completedCount,
      delayMinutes: session.delayMinutes,
      averageDurationMinutes: 12,
      extendsBeyondWindow,
    });
  }

  @Get('sessions/:slotId/audit')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get immutable audit trail for a consultation window queue' })
  async getAuditEvents(@Req() req: any, @Param('slotId') slotId: string) {
    return this.queueEngine.getQueueAuditEvents(req.user, slotId);
  }

  @Patch('sessions/:slotId/policy')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update MANUAL/AUTONOMOUS mode and doctor-approved priority policies' })
  async updateQueuePolicy(
    @Req() req: any,
    @Param('slotId') slotId: string,
    @Body() dto: UpdateQueuePolicyDto,
  ) {
    return this.queueEngine.updateQueuePolicy(req.user, slotId, dto);
  }

  @Get('sessions/:slotId/optimization')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Preview explainable queue optimization recommendations without mutating state' })
  async previewOptimization(@Req() req: any, @Param('slotId') slotId: string) {
    return this.queueEngine.previewOptimization(req.user, slotId);
  }

  @Post('sessions/:slotId/optimization/apply')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Validate and apply a doctor-approved queue optimization plan' })
  async applyOptimization(
    @Req() req: any,
    @Param('slotId') slotId: string,
    @Body() dto: ApplyOptimizationDto,
  ) {
    return this.queueEngine.applyOptimization(req.user, slotId, dto);
  }

  @Patch('sessions/:slotId/state')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Start, pause, or complete a consultation window queue session' })
  async updateQueueState(@Req() req: any, @Param('slotId') slotId: string, @Body() dto: UpdateQueueStateDto) {
    return this.queueEngine.updateQueueState(req.user, slotId, dto);
  }

  @Patch('sessions/:slotId/delay')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Set doctor delay offset in minutes and recalculate queue ETAs' })
  async updateDelay(@Req() req: any, @Param('slotId') slotId: string, @Body() dto: UpdateQueueDelayDto) {
    return this.queueEngine.updateDelay(req.user, slotId, dto);
  }

  @Get('prediction-metrics')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get persisted Gemini lifecycle metrics, worker health, and thresholds (no API key exposed)' })
  async getPredictionMetrics() {
    return this.geminiWorker.getGlobalSummary();
  }

  @Get('sessions/:slotId/prediction-status')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get operational duration prediction and Gemini lifecycle status for a consultation window' })
  async getPredictionStatus(
    @Req() req: any,
    @Param('slotId') slotId: string,
    @Query('visitCategory') visitCategory?: string,
  ) {
    const session = await this.queueEngine.getDoctorQueueSession(req.user, slotId);
    return this.geminiPrediction.predictDuration({
      doctorProfileId: (session as any).doctorProfileId || slotId,
      visitCategory: visitCategory || 'GENERAL',
      consultationType: 'IN_PERSON',
      recentDelayMinutes: session.delayMinutes ?? 0,
      windowKey: slotId,
    });
  }

  @Post('sessions/:slotId/prediction-evaluate')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Run chronological Gemini duration evaluation and update activation gate for this doctor/category' })
  async evaluatePredictionLifecycle(
    @Req() req: any,
    @Param('slotId') slotId: string,
    @Query('visitCategory') visitCategory?: string,
  ) {
    const session = await this.queueEngine.getDoctorQueueSession(req.user, slotId);
    return this.geminiWorker.evaluateScopeWithLease(
      (session as any).doctorProfileId || slotId,
      visitCategory || 'GENERAL',
    );
  }

  @Post('sessions/:slotId/walk-in')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Admit a walk-in patient into the consultation window queue' })
  async addWalkIn(@Req() req: any, @Param('slotId') slotId: string, @Body() dto: WalkInQueueDto) {
    return this.queueEngine.addWalkIn(req.user, slotId, dto);
  }

  @Post('sessions/:slotId/entries/:appointmentId/check-in')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  async checkIn(@Req() req: any, @Param('slotId') slotId: string, @Param('appointmentId') appointmentId: string) {
    return this.queueEngine.checkInEntry(req.user, slotId, appointmentId);
  }

  @Post('sessions/:slotId/entries/:appointmentId/start')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  async startConsultation(
    @Req() req: any,
    @Param('slotId') slotId: string,
    @Param('appointmentId') appointmentId: string,
  ) {
    return this.queueEngine.startConsultation(req.user, slotId, appointmentId);
  }

  @Post('sessions/:slotId/entries/:appointmentId/complete')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  async completeConsultation(
    @Req() req: any,
    @Param('slotId') slotId: string,
    @Param('appointmentId') appointmentId: string,
  ) {
    return this.queueEngine.completeConsultation(req.user, slotId, appointmentId);
  }

  @Post('sessions/:slotId/entries/:appointmentId/no-show')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  async markNoShow(@Req() req: any, @Param('slotId') slotId: string, @Param('appointmentId') appointmentId: string) {
    return this.queueEngine.markNoShow(req.user, slotId, appointmentId);
  }

  @Post('sessions/:slotId/entries/:appointmentId/cancel')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  async cancelEntry(
    @Req() req: any,
    @Param('slotId') slotId: string,
    @Param('appointmentId') appointmentId: string,
    @Query('reason') reason?: string,
  ) {
    return this.queueEngine.cancelWindowBooking(req.user, slotId, appointmentId, reason);
  }

  @Patch('sessions/:slotId/entries/:appointmentId/reorder')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  async reorderEntry(
    @Req() req: any,
    @Param('slotId') slotId: string,
    @Param('appointmentId') appointmentId: string,
    @Body() dto: ReorderQueueEntryDto,
  ) {
    return this.queueEngine.reorderEntry(req.user, slotId, appointmentId, dto);
  }

  @Patch('sessions/:slotId/entries/:appointmentId/lock')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  async lockEntry(
    @Req() req: any,
    @Param('slotId') slotId: string,
    @Param('appointmentId') appointmentId: string,
    @Body() dto: LockQueueEntryDto,
  ) {
    return this.queueEngine.setEntryLock(req.user, slotId, appointmentId, dto);
  }

  @Patch('sessions/:slotId/entries/:appointmentId/priority')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  async setPriority(
    @Req() req: any,
    @Param('slotId') slotId: string,
    @Param('appointmentId') appointmentId: string,
    @Body() dto: SetQueuePriorityDto,
  ) {
    return this.queueEngine.setEntryPriority(req.user, slotId, appointmentId, dto);
  }
}
