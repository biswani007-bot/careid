import {
  Controller, Get, Post, Put, Delete, Body, Param, Query, UseGuards, Req, HttpCode, HttpStatus,
  UseInterceptors, UploadedFile, BadRequestException,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiTags, ApiOperation, ApiResponse as SwaggerResponse, ApiBearerAuth, ApiParam, ApiQuery, ApiConsumes } from '@nestjs/swagger';
import { AuthGuard } from '@nestjs/passport';
import { RolesGuard } from '@modules/auth/infrastructure/guards/roles.guard';
import { Roles } from '@modules/auth/infrastructure/decorators/roles.decorator';
import { OCRJobService } from '../../application/use-cases/ocr.service';
import { GeminiOcrClient } from '../../infrastructure/clients/gemini-ocr.client';
import { validateDocumentBuffer, MAX_ATTACHMENT_FILE_SIZE } from '@common/utils/file-security.util';
import {
  OCRJobResponseDto, ExtractedFieldResponseDto, OCRTemplateResponseDto,
  OCRVerificationResponseDto, OCRDashboardResponseDto, OCRReviewHistoryItemDto,
} from '../dto/ocr-response.dto';
import {
  CreateOCRJobDto, CreateOCRTemplateDto, UpdateOCRTemplateDto, VerifyOCRDto,
  OCRReviewHistoryQueryDto,
} from '../dto/ocr-enterprise.dto';

@ApiTags('OCR & Document Processing')
@Controller('ocr')
@UseGuards(AuthGuard('jwt'), RolesGuard)
@ApiBearerAuth('JWT-Auth')
export class OCRController {
  constructor(
    private readonly ocrJobService: OCRJobService,
    private readonly geminiOcrClient: GeminiOcrClient,
  ) {}

  private normalizeClinicalDocumentMime(file: any): string {
    if (!Buffer.isBuffer(file?.buffer) || file.buffer.length > MAX_ATTACHMENT_FILE_SIZE) {
      throw new BadRequestException('Select a supported image or PDF no larger than 15 MiB');
    }
    const format = validateDocumentBuffer(file.buffer);
    return ({ jpg: 'image/jpeg', png: 'image/png', webp: 'image/webp', pdf: 'application/pdf' })[format];
  }

  // ─── Analytics & Dashboard ───────────────────────────────────────────────

  @Get('dashboard')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get Enterprise OCR Platform analytics dashboard summary' })
  @SwaggerResponse({ status: 200, type: OCRDashboardResponseDto })
  async getDashboard(): Promise<OCRDashboardResponseDto> {
    return this.ocrJobService.getDashboardStats();
  }

  @Get('statistics')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get Enterprise OCR accuracy & throughput statistics' })
  @SwaggerResponse({ status: 200, type: OCRDashboardResponseDto })
  async getStatistics(): Promise<OCRDashboardResponseDto> {
    return this.ocrJobService.getDashboardStats();
  }

  // ─── OCR Jobs ─────────────────────────────────────────────────────────────

  @Post('jobs')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Submit medical attachment for local CPU OCR processing' })
  @SwaggerResponse({ status: 201, type: OCRJobResponseDto })
  async submitJob(@Req() req: any, @Body() dto: CreateOCRJobDto): Promise<OCRJobResponseDto> {
    return this.ocrJobService.submitJob(req.user.userId, dto);
  }

  @Post(['reprocess/:jobId', 'jobs/:jobId/reprocess'])
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Reprocess a completed, failed, or review-required OCR job' })
  @ApiParam({ name: 'jobId', description: 'OCR Job ID' })
  @SwaggerResponse({ status: 200, type: OCRJobResponseDto })
  async reprocessJob(@Req() req: any, @Param('jobId') jobId: string): Promise<OCRJobResponseDto> {
    return this.ocrJobService.reprocessJob(jobId, req.user);
  }

