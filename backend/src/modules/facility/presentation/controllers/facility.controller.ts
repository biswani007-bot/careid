import {
  Controller, Post, Get, Put, Delete, Body, Param, Query, UseGuards, Req, Res,
  HttpCode, HttpStatus, UseInterceptors, UploadedFile,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import type { Response } from 'express';
import { ApiTags, ApiOperation, ApiResponse as SwaggerResponse, ApiBearerAuth, ApiParam, ApiQuery } from '@nestjs/swagger';
import { AuthGuard } from '@nestjs/passport';
import { RolesGuard } from '@modules/auth/infrastructure/guards/roles.guard';
import { Roles } from '@modules/auth/infrastructure/decorators/roles.decorator';
import { FacilityService } from '../../application/use-cases/facility.service';
import {
  RegisterFacilityDto, CreateDepartmentDto, CreateRoomDto, AddFacilityLicenseDto,
  AddFacilityAccreditationDto, AttachFacilityDocumentDto, AssignDoctorToFacilityDto, FacilityActionDto,
  AddFacilityMemberDto,
} from '../dto/register-facility.dto';
import {
  FacilityFullResponseDto, FullDepartmentResponseDto, RoomResponseDto,
  FacilityDocumentResponseDto, FacilityHistoryItemDto, FacilityStatsResponseDto,
} from '../dto/facility-response.dto';
import { FacilityResponseDto, DepartmentResponseDto } from '../dto/facility.dto';
import { DoctorProfileResponseDto } from '../../../../modules/doctor/presentation/dto/doctor-profile.dto';

@ApiTags('Facilities Public')
@Controller('facilities')
export class FacilityPublicController {
  constructor(private readonly facilityService: FacilityService) {}

  @Get()
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List all registered facility profiles' })
  @ApiQuery({ name: 'page', required: false, type: Number, description: 'Page number (default: 1)' })
  @ApiQuery({ name: 'limit', required: false, type: Number, description: 'Items per page (max: 100, default: 50)' })
  @SwaggerResponse({ status: 200, type: [FacilityFullResponseDto] })
  async getFacilities(
    @Query('page') page?: number,
    @Query('limit') limit?: number,
  ): Promise<FacilityFullResponseDto[]> {
    return this.facilityService.getFacilities(page ? Number(page) : 1, limit ? Number(limit) : 50);
  }
}

@ApiTags('Facilities')
@Controller('facilities')
@UseGuards(AuthGuard('jwt'), RolesGuard)
@ApiBearerAuth('JWT-Auth')
export class FacilityController {
  constructor(private readonly facilityService: FacilityService) {}

  @Post()
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Register/Create a facility profile in Master Registry' })
  @SwaggerResponse({ status: 201, type: FacilityFullResponseDto })
  async registerFacility(@Req() req: any, @Body() dto: RegisterFacilityDto): Promise<FacilityFullResponseDto> {
    return this.facilityService.registerFacility(req.user.userId, dto);
  }

  @Get('search')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Enterprise facility search (by name, code, city, type)' })
  @ApiQuery({ name: 'q', required: true })
  @SwaggerResponse({ status: 200, type: [FacilityFullResponseDto] })
  async searchFacilities(@Query('q') query: string): Promise<FacilityFullResponseDto[]> {
    return this.facilityService.searchFacilities(query);
  }

  @Get('statistics')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get platform-wide facility directory statistics' })
  @SwaggerResponse({ status: 200, type: FacilityStatsResponseDto })
  async getStatistics(): Promise<FacilityStatsResponseDto> {
    return this.facilityService.getStatistics();
  }

  @Get(':id')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get complete facility details' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @SwaggerResponse({ status: 200, type: FacilityFullResponseDto })
  async getFacilityById(@Param('id') id: string): Promise<FacilityFullResponseDto> {
    return this.facilityService.getFacilityById(id);
  }

  @Put(':id')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update facility details' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @SwaggerResponse({ status: 200, type: FacilityFullResponseDto })
  async updateFacility(
    @Req() req: any,
    @Param('id') id: string,
    @Body() dto: Partial<RegisterFacilityDto>,
  ): Promise<FacilityFullResponseDto> {
    return this.facilityService.updateFacility(id, dto, req.user);
  }

  @Delete(':id')
  @Roles('ADMIN', 'SUPER_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Soft-delete a facility' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @SwaggerResponse({ status: 200, description: 'Facility soft-deleted' })
  async softDeleteFacility(@Param('id') id: string): Promise<any> {
    return this.facilityService.softDeleteFacility(id);
  }

  @Post(':id/verify')
  @Roles('ADMIN', 'SUPER_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Approve & verify facility registration' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @SwaggerResponse({ status: 200, type: FacilityFullResponseDto })
  async verifyFacility(@Req() req: any, @Param('id') id: string, @Body() dto: FacilityActionDto): Promise<FacilityFullResponseDto> {
    return this.facilityService.verifyFacility(id, dto, req.user.userId);
  }

  @Post(':id/suspend')
  @Roles('ADMIN', 'SUPER_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Suspend facility registration' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @SwaggerResponse({ status: 200, type: FacilityFullResponseDto })
  async suspendFacility(@Req() req: any, @Param('id') id: string, @Body() dto: FacilityActionDto): Promise<FacilityFullResponseDto> {
    return this.facilityService.suspendFacility(id, dto, req.user.userId);
  }

  @Post(':id/restore')
  @Roles('ADMIN', 'SUPER_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Restore suspended facility registration' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @SwaggerResponse({ status: 200, type: FacilityFullResponseDto })
  async restoreFacility(@Req() req: any, @Param('id') id: string, @Body() dto: FacilityActionDto): Promise<FacilityFullResponseDto> {
    return this.facilityService.restoreFacility(id, dto, req.user.userId);
  }

  @Post(':id/generate-qr')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Generate Facility Digital Identity QR token' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @SwaggerResponse({ status: 200, description: 'Generated QR Token details' })
  async generateQr(@Req() req: any, @Param('id') id: string): Promise<any> {
    return this.facilityService.generateQr(req.user.userId, id);
  }

  @Get(':id/chargemaster')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get facility procedure chargemaster and standard pricing schedule (Phase 9)' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @SwaggerResponse({ status: 200, description: 'Facility chargemaster catalogue' })
  async getChargemaster(@Param('id') id: string) {
    return this.facilityService.getChargemaster(id);
  }

  @Post(':id/chargemaster')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Configure or override procedure price for a facility' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @SwaggerResponse({ status: 201, description: 'Facility procedure price configured' })
  async setFacilityProcedurePrice(
    @Param('id') id: string,
    @Body() dto: { procedureCode: string; price: number; currency?: string; effectiveFrom?: string; effectiveTo?: string },
  ) {
    return this.facilityService.setFacilityProcedurePrice(id, dto);
  }

  @Get(':id/procedures/:code/price')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get active procedure price for a specific facility' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @ApiParam({ name: 'code', description: 'CPT or Procedure Code' })
  @SwaggerResponse({ status: 200, description: 'Effective procedure price details' })
  async getFacilityProcedurePrice(
    @Param('id') id: string,
    @Param('code') code: string,
  ) {
    return this.facilityService.getFacilityProcedurePrice(id, code);
  }

  @Get(':id/departments')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List facility departments' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @SwaggerResponse({ status: 200, type: [FullDepartmentResponseDto] })
  async getDepartments(@Param('id') id: string): Promise<FullDepartmentResponseDto[]> {
    return this.facilityService.getDepartments(id);
  }

  @Post(':id/departments')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Create facility department' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @SwaggerResponse({ status: 201, type: FullDepartmentResponseDto })
  async createDepartment(@Param('id') id: string, @Body() dto: CreateDepartmentDto): Promise<FullDepartmentResponseDto> {
    return this.facilityService.createDepartment(id, dto);
  }

  @Get(':id/rooms')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List facility rooms' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @SwaggerResponse({ status: 200, type: [RoomResponseDto] })
  async getRooms(@Param('id') id: string): Promise<RoomResponseDto[]> {
    return this.facilityService.getRooms(id);
  }

  @Post(':id/rooms')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Create facility room' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @SwaggerResponse({ status: 201, type: RoomResponseDto })
  async createRoom(@Param('id') id: string, @Body() dto: CreateRoomDto): Promise<RoomResponseDto> {
    return this.facilityService.createRoom(id, dto);
  }

  @Post(':id/assign-doctor')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Assign doctor to facility' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @SwaggerResponse({ status: 200, description: 'Doctor assigned to facility' })
  async assignDoctor(@Param('id') id: string, @Body() dto: AssignDoctorToFacilityDto): Promise<any> {
    return this.facilityService.assignDoctor(id, dto);
  }

  @Get(':id/doctors')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List associated facility doctors' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @SwaggerResponse({ status: 200, type: [DoctorProfileResponseDto] })
  async listDoctors(@Param('id') id: string): Promise<DoctorProfileResponseDto[]> {
    return this.facilityService.listDoctors(id);
  }

  @Get(':id/documents')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List attached facility credential documents' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @SwaggerResponse({ status: 200, type: [FacilityDocumentResponseDto] })
  async getDocuments(@Param('id') id: string): Promise<FacilityDocumentResponseDto[]> {
    return this.facilityService.getDocuments(id);
  }

  @Post(':id/documents')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Attach credential document (reusing MedicalAttachment)' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @SwaggerResponse({ status: 201, type: FacilityDocumentResponseDto })
  async attachDocument(@Param('id') id: string, @Body() dto: AttachFacilityDocumentDto): Promise<FacilityDocumentResponseDto> {
    return this.facilityService.attachDocument(id, dto);
  }

  @Get(':id/history')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get complete verification & status lifecycle history' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @SwaggerResponse({ status: 200, type: [FacilityHistoryItemDto] })
  async getHistory(@Param('id') id: string): Promise<FacilityHistoryItemDto[]> {
    return this.facilityService.getHistory(id);
  }

  @Get(':id/pricing-rules')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get facility pricing and discount governance rules (Stages 1–6)' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @SwaggerResponse({ status: 200, description: 'Facility pricing rules and discount approval thresholds' })
  async getPricingRules(@Param('id') id: string): Promise<any> {
    return this.facilityService.getPricingRules(id);
  }

  @Get(':id/media')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List campus imagery uploaded for a facility' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  async listFacilityMedia(@Param('id') id: string): Promise<any[]> {
    return this.facilityService.listFacilityMedia(id);
  }

  @Post(':id/media')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.CREATED)
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 5 * 1024 * 1024, files: 1 } }))
  @ApiOperation({ summary: 'Upload campus imagery for a facility (JPEG, PNG, WebP, max 5MB)' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  async uploadFacilityMedia(
    @Param('id') id: string,
    @UploadedFile() file: { buffer?: Buffer; mimetype?: string; originalname?: string; size?: number },
    @Req() req: any,
  ): Promise<any> {
    const userId = req.user?.id || req.user?.userId;
    return this.facilityService.uploadFacilityMedia(id, file, userId);
  }

  @Get(':id/roles')
  @Roles('SUPER_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List active dynamic facility roles for a specific facility (Super Admin only)' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  async listFacilityRoles(@Param('id') id: string) {
    return this.facilityService.listFacilityRoles(id);
  }

  @Get(':id/members')
  @Roles('SUPER_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List Main Facility Admin and Facility Manager memberships for a facility' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  async listFacilityMembers(@Param('id') id: string) {
    return this.facilityService.listFacilityMembers(id);
  }

  @Get(':id/logo')
  @Roles('ADMIN', 'SUPER_ADMIN')
  @ApiOperation({ summary: 'Stream facility branding logo (Admin / Super Admin)' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  async getFacilityLogo(
    @Param('id') id: string,
    @Res() res: Response,
  ) {
    const { buffer, contentType } = await this.facilityService.getFacilityLogoFile(id);
    res.setHeader('Content-Type', contentType);
    res.setHeader('Cache-Control', 'private, max-age=300');
    res.send(buffer);
  }

  @Get(':id/members/:userId/photo')
  @Roles('SUPER_ADMIN')
  @ApiOperation({ summary: 'Stream a facility member personal profile avatar (Super Admin only)' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @ApiParam({ name: 'userId', description: 'Member User ID' })
  async getFacilityMemberAvatar(
    @Param('id') id: string,
    @Param('userId') userId: string,
    @Res() res: Response,
  ) {
    const { buffer, contentType } = await this.facilityService.getFacilityMemberAvatarFile(id, userId);
    res.setHeader('Content-Type', contentType);
    res.setHeader('Cache-Control', 'private, max-age=300');
    res.send(buffer);
  }

  @Post(':id/members')
  @Roles('SUPER_ADMIN')
  @HttpCode(HttpStatus.CREATED)
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 5 * 1024 * 1024, files: 1 } }))
  @ApiOperation({ summary: 'Add a Main Facility Admin or Facility Manager account to a facility (Super Admin only)' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  async addFacilityMember(
    @Param('id') id: string,
    @Body() dto: AddFacilityMemberDto,
    @Req() req: any,
    @UploadedFile() file?: { originalname?: string; mimetype?: string; size?: number; buffer?: Buffer },
  ) {
    const actorUserId = req.user?.id || req.user?.userId;
    return this.facilityService.addFacilityMember(id, dto, actorUserId, file);
  }

  @Get(':id/media/:mediaId')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Stream an authorized facility media image' })
  @ApiParam({ name: 'id', description: 'Facility Profile ID' })
  @ApiParam({ name: 'mediaId', description: 'Media ID' })
  async getFacilityMediaFile(
    @Param('id') id: string,
    @Param('mediaId') mediaId: string,
    @Res() res: Response,
  ): Promise<void> {
    const file = await this.facilityService.getFacilityMediaFile(id, mediaId);
    res.setHeader('Content-Type', file.mimeType);
    res.setHeader('Content-Disposition', `inline; filename="${file.originalName.replace(/"/g, '')}"`);
    res.setHeader('Cache-Control', 'private, max-age=300');
    res.send(file.buffer);
  }
}
