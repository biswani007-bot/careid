import {
  Controller, Post, Get, Put, Patch, Delete, Body, Param, Query, Headers, UseGuards, Req, Res, StreamableFile, HttpCode, HttpStatus,
  UseInterceptors, UploadedFile,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiTags, ApiOperation, ApiResponse as SwaggerResponse, ApiBearerAuth, ApiParam, ApiQuery, ApiConsumes } from '@nestjs/swagger';
import { AuthGuard } from '@nestjs/passport';
import { RolesGuard } from '@modules/auth/infrastructure/guards/roles.guard';
import { Roles } from '@modules/auth/infrastructure/decorators/roles.decorator';
import { DoctorService } from '../../application/use-cases/doctor.service';
import {
  RegisterDoctorDto, UpdateProfessionalCredentialsDto, AddQualificationDto, AddCertificationDto, AddExperienceDto,
  AttachDoctorDocumentDto, DoctorActionDto, RenewLicenseDto,
} from '../dto/register-doctor.dto';
import {
  DoctorProfileFullResponseDto, DoctorDocumentResponseDto, DoctorHistoryItemDto, DoctorStatsResponseDto,
} from '../dto/doctor-response.dto';
import { DoctorProfileResponseDto, ScheduleSlotResponseDto } from '../dto/doctor-profile.dto';
import { SubmitDoctorRatingDto, DoctorRatingSummaryDto } from '../dto/doctor-rating.dto';
import { DoctorPatientRecordsQueryDto } from '../dto/doctor-patient-records.dto';
import {
  DoctorPatientsQueryDto,
  DoctorSubjectPaginationQueryDto,
  DoctorPatientSummaryDto,
  DoctorPatientDetailDto,
  CreateDoctorPrescriptionDto,
  DoctorPrescriptionResponseDto,
  PrescriptionDetailDto,
  CreateDoctorVitalsDto,
  DoctorVitalSignsResponseDto,
  CreateHospitalAdmissionDto,
  HospitalAdmissionResponseDto,
  UpdateClinicalAlertsDto,
} from '../dto/doctor-patient-management.dto';
import {
  DoctorRegisterPatientDto,
  DoctorRegisterPatientResponseDto,
} from '../dto/doctor-register-patient.dto';
import { PaginationQueryDto, PaginatedResponseDto } from '@common/dto/pagination.dto';
import {
  MedicalRecordResponseDto,
  MedicalTimelineItemDto,
} from '@modules/medical-record/presentation/dto/medical-record-response.dto';
import {
  CreateMedicalRecordDto,
  UpdateMedicalRecordDto,
} from '@modules/medical-record/presentation/dto/create-medical-record.dto';

@ApiTags('Doctors Master Data')
@Controller('doctors')
export class DoctorPublicMasterDataController {
  constructor(private readonly doctorService: DoctorService) {}

  @Get('specialties')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List active medical specialties for dropdown selection' })
  @ApiQuery({ name: 'search', required: false, type: String })
  @ApiQuery({ name: 'practiceType', required: false, type: String })
  async getSpecialties(
    @Query('search') search?: string,
    @Query('practiceType') practiceType?: string,
  ): Promise<any[]> {
    return this.doctorService.getSpecialties(true, search, practiceType);
  }

  @Get('clinical-practice-types')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List active clinical practice types for form dropdowns' })
  @SwaggerResponse({ status: 200, description: 'Active clinical practice types' })
  async getClinicalPracticeTypes(): Promise<any[]> {
    return this.doctorService.getActiveClinicalPracticeTypes();
  }

  @Post('self-register')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Self-register a doctor profile (always created with PENDING verificationStatus)' })
  @SwaggerResponse({ status: 201, type: DoctorProfileFullResponseDto })
  async selfRegisterDoctor(@Req() req: any, @Body() dto: RegisterDoctorDto): Promise<DoctorProfileFullResponseDto> {
    const callerUserId = req.user?.id || req.user?.userId;
    return this.doctorService.registerDoctor(callerUserId, dto);
  }

  @Post('self-register/:id/documents/upload')
  @UseInterceptors(FileInterceptor('file', {
    limits: { fileSize: 10 * 1024 * 1024 },
  }))
  @HttpCode(HttpStatus.CREATED)
  @ApiConsumes('multipart/form-data')
  @ApiOperation({ summary: 'Upload verification document during pending doctor self-registration' })
  async uploadSelfRegisterDocument(
    @Param('id') id: string,
    @Headers('x-registration-token') regToken: string,
    @Body('documentType') documentType?: string,
    @UploadedFile() file?: any,
  ): Promise<DoctorDocumentResponseDto> {
    const verified = await this.doctorService.verifyRegistrationUploadToken(id, regToken);
    return this.doctorService.uploadDocument(verified.userId, ['DOCTOR'], id, documentType, file);
  }