  @Get('jobs')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List all OCR jobs with optional status, document type and pagination filters' })
  @ApiQuery({ name: 'status', required: false })
  @ApiQuery({ name: 'documentType', required: false })
  @ApiQuery({ name: 'page', required: false, description: 'Page number (default: 1)' })
  @ApiQuery({ name: 'limit', required: false, description: 'Items per page (default: 50, max: 100)' })
  @SwaggerResponse({ status: 200, type: [OCRJobResponseDto] })
  async getJobs(
    @Req() req: any,
    @Query('status') status?: string,
    @Query('documentType') documentType?: string,
    @Query('page') page?: number,
    @Query('limit') limit?: number,
  ): Promise<OCRJobResponseDto[]> {
    let effectiveReq = req;
    let effStatus = status;
    let effDocType = documentType;
    let effPage = page;
    let effLimit = limit;
    if (typeof req === 'string') {
      effStatus = req;
      effDocType = status;
      effPage = documentType as any;
      effLimit = page as any;
      effectiveReq = undefined;
    }
    const caller = effectiveReq?.user || (effectiveReq?.roles ? effectiveReq : undefined);
    return this.ocrJobService.getJobs(effStatus, effDocType, effPage, effLimit, caller);
  }

  @Get('jobs/:id')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get OCR job status and details by ID' })
  @ApiParam({ name: 'id', description: 'OCR Job ID' })
  @SwaggerResponse({ status: 200, type: OCRJobResponseDto })
  async getJobById(
    @Req() req: any,
    @Param('id') id?: string,
  ): Promise<OCRJobResponseDto> {
    const effectiveId = typeof id === 'string' ? id : (typeof req === 'string' ? req : req?.params?.id);
    const effectiveReq = typeof id === 'string' ? req : undefined;
    const caller = effectiveReq?.user || (effectiveReq?.roles ? effectiveReq : undefined);
    return this.ocrJobService.getJobById(effectiveId, caller);
  }

  @Delete('jobs/:id')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Soft delete an OCR job / upload' })
  @ApiParam({ name: 'id', description: 'OCR Job ID' })
  @SwaggerResponse({ status: 200, description: 'OCR job soft-deleted' })
  async softDeleteJob(
    @Req() req: any,
    @Param('id') id: string,
  ): Promise<{ message: string }> {
    const caller = req?.user || (req?.roles ? req : undefined);
    return this.ocrJobService.softDeleteJob(id, caller);
  }

  // ─── OCR Results ─────────────────────────────────────────────────────────

  @Get('jobs/:id/text')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get extracted raw OCR text for job' })
  @ApiParam({ name: 'id', description: 'OCR Job ID' })
  @SwaggerResponse({ status: 200, description: 'Raw text result' })
  async getJobText(
    @Req() req: any,
    @Param('id') id?: string,
  ): Promise<{ text: string }> {
    const effectiveId = typeof id === 'string' ? id : (typeof req === 'string' ? req : req?.params?.id);
    const effectiveReq = typeof id === 'string' ? req : undefined;
    const caller = effectiveReq?.user || (effectiveReq?.roles ? effectiveReq : undefined);
    return this.ocrJobService.getJobText(effectiveId, caller);
  }

  @Get('jobs/:id/fields')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get extracted structured fields with confidence scores' })
  @ApiParam({ name: 'id', description: 'OCR Job ID' })
  @SwaggerResponse({ status: 200, type: [ExtractedFieldResponseDto] })
  async getJobFields(
    @Req() req: any,
    @Param('id') id?: string,
  ): Promise<ExtractedFieldResponseDto[]> {
    const effectiveId = typeof id === 'string' ? id : (typeof req === 'string' ? req : req?.params?.id);
    const effectiveReq = typeof id === 'string' ? req : undefined;
    const caller = effectiveReq?.user || (effectiveReq?.roles ? effectiveReq : undefined);
    return this.ocrJobService.getJobFields(effectiveId, caller);
  }

