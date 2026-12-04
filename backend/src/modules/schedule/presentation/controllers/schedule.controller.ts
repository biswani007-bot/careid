import {
  Controller, Post, Get, Put, Patch, Delete, Body, Param, Query, UseGuards, Req, HttpCode, HttpStatus,
} from '@nestjs/common';
import { ApiTags, ApiOperation, ApiResponse as SwaggerResponse, ApiBearerAuth, ApiParam, ApiQuery } from '@nestjs/swagger';
import { AuthGuard } from '@nestjs/passport';
import { RolesGuard } from '@modules/auth/infrastructure/guards/roles.guard';
import { Roles } from '@modules/auth/infrastructure/decorators/roles.decorator';
import { ScheduleService } from '../../application/use-cases/schedule.service';
import {
  CreateScheduleDto, GenerateSlotsDto, BlockScheduleDto, CreateLeaveBlockDto,
  CreateManualSlotDto, UpdateManualSlotDto,
} from '../dto/create-schedule.dto';
import {
  ScheduleFullResponseDto, GeneratedSlotResponseDto, ScheduleAuditLogResponseDto, ScheduleStatsResponseDto,
} from '../dto/schedule-response.dto';

@ApiTags('Schedules')
@Controller('schedules')
@UseGuards(AuthGuard('jwt'), RolesGuard)
@ApiBearerAuth('JWT-Auth')
export class ScheduleController {
  constructor(private readonly scheduleService: ScheduleService) {}

  @Post()
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN', 'DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Create a schedule profile (doctor / staff / facility)' })
  @SwaggerResponse({ status: 201, type: ScheduleFullResponseDto })
  async createSchedule(@Req() req: any, @Body() dto: CreateScheduleDto): Promise<ScheduleFullResponseDto> {
    return this.scheduleService.createSchedule(req.user, dto);
  }

  @Get()
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List schedule profiles (optionally filtered by doctorProfileId and isActive)' })
  @ApiQuery({ name: 'doctorProfileId', required: false, type: String })
  @ApiQuery({ name: 'isActive', required: false, type: Boolean })
  @SwaggerResponse({ status: 200, type: [ScheduleFullResponseDto] })
  async getSchedules(
    @Query('doctorProfileId') doctorProfileId?: string,
    @Query('isActive') isActive?: string,
  ): Promise<ScheduleFullResponseDto[]> {
    const activeFilter = isActive === undefined ? undefined : isActive === 'true';
    return this.scheduleService.getSchedules(doctorProfileId, activeFilter);
  }

  @Get('doctor/:doctorProfileId/availability')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get real bookable availability dates and slots for a doctor' })
  @ApiParam({ name: 'doctorProfileId', description: 'Doctor Profile UUID' })
  @ApiQuery({ name: 'fromDate', required: true, example: '2026-11-26' })
  @ApiQuery({ name: 'toDate', required: true, example: '2026-12-10' })
  @ApiQuery({ name: 'serviceId', required: false, type: String })
  @ApiQuery({ name: 'facilityId', required: false, type: String })
  async getDoctorAvailability(
    @Param('doctorProfileId') doctorProfileId: string,
    @Query('fromDate') fromDate: string,
    @Query('toDate') toDate: string,
    @Query('serviceId') serviceId?: string,
    @Query('facilityId') facilityId?: string,
  ) {
    return this.scheduleService.getDoctorAvailability(
      doctorProfileId,
      fromDate,
      toDate,
      serviceId,
      facilityId,
    );
  }

  @Get('search')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Search schedules by owner type, title, facility or doctor' })
  @ApiQuery({ name: 'q', required: true })
  @SwaggerResponse({ status: 200, type: [ScheduleFullResponseDto] })
  async searchSchedules(@Query('q') query: string): Promise<ScheduleFullResponseDto[]> {
    return this.scheduleService.searchSchedules(query);
  }

  @Get('statistics')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Platform-wide scheduling engine statistics' })
  @SwaggerResponse({ status: 200, type: ScheduleStatsResponseDto })
  async getStatistics(): Promise<ScheduleStatsResponseDto> {
    return this.scheduleService.getStatistics();
  }

  @Post('me/slots')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Create a manual appointment slot for the authenticated verified doctor' })
  @SwaggerResponse({ status: 201, type: GeneratedSlotResponseDto })
  async createManualSlot(@Req() req: any, @Body() dto: CreateManualSlotDto): Promise<GeneratedSlotResponseDto> {
    return this.scheduleService.createManualSlot(req.user, dto);
  }

  @Get('me/slots')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List manual and generated slots for the authenticated doctor' })
  async listMySlots(
    @Req() req: any,
    @Query('fromDate') fromDate?: string,
    @Query('toDate') toDate?: string,
    @Query('status') status?: string,
    @Query('source') source?: string,
    @Query('scheduleId') scheduleId?: string,
  ) {
    return this.scheduleService.listMySlots(req.user, { fromDate, toDate, status, source, scheduleId });
  }