  @Delete('self-register/:id/documents/:docId')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Delete a verification document during pending doctor self-registration' })
  async deleteSelfRegisterDocument(
    @Param('id') id: string,
    @Param('docId') docId: string,
    @Headers('x-registration-token') regToken: string,
  ): Promise<any> {
    const verified = await this.doctorService.verifyRegistrationUploadToken(id, regToken);
    return this.doctorService.deleteDocument(verified.userId, ['DOCTOR'], id, docId);
  }

  @Post('self-register/:id/photo')
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 2 * 1024 * 1024 } }))
  @HttpCode(HttpStatus.OK)
  @ApiConsumes('multipart/form-data')
  @ApiOperation({ summary: 'Upload profile photo during pending doctor self-registration' })
  async uploadSelfRegisterPhoto(
    @Param('id') id: string,
    @Headers('x-registration-token') regToken: string,
    @UploadedFile() file?: any,
  ): Promise<any> {
    const verified = await this.doctorService.verifyRegistrationUploadToken(id, regToken);
    return this.doctorService.uploadDoctorPhoto(id, verified.userId, ['DOCTOR'], file);
  }
}

@ApiTags('Doctors')
@Controller('doctors')
@UseGuards(AuthGuard('jwt'), RolesGuard)
@ApiBearerAuth('JWT-Auth')
export class DoctorController {
  constructor(private readonly doctorService: DoctorService) {}

  @Post()
  @Roles('ADMIN', 'SUPER_ADMIN')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Register/Create a doctor profile in Master Registry' })
  @SwaggerResponse({ status: 201, type: DoctorProfileFullResponseDto })
  async registerDoctor(@Req() req: any, @Body() dto: RegisterDoctorDto): Promise<DoctorProfileFullResponseDto> {
    return this.doctorService.registerDoctor(req.user.userId, dto);
  }