  @Get('jobs/:id/json')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get formatted structured JSON output of OCR job' })
  @ApiParam({ name: 'id', description: 'OCR Job ID' })
  @SwaggerResponse({ status: 200, description: 'Structured JSON object' })
  async getJobJson(
    @Req() req: any,
    @Param('id') id?: string,
  ): Promise<any> {
    const effectiveId = typeof id === 'string' ? id : (typeof req === 'string' ? req : req?.params?.id);
    const effectiveReq = typeof id === 'string' ? req : undefined;
    const caller = effectiveReq?.user || (effectiveReq?.roles ? effectiveReq : undefined);
    return this.ocrJobService.getJobJson(effectiveId, caller);
  }

  // ─── Templates ───────────────────────────────────────────────────────────

  @Post('templates')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Create an OCR Document Template with field definitions' })
  @SwaggerResponse({ status: 201, type: OCRTemplateResponseDto })
  async createTemplate(@Req() req: any, @Body() dto: CreateOCRTemplateDto): Promise<OCRTemplateResponseDto> {
    return this.ocrJobService.createTemplate(req.user.userId, dto);
  }

  @Get('templates')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List all OCR Document Templates' })
  @SwaggerResponse({ status: 200, type: [OCRTemplateResponseDto] })
  async getTemplates(): Promise<OCRTemplateResponseDto[]> {
    return this.ocrJobService.getTemplates();
  }

  @Put('templates/:id')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update OCR Document Template and increment version' })
  @ApiParam({ name: 'id', description: 'Template ID' })
  @SwaggerResponse({ status: 200, type: OCRTemplateResponseDto })
  async updateTemplate(
    @Req() req: any,
    @Param('id') id: string,
    @Body() dto: UpdateOCRTemplateDto,
  ): Promise<OCRTemplateResponseDto> {
    return this.ocrJobService.updateTemplate(id, dto, req.user.userId);
  }

  @Delete('templates/:id')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Soft-delete an OCR Document Template' })
  @ApiParam({ name: 'id', description: 'Template ID' })
  @SwaggerResponse({ status: 200, description: 'Template soft-deleted' })
  async softDeleteTemplate(@Req() req: any, @Param('id') id: string): Promise<any> {
    return this.ocrJobService.softDeleteTemplate(id, req.user.userId);
  }

  // ─── Human Verification Workflow ─────────────────────────────────────────

  @Get('reviews/history')
  @HttpCode(HttpStatus.OK)
  @Roles('ADMIN', 'SUPER_ADMIN', 'DOCTOR', 'STAFF')
  @ApiOperation({ summary: 'Get paginated audit history of completed human OCR reviews' })
  @SwaggerResponse({ status: 200, type: [OCRReviewHistoryItemDto] })
  async getReviewHistory(
    @Req() req?: any,
    @Query() query?: OCRReviewHistoryQueryDto,
  ) {
    const isFirstArgQuery = req && !req.user && !req.headers && !req.roles;
    const effectiveQuery = isFirstArgQuery ? req : (query || {});
    const caller = isFirstArgQuery ? undefined : (req?.user || (req?.roles ? req : undefined));
    return this.ocrJobService.getReviewHistory(effectiveQuery, caller);
  }

  @Get('review')
  @HttpCode(HttpStatus.OK)
  @Roles('ADMIN', 'SUPER_ADMIN', 'DOCTOR', 'STAFF')
  @ApiOperation({ summary: 'List OCR jobs requiring manual human verification' })
  @SwaggerResponse({ status: 200, type: [OCRJobResponseDto] })
  async getJobsRequiringReview(@Req() req?: any): Promise<OCRJobResponseDto[]> {
    const caller = req?.user || (req?.roles ? req : undefined);
    return this.ocrJobService.getJobsRequiringReview(caller);
  }

