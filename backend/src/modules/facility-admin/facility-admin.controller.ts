import {
  Controller,
  Get,
  Post,
  Put,
  Param,
  Query,
  Body,
  Req,
  Res,
  UseGuards,
  HttpCode,
  HttpStatus,
} from '@nestjs/common';
import type { Response } from 'express';
import { ApiTags, ApiBearerAuth, ApiOperation } from '@nestjs/swagger';
import { AuthGuard } from '@nestjs/passport';
import { RolesGuard } from '@modules/auth/infrastructure/guards/roles.guard';
import { Roles } from '@modules/auth/infrastructure/decorators/roles.decorator';
import { FacilityAdminService } from './facility-admin.service';

@ApiTags('Facility Admin')
@ApiBearerAuth()
@UseGuards(AuthGuard('jwt'), RolesGuard)
@Roles('FACILITY_ADMIN')
@Controller('facility-admin')
export class FacilityAdminController {
  constructor(private readonly service: FacilityAdminService) {}

  @Get('me')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get authenticated Facility Admin profile and assigned facility' })
  getMe(@Req() req: any) {
    return this.service.getMe(req.user?.userId || req.user?.id);
  }

  @Get('dashboard')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get facility-scoped dashboard statistics and activity' })
  getDashboard(@Req() req: any) {
    return this.service.getDashboard(req.user?.userId || req.user?.id);
  }

  @Get('doctors')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List doctors mapped to the authenticated Facility Admin facility' })
  getDoctors(@Req() req: any, @Query('search') search?: string) {
    return this.service.getDoctors(req.user?.userId || req.user?.id, search);
  }

  @Get('doctors/:doctorId')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get mapped doctor detail and facility-scoped statistics' })
  getDoctorDetail(@Req() req: any, @Param('doctorId') doctorId: string) {
    return this.service.getDoctorDetail(req.user?.userId || req.user?.id, doctorId);
  }

  @Get('doctors/:doctorId/schedule')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get read-only doctor schedule (day/week/month) scoped to assigned facility' })
  getDoctorSchedule(
    @Req() req: any,
    @Param('doctorId') doctorId: string,
    @Query('view') view?: 'day' | 'week' | 'month',
    @Query('date') date?: string,
  ) {
    return this.service.getDoctorSchedule(
      req.user?.userId || req.user?.id,
      doctorId,
      view === 'day' || view === 'month' ? view : 'week',
      date,
    );
  }

  @Get('appointments')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List facility-wide appointments with stats, filters, and pagination' })
  getAppointments(
    @Req() req: any,
    @Query('doctorId') doctorId?: string,
    @Query('patientId') patientId?: string,
    @Query('startDate') startDate?: string,
    @Query('endDate') endDate?: string,
    @Query('status') status?: string,
    @Query('search') search?: string,
    @Query('page') page?: string,
    @Query('limit') limit?: string,
  ) {
    return this.service.getAppointments(req.user?.userId || req.user?.id, {
      doctorId,
      patientId,
      startDate,
      endDate,
      status,
      search,
      page: page ? Number(page) : 1,
      limit: limit ? Number(limit) : 20,
    });
  }

  @Get('patients')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List patients associated with the assigned facility' })
  getPatients(@Req() req: any, @Query('search') search?: string) {
    return this.service.getPatients(req.user?.userId || req.user?.id, search);
  }

  @Get('patients/subjects')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List facility-scoped main patients, family members, and pets for selectors' })
  getPatientSubjects(@Req() req: any, @Query('search') search?: string) {
    return this.service.getPatientSubjects(req.user?.userId || req.user?.id, search);
  }

  @Get('patients/:subjectType/:subjectId/photo')
  @ApiOperation({ summary: 'Stream facility-scoped patient, family member, or pet profile photo' })
  async getSubjectPhoto(
    @Req() req: any,
    @Res() res: Response,
    @Param('subjectType') subjectType: string,
    @Param('subjectId') subjectId: string,
  ) {
    const normalized =
      subjectType === 'FAMILY_MEMBER' || subjectType === 'PET' ? subjectType : 'MAIN_PATIENT';
    const { buffer, contentType } = await this.service.getSubjectPhoto(
      req.user?.userId || req.user?.id,
      normalized,
      subjectId,
    );
    res.setHeader('Content-Type', contentType);
    res.setHeader('Cache-Control', 'private, max-age=300');
    res.send(buffer);
  }