  @Get()
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List all registered doctor profiles in Master Registry with optional specialty and search filter' })
  @ApiQuery({ name: 'page', required: false, type: Number, description: 'Page number (default: 1)' })
  @ApiQuery({ name: 'limit', required: false, type: Number, description: 'Items per page (max: 100, default: 50)' })
  @ApiQuery({ name: 'specialty', required: false, type: String, description: 'Filter by doctor specialization (e.g., Dentist, Cardiology)' })
  @ApiQuery({ name: 'search', required: false, type: String, description: 'Search doctor name or license' })
  @ApiQuery({ name: 'status', required: false, type: String, description: 'Filter by verification status (default: VERIFIED for patient discovery)' })
  @ApiQuery({ name: 'practiceType', required: false, type: String, description: 'Filter by clinical practice type (HUMAN_HEALTHCARE, VETERINARY_MEDICINE, or ALL)' })
  @SwaggerResponse({ status: 200, type: [DoctorProfileFullResponseDto] })
  async getDoctors(
    @Req() req: any,
    @Query('page') page?: number,
    @Query('limit') limit?: number,
    @Query('specialty') specialty?: string,
    @Query('search') search?: string,
    @Query('status') status?: string,
    @Query('practiceType') practiceType?: string,
  ): Promise<DoctorProfileFullResponseDto[]> {
    const isStaffOrAdmin = req.user?.roles?.some((r: string) => ['ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r));
    const effectiveStatus = isStaffOrAdmin ? status : 'VERIFIED';
    return this.doctorService.getDoctors(
      page ? Number(page) : 1,
      limit ? Number(limit) : 50,
      specialty,
      search,
      effectiveStatus,
      practiceType,
    );
  }

  @Get('search')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Enterprise doctor search (by name, registration, license, dept, specialization)' })
  @ApiQuery({ name: 'q', required: true })
  @ApiQuery({ name: 'practiceType', required: false, type: String })
  @SwaggerResponse({ status: 200, type: [DoctorProfileFullResponseDto] })
  async searchDoctors(
    @Req() req: any,
    @Query('q') query: string,
    @Query('practiceType') practiceType?: string,
  ): Promise<DoctorProfileFullResponseDto[]> {
    const isStaffOrAdmin = req.user?.roles?.some((r: string) => ['ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r));
    return this.doctorService.searchDoctors(query, !isStaffOrAdmin, practiceType);
  }

  @Get('categories')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get verified active provider counts by practice category' })
  async getVerifiedCategories() {
    return this.doctorService.getVerifiedCategories();
  }

  @Get('statistics')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get platform-wide doctor directory statistics' })
  @SwaggerResponse({ status: 200, type: DoctorStatsResponseDto })
  async getStatistics(): Promise<DoctorStatsResponseDto> {
    return this.doctorService.getStatistics();
  }

  @Get('verification/pending')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List doctor profiles pending admin verification' })
  @SwaggerResponse({ status: 200, type: [DoctorProfileFullResponseDto] })
  async getPendingDoctors(): Promise<DoctorProfileFullResponseDto[]> {
    return this.doctorService.getPendingDoctors();
  }

  @Get('me')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get current authenticated doctor profile' })
  @SwaggerResponse({ status: 200, type: DoctorProfileFullResponseDto })
  async getMyProfile(@Req() req: any): Promise<DoctorProfileFullResponseDto> {
    return this.doctorService.getMyProfile(req.user.userId);
  }

  @Patch('me/professional-credentials')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update authenticated doctor professional credentials (doctor-only)' })
  @SwaggerResponse({ status: 200, type: DoctorProfileFullResponseDto })
  async updateMyProfessionalCredentials(
    @Req() req: any,
    @Body() dto: UpdateProfessionalCredentialsDto,
  ): Promise<DoctorProfileFullResponseDto> {
    return this.doctorService.updateMyProfessionalCredentials(req.user.userId, dto);
  }

  @Post(['patients', 'patients/register'])
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Doctor-initiated direct patient registration and clinical onboarding' })
  @SwaggerResponse({ status: 201, type: DoctorRegisterPatientResponseDto })
  @SwaggerResponse({ status: 400, description: 'Bad Request - Validation failure or malformed payload' })
  @SwaggerResponse({ status: 401, description: 'Unauthorized' })
  @SwaggerResponse({ status: 403, description: 'Forbidden - Doctor authorization active status required' })
  async registerPatient(
    @Req() req: any,
    @Body() dto: DoctorRegisterPatientDto,
  ): Promise<DoctorRegisterPatientResponseDto> {
    const callerUserId = req.user?.id || req.user?.userId;
    return this.doctorService.registerPatientByDoctor(callerUserId, dto, req.ip);
  }

  @Post('patients/:patientProfileId/photo')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.OK)
  @UseInterceptors(FileInterceptor('file', {
    limits: { fileSize: 5 * 1024 * 1024 },
  }))
  @ApiOperation({ summary: 'Upload or update patient profile photo by doctor' })
  @ApiConsumes('multipart/form-data', 'application/json')
  @SwaggerResponse({ status: 200, description: 'Profile photo uploaded successfully' })
  async uploadPatientPhoto(
    @Req() req: any,
    @Param('patientProfileId') patientProfileId: string,
    @Body() dto: any,
    @UploadedFile() file?: any,
  ): Promise<any> {
    const callerUserId = req.user?.id || req.user?.userId;
    return this.doctorService.uploadPatientPhotoByDoctor(
      callerUserId,
      patientProfileId,
      dto?.photoUrl,
      dto?.photoKey,
      file,
      req.ip,
    );
  }

  @Delete('patients/:patientProfileId/photo')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Remove patient profile photo by doctor' })
  @SwaggerResponse({ status: 200, description: 'Profile photo removed successfully' })
  async deletePatientPhoto(
    @Req() req: any,
    @Param('patientProfileId') patientProfileId: string,
  ): Promise<any> {
    const callerUserId = req.user?.id || req.user?.userId;
    return this.doctorService.deletePatientPhotoByDoctor(callerUserId, patientProfileId, req.ip);
  }

  @Get('patients')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List patients the authenticated doctor is authorized to treat' })
  @SwaggerResponse({ status: 200, type: PaginatedResponseDto })
  @SwaggerResponse({ status: 401, description: 'Unauthorized' })
  @SwaggerResponse({ status: 403, description: 'Forbidden - Doctor role required' })
  async getPatients(
    @Req() req: any,
    @Query() query: DoctorPatientsQueryDto,
  ): Promise<PaginatedResponseDto<DoctorPatientSummaryDto>> {
    return this.doctorService.getAuthorizedPatients(req.user.userId, query, req.ip);
  }

  @Get('clinical-subjects/family/:familyMemberId/profile')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get authorized family-member clinical profile' })
  async getFamilyMemberProfile(
    @Req() req: any,
    @Param('familyMemberId') familyMemberId: string,
  ) {
    return this.doctorService.getFamilyMemberClinicalProfile(req.user.userId, familyMemberId, req.ip);
  }

  @Get('clinical-subjects/family/:familyMemberId/medical-records')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get authorized family-member medical records and supporting documents' })
  async getFamilyMemberMedicalRecords(
    @Req() req: any,
    @Param('familyMemberId') familyMemberId: string,
    @Query() query: DoctorPatientRecordsQueryDto,
  ) {
    return this.doctorService.getFamilyMemberMedicalRecords(req.user.userId, familyMemberId, query, req.ip);
  }

  @Get('clinical-subjects/family/:familyMemberId/vitals')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get authorized family-member vital signs' })
  async getFamilyMemberVitals(
    @Req() req: any,
    @Param('familyMemberId') familyMemberId: string,
  ) {
    return this.doctorService.getFamilyMemberVitals(req.user.userId, familyMemberId, req.ip);
  }

  @Get('clinical-subjects/family/:familyMemberId/prescriptions')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get authorized family-member prescriptions' })
  async getFamilyMemberPrescriptions(
    @Req() req: any,
    @Param('familyMemberId') familyMemberId: string,
  ) {
    return this.doctorService.getFamilyMemberPrescriptions(req.user.userId, familyMemberId, req.ip);
  }

  @Get('patients/:patientProfileId/medical-records/timeline')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get authorized patient medical record timeline' })
  @ApiParam({ name: 'patientProfileId', description: 'Patient Profile ID' })
  @SwaggerResponse({ status: 200, type: PaginatedResponseDto })
  @SwaggerResponse({ status: 401, description: 'Unauthorized' })
  @SwaggerResponse({ status: 403, description: 'Forbidden - Doctor authorization required' })
  @SwaggerResponse({ status: 404, description: 'Patient or Doctor profile not found' })
  async getPatientTimeline(
    @Req() req: any,
    @Param('patientProfileId') patientProfileId: string,
    @Query() query: DoctorSubjectPaginationQueryDto,
  ): Promise<PaginatedResponseDto<MedicalTimelineItemDto>> {
    return this.doctorService.getPatientTimeline(req.user.userId, patientProfileId, query, req.ip);
  }

  @Get('patients/:patientProfileId/medical-records/export')
  @Roles('DOCTOR', 'PRACTITIONER', 'STAFF', 'ADMIN', 'SUPER_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Export complete unified clinical medical record for authorized patient (JSON or PDF)' })
  @ApiParam({ name: 'patientProfileId', description: 'Patient Profile UUID' })
  @ApiQuery({ name: 'format', required: false, enum: ['JSON', 'PDF'], description: 'Export format: JSON (default) or PDF binary stream' })
  @SwaggerResponse({ status: 200, description: 'Unified clinical record exported successfully' })
  @SwaggerResponse({ status: 400, description: 'Bad Request - Invalid UUID' })
  @SwaggerResponse({ status: 401, description: 'Unauthorized' })
  @SwaggerResponse({ status: 403, description: 'Forbidden - Doctor authorization required' })
  @SwaggerResponse({ status: 404, description: 'Patient or Doctor profile not found' })
  async exportPatientMedicalRecords(
    @Req() req: any,
    @Res({ passthrough: true }) res: any,
    @Param('patientProfileId') patientProfileId: string,
    @Query('format') format?: string,
    @Query('familyMemberId') familyMemberId?: string,
    @Query('recipientType') recipientType?: string,
  ): Promise<any> {
    const roles: string[] = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    const reqFormat = format || (req.headers?.accept?.includes('application/pdf') ? 'PDF' : 'JSON');
    const result = await this.doctorService.exportPatientMedicalRecords(
      req.user.userId,
      patientProfileId,
      reqFormat,
      roles,
      req.ip,
      { familyMemberId, recipientType },
    );

    if (result.format === 'PDF' && result.buffer) {
      res.setHeader('Content-Type', 'application/pdf');
      res.setHeader(
        'Content-Disposition',
        `attachment; filename="careid-clinical-record-${patientProfileId.substring(0, 8).toUpperCase()}.pdf"`,
      );
      res.setHeader('Content-Length', result.buffer.length.toString());
      return new StreamableFile(result.buffer);
    }

    return result.data;
  }

  @Get('patients/:patientProfileId/medical-records')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get authorized patient medical records with pagination' })
  @ApiParam({ name: 'patientProfileId', description: 'Patient Profile ID' })
  @SwaggerResponse({ status: 200, type: PaginatedResponseDto })
  @SwaggerResponse({ status: 401, description: 'Unauthorized' })
  @SwaggerResponse({ status: 403, description: 'Forbidden - Doctor authorization required' })
  @SwaggerResponse({ status: 404, description: 'Patient or Doctor profile not found' })
  async getPatientMedicalRecords(
    @Req() req: any,
    @Param('patientProfileId') patientProfileId: string,
    @Query() query: DoctorPatientRecordsQueryDto,
  ): Promise<PaginatedResponseDto<MedicalRecordResponseDto>> {
    return this.doctorService.getPatientMedicalRecords(req.user.userId, patientProfileId, query, req.ip);
  }

  @Post('patients/:patientProfileId/encounters')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Document clinical encounter, diagnoses, vitals, procedures for an authorized patient' })
  @ApiParam({ name: 'patientProfileId', description: 'Patient Profile ID' })
  @SwaggerResponse({ status: 201, type: MedicalRecordResponseDto })
  @SwaggerResponse({ status: 401, description: 'Unauthorized' })
  @SwaggerResponse({ status: 403, description: 'Forbidden - Doctor authorization required' })
  @SwaggerResponse({ status: 404, description: 'Patient or Doctor profile not found' })
  async createPatientEncounter(
    @Req() req: any,
    @Param('patientProfileId') patientProfileId: string,
    @Body() dto: CreateMedicalRecordDto,
  ): Promise<MedicalRecordResponseDto> {
    return this.doctorService.createPatientEncounter(req.user.userId, patientProfileId, dto, req.ip);
  }

  @Post('patients/:patientProfileId/medical-records')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Create medical record for an authorized patient' })
  @ApiParam({ name: 'patientProfileId', description: 'Patient Profile ID' })
  @SwaggerResponse({ status: 201, type: MedicalRecordResponseDto })
  async createPatientMedicalRecord(
    @Req() req: any,
    @Param('patientProfileId') patientProfileId: string,
    @Body() dto: CreateMedicalRecordDto,
  ): Promise<MedicalRecordResponseDto> {
    return this.doctorService.createPatientEncounter(req.user.userId, patientProfileId, dto, req.ip);
  }

  @Put('patients/:patientProfileId/medical-records/:recordId')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update clinical notes/record documented by doctor' })
  @ApiParam({ name: 'patientProfileId', description: 'Patient Profile ID' })
  @ApiParam({ name: 'recordId', description: 'Medical Record ID' })
  @SwaggerResponse({ status: 200, type: MedicalRecordResponseDto })
  @SwaggerResponse({ status: 403, description: 'Forbidden - Authorship required' })
  @SwaggerResponse({ status: 404, description: 'Record not found' })
  async updatePatientMedicalRecord(
    @Req() req: any,
    @Param('patientProfileId') patientProfileId: string,
    @Param('recordId') recordId: string,
    @Body() dto: UpdateMedicalRecordDto,
  ): Promise<MedicalRecordResponseDto> {
    return this.doctorService.updatePatientMedicalRecord(req.user.userId, patientProfileId, recordId, dto, req.ip);
  }

  @Get('patients/:patientProfileId/legacy-unscoped-summary')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Read-only diagnostic summary of legacy unscoped (familyMemberId = null) clinical records' })
  @ApiParam({ name: 'patientProfileId', description: 'Patient Profile ID' })
  async getPatientLegacyUnscopedSummary(
    @Req() req: any,
    @Param('patientProfileId') patientProfileId: string,
  ): Promise<any> {
    return this.doctorService.getPatientLegacyUnscopedSummary(req.user.userId, patientProfileId, req.ip);
  }

  @Get('patients/:patientProfileId/vitals')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List vital signs records for an authorized patient' })
  @ApiParam({ name: 'patientProfileId', description: 'Patient Profile ID' })
  @SwaggerResponse({ status: 200, type: PaginatedResponseDto })
  @SwaggerResponse({ status: 401, description: 'Unauthorized' })
  @SwaggerResponse({ status: 403, description: 'Forbidden - Doctor authorization required' })
  @SwaggerResponse({ status: 404, description: 'Patient or Doctor profile not found' })
  async getPatientVitals(
    @Req() req: any,
    @Param('patientProfileId') patientProfileId: string,
    @Query() query: DoctorSubjectPaginationQueryDto,
  ): Promise<PaginatedResponseDto<DoctorVitalSignsResponseDto>> {
    return this.doctorService.getPatientVitals(req.user.userId, patientProfileId, query, req.ip);
  }

  @Post('patients/:patientProfileId/vitals')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Record vital signs for an authorized patient' })
  @ApiParam({ name: 'patientProfileId', description: 'Patient Profile ID' })
  @SwaggerResponse({ status: 201, type: DoctorVitalSignsResponseDto })
  @SwaggerResponse({ status: 400, description: 'Bad Request - Validation failure' })
  @SwaggerResponse({ status: 401, description: 'Unauthorized' })
  @SwaggerResponse({ status: 403, description: 'Forbidden - Doctor authorization required' })
  @SwaggerResponse({ status: 404, description: 'Patient or Doctor profile not found' })
  async createPatientVitals(
    @Req() req: any,
    @Param('patientProfileId') patientProfileId: string,
    @Body() dto: CreateDoctorVitalsDto,
  ): Promise<DoctorVitalSignsResponseDto> {
    return this.doctorService.createPatientVitals(req.user.userId, patientProfileId, dto, req.ip);
  }

  @Get('patients/:patientProfileId/admissions')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List hospital admission records for an authorized patient' })
  @ApiParam({ name: 'patientProfileId', description: 'Patient Profile ID' })
  @SwaggerResponse({ status: 200, type: PaginatedResponseDto })
  @SwaggerResponse({ status: 401, description: 'Unauthorized' })
  @SwaggerResponse({ status: 403, description: 'Forbidden - Doctor authorization required' })
  @SwaggerResponse({ status: 404, description: 'Patient or Doctor profile not found' })
  async getPatientAdmissions(
    @Req() req: any,
    @Param('patientProfileId') patientProfileId: string,
    @Query() query: DoctorSubjectPaginationQueryDto,
  ): Promise<PaginatedResponseDto<HospitalAdmissionResponseDto>> {
    return this.doctorService.getPatientAdmissions(req.user.userId, patientProfileId, query, req.ip);
  }

  @Post('patients/:patientProfileId/admissions')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Record a hospital admission for an authorized patient' })
  @ApiParam({ name: 'patientProfileId', description: 'Patient Profile ID' })
  @SwaggerResponse({ status: 201, type: HospitalAdmissionResponseDto })
  @SwaggerResponse({ status: 400, description: 'Bad Request - Validation failure' })
  @SwaggerResponse({ status: 401, description: 'Unauthorized' })
  @SwaggerResponse({ status: 403, description: 'Forbidden - Doctor authorization required' })
  @SwaggerResponse({ status: 404, description: 'Patient or Doctor profile not found' })
  async createPatientAdmission(
    @Req() req: any,
    @Param('patientProfileId') patientProfileId: string,
    @Body() dto: CreateHospitalAdmissionDto,
  ): Promise<HospitalAdmissionResponseDto> {
    return this.doctorService.createPatientAdmission(req.user.userId, patientProfileId, dto, req.ip);
  }

  @Get('patients/:patientProfileId')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get complete demographic information for an authorized patient' })
  @ApiParam({ name: 'patientProfileId', description: 'Patient Profile ID' })
  @SwaggerResponse({ status: 200, type: DoctorPatientDetailDto })
  @SwaggerResponse({ status: 401, description: 'Unauthorized' })
  @SwaggerResponse({ status: 403, description: 'Forbidden - Doctor authorization required' })
  @SwaggerResponse({ status: 404, description: 'Patient or Doctor profile not found' })
  async getPatientProfile(
    @Req() req: any,
    @Param('patientProfileId') patientProfileId: string,
  ): Promise<DoctorPatientDetailDto> {
    return this.doctorService.getPatientProfile(req.user.userId, patientProfileId, req.ip);
  }

  @Patch('patients/:patientProfileId/clinical-alerts')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update patient clinical alerts (known allergies, chronic conditions, disabilities)' })
  @ApiParam({ name: 'patientProfileId', description: 'Patient Profile ID' })
  @SwaggerResponse({ status: 200, type: DoctorPatientDetailDto })
  @SwaggerResponse({ status: 401, description: 'Unauthorized' })
  @SwaggerResponse({ status: 403, description: 'Forbidden - Doctor authorization required' })
  @SwaggerResponse({ status: 404, description: 'Patient or Doctor profile not found' })
  async updatePatientClinicalAlerts(
    @Req() req: any,
    @Param('patientProfileId') patientProfileId: string,
    @Body() dto: UpdateClinicalAlertsDto,
  ): Promise<DoctorPatientDetailDto> {
    return this.doctorService.updatePatientClinicalAlerts(req.user.userId, patientProfileId, dto, req.ip);
  }

  @Get('photo/file/:filename')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Serve locally uploaded doctor profile photo' })
  @ApiParam({ name: 'filename', description: 'Photo filename' })
  async getPhotoFile(@Param('filename') filename: string, @Res() res: any): Promise<void> {
    return this.doctorService.serveDoctorPhotoFile(filename, res);
  }

  @Post(':id/photo')
  @Roles('ADMIN', 'SUPER_ADMIN', 'DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.OK)
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 2 * 1024 * 1024 } }))
  @ApiConsumes('multipart/form-data')
  @ApiOperation({ summary: 'Upload doctor profile photo (JPG or PNG, max 2MB)' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  @SwaggerResponse({ status: 200, description: 'Profile photo uploaded successfully' })
  async uploadPhoto(
    @Req() req: any,
    @Param('id') id: string,
    @UploadedFile() file?: any,
  ): Promise<any> {
    const callerUserId = req.user?.id || req.user?.userId;
    const roles: string[] = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.doctorService.uploadDoctorPhoto(id, callerUserId, roles, file);
  }

  @Get(':id')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get complete doctor profile details' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  @SwaggerResponse({ status: 200, type: DoctorProfileFullResponseDto })
  async getDoctorById(@Param('id') id: string, @Req() req?: any): Promise<DoctorProfileFullResponseDto> {
    return req?.user
      ? this.doctorService.getDoctorById(id, req.user)
      : this.doctorService.getDoctorById(id);
  }

  @Put(':id')
  @Roles('ADMIN', 'SUPER_ADMIN', 'DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update doctor profile details' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  @SwaggerResponse({ status: 200, type: DoctorProfileFullResponseDto })
  async updateDoctor(
    @Req() req: any,
    @Param('id') id: string,
    @Body() dto: Partial<RegisterDoctorDto>,
  ): Promise<DoctorProfileFullResponseDto> {
    return this.doctorService.updateDoctor(id, dto, req.user);
  }

  @Post(':id/credential-update-request')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Request regulated credential update without overwriting verified credentials' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  async requestCredentialUpdate(
    @Req() req: any,
    @Param('id') id: string,
    @Body()
    body: {
      registrationNumber?: string;
      licenseNumber?: string;
      medicalCouncil?: string;
      registrationExpiryDate?: string;
      reason?: string;
    },
  ): Promise<any> {
    const callerUserId = req.user?.id || req.user?.userId;
    return this.doctorService.requestCredentialUpdate(id, callerUserId, body);
  }

  @Delete(':id')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Soft-delete a doctor profile' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  @SwaggerResponse({ status: 200, description: 'Doctor profile soft-deleted' })
  async softDeleteDoctor(@Param('id') id: string): Promise<any> {
    return this.doctorService.softDeleteDoctor(id);
  }

  @Post(':id/verify')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Approve & verify doctor registration' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  @SwaggerResponse({ status: 200, type: DoctorProfileFullResponseDto })
  async verifyDoctor(@Req() req: any, @Param('id') id: string, @Body() dto: DoctorActionDto): Promise<DoctorProfileFullResponseDto> {
    return this.doctorService.verifyDoctor(id, dto, req.user.userId);
  }

  @Post(':id/reject')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Reject doctor verification with reason' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  @SwaggerResponse({ status: 200, type: DoctorProfileFullResponseDto })
  async rejectDoctor(@Req() req: any, @Param('id') id: string, @Body() dto: DoctorActionDto): Promise<DoctorProfileFullResponseDto> {
    return this.doctorService.rejectDoctor(id, dto, req.user.userId);
  }

  @Post(':id/suspend')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Suspend doctor registration' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  @SwaggerResponse({ status: 200, type: DoctorProfileFullResponseDto })
  async suspendDoctor(@Req() req: any, @Param('id') id: string, @Body() dto: DoctorActionDto): Promise<DoctorProfileFullResponseDto> {
    return this.doctorService.suspendDoctor(id, dto, req.user.userId);
  }

  @Post(':id/restore')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Restore suspended doctor registration' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  @SwaggerResponse({ status: 200, type: DoctorProfileFullResponseDto })
  async restoreDoctor(@Req() req: any, @Param('id') id: string, @Body() dto: DoctorActionDto): Promise<DoctorProfileFullResponseDto> {
    return this.doctorService.restoreDoctor(id, dto, req.user);
  }

  @Post(':id/renew-license')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Renew medical registration license (extends expiry)' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  @SwaggerResponse({ status: 200, type: DoctorProfileFullResponseDto })
  async renewLicense(@Req() req: any, @Param('id') id: string, @Body() dto: RenewLicenseDto): Promise<DoctorProfileFullResponseDto> {
    return this.doctorService.renewLicense(id, dto, req.user.userId);
  }

  @Post(':id/generate-qr')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Generate/Issue Doctor Digital Verification QR token' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  @SwaggerResponse({ status: 200, description: 'Generated QR Token details' })
  async generateQr(@Req() req: any, @Param('id') id: string): Promise<any> {
    return this.doctorService.generateQr(req.user.userId, id);
  }

  @Get(':id/documents')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List attached doctor credential documents' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  @SwaggerResponse({ status: 200, type: [DoctorDocumentResponseDto] })
  async getDocuments(@Param('id') id: string): Promise<DoctorDocumentResponseDto[]> {
    return this.doctorService.getDocuments(id);
  }

  @Post(':id/documents')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Attach credential document (reusing MedicalAttachment)' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  @SwaggerResponse({ status: 201, type: DoctorDocumentResponseDto })
  async attachDocument(@Param('id') id: string, @Body() dto: AttachDoctorDocumentDto): Promise<DoctorDocumentResponseDto> {
    return this.doctorService.attachDocument(id, dto);
  }

  @Post(':id/documents/upload')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN')
  @UseInterceptors(FileInterceptor('file', {
    limits: { fileSize: 10 * 1024 * 1024 },
  }))
  @HttpCode(HttpStatus.CREATED)
  @ApiConsumes('multipart/form-data')
  @ApiOperation({ summary: 'Upload and attach a doctor credential document (PDF, JPG, PNG)' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  @SwaggerResponse({ status: 201, type: DoctorDocumentResponseDto })
  async uploadDocument(
    @Req() req: any,
    @Param('id') id: string,
    @Body('documentType') documentType?: string,
    @UploadedFile() file?: any,
  ): Promise<DoctorDocumentResponseDto> {
    const callerUserId = req.user?.id || req.user?.userId;
    const roles: string[] = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.doctorService.uploadDocument(callerUserId, roles, id, documentType, file);
  }

  @Get(':id/documents/:docId/file')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Download/view an uploaded doctor credential document' })
  async getDocumentFile(
    @Req() req: any,
    @Res({ passthrough: true }) res: any,
    @Param('id') id: string,
    @Param('docId') docId: string,
    @Query('download') download?: string,
  ): Promise<StreamableFile> {
    const callerUserId = req.user?.id || req.user?.userId;
    const roles: string[] = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    const result = await this.doctorService.getDocumentFile(callerUserId, roles, id, docId);
    const disposition = download === '1' || download === 'true' ? 'attachment' : 'inline';
    res.set({
      'Content-Type': result.mimeType,
      'Content-Disposition': `${disposition}; filename="${result.fileName}"`,
    });
    return new StreamableFile(result.buffer);
  }

  @Delete(':id/documents/:docId')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Delete a doctor credential document and its private stored file' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  @ApiParam({ name: 'docId', description: 'Doctor Document ID' })
  async deleteDocument(
    @Req() req: any,
    @Param('id') id: string,
    @Param('docId') docId: string,
    @Body('reason') bodyReason?: string,
    @Query('reason') queryReason?: string,
  ): Promise<any> {
    const callerUserId = req.user?.id || req.user?.userId;
    const roles: string[] = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.doctorService.deleteDocument(
      callerUserId,
      roles,
      id,
      docId,
      bodyReason || queryReason,
    );
  }

  @Get(':id/history')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get complete verification & status lifecycle history' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  @SwaggerResponse({ status: 200, type: [DoctorHistoryItemDto] })
  async getHistory(@Param('id') id: string): Promise<DoctorHistoryItemDto[]> {
    return this.doctorService.getHistory(id);
  }

  @Get(':id/slots')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get Doctor Availability Schedule Slots' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  @SwaggerResponse({ status: 200, type: [ScheduleSlotResponseDto] })
  async getDoctorSlots(@Param('id') doctorId: string): Promise<ScheduleSlotResponseDto[]> {
    return this.doctorService.getDoctorSlots(doctorId);
  }

  @Get(':id/ratings')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get doctor rating summary and caller patient rating' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  @SwaggerResponse({ status: 200, type: DoctorRatingSummaryDto })
  async getDoctorRatings(
    @Req() req: any,
    @Param('id') doctorId: string,
  ): Promise<DoctorRatingSummaryDto> {
    const callerUserId = req.user?.id || req.user?.userId;
    return this.doctorService.getDoctorRatings(doctorId, callerUserId);
  }

  @Post(':id/ratings')
  @Roles('PATIENT')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Submit or update authenticated patient rating (1-5 stars) for a doctor' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  @SwaggerResponse({ status: 200, type: DoctorRatingSummaryDto })
  async submitDoctorRating(
    @Req() req: any,
    @Param('id') doctorId: string,
    @Body() dto: SubmitDoctorRatingDto,
  ): Promise<DoctorRatingSummaryDto> {
    const callerUserId = req.user?.id || req.user?.userId;
    return this.doctorService.submitDoctorRating(doctorId, callerUserId, dto.rating);
  }

  @Get(':id/primary-facility-gallery')
  @UseGuards(AuthGuard('jwt'))
  @ApiBearerAuth()
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get gallery image metadata for a doctor primary facility only' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  async getPrimaryFacilityGallery(@Param('id') doctorId: string) {
    return this.doctorService.getPrimaryFacilityGallery(doctorId);
  }

  @Get(':id/primary-facility-gallery/:imageId/file')
  @UseGuards(AuthGuard('jwt'))
  @ApiBearerAuth()
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Stream a gallery image belonging to a doctor primary facility only' })
  @ApiParam({ name: 'id', description: 'Doctor Profile ID' })
  @ApiParam({ name: 'imageId', description: 'Facility Image ID' })
  async getPrimaryFacilityGalleryImageFile(
    @Param('id') doctorId: string,
    @Param('imageId') imageId: string,
    @Res() res: any,
  ): Promise<void> {
    return this.doctorService.servePrimaryFacilityGalleryImage(doctorId, imageId, res);
  }
}