  @Post('jobs/:jobId/reevaluate-subject')
  @HttpCode(HttpStatus.OK)
  @Roles('PATIENT', 'ADMIN', 'SUPER_ADMIN')
  @ApiOperation({ summary: 'Re-evaluate OCR job identity against the selected PET or FAMILY_MEMBER subject' })
  @ApiParam({ name: 'jobId', description: 'OCR Job ID' })
  async reevaluateSubjectIdentity(
    @Req() req: any,
    @Param('jobId') jobId: string,
    @Body()
    body: {
      recipientType?: string;
      petId?: string;
      familyMemberId?: string;
      confirmSave?: boolean;
      category?: string;
      subCategory?: string;
      title?: string;
      serviceDate?: string;
      providerName?: string;
      facilityName?: string;
      clinicalNotes?: string;
    },
  ): Promise<OCRJobResponseDto> {
    const userId = req.user?.id || req.user?.userId;
    const roles: string[] = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.ocrJobService.reevaluateJobSubjectIdentity({
      ocrJobId: jobId,
      userId,
      roles,
      recipientType: body?.recipientType || 'SELF',
      petId: body?.petId,
      familyMemberId: body?.familyMemberId,
      confirmSave: body?.confirmSave === true,
      category: body?.category,
      subCategory: body?.subCategory,
      title: body?.title,
      serviceDate: body?.serviceDate,
      providerName: body?.providerName,
      facilityName: body?.facilityName,
      clinicalNotes: body?.clinicalNotes,
    });
  }

  @Post('review/:jobId')
  @HttpCode(HttpStatus.OK)
  @Roles('ADMIN', 'SUPER_ADMIN', 'DOCTOR', 'STAFF')
  @ApiOperation({ summary: 'Submit human verification review for low-confidence OCR job' })
  @ApiParam({ name: 'jobId', description: 'OCR Job ID' })
  @SwaggerResponse({ status: 200, type: OCRVerificationResponseDto })
  async submitVerification(
    @Req() req: any,
    @Param('jobId') jobId: string,
    @Body() dto: VerifyOCRDto,
  ): Promise<OCRVerificationResponseDto> {
    const caller = req?.user || (req?.roles ? req : req);
    return this.ocrJobService.submitVerification(jobId, caller, dto);
  }

  // ─── Gemini AI Document Extraction Endpoints ──────────────────────────────

  @Post('insurance/extract')
  @HttpCode(HttpStatus.OK)
  @UseInterceptors(FileInterceptor('file'))
  @ApiConsumes('multipart/form-data')
  @ApiOperation({ summary: 'Extract structured insurance policy data via Gemini AI OCR' })
  async extractInsuranceCard(
    @Req() req: any,
    @UploadedFile() file: any,
    @Body() body?: any,
  ) {
    if (!file?.buffer) {
      throw new BadRequestException('A document image or PDF file is required for OCR extraction');
    }
    const result = await this.geminiOcrClient.extractInsuranceCard(file.buffer, file.mimetype || 'image/jpeg');
    const fields: Array<{ label: string; value: string; confidence?: number }> = [];
    if (result.providerName) fields.push({ label: 'providerName', value: result.providerName, confidence: result.confidence });
    if (result.policyNumber) fields.push({ label: 'policyNumber', value: result.policyNumber, confidence: result.confidence });
    if (result.groupNumber) fields.push({ label: 'groupNumber', value: result.groupNumber, confidence: result.confidence });
    if (result.memberName) fields.push({ label: 'memberName', value: result.memberName, confidence: result.confidence });
    if (result.insuranceType) fields.push({ label: 'insuranceType', value: result.insuranceType, confidence: result.confidence });
    if (result.copayDetails) fields.push({ label: 'copayDetails', value: result.copayDetails, confidence: result.confidence });

    const job = await this.ocrJobService.registerAiOcrJob({
      userId: req?.user?.userId || req?.user?.id,
      documentType: 'INSURANCE',
      fields,
      overallConfidence: result.confidence ?? 0,
      filename: file.originalname,
      fileBuffer: file.buffer,
      mimeType: file.mimetype || 'image/jpeg',
      engineModel: this.geminiOcrClient.getModelName(),
    });

    return {
      success: true,
      data: {
        ...result,
        ocrJobId: job.id,
        verificationStatus: job.status,
      },
      engine: 'Google-Gemini-AI',
    };
  }