  @Patch('me/slots/:slotId')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Edit an eligible unbooked manual/available slot' })
  @SwaggerResponse({ status: 200, type: GeneratedSlotResponseDto })
  async updateManualSlot(
    @Req() req: any,
    @Param('slotId') slotId: string,
    @Body() dto: UpdateManualSlotDto,
  ): Promise<GeneratedSlotResponseDto> {
    return this.scheduleService.updateManualSlot(req.user, slotId, dto);
  }

  @Delete('me/slots/:slotId')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Soft-cancel an eligible unbooked slot' })
  async cancelManualSlot(
    @Req() req: any,
    @Param('slotId') slotId: string,
    @Query('reason') reason?: string,
  ) {
    return this.scheduleService.cancelManualSlot(req.user, slotId, reason);
  }

  @Get(':id')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get schedule detail with working hours, exceptions, leave blocks' })
  @ApiParam({ name: 'id', description: 'Schedule ID' })
  @SwaggerResponse({ status: 200, type: ScheduleFullResponseDto })
  async getScheduleById(@Param('id') id: string): Promise<ScheduleFullResponseDto> {
    return this.scheduleService.getScheduleById(id);
  }

  @Put(':id')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN', 'DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update schedule profile and/or working hours' })
  @ApiParam({ name: 'id', description: 'Schedule ID' })
  @SwaggerResponse({ status: 200, type: ScheduleFullResponseDto })
  async updateSchedule(@Req() req: any, @Param('id') id: string, @Body() dto: Partial<CreateScheduleDto>): Promise<ScheduleFullResponseDto> {
    return this.scheduleService.updateSchedule(id, dto, req.user);
  }

  @Delete(':id')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Soft-delete a schedule profile' })
  @ApiParam({ name: 'id', description: 'Schedule ID' })
  @SwaggerResponse({ status: 200, description: 'Schedule soft-deleted' })
  async softDeleteSchedule(@Param('id') id: string): Promise<any> {
    return this.scheduleService.softDeleteSchedule(id);
  }

  @Post(':id/generate-slots')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Run slot generation engine for a date range' })
  @ApiParam({ name: 'id', description: 'Schedule ID' })
  @SwaggerResponse({ status: 200, description: 'Generated availability slots' })
  async generateSlots(@Req() req: any, @Param('id') id: string, @Body() dto: GenerateSlotsDto): Promise<any> {
    return this.scheduleService.generateSlots(id, dto, req.user);
  }

  @Get(':id/slots')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get generated slots for a schedule in a date range' })
  @ApiParam({ name: 'id', description: 'Schedule ID' })
  @ApiQuery({ name: 'fromDate', required: true, example: '2025-08-01' })
  @ApiQuery({ name: 'toDate', required: true, example: '2025-08-31' })
  @SwaggerResponse({ status: 200, type: [GeneratedSlotResponseDto] })
  async getSlots(
    @Req() req: any,
    @Param('id') id: string,
    @Query('fromDate') fromDate: string,
    @Query('toDate') toDate: string,
  ): Promise<GeneratedSlotResponseDto[]> {
    return this.scheduleService.getSlots(id, fromDate, toDate, req.user);
  }

  @Post(':id/block')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN', 'DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Add schedule exception (vacation, conference, emergency, etc.)' })
  @ApiParam({ name: 'id', description: 'Schedule ID' })
  @SwaggerResponse({ status: 200, type: ScheduleFullResponseDto })
  async blockSchedule(@Req() req: any, @Param('id') id: string, @Body() dto: BlockScheduleDto): Promise<ScheduleFullResponseDto> {
    return this.scheduleService.blockSchedule(id, dto, req.user);
  }

  @Post(':id/unblock')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN', 'DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Remove a schedule exception by its ID' })
  @ApiParam({ name: 'id', description: 'Schedule ID' })
  @ApiQuery({ name: 'exceptionId', required: true })
  @SwaggerResponse({ status: 200, type: ScheduleFullResponseDto })
  async unblockSchedule(@Req() req: any, @Param('id') id: string, @Query('exceptionId') exceptionId: string): Promise<ScheduleFullResponseDto> {
    return this.scheduleService.unblockSchedule(id, exceptionId, req.user);
  }

  @Post(':id/leave')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN', 'DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Add leave block (sick, casual, earned, emergency) to schedule' })
  @ApiParam({ name: 'id', description: 'Schedule ID' })
  @SwaggerResponse({ status: 200, type: ScheduleFullResponseDto })
  async addLeaveBlock(@Req() req: any, @Param('id') id: string, @Body() dto: CreateLeaveBlockDto): Promise<ScheduleFullResponseDto> {
    return this.scheduleService.addLeaveBlock(id, dto, req.user);
  }

  @Get(':id/history')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get full schedule audit & modification history' })
  @ApiParam({ name: 'id', description: 'Schedule ID' })
  @SwaggerResponse({ status: 200, type: [ScheduleAuditLogResponseDto] })
  async getHistory(@Param('id') id: string): Promise<ScheduleAuditLogResponseDto[]> {
    return this.scheduleService.getHistory(id);
  }
}