  @Get('patients/:patientId')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get facility-scoped patient, family member, or pet detail' })
  getPatientDetail(
    @Req() req: any,
    @Param('patientId') patientId: string,
    @Query('subjectType') subjectType?: string,
  ) {
    const normalized =
      subjectType === 'FAMILY_MEMBER' || subjectType === 'PET' ? subjectType : 'MAIN_PATIENT';
    return this.service.getPatientDetail(req.user?.userId || req.user?.id, patientId, normalized);
  }

  @Get('health-records')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List health records strictly isolated to the selected subject within facility scope' })
  getHealthRecords(
    @Req() req: any,
    @Query('subjectType') subjectType?: string,
    @Query('subjectId') subjectId?: string,
  ) {
    const normalized =
      subjectType === 'MAIN_PATIENT' || subjectType === 'FAMILY_MEMBER' || subjectType === 'PET'
        ? subjectType
        : undefined;
    return this.service.getHealthRecords(req.user?.userId || req.user?.id, normalized, subjectId);
  }

  @Get('consultations')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List consultations for the assigned facility' })
  getConsultations(@Req() req: any) {
    return this.service.getConsultations(req.user?.userId || req.user?.id);
  }

  @Get('prescriptions')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List prescriptions for the assigned facility' })
  getPrescriptions(@Req() req: any) {
    return this.service.getPrescriptions(req.user?.userId || req.user?.id);
  }

  @Get('facility')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get assigned facility full details' })
  getOwnFacility(@Req() req: any) {
    return this.service.getOwnFacility(req.user?.userId || req.user?.id);
  }

  @Put('facility')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update assigned facility operational details (governance fields blocked)' })
  updateOwnFacility(@Req() req: any, @Body() body: Record<string, any>) {
    return this.service.updateOwnFacility(req.user?.userId || req.user?.id, body);
  }

  // ─── Office Chat ──────────────────────────────────────────────────────────

  @Get('chat/conversations')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List facility-scoped Office Chat conversations with unread counts' })
  getChatConversations(@Req() req: any) {
    return this.service.getChatConversations(req.user?.userId || req.user?.id);
  }

  @Get('chat/conversations/:conversationId/messages')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get messages in a facility-scoped Office Chat conversation' })
  getChatMessages(@Req() req: any, @Param('conversationId') conversationId: string) {
    return this.service.getChatMessages(req.user?.userId || req.user?.id, conversationId);
  }

  @Post('chat/conversations/:conversationId/messages')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Send a message in a facility-scoped Office Chat conversation' })
  sendChatMessage(
    @Req() req: any,
    @Param('conversationId') conversationId: string,
    @Body('content') content: string,
  ) {
    return this.service.sendChatMessage(req.user?.userId || req.user?.id, conversationId, content);
  }

  // ─── Support Tickets ──────────────────────────────────────────────────────

  @Get('support/tickets')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List support tickets for the authenticated Facility Admin' })
  getSupportTickets(@Req() req: any) {
    return this.service.getSupportTickets(req.user?.userId || req.user?.id);
  }

  @Post('support/tickets')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Create a support ticket for the assigned facility' })
  createSupportTicket(
    @Req() req: any,
    @Body() body: { subject: string; description: string; category?: string; priority?: string },
  ) {
    return this.service.createSupportTicket(req.user?.userId || req.user?.id, body);
  }

  @Post('support/tickets/:ticketId/reply')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Reply to a support ticket owned by the authenticated Facility Admin' })
  replySupportTicket(
    @Req() req: any,
    @Param('ticketId') ticketId: string,
    @Body('message') message: string,
  ) {
    return this.service.replySupportTicket(req.user?.userId || req.user?.id, ticketId, message);
  }
}