  @Post('health-record/extract')
  @HttpCode(HttpStatus.OK)
  @UseInterceptors(FileInterceptor('file'))
  @ApiConsumes('multipart/form-data')
  @ApiOperation({ summary: 'Extract medical report metadata via Gemini AI OCR' })
  async extractHealthRecord(
    @Req() req: any,
    @UploadedFile() file: any,
    @Body() body?: any,
  ) {
    if (!file?.buffer) {
      throw new BadRequestException('A medical document image or PDF file is required for OCR extraction');
    }
    const actualMime = this.normalizeClinicalDocumentMime(file);
    const result = await this.geminiOcrClient.extractHealthRecord(file.buffer, actualMime);
    const fields: Array<{ label: string; value: string; confidence?: number }> = [];
    if (result.title) fields.push({ label: 'title', value: result.title, confidence: result.confidence });
    if (result.documentType) fields.push({ label: 'documentType', value: result.documentType, confidence: result.confidence });
    if (result.documentDate) fields.push({ label: 'documentDate', value: result.documentDate, confidence: result.confidence });
    if (result.providerOrFacility) fields.push({ label: 'providerOrFacility', value: result.providerOrFacility, confidence: result.confidence });
    if (result.prescribingDoctor) fields.push({ label: 'prescribingDoctor', value: result.prescribingDoctor, confidence: result.confidence });
    if (result.patientName) fields.push({ label: 'patientName', value: result.patientName, confidence: result.confidence });
    if (result.documentedDiagnosis) fields.push({ label: 'documentedDiagnosis', value: result.documentedDiagnosis, confidence: result.confidence });
    if (result.vitals?.bloodPressure) fields.push({ label: 'bloodPressure', value: result.vitals.bloodPressure, confidence: result.confidence });
    if (result.vitals?.heartRate) fields.push({ label: 'heartRate', value: result.vitals.heartRate, confidence: result.confidence });
    if (result.vitals?.temperature) fields.push({ label: 'temperature', value: result.vitals.temperature, confidence: result.confidence });
    if (result.medications && result.medications.length > 0) {
      fields.push({ label: 'medicationsCount', value: result.medications.length.toString(), confidence: result.confidence });
      result.medications.forEach((m, idx) => {
        fields.push({ label: `medication_${idx + 1}`, value: JSON.stringify(m), confidence: result.confidence });
      });
    }
    if (result.laboratoryInvestigations && result.laboratoryInvestigations.length > 0) {
      result.laboratoryInvestigations.forEach((l, idx) => {
        fields.push({ label: `lab_${idx + 1}`, value: JSON.stringify(l), confidence: result.confidence });
      });
    }
    if (result.clinicalNotes) fields.push({ label: 'clinicalNotes', value: result.clinicalNotes, confidence: result.confidence });
    if (result.summaryText && result.summaryText !== result.clinicalNotes) fields.push({ label: 'summaryText', value: result.summaryText, confidence: result.confidence });
    if (result.recommendations && result.recommendations.length > 0) {
      fields.push({ label: 'recommendations', value: result.recommendations.join('; '), confidence: result.confidence });
    }
    if (result.additionalFields && result.additionalFields.length > 0) {
      result.additionalFields.forEach((af) => {
        fields.push({ label: af.label, value: af.value, confidence: result.confidence });
      });
    }

    const rawText =
      (result.rawText && result.rawText.trim()) ||
      (result.summaryText && result.summaryText.trim()) ||
      (result.clinicalNotes && result.clinicalNotes.trim()) ||
      undefined;

    const job = await this.ocrJobService.registerAiOcrJob({
      userId: req?.user?.userId || req?.user?.id,
      targetProfileId: body?.targetProfileId || body?.patientProfileId,
      targetPatientName: body?.targetPatientName,
      recipientType: body?.recipientType,
      petId: body?.petId,
      familyMemberId: body?.familyMemberId,
      documentType: 'HEALTH_RECORD',
      fields,
      overallConfidence: result.confidence ?? 0,
      rawText,
      filename: file.originalname,
      fileBuffer: file.buffer,
      mimeType: actualMime,
      engineModel: this.geminiOcrClient.getModelName(),
    });

    return {
      success: true,
      data: {
        ...result,
        ocrJobId: job.id,
        verificationStatus: job.status,
      },
      engine: 'Google-Gemini-AI',
    };
  }

