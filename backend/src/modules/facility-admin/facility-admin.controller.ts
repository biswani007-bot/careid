import {
  Controller,
  Get,
  Post,
  Put,
  Delete,
  Param,
  Query,
  Body,
  Req,
  Res,
  UseGuards,
  UseInterceptors,
  UploadedFile,
  UploadedFiles,
  HttpCode,
  HttpStatus,
} from '@nestjs/common';
import { FileInterceptor, FilesInterceptor } from '@nestjs/platform-express';
import type { Response } from 'express';
import { ApiTags, ApiBearerAuth, ApiOperation } from '@nestjs/swagger';
import { AuthGuard } from '@nestjs/passport';
import { RolesGuard } from '@modules/auth/infrastructure/guards/roles.guard';
import { Roles } from '@modules/auth/infrastructure/decorators/roles.decorator';
import { FacilityAdminService } from './facility-admin.service';
import { AddFacilityMemberDto } from '@modules/facility/presentation/dto/register-facility.dto';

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

  @Put('me')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update authenticated Facility Admin personal profile (name, phone only)' })
  updateMe(@Req() req: any, @Body() body: Record<string, any>) {
    return this.service.updateMe(req.user?.userId || req.user?.id, body);
  }

  @Post('me/photo')
  @HttpCode(HttpStatus.OK)
  @UseInterceptors(
    FileInterceptor('file', { limits: { fileSize: 5 * 1024 * 1024, files: 1 } }),
  )
  @ApiOperation({ summary: 'Upload authenticated Facility Admin personal profile photo' })
  uploadMyAvatar(
    @Req() req: any,
    @UploadedFile() file: { originalname?: string; mimetype?: string; size?: number; buffer?: Buffer },
  ) {
    return this.service.uploadMyAvatar(req.user?.userId || req.user?.id, file);
  }

  @Get('me/photo')
  @ApiOperation({ summary: 'Stream authenticated Facility Admin personal profile photo' })
  async getMyAvatar(@Req() req: any, @Res() res: Response) {
    const { buffer, contentType } = await this.service.getMyAvatarFile(req.user?.userId || req.user?.id);
    res.setHeader('Content-Type', contentType);
    res.setHeader('Cache-Control', 'private, max-age=300');
    res.send(buffer);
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

  @Get('doctors/:doctorId/photo')
  @ApiOperation({ summary: 'Stream facility-scoped mapped doctor profile photo' })
  async getDoctorPhoto(
    @Req() req: any,
    @Res() res: Response,
    @Param('doctorId') doctorId: string,
  ) {
    const { buffer, contentType } = await this.service.getDoctorPhoto(
      req.user?.userId || req.user?.id,
      doctorId,
    );
    res.setHeader('Content-Type', contentType);
    res.setHeader('Cache-Control', 'private, max-age=300');
    res.send(buffer);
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

  @Get('health-records/attachments/:attachmentId')
  @ApiOperation({ summary: 'Stream facility-scoped health record attachment file (PDF/image)' })
  async getHealthRecordAttachmentFile(
    @Req() req: any,
    @Res() res: Response,
    @Param('attachmentId') attachmentId: string,
    @Query('subjectType') subjectType?: string,
    @Query('subjectId') subjectId?: string,
  ) {
    const normalized =
      subjectType === 'FAMILY_MEMBER' || subjectType === 'PET' ? subjectType : 'MAIN_PATIENT';
    const { buffer, contentType, fileName } = await this.service.getHealthRecordAttachmentFile(
      req.user?.userId || req.user?.id,
      attachmentId,
      normalized,
      subjectId || '',
    );
    res.setHeader('Content-Type', contentType);
    res.setHeader('Content-Disposition', `inline; filename="${fileName.replace(/["\\\r\n]/g, '')}"`);
    res.setHeader('Cache-Control', 'private, max-age=300');
    res.send(buffer);
  }

  @Get('health-records/:recordId/detail')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get facility-scoped health record detail with original attachments and OCR content' })
  getHealthRecordDetail(
    @Req() req: any,
    @Param('recordId') recordId: string,
    @Query('subjectType') subjectType?: string,
    @Query('subjectId') subjectId?: string,
  ) {
    const normalized =
      subjectType === 'FAMILY_MEMBER' || subjectType === 'PET' ? subjectType : 'MAIN_PATIENT';
    return this.service.getHealthRecordDetail(
      req.user?.userId || req.user?.id,
      recordId,
      normalized,
      subjectId || '',
    );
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

  @Post('facility/logo')
  @HttpCode(HttpStatus.OK)
  @UseInterceptors(
    FileInterceptor('file', { limits: { fileSize: 5 * 1024 * 1024, files: 1 } }),
  )
  @ApiOperation({ summary: 'Upload assigned facility logo (separate from gallery images)' })
  uploadFacilityLogo(
    @Req() req: any,
    @UploadedFile() file: { originalname?: string; mimetype?: string; size?: number; buffer?: Buffer },
  ) {
    return this.service.uploadFacilityLogo(req.user?.userId || req.user?.id, file);
  }

  @Get('facility/logo')
  @ApiOperation({ summary: 'Stream assigned facility logo' })
  async getFacilityLogo(@Req() req: any, @Res() res: Response) {
    const { buffer, contentType } = await this.service.getFacilityLogoFile(req.user?.userId || req.user?.id);
    res.setHeader('Content-Type', contentType);
    res.setHeader('Cache-Control', 'private, max-age=300');
    res.send(buffer);
  }

  @Get('facility/images')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List gallery images for the assigned facility' })
  getFacilityImages(@Req() req: any) {
    return this.service.getFacilityImages(req.user?.userId || req.user?.id);
  }

  @Post('facility/images')
  @HttpCode(HttpStatus.CREATED)
  @UseInterceptors(
    FilesInterceptor('files', 10, {
      limits: { fileSize: 5 * 1024 * 1024, files: 10 },
    }),
  )
  @ApiOperation({ summary: 'Upload one or multiple gallery images for the assigned facility' })
  uploadFacilityImages(
    @Req() req: any,
    @UploadedFiles() files: Array<{ originalname?: string; mimetype?: string; size?: number; buffer?: Buffer }>,
    @Body('caption') caption?: string,
  ) {
    return this.service.uploadFacilityImages(req.user?.userId || req.user?.id, files, caption);
  }

  @Get('facility/images/:imageId/file')
  @ApiOperation({ summary: 'Stream a facility-scoped gallery image' })
  async getFacilityImageFile(
    @Req() req: any,
    @Res() res: Response,
    @Param('imageId') imageId: string,
  ) {
    const { buffer, contentType } = await this.service.getFacilityImageFile(
      req.user?.userId || req.user?.id,
      imageId,
    );
    res.setHeader('Content-Type', contentType);
    res.setHeader('Cache-Control', 'private, max-age=300');
    res.send(buffer);
  }

  @Delete('facility/images/:imageId')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Delete a gallery image belonging to the assigned facility' })
  deleteFacilityImage(@Req() req: any, @Param('imageId') imageId: string) {
    return this.service.deleteFacilityImage(req.user?.userId || req.user?.id, imageId);
  }

  // ─── Facility Role Management (MAIN_FACILITY_ADMIN only) ──────────────────

  @Get('facility/members')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List Main Facility Admin and Facility Manager members (Main Facility Admin only)' })
  listMyFacilityMembers(@Req() req: any) {
    return this.service.listMyFacilityMembers(req.user?.userId || req.user?.id);
  }

  @Post('facility/members')
  @HttpCode(HttpStatus.CREATED)
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 5 * 1024 * 1024, files: 1 } }))
  @ApiOperation({ summary: 'Add a Main Facility Admin or Facility Manager to the authenticated facility (Main Facility Admin only)' })
  addMyFacilityMember(
    @Req() req: any,
    @Body() dto: AddFacilityMemberDto,
    @UploadedFile() file?: { originalname?: string; mimetype?: string; size?: number; buffer?: Buffer },
  ) {
    return this.service.addMyFacilityMember(req.user?.userId || req.user?.id, dto, file);
  }

  // ─── Role-Based Access Control (MAIN_FACILITY_ADMIN only) ─────────────────

  @Get('rbac/members')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List Facility Managers and their module permissions (Main Facility Admin only)' })
  getRbacMembers(@Req() req: any) {
    return this.service.getRbacMembers(req.user?.userId || req.user?.id);
  }

  @Put('rbac/members/:memberId/permissions')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update module permissions for a Facility Manager (Main Facility Admin only)' })
  updateRbacMemberPermissions(
    @Req() req: any,
    @Param('memberId') memberId: string,
    @Body('permissions') permissions: string[],
  ) {
    return this.service.updateRbacMemberPermissions(
      req.user?.userId || req.user?.id,
      memberId,
      permissions,
    );
  }

  // ─── Dynamic Facility Roles (MAIN_FACILITY_ADMIN only) ───────────────────

  @Get('rbac/roles')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List all active facility roles (system and custom) with member counts' })
  getRbacRoles(@Req() req: any) {
    return this.service.getRbacRoles(req.user?.userId || req.user?.id);
  }

  @Post('rbac/roles')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Create a new custom role for the authenticated facility' })
  createRbacRole(
    @Req() req: any,
    @Body() body: { name?: string; description?: string },
  ) {
    return this.service.createRbacRole(req.user?.userId || req.user?.id, body);
  }

  @Put('rbac/roles/:roleId/permissions')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update module permissions for a customizable facility role' })
  updateRbacRolePermissions(
    @Req() req: any,
    @Param('roleId') roleId: string,
    @Body('permissions') permissions: string[],
  ) {
    return this.service.updateRbacRolePermissions(
      req.user?.userId || req.user?.id,
      roleId,
      permissions,
    );
  }

  @Delete('rbac/roles/:roleId')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Soft-delete an unused custom facility role' })
  deleteRbacRole(@Req() req: any, @Param('roleId') roleId: string) {
    return this.service.deleteRbacRole(req.user?.userId || req.user?.id, roleId);
  }

  @Get('rbac/roles/:roleId/members')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List members assigned to a specific facility role (Main Facility Admin only)' })
  getRbacRoleMembers(@Req() req: any, @Param('roleId') roleId: string) {
    return this.service.getRbacRoleMembers(req.user?.userId || req.user?.id, roleId);
  }

  @Get('rbac/members/:memberUserId/photo')
  @ApiOperation({ summary: 'Stream a facility role member profile photo (Main Facility Admin only)' })
  async getRbacMemberPhoto(
    @Req() req: any,
    @Res() res: Response,
    @Param('memberUserId') memberUserId: string,
  ) {
    const { buffer, contentType } = await this.service.getRbacMemberPhotoFile(
      req.user?.userId || req.user?.id,
      memberUserId,
    );
    res.setHeader('Content-Type', contentType);
    res.setHeader('Cache-Control', 'private, max-age=300');
    res.send(buffer);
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