  @Post('dental-record/extract')
  @HttpCode(HttpStatus.OK)
  @UseInterceptors(FileInterceptor('file'))
  @ApiConsumes('multipart/form-data')
  @ApiOperation({ summary: 'Extract dental record metadata via Gemini AI OCR' })
  async extractDentalRecord(
    @Req() req: any,
    @UploadedFile() file: any,
    @Body() body?: any,
  ) {
    if (!file?.buffer) {
      throw new BadRequestException('A dental document image or PDF file is required for OCR extraction');
    }
    const actualMime = this.normalizeClinicalDocumentMime(file);
    const result = await this.geminiOcrClient.extractDentalRecord(file.buffer, actualMime);
    const fields: Array<{ label: string; value: string; confidence?: number }> = [];
    if (result.title) fields.push({ label: 'title', value: result.title, confidence: result.confidence });
    if (result.documentDate) fields.push({ label: 'documentDate', value: result.documentDate, confidence: result.confidence });
    if (result.clinicName) fields.push({ label: 'clinicName', value: result.clinicName, confidence: result.confidence });
    if (result.dentistName) fields.push({ label: 'dentistName', value: result.dentistName, confidence: result.confidence });
    if (result.procedureOrTooth) fields.push({ label: 'procedureOrTooth', value: result.procedureOrTooth, confidence: result.confidence });

    const job = await this.ocrJobService.registerAiOcrJob({
      userId: req?.user?.userId || req?.user?.id,
      targetProfileId: body?.targetProfileId || body?.patientProfileId,
      targetPatientName: body?.targetPatientName,
      recipientType: body?.recipientType,
      petId: body?.petId,
      familyMemberId: body?.familyMemberId,
      documentType: 'DENTAL',
      fields,
      overallConfidence: result.confidence ?? 0,
      filename: file.originalname,
      fileBuffer: file.buffer,
      mimeType: actualMime,
      engineModel: this.geminiOcrClient.getModelName(),
    });

    return {
      success: true,
      data: {
        ...result,
        ocrJobId: job.id,
        verificationStatus: job.status,
      },
      engine: 'Google-Gemini-AI',
    };
  }

  @Post('vision-record/extract')
  @HttpCode(HttpStatus.OK)
  @UseInterceptors(FileInterceptor('file'))
  @ApiConsumes('multipart/form-data')
  @ApiOperation({ summary: 'Extract vision/optometry prescription metadata via Gemini AI OCR' })
  async extractVisionRecord(
    @Req() req: any,
    @UploadedFile() file: any,
    @Body() body?: any,
  ) {
    if (!file?.buffer) {
      throw new BadRequestException('A vision prescription document image or PDF file is required for OCR extraction');
    }
    const actualMime = this.normalizeClinicalDocumentMime(file);
    const result = await this.geminiOcrClient.extractVisionRecord(file.buffer, actualMime);
    const fields: Array<{ label: string; value: string; confidence?: number }> = [];
    if (result.title) fields.push({ label: 'title', value: result.title, confidence: result.confidence });
    if (result.clinicOrOptometrist) fields.push({ label: 'clinicOrOptometrist', value: result.clinicOrOptometrist, confidence: result.confidence });
    if (result.prescribingDoctor) fields.push({ label: 'prescribingDoctor', value: result.prescribingDoctor, confidence: result.confidence });
    if (result.rightEyeSphere) fields.push({ label: 'rightEyeSphere', value: result.rightEyeSphere, confidence: result.confidence });
    if (result.leftEyeSphere) fields.push({ label: 'leftEyeSphere', value: result.leftEyeSphere, confidence: result.confidence });
    if (result.pupillaryDistance) fields.push({ label: 'pupillaryDistance', value: result.pupillaryDistance, confidence: result.confidence });

    const job = await this.ocrJobService.registerAiOcrJob({
      userId: req?.user?.userId || req?.user?.id,
      targetProfileId: body?.targetProfileId || body?.patientProfileId,
      targetPatientName: body?.targetPatientName,
      recipientType: body?.recipientType,
      petId: body?.petId,
      familyMemberId: body?.familyMemberId,
      documentType: 'VISION',
      fields,
      overallConfidence: result.confidence ?? 0,
      filename: file.originalname,
      fileBuffer: file.buffer,
      mimeType: actualMime,
      engineModel: this.geminiOcrClient.getModelName(),
    });

    return {
      success: true,
      data: {
        ...result,
        ocrJobId: job.id,
        verificationStatus: job.status,
      },
      engine: 'Google-Gemini-AI',
    };
  }

  @Post('dynamic/extract')
  @HttpCode(HttpStatus.OK)
  @UseInterceptors(FileInterceptor('file'))
  @ApiConsumes('multipart/form-data')
  @ApiOperation({ summary: 'Extract dynamic document metadata (Health, Insurance, Identity, Transport, etc.) via Gemini AI OCR' })
  async extractDynamicDocument(
    @Req() req: any,
    @UploadedFile() file: any,
    @Body() body?: any,
  ) {
    if (!file?.buffer) {
      throw new BadRequestException('A document image or PDF file is required for dynamic OCR extraction');
    }
    const result = await this.geminiOcrClient.extractDynamicDocument(file.buffer, file.mimetype || 'image/jpeg');

    const job = await this.ocrJobService.registerAiOcrJob({
      userId: req?.user?.userId || req?.user?.id,
      targetProfileId: body?.targetProfileId || body?.patientProfileId,
      targetPatientName: body?.targetPatientName,
      recipientType: body?.recipientType,
      petId: body?.petId,
      familyMemberId: body?.familyMemberId,
      documentType: result.documentCategory,
      fields: result.fields,
      overallConfidence: result.confidence ?? 0,
      rawText: result.summaryText,
      filename: file.originalname,
      fileBuffer: file.buffer,
      mimeType: file.mimetype || 'image/jpeg',
      engineModel: this.geminiOcrClient.getModelName(),
    });

    return {
      success: true,
      data: {
        ...result,
        ocrJobId: job.id,
        verificationStatus: job.status,
      },
      engine: 'Google-Gemini-AI',
    };
  }

  @Post('family-members/:memberId/supporting-document')
  @HttpCode(HttpStatus.CREATED)
  @Roles('PATIENT', 'ADMIN', 'SUPER_ADMIN')
  @UseInterceptors(FileInterceptor('file'))
  @ApiConsumes('multipart/form-data')
  @ApiOperation({ summary: 'Upload a family member supporting document, run OCR, and apply multi-factor identity matching' })
  async uploadFamilySupportingDocument(
    @Req() req: any,
    @Param('memberId') memberId: string,
    @UploadedFile() file: any,
  ) {
    if (!file?.buffer) {
      throw new BadRequestException('A supporting PDF or image file is required');
    }
    const actualMime = this.normalizeClinicalDocumentMime(file);
    let extractionFailed = false;
    let docCategory = 'OTHER';
    let docSubtype: string | undefined;
    let fields: Array<{ label: string; value: string; confidence?: number }> = [];
    let confidence = 0;
    let rawText: string | undefined;

    try {
      const result = await this.geminiOcrClient.extractDynamicDocument(file.buffer, actualMime);
      docCategory = result.documentCategory || 'OTHER';
      docSubtype = result.documentSubtype;
      fields = Array.isArray(result.fields) ? result.fields : [];
      confidence = Number(result.confidence ?? 0);
      rawText = result.summaryText;
    } catch {
      extractionFailed = true;
    }

    const userId = req?.user?.userId || req?.user?.id;
    const outcome = await this.ocrJobService.processFamilySupportingDocument({
      userId,
      memberId,
      fileBuffer: file.buffer,
      filename: file.originalname || 'supporting_document',
      mimeType: actualMime,
      documentCategory: docCategory,
      documentSubtype: docSubtype,
      fields,
      overallConfidence: confidence,
      rawText,
      extractionFailed,
      engineModel: this.geminiOcrClient.getModelName(),
    });

    return {
      success: true,
      data: outcome,
    };
  }
}



