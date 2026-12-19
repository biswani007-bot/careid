import {
  Injectable,
  NotFoundException,
  ConflictException,
  ForbiddenException,
  BadRequestException,
  ServiceUnavailableException,
  Inject,
  Optional,
} from '@nestjs/common';
import * as path from 'path';
import * as fs from 'fs';
import { createHash, randomUUID } from 'node:crypto';
import { AntivirusScannerService } from '@modules/storage/infrastructure/antivirus-scanner.service';
import { IOcrRepository } from '../../domain/repositories/ocr.repository.interface';
import { evaluateFamilySupportingDocumentOcrMatch } from './family-document-matcher';
import {
  OCRJobResponseDto, ExtractedFieldResponseDto, OCRTemplateResponseDto,
  OCRVerificationResponseDto, OCRDashboardResponseDto,
} from '../../presentation/dto/ocr-response.dto';
import {
  CreateOCRJobDto, CreateOCRTemplateDto, UpdateOCRTemplateDto, VerifyOCRDto,
  OCRReviewHistoryQueryDto,
} from '../../presentation/dto/ocr-enterprise.dto';
import { buildPaginationMeta } from '@common/dto/pagination.dto';
import { Logger } from 'nestjs-pino';
import { OcrWorkerClient, OcrWorkerResponse } from '../../infrastructure/clients/ocr-worker.client';
import { DocumentFieldExtractor } from '../../domain/services/document-field-extractor';

@Injectable()
export class OCRJobService {
  constructor(
    @Inject('IOcrRepository')
    private readonly ocrRepository: IOcrRepository,
    private readonly logger: Logger,
    @Optional()
    private readonly ocrWorkerClient?: OcrWorkerClient,
    @Optional()
    private readonly antivirusScanner?: AntivirusScannerService,
  ) {}

  // ─── Dashboard Stats ─────────────────────────────────────────────────────

  async getDashboardStats(): Promise<OCRDashboardResponseDto> {
    return this.ocrRepository.getDashboardStats();
  }

  // ─── OCR Jobs ─────────────────────────────────────────────────────────────

  async submitJob(userId: string, dto: CreateOCRJobDto): Promise<OCRJobResponseDto> {
    const job = await this.ocrRepository.createJob({ ...dto, submittedBy: userId });

    // Trigger local CPU-based OCR pipeline processing
    await this.processJobLocalPipeline(job.id);

    const processedJob = await this.ocrRepository.findJobById(job.id);
    await this.ocrRepository.createAuditLog({
      ocrJobId: job.id,
      action: 'JOB_SUBMITTED',
      performedBy: userId,
      details: `Submitted OCR job for attachment ${dto.medicalAttachmentId}`,
    });

    return this.mapJob(processedJob || job);
  }

  async reprocessJob(jobId: string, caller?: { userId: string; roles: string[] }): Promise<OCRJobResponseDto> {
    const job = await this.ocrRepository.findJobById(jobId);
    if (!job) {
      throw new NotFoundException('OCR job not found');
    }

    if (caller) {
      const roles = caller.roles || [];
      const isSuperAdmin = roles.includes('SUPER_ADMIN');
      const isAdmin = roles.includes('ADMIN');
      const isOwner = job.submittedBy === caller.userId;

      if (!isSuperAdmin && !isAdmin && !isOwner) {
        throw new ForbiddenException('You are not authorized to reprocess this OCR job');
      }
    }

    // State transition validation: active processing cannot be reprocessed simultaneously
    const inProgressStates = ['PREPROCESSING', 'OCR_RUNNING', 'EXTRACTING'];
    if (inProgressStates.includes(job.status)) {
      throw new ConflictException(`Cannot reprocess OCR job in active state '${job.status}'. Wait for current execution to finish.`);
    }

    // Execute local OCR processing pipeline
    await this.processJobLocalPipeline(job.id);

    const reprocessed = await this.ocrRepository.findJobById(job.id);
    await this.ocrRepository.createAuditLog({
      ocrJobId: job.id,
      action: 'JOB_REPROCESSED',
      performedBy: caller?.userId,
      details: `Reprocessed OCR job for attachment ${job.medicalAttachmentId}`,
    });

    return this.mapJob(reprocessed || job);
  }

  async validateJobAccess(jobId: string, caller?: any): Promise<any> {
    const job = await this.ocrRepository.findJobById(jobId);
    if (!job) {
      throw new NotFoundException('OCR job not found');
    }
    if (!caller) {
      return job;
    }

    const roles: string[] = Array.isArray(caller.roles)
      ? caller.roles
      : (caller.role ? [caller.role] : []);
    const upperRoles = roles.map((r) => r.toUpperCase());
    const userId = caller.userId || caller.id;

    if (upperRoles.includes('ADMIN') || upperRoles.includes('SUPER_ADMIN')) {
      return job;
    }

    if (job.submittedBy && job.submittedBy === userId) {
      return job;
    }

    if (typeof this.ocrRepository.verifyJobAccess === 'function') {
      const allowed = await this.ocrRepository.verifyJobAccess(jobId, userId, roles);
      if (!allowed) {
        throw new ForbiddenException('Access denied: You do not have permission to view or manage this OCR job.');
      }
    } else {
      if (typeof this.ocrRepository.findAttachmentById === 'function') {
        const att = await this.ocrRepository.findAttachmentById(job.medicalAttachmentId);
        if (att && caller.patientProfileId && att.patientProfileId === caller.patientProfileId) {
          return job;
        }
      }
      throw new ForbiddenException('Access denied: You do not have permission to view or manage this OCR job.');
    }

    return job;
  }

  async getJobs(status?: string, documentType?: string, page = 1, limit = 50, caller?: any): Promise<OCRJobResponseDto[]> {
    let jobs: any[];
    if (caller && typeof this.ocrRepository.findJobsScoped === 'function') {
      const roles: string[] = Array.isArray(caller.roles)
        ? caller.roles
        : (caller.role ? [caller.role] : []);
      const userId = caller.userId || caller.id;
      jobs = await this.ocrRepository.findJobsScoped(userId, roles, status, documentType, page, limit);
    } else {
      jobs = await this.ocrRepository.findJobs(status, documentType, page, limit);
    }
    return jobs.map((j) => this.mapJob(j));
  }

  async getJobById(id: string, caller?: any): Promise<OCRJobResponseDto> {
    const job = await this.validateJobAccess(id, caller);
    return this.mapJob(job);
  }

  async softDeleteJob(id: string, caller?: any): Promise<{ message: string }> {
    const job = await this.validateJobAccess(id, caller);

    const attachment =
      job.medicalAttachmentId &&
      typeof this.ocrRepository.findAttachmentById === 'function'
        ? await this.ocrRepository.findAttachmentById(job.medicalAttachmentId)
        : null;

    if (attachment?.medicalRecord && !attachment.medicalRecord.isDeleted) {
      const rec = attachment.medicalRecord;
      if (rec.status === 'ARCHIVED') {
        throw new ForbiddenException(
          'Archived clinical records are retained and cannot be deleted.',
        );
      }
      if (rec.isVerified === true || rec.sourceType === 'Prescribed by Doctor') {
        throw new ForbiddenException(
          'Doctor-authored or clinically verified records cannot be deleted.',
        );
      }
    }

    if (typeof this.ocrRepository.softDeleteJobCascade === 'function') {
      await this.ocrRepository.softDeleteJobCascade(id);
    } else {
      await this.ocrRepository.softDeleteJob(id);
    }

    await this.ocrRepository.createAuditLog({
      ocrJobId: id,
      action: 'OCR_JOB_DELETED',
      performedBy: caller?.userId || caller?.id || 'SYSTEM',
      details: `Soft-deleted OCR job ${id}`,
    });

    return { message: 'OCR job soft-deleted successfully' };
  }

  async getJobText(id: string, caller?: any): Promise<{ text: string }> {
    await this.validateJobAccess(id, caller);
    const pages = await this.ocrRepository.findPagesByJobId(id);
    const combinedText = pages.map((p) => p.rawText || '').join('\n\n--- Page Break ---\n\n');
    return { text: combinedText };
  }

  async getJobFields(id: string, caller?: any): Promise<ExtractedFieldResponseDto[]> {
    await this.validateJobAccess(id, caller);
    const fields = await this.ocrRepository.findExtractedFieldsByJobId(id);
    return fields.map((f) => ({
      id: f.id,
      ocrJobId: f.ocrJobId,
      fieldName: f.fieldName,
      fieldValue: f.fieldValue,
      confidence: f.confidence,
      boundingBox: f.boundingBox
        ? typeof f.boundingBox === 'string'
          ? (() => {
              try {
                return JSON.parse(f.boundingBox);
              } catch {
                return f.boundingBox;
              }
            })()
          : f.boundingBox
        : undefined,
      validationStatus: f.validationStatus,
      requiresReview: f.requiresReview,
      createdAt: f.createdAt.toISOString(),
    }));
  }

  async getJobJson(id: string, caller?: any): Promise<any> {
    const job = await this.validateJobAccess(id, caller);
    const fields = await this.ocrRepository.findExtractedFieldsByJobId(id);
    const structuredObject: Record<string, any> = {};
    for (const f of fields) {
      structuredObject[f.fieldName] = {
        value: f.fieldValue,
        confidence: f.confidence,
        status: f.validationStatus,
      };
    }

    return {
      jobId: job.id,
      medicalAttachmentId: job.medicalAttachmentId,
      documentType: job.documentType,
      overallConfidence: job.overallConfidence,
      confidenceLevel: job.confidenceLevel,
      status: job.status,
      isSimulated: false,
      engine: 'PP-OCRv4-Mobile-CPU',
      fields: structuredObject,
    };
  }

  // ─── Templates ───────────────────────────────────────────────────────────

  async createTemplate(userId: string, dto: CreateOCRTemplateDto): Promise<OCRTemplateResponseDto> {
    const existing = await this.ocrRepository.findTemplateByCode(dto.code);
    if (existing) throw new ConflictException(`OCR Template code '${dto.code}' already exists`);

    const tpl = await this.ocrRepository.createTemplate(dto);
    await this.ocrRepository.createAuditLog({
      action: 'TEMPLATE_CREATED',
      performedBy: userId,
      details: `Created OCR Template ${tpl.name} (${tpl.code})`,
    });
    return this.mapTemplate(tpl);
  }

  async getTemplates(): Promise<OCRTemplateResponseDto[]> {
    const templates = await this.ocrRepository.findTemplates();
    return templates.map((t) => this.mapTemplate(t));
  }

  async updateTemplate(id: string, dto: UpdateOCRTemplateDto, userId: string): Promise<OCRTemplateResponseDto> {
    const tpl = await this.ocrRepository.findTemplateById(id);
    if (!tpl) throw new NotFoundException('OCR Template not found');

    const updated = await this.ocrRepository.updateTemplate(id, dto);
    await this.ocrRepository.createAuditLog({
      action: 'TEMPLATE_UPDATED',
      performedBy: userId,
      details: `Updated OCR Template ${id} to version ${updated.version}`,
    });
    return this.mapTemplate(updated);
  }

  async softDeleteTemplate(id: string, userId: string): Promise<{ message: string }> {
    const tpl = await this.ocrRepository.findTemplateById(id);
    if (!tpl) throw new NotFoundException('OCR Template not found');

    await this.ocrRepository.softDeleteTemplate(id);
    await this.ocrRepository.createAuditLog({
      action: 'TEMPLATE_DELETED',
      performedBy: userId,
      details: `Soft-deleted OCR Template ${tpl.name}`,
    });
    return { message: 'OCR Template soft-deleted successfully' };
  }

  private mapTemplate(t: any): OCRTemplateResponseDto {
    return {
      id: t.id,
      code: t.code,
      name: t.name,
      documentType: t.documentType,
      fieldDefinitions: t.fieldDefinitions ? JSON.parse(t.fieldDefinitions) : undefined,
      validationRules: t.validationRules ? JSON.parse(t.validationRules) : undefined,
      version: t.version,
      isActive: t.isActive,
      createdAt: t.createdAt.toISOString(),
      updatedAt: t.updatedAt.toISOString(),
    };
  }

  // ─── Verification ────────────────────────────────────────────────────────

  async getJobsRequiringReview(caller?: { userId: string; roles: string[] }): Promise<OCRJobResponseDto[]> {
    let facilityIds: string[] | undefined = undefined;

    if (caller) {
      const roles = caller.roles || [];
      const isAdmin = roles.includes('ADMIN') || roles.includes('SUPER_ADMIN');

      if (!isAdmin) {
        facilityIds = await this.ocrRepository.getUserActiveFacilityIds(caller.userId);
        if (facilityIds.length === 0) {
          throw new ForbiddenException('Active healthcare facility affiliation is required to access the OCR review queue');
        }
      }
    }

    const jobs = await this.ocrRepository.findJobsRequiringReview(facilityIds);
    return jobs.map((j) => this.mapJob(j));
  }

  async submitVerification(
    jobId: string,
    caller: string | { userId: string; roles: string[] },
    dto: VerifyOCRDto,
  ): Promise<OCRVerificationResponseDto> {
    const userId = typeof caller === 'string' ? caller : caller.userId;
    const roles = typeof caller === 'object' && caller?.roles ? caller.roles : [];

    const validStatuses = ['APPROVED', 'REJECTED', 'CORRECTED', 'NEEDS_CORRECTION'];
    if (!validStatuses.includes(dto.reviewStatus)) {
      throw new BadRequestException(`Invalid review status: ${dto.reviewStatus}. Must be APPROVED, REJECTED, CORRECTED, or NEEDS_CORRECTION.`);
    }

    if (dto.reviewStatus === 'CORRECTED') {
      if (!dto.corrections || dto.corrections.length === 0) {
        throw new BadRequestException('Field corrections must be provided when reviewStatus is CORRECTED');
      }
    }

    const isSuperAdmin = roles.includes('SUPER_ADMIN');
    const isAdmin = roles.includes('ADMIN');

    // For DOCTOR and STAFF, enforce facility scoping and active facility requirement
    if (!isSuperAdmin && !isAdmin && roles.length > 0) {
      const userFacilityIds = await this.ocrRepository.getUserActiveFacilityIds(userId);
      if (userFacilityIds.length === 0) {
        throw new ForbiddenException('Active healthcare facility affiliation is required to review OCR jobs');
      }

      const jobFacilityIds = await this.ocrRepository.getJobFacilityIds(jobId);
      const hasFacilityMatch = jobFacilityIds.some((fid) => userFacilityIds.includes(fid));

      if (!hasFacilityMatch) {
        // Also check if caller submitted this job
        const job = await this.ocrRepository.findJobById(jobId);
        if (!job) {
          throw new NotFoundException('OCR job not found');
        }
        if (job.submittedBy !== userId) {
          throw new ForbiddenException('You are not authorized to review OCR jobs outside your affiliated facility');
        }
      }
    }

    // Execute atomic transaction for corrections, verification, audit log, and job status transition
    const ver = await this.ocrRepository.submitVerificationTransaction(jobId, userId, {
      reviewStatus: dto.reviewStatus,
      reviewNotes: dto.reviewNotes,
      confirmIdentityOverride: dto.confirmIdentityOverride,
      corrections: dto.corrections,
    });

    return {
      id: ver.id,
      ocrJobId: ver.ocrJobId,
      reviewedBy: ver.reviewedBy,
      reviewStatus: ver.reviewStatus,
      reviewNotes: ver.reviewNotes || undefined,
      completedAt: ver.completedAt ? ver.completedAt.toISOString() : undefined,
      createdAt: ver.createdAt.toISOString(),
    };
  }

  async getReviewHistory(
    dto: OCRReviewHistoryQueryDto,
    caller?: { userId: string; roles: string[] },
  ): Promise<{ data: any[]; meta: any }> {
    this.logger.log({ msg: 'OCR review history requested', query: dto });
    const page = dto.page || 1;
    const limit = dto.limit || 20;
    const startDate = dto.startDate ? new Date(dto.startDate) : undefined;
    const endDate = dto.endDate ? new Date(dto.endDate) : undefined;

    let facilityIds: string[] | undefined = undefined;

    if (caller) {
      const roles = caller.roles || [];
      const isAdmin = roles.includes('ADMIN') || roles.includes('SUPER_ADMIN');

      if (!isAdmin) {
        facilityIds = await this.ocrRepository.getUserActiveFacilityIds(caller.userId);
        if (facilityIds.length === 0) {
          throw new ForbiddenException('Active healthcare facility affiliation is required to view OCR review history');
        }

        // If reviewerId filter is provided for another user, verify they share facility
        if (dto.reviewerId && dto.reviewerId !== caller.userId) {
          const targetFacilityIds = await this.ocrRepository.getUserActiveFacilityIds(dto.reviewerId);
          const shareFacility = targetFacilityIds.some((fid) => facilityIds?.includes(fid));
          if (!shareFacility) {
            throw new ForbiddenException('You are not authorized to view review history from other facilities');
          }
        }
      }
    }

    const result = await this.ocrRepository.findReviewHistory({
      page,
      limit,
      status: dto.status,
      reviewerId: dto.reviewerId,
      facilityIds,
      startDate,
      endDate,
    });

    const items = result.items.map((v) => ({
      id: v.id,
      ocrJobId: v.ocrJobId,
      reviewedBy: v.reviewedBy,
      reviewStatus: v.reviewStatus,
      reviewNotes: v.reviewNotes || undefined,
      completedAt: v.completedAt ? v.completedAt.toISOString() : undefined,
      createdAt: v.createdAt.toISOString(),
      job: v.ocrJob ? {
        id: v.ocrJob.id,
        medicalAttachmentId: v.ocrJob.medicalAttachmentId,
        documentType: v.ocrJob.documentType,
        status: v.ocrJob.status,
        overallConfidence: v.ocrJob.overallConfidence,
      } : undefined,
      fields: v.ocrJob?.extractedFields?.map((f: any) => ({
        id: f.id,
        ocrJobId: f.ocrJobId,
        fieldName: f.fieldName,
        fieldValue: f.fieldValue,
        confidence: f.confidence,
        validationStatus: f.validationStatus,
        requiresReview: f.requiresReview,
        createdAt: f.createdAt.toISOString(),
      })) || [],
    }));

    return {
      data: items,
      meta: buildPaginationMeta(result.total, dto.page, dto.limit),
    };
  }

  // ─── Local CPU OCR Pipeline Engine ───────────────────────────────────────

  private async processJobLocalPipeline(jobId: string): Promise<void> {
    const startTime = Date.now();
    const job = await this.ocrRepository.findJobById(jobId);
    if (!job) {
      throw new NotFoundException('OCR job not found');
    }

    await this.ocrRepository.updateJobStatus(jobId, 'PREPROCESSING');

    // 1. Resolve document source file
    let resolvedFilePath: string | undefined;
    let fileBuffer: Buffer | undefined;
    let originalFilename = 'document.png';

    if (job.medicalAttachmentId) {
      const attachment = typeof this.ocrRepository.findAttachmentById === 'function'
        ? await this.ocrRepository.findAttachmentById(job.medicalAttachmentId)
        : null;
      if (attachment) {
        originalFilename = attachment.fileName || attachment.originalName || originalFilename;

        // Check local storage locations
        const candidatePaths = [
          path.join(process.cwd(), 'data', 'uploads', 'attachments', originalFilename),
          path.join(process.cwd(), 'data', 'uploads', originalFilename),
          attachment.storageKey ? path.join(process.cwd(), attachment.storageKey) : null,
          attachment.storageKey ? path.join(process.cwd(), 'data', attachment.storageKey) : null,
        ].filter(Boolean) as string[];

        for (const p of candidatePaths) {
          if (fs.existsSync(p)) {
            resolvedFilePath = p;
            break;
          }
        }

        // If not found locally and storageUrl is http/https, fetch buffer
        if (!resolvedFilePath && attachment.storageUrl && /^https?:\/\//i.test(attachment.storageUrl)) {
          try {
            const resp = await fetch(attachment.storageUrl);
            if (resp.ok) {
              const arrayBuf = await resp.arrayBuffer();
              fileBuffer = Buffer.from(arrayBuf);
            }
          } catch (fetchErr: any) {
            this.logger.warn(`Could not fetch attachment from remote URL ${attachment.storageUrl}: ${fetchErr.message}`);
          }
        }
      }
    }

    // Ensure source document file was resolved from storage or local disk
    if (!resolvedFilePath && !fileBuffer) {
      const errMsg = `Source document file for medical attachment '${job.medicalAttachmentId}' could not be resolved from storage or disk.`;
      const durationMs = Date.now() - startTime;
      await this.ocrRepository.updateJobStatus(jobId, 'FAILED', 0.0, 'LOW', durationMs, errMsg);
      throw new NotFoundException(errMsg);
    }

    const ext = path.extname(originalFilename).toLowerCase();
    const allowedExtensions = ['.png', '.jpg', '.jpeg', '.tiff', '.tif', '.bmp', '.webp', '.pdf'];
    if (ext && !allowedExtensions.includes(ext)) {
      const errMsg = `Unsupported file format '${ext}'. OCR engine only supports standard image files (PNG, JPG, TIFF, BMP, WEBP) and PDF documents.`;
      const durationMs = Date.now() - startTime;
      await this.ocrRepository.updateJobStatus(jobId, 'FAILED', 0.0, 'LOW', durationMs, errMsg);
      throw new BadRequestException(errMsg);
    }

    await this.ocrRepository.updateJobStatus(jobId, 'OCR_RUNNING');

    let workerResult: OcrWorkerResponse;
    if (this.ocrWorkerClient) {
      try {
        if (fileBuffer) {
          workerResult = await this.ocrWorkerClient.processBuffer(fileBuffer, originalFilename, job.documentType);
        } else if (resolvedFilePath) {
          const workerUrl = typeof this.ocrWorkerClient.getWorkerUrl === 'function' ? this.ocrWorkerClient.getWorkerUrl() : '';
          const isRemoteWorker = Boolean(
            workerUrl &&
            !workerUrl.startsWith('http://127.0.0.1') &&
            !workerUrl.startsWith('http://localhost') &&
            !workerUrl.startsWith('http://0.0.0.0')
          );

          if (isRemoteWorker) {
            if (fs.existsSync(resolvedFilePath)) {
              const diskBuf = await fs.promises.readFile(resolvedFilePath);
              workerResult = await this.ocrWorkerClient.processBuffer(diskBuf, originalFilename, job.documentType);
            } else {
              throw new BadRequestException(
                'Remote OCR service requires binary multipart transfer (processBuffer), but source document file is not found on disk.',
              );
            }
          } else {
            workerResult = await this.ocrWorkerClient.processFile(resolvedFilePath, job.documentType);
          }
        } else {
          throw new BadRequestException('No source document file available for OCR processing');
        }
      } catch (err: any) {
        const durationMs = Date.now() - startTime;
        await this.ocrRepository.updateJobStatus(jobId, 'FAILED', 0.0, 'LOW', durationMs, err.message);
        this.logger.error(`OCR processing failed for job ${jobId}: ${err.message}`);
        throw err;
      }
    } else {
      const errMsg = 'OCR worker client service is unavailable. Cannot process document.';
      const durationMs = Date.now() - startTime;
      await this.ocrRepository.updateJobStatus(jobId, 'FAILED', 0.0, 'LOW', durationMs, errMsg);
      throw new ServiceUnavailableException(errMsg);
    }

    if (!workerResult.success) {
      const errMsg = workerResult.error || 'OCR worker reported failure processing document.';
      const durationMs = Date.now() - startTime;
      await this.ocrRepository.updateJobStatus(jobId, 'FAILED', 0.0, 'LOW', durationMs, errMsg);
      throw new ServiceUnavailableException(errMsg);
    }

    // Persist OCR pages
    await this.ocrRepository.updateJobStatus(jobId, 'EXTRACTING');

    for (const page of workerResult.pages || []) {
      await this.ocrRepository.createPage({
        ocrJobId: jobId,
        pageNumber: page.pageNumber,
        imagePath: page.imagePath || resolvedFilePath || originalFilename,
        rawText: page.rawText,
        confidence: page.confidence || workerResult.overallConfidence,
        rotationAngle: 0.0,
        processingMetadata: {
          engine: workerResult.engine,
          ocrVersion: workerResult.ocrVersion || 'PP-OCRv4',
          isSimulated: false,
          durationMs: workerResult.durationMs,
        },
      });
    }

    // Extract structured clinical / financial fields
    const fieldsToExtract = DocumentFieldExtractor.extractFields(workerResult, job.documentType);

    let sumConfidence = 0;
    for (const f of fieldsToExtract) {
      sumConfidence += f.confidence;
      await this.ocrRepository.createExtractedField({
        ocrJobId: jobId,
        fieldName: f.name,
        fieldValue: f.value,
        confidence: f.confidence,
        boundingBox: f.boundingBox ? JSON.stringify(f.boundingBox) : undefined,
        validationStatus: f.validationStatus,
        requiresReview: f.requiresReview,
      });
    }

    const overallConfidence = fieldsToExtract.length > 0 ? sumConfidence / fieldsToExtract.length : workerResult.overallConfidence;
    const confidenceLevel = overallConfidence >= 0.90 ? 'HIGH' : overallConfidence >= 0.75 ? 'MEDIUM' : 'LOW';
    const finalStatus = overallConfidence < 0.85 ? 'REVIEW_REQUIRED' : 'COMPLETED';
    const durationMs = Date.now() - startTime;

    await this.ocrRepository.updateJobStatus(jobId, finalStatus, overallConfidence, confidenceLevel, durationMs);
  }

  private mapJob(j: any): OCRJobResponseDto {
    let targetProfileId: string | undefined;
    let targetPatientName: string | undefined;
    let recipientType: string | undefined;
    let petId: string | undefined;
    let familyMemberId: string | undefined;
    let documentSubjectName: string | undefined;
    let isIdentityMismatch: boolean | undefined;
    let autoApprovalBlockedReason: string | undefined;

    if (Array.isArray(j.pages)) {
      for (const p of j.pages) {
        if (p.processingMetadata) {
          const meta = typeof p.processingMetadata === 'string'
            ? (() => { try { return JSON.parse(p.processingMetadata); } catch { return null; } })()
            : p.processingMetadata;
          if (meta) {
            if (meta.targetProfileId) targetProfileId = meta.targetProfileId;
            if (meta.targetPatientName) targetPatientName = meta.targetPatientName;
            if (meta.recipientType) recipientType = String(meta.recipientType);
            if (meta.petId) petId = String(meta.petId);
            if (meta.familyMemberId) familyMemberId = String(meta.familyMemberId);
            if (meta.documentSubjectName) documentSubjectName = meta.documentSubjectName;
            if (typeof meta.isIdentityMismatch === 'boolean') isIdentityMismatch = meta.isIdentityMismatch;
            if (meta.autoApprovalBlockedReason) autoApprovalBlockedReason = String(meta.autoApprovalBlockedReason);
          }
        }
      }
    }

    if (!documentSubjectName && Array.isArray(j.extractedFields)) {
      const pField = j.extractedFields.find((f: any) =>
        f.fieldName === 'patient_name' || f.fieldName === 'patientName' || f.fieldName === 'memberName'
      );
      if (pField && pField.fieldValue) {
        documentSubjectName = pField.fieldValue;
      }
    }

    const verifications = Array.isArray(j.verifications) ? j.verifications : [];
    const latestVer = verifications.length > 0
      ? [...verifications].sort((a: any, b: any) => new Date(b.createdAt || 0).getTime() - new Date(a.createdAt || 0).getTime())[0]
      : null;
    const latestReviewStatus = latestVer?.reviewStatus ? String(latestVer.reviewStatus).toUpperCase() : undefined;

    let patientUploadStatus = 'PROCESSING';
    if (j.status === 'FAILED' || latestReviewStatus === 'REJECTED') {
      patientUploadStatus = 'REJECTED';
    } else if (j.status === 'COMPLETED' || latestReviewStatus === 'APPROVED' || latestReviewStatus === 'CORRECTED') {
      patientUploadStatus = 'APPROVED';
    } else if (j.status === 'REVIEW_REQUIRED' && latestReviewStatus === 'NEEDS_CORRECTION') {
      patientUploadStatus = 'NEEDS_CORRECTION';
    } else if (j.status === 'REVIEW_REQUIRED') {
      patientUploadStatus = 'AWAITING_REVIEW';
    } else if (j.status === 'QUEUED') {
      patientUploadStatus = 'UPLOADED';
    }

    const attachment = (j as any).attachment || null;
    const liveProfile = (j as any).patientProfile || attachment?.patientProfile || null;
    const livePatientName = liveProfile
      ? [liveProfile.firstName, liveProfile.lastName].filter(Boolean).join(' ').trim()
      : '';
    const resolvedPatientId = liveProfile?.id || attachment?.patientProfileId || targetProfileId;
    const resolvedPatientNumber = liveProfile?.patientNumber || undefined;
    const resolvedPatientName = livePatientName || targetPatientName;

    if (attachment?.virusScanStatus && attachment.virusScanStatus !== 'CLEAN') {
      const scanBlocker = attachment.virusScanStatus === 'PENDING' ? 'SECURITY_SCAN_PENDING' : 'SECURITY_SCAN_FAILED';
      if (!autoApprovalBlockedReason) {
        autoApprovalBlockedReason = scanBlocker;
      } else if (!autoApprovalBlockedReason.includes(scanBlocker)) {
        autoApprovalBlockedReason = `${autoApprovalBlockedReason}, ${scanBlocker}`;
      }
    }

    return {
      id: j.id,
      medicalAttachmentId: j.medicalAttachmentId,
      documentType: j.documentType,
      status: j.status,
      submittedBy: j.submittedBy || undefined,
      startedAt: j.startedAt ? j.startedAt.toISOString() : undefined,
      completedAt: j.completedAt ? j.completedAt.toISOString() : undefined,
      processingTimeMs: j.processingTimeMs || undefined,
      overallConfidence: j.overallConfidence || undefined,
      confidenceLevel: j.confidenceLevel,
      failureReason: j.failureReason || undefined,
      isSimulated: false,
      extractionEngine: 'PP-OCRv4-Mobile-CPU',
      patientId: resolvedPatientId,
      patientNumber: resolvedPatientNumber,
      patientName: resolvedPatientName,
      targetProfileId: resolvedPatientId,
      targetPatientName: resolvedPatientName,
      recipientType,
      petId,
      familyMemberId,
      documentSubjectName,
      isIdentityMismatch,
      autoApprovalBlockedReason,
      virusScanStatus: attachment?.virusScanStatus || undefined,
      attachmentMimeType: attachment?.mimeType || undefined,
      attachmentFileName: attachment?.fileName || undefined,
      publishedMedicalRecordId: attachment?.medicalRecordId || undefined,
      patientUploadStatus,
      reviewNotes: latestVer?.reviewNotes || j.failureReason || undefined,
      pages: j.pages?.map((p: any) => ({
        id: p.id,
        ocrJobId: p.ocrJobId,
        pageNumber: p.pageNumber,
        imagePath: p.imagePath || undefined,
        rawText: p.rawText || undefined,
        confidence: p.confidence,
        rotationAngle: p.rotationAngle,
        processingMetadata: p.processingMetadata
          ? typeof p.processingMetadata === 'string'
            ? (() => {
                try {
                  return JSON.parse(p.processingMetadata);
                } catch {
                  return p.processingMetadata;
                }
              })()
            : p.processingMetadata
          : undefined,
        createdAt: p.createdAt.toISOString(),
      })) || [],
      extractedFields: j.extractedFields?.map((f: any) => ({
        id: f.id,
        ocrJobId: f.ocrJobId,
        fieldName: f.fieldName,
        fieldValue: f.fieldValue,
        confidence: f.confidence,
        boundingBox: f.boundingBox
          ? typeof f.boundingBox === 'string'
            ? (() => {
                try {
                  return JSON.parse(f.boundingBox);
                } catch {
                  return f.boundingBox;
                }
              })()
            : f.boundingBox
          : undefined,
        validationStatus: f.validationStatus,
        requiresReview: f.requiresReview,
        createdAt: f.createdAt.toISOString(),
      })) || [],
      verifications: j.verifications?.map((v: any) => ({
        id: v.id,
        ocrJobId: v.ocrJobId,
        reviewedBy: v.reviewedBy,
        reviewStatus: v.reviewStatus,
        reviewNotes: v.reviewNotes || undefined,
        completedAt: v.completedAt ? v.completedAt.toISOString() : undefined,
        createdAt: v.createdAt.toISOString(),
      })) || [],
      createdAt: j.createdAt ? (typeof j.createdAt === 'string' ? j.createdAt : j.createdAt.toISOString()) : new Date().toISOString(),
      updatedAt: j.updatedAt ? (typeof j.updatedAt === 'string' ? j.updatedAt : j.updatedAt.toISOString()) : new Date().toISOString(),
    };
  }

  // ─── Direct Durable OCR Job Ingestion for AI Document Scans ─────────────

  async registerAiOcrJob(params: {
    userId?: string;
    targetProfileId?: string;
    targetPatientName?: string;
    recipientType?: string;
    petId?: string;
    familyMemberId?: string;
    documentType: string;
    fields: Array<{ label: string; value: string; confidence?: number; isSensitive?: boolean }>;
    overallConfidence: number;
    rawText?: string;
    filename?: string;
    fileBuffer?: Buffer;
    mimeType?: string;
    engineModel?: string;
  }): Promise<OCRJobResponseDto> {
    const validDocTypes: Record<string, string> = {
      INSURANCE: 'INSURANCE_DOCUMENT',
      HEALTH_RECORD: 'UNKNOWN',
      DENTAL: 'MEDICAL_REPORT',
      VISION: 'MEDICAL_REPORT',
      IDENTITY: 'HEALTH_CARD',
      TRANSPORT: 'UNKNOWN',
      OTHER: 'UNKNOWN',
    };

    const extractedType = params.fields.find((field) => field.label === 'documentType')?.value.trim().toUpperCase().replace(/[ -]+/g, '_');
    const supportedTypes = new Set(['PRESCRIPTION', 'LAB_REPORT', 'DIAGNOSTIC_REPORT', 'MEDICAL_REPORT', 'REFERRAL', 'DISCHARGE_SUMMARY', 'VACCINATION_RECORD', 'MEDICAL_CERTIFICATE']);
    const docTypeEnum = extractedType && supportedTypes.has(extractedType)
      ? extractedType : validDocTypes[params.documentType.toUpperCase()] || 'UNKNOWN';
    const validFields = Array.isArray(params.fields)
      ? params.fields.filter((f) => f && f.label && typeof f.value === 'string' && f.value.trim().length > 0)
      : [];
    const totalFields = Array.isArray(params.fields) ? params.fields.length : 0;

    let finalConfidence = typeof params.overallConfidence === 'number' && params.overallConfidence > 0
      ? params.overallConfidence
      : 0;
    let confidenceSource: 'GEMINI' | 'MEASURED_EXTRACTION_QUALITY' = 'GEMINI';
    let scoringMethod = 'gemini_model_confidence';

    if (finalConfidence <= 0) {
      confidenceSource = 'MEASURED_EXTRACTION_QUALITY';
      if (validFields.length === 0) {
        finalConfidence = 0;
        scoringMethod = 'insufficient_evidence_no_fields';
      } else {
        const nonEmptyRatio = totalFields > 0 ? validFields.length / totalFields : 0;
        const fieldCountFactor = Math.min(1, validFields.length / 5);
        const hasRawText = Boolean(params.rawText && params.rawText.trim().length > 20);
        finalConfidence = Number(
          (0.45 + 0.30 * nonEmptyRatio + 0.15 * fieldCountFactor + (hasRawText ? 0.05 : 0)).toFixed(2),
        );
        scoringMethod = 'non_empty_fields_ratio_v1';
      }
    }

    const confidenceLevel =
      finalConfidence >= 0.80 ? 'HIGH' : finalConfidence >= 0.50 ? 'MEDIUM' : 'LOW';

    // Extract document subject name from fields if available
    let documentSubjectName: string | undefined;
    const pField = params.fields.find((f) => {
      const lbl = f.label.toLowerCase().replace(/[^a-z]/g, '');
      return (
        lbl === 'patientname' ||
        lbl === 'membername' ||
        lbl === 'patient' ||
        lbl === 'passengername' ||
        lbl === 'cardholdername'
      );
    });
    if (pField && pField.value) {
      documentSubjectName = pField.value.trim();
    }

    // Determine target profile and clinical subject (SELF | FAMILY_MEMBER | PET)
    let targetProfileId = params.targetProfileId;
    let targetPatientName = params.targetPatientName;
    const rawRecipientType = String(params.recipientType || '').trim().toUpperCase();
    const rawPetId = params.petId ? String(params.petId).trim() : '';
    const rawFamilyMemberId = params.familyMemberId ? String(params.familyMemberId).trim() : '';
    let resolvedRecipientType: 'SELF' | 'FAMILY_MEMBER' | 'PET' =
      rawRecipientType === 'PET' || rawPetId
        ? 'PET'
        : rawRecipientType === 'FAMILY_MEMBER' || rawFamilyMemberId
          ? 'FAMILY_MEMBER'
          : 'SELF';
    let resolvedPetId: string | null = null;
    let resolvedFamilyMemberId: string | null = null;

    if (rawPetId && rawFamilyMemberId) {
      throw new ForbiddenException('Cannot specify both petId and familyMemberId for OCR subject');
    }

    // 0. Resolve Patient Profile & Validate Subject Ownership
    let attachmentId = '00000000-0000-0000-0000-000000000000';
    let documentUrl: string | undefined;

    if (params.fileBuffer && params.fileBuffer.length > 0) {
      const profile = params.userId
        ? await this.ocrRepository.findPatientProfileByUserId(params.userId)
        : null;
      if (!profile || (targetProfileId && targetProfileId !== profile.id)) {
        throw new ForbiddenException('OCR attachment subject is not authorized');
      }

      if (resolvedRecipientType === 'PET') {
        if (!rawPetId) {
          throw new ForbiddenException('petId is required for PET OCR uploads');
        }
        const pet = await this.ocrRepository.findPetById?.(rawPetId);
        if (!pet || pet.ownerUserId !== params.userId) {
          throw new ForbiddenException('OCR attachment pet subject is not authorized');
        }
        resolvedPetId = pet.id;
        // Authoritatively match against the PET's name, never the guardian's human name.
        targetPatientName = pet.name;
      } else if (resolvedRecipientType === 'FAMILY_MEMBER') {
        if (!rawFamilyMemberId) {
          throw new ForbiddenException('familyMemberId is required for FAMILY_MEMBER OCR uploads');
        }
        const member = await this.ocrRepository.findFamilyMemberById?.(rawFamilyMemberId);
        if (!member || member.patientProfileId !== profile.id || member.status !== 'ACTIVE') {
          throw new ForbiddenException('OCR attachment family member subject is not authorized');
        }
        resolvedFamilyMemberId = member.id;
        // Authoritatively match against the FAMILY MEMBER's name, never the primary account holder.
        targetPatientName = member.fullName;
      }

      try {

        if (profile) {
          if (!targetProfileId) targetProfileId = profile.id;
          if (!targetPatientName) {
            targetPatientName = [profile.firstName, profile.lastName].filter(Boolean).join(' ').trim() || profile.fullName;
          }

          const ext = params.mimeType === 'image/webp' ? '.webp' : (params.mimeType?.includes('png') ? '.png' : (params.mimeType?.includes('pdf') ? '.pdf' : '.jpg'));
          const safeName = path.basename((params.filename || 'scanned_document').replace(/\\/g, '/')).replace(/[^a-zA-Z0-9._-]/g, '_');
          const fileName = `att-${profile.id}-${randomUUID()}-${safeName}${ext}`;
          const uploadDir = path.join(process.cwd(), 'data', 'uploads', 'attachments');
          if (!fs.existsSync(uploadDir)) {
            fs.mkdirSync(uploadDir, { recursive: true });
          }
          const diskPath = path.join(uploadDir, fileName);
          fs.writeFileSync(diskPath, params.fileBuffer);
          if (!fs.existsSync(diskPath) || fs.statSync(diskPath).size !== params.fileBuffer.length) {
            throw new ServiceUnavailableException('OCR original attachment persistence verification failed');
          }

          const storageKey = `attachments/${fileName}`;
          documentUrl = `/api/v1/attachments/file/${fileName}`;

          const attachment = await this.ocrRepository.createMedicalAttachment({
            patientProfileId: profile.id,
            familyMemberId: resolvedFamilyMemberId || undefined,
            fileName,
            originalName: params.filename || 'scanned_document',
            fileSize: params.fileBuffer.length,
            mimeType: params.mimeType || 'image/jpeg',
            category: docTypeEnum === 'INSURANCE_DOCUMENT' ? 'INSURANCE_DOCUMENT' : 'SCANNED_DOC',
            storageKey,
            storageUrl: documentUrl,
            checksum: createHash('sha256').update(params.fileBuffer).digest('hex'),
          });

          if (attachment?.id) {
            attachmentId = attachment.id;
            // Scan the originally persisted bytes synchronously so virusScanStatus is known immediately.
            try {
              await this.antivirusScanner?.scanAttachment(attachmentId);
            } catch {
              // Fail closed: attachment remains non-CLEAN and blocked until scan succeeds
            }
          }
        }
      } catch {
        throw new ServiceUnavailableException('OCR original attachment could not be stored');
      }
    }

    // Compute identity mismatch flag
    let isIdentityMismatch = false;
    if (documentSubjectName && targetPatientName) {
      const normDoc = documentSubjectName.toLowerCase().replace(/[^a-z0-9]/g, '');
      const normTarget = targetPatientName.toLowerCase().replace(/[^a-z0-9]/g, '');
      if (normDoc && normTarget && !normTarget.includes(normDoc) && !normDoc.includes(normTarget)) {
        isIdentityMismatch = true;
      }
    }

    const hasValidAttachment =
      attachmentId !== '00000000-0000-0000-0000-000000000000' &&
      Boolean(params.fileBuffer && params.fileBuffer.length > 0);
    const hasVerifiedSubjectOwnership = Boolean(targetProfileId);
    const hasQualityConfidence =
      finalConfidence >= 0.80 &&
      (confidenceSource as string) !== 'NO_DATA' &&
      params.fields.length >= 2;
    const hasVerifiedIdentity = Boolean(
      documentSubjectName && targetPatientName && !isIdentityMismatch,
    );
    const hasNoSuspiciousData = !params.fields.some((f) =>
      String(f.value || '').includes('?'),
    );

    const autoApprovalBlockers: string[] = [];
    if (!hasValidAttachment) autoApprovalBlockers.push('MISSING_VALID_ATTACHMENT');
    if (!hasVerifiedSubjectOwnership) autoApprovalBlockers.push('UNVERIFIED_SUBJECT_OWNERSHIP');
    if (!hasQualityConfidence) autoApprovalBlockers.push('INSUFFICIENT_OCR_QUALITY');
    if (isIdentityMismatch) autoApprovalBlockers.push('IDENTITY_MISMATCH');
    else if (!hasVerifiedIdentity) autoApprovalBlockers.push('UNVERIFIED_CLINICAL_IDENTITY');
    if (!hasNoSuspiciousData) autoApprovalBlockers.push('SUSPICIOUS_EXTRACTED_DATA');

    const shouldAutoApprove = autoApprovalBlockers.length === 0;
    const approvedAtIso = shouldAutoApprove ? new Date().toISOString() : null;
    const approvalReason = shouldAutoApprove
      ? 'Automatically approved: valid document, OCR quality >= 0.80, clinical subject ownership verified, and identity matched.'
      : null;

    // 1. Create durable OCR Job with real attachment reference
    const job = await this.ocrRepository.createJob({
      medicalAttachmentId: attachmentId,
      documentType: docTypeEnum,
      status: 'REVIEW_REQUIRED',
      submittedBy: params.userId || null,
    });

    // 2. Update status and calibrated confidence
    await this.ocrRepository.updateJobStatus(
      job.id,
      'REVIEW_REQUIRED',
      finalConfidence,
      confidenceLevel,
      undefined,
      undefined,
    );

    // 3. Create real OCR Page with documentUrl, target profile, and identity metadata
    await this.ocrRepository.createPage({
      ocrJobId: job.id,
      pageNumber: 1,
      imagePath: documentUrl || null,
      rawText: params.rawText || null,
      confidence: finalConfidence,
      rotationAngle: 0.0,
      processingMetadata: {
        engine: params.engineModel || 'Gemini AI',
        confidenceSource,
        scoringMethod,
        uploadedAt: new Date().toISOString(),
        originalFilename: params.filename,
        targetProfileId: targetProfileId || null,
        targetPatientName: targetPatientName || null,
        recipientType: resolvedRecipientType,
        petId: resolvedPetId,
        familyMemberId: resolvedFamilyMemberId,
        documentSubjectName: documentSubjectName || null,
        isIdentityMismatch,
        approvalSource: shouldAutoApprove ? 'AUTO_APPROVAL' : null,
        approvedAt: approvedAtIso,
        approvalReason,
        autoApprovalBlockedReason: autoApprovalBlockers.length > 0 ? autoApprovalBlockers.join(', ') : null,
      },
    });

    // 4. Persist extracted fields
    for (const f of params.fields) {
      if (f.label && f.value) {
        await this.ocrRepository.createExtractedField({
          ocrJobId: job.id,
          fieldName: f.label,
          fieldValue: f.isSensitive ? f.value.replace(/\d(?=\d{4})/g, 'X') : f.value,
          confidence: f.confidence || finalConfidence,
          validationStatus: shouldAutoApprove ? 'VALID' : 'PENDING',
          requiresReview: !shouldAutoApprove,
        });
      }
    }

    // 5. Create Audit Log & Auto-Approve atomically if eligible
    await this.ocrRepository.createAuditLog({
      ocrJobId: job.id,
      action: 'AI_OCR_PROCESSED',
      performedBy: params.userId,
      details: `${params.engineModel || 'Gemini AI'} extracted ${params.fields.length} fields for ${params.documentType} (Status: ${shouldAutoApprove ? 'AUTO_APPROVED' : 'REVIEW_REQUIRED'}, Blockers: ${autoApprovalBlockers.join(',') || 'NONE'}, Attachment: ${attachmentId})`,
    });

    if (shouldAutoApprove) {
      await this.ocrRepository.submitVerificationTransaction(job.id, 'SYSTEM_AUTO_APPROVAL', {
        reviewStatus: 'APPROVED',
        reviewNotes: approvalReason!,
      });
      await this.ocrRepository.createAuditLog({
        ocrJobId: job.id,
        action: 'OCR_AUTO_APPROVED',
        performedBy: 'SYSTEM_AUTO_APPROVAL',
        details: `${approvalReason} (approvedAt=${approvedAtIso})`,
      });
    }

    const refreshed = await this.ocrRepository.findJobById(job.id);
    return this.mapJob(refreshed || job);
  }

  async reevaluateJobSubjectIdentity(params: {
    ocrJobId: string;
    userId: string;
    roles?: string[];
    recipientType: string;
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
  }): Promise<OCRJobResponseDto> {
    const job = await this.ocrRepository.findJobById(params.ocrJobId);
    if (!job) {
      throw new NotFoundException(`OCR Job ${params.ocrJobId} not found`);
    }

    const isAdmin = (params.roles || []).some((r) =>
      ['ADMIN', 'SUPER_ADMIN'].includes(String(r).toUpperCase()),
    );
    const profile = !isAdmin
      ? await this.ocrRepository.findPatientProfileByUserId(params.userId)
      : null;
    const ownerProfileId = (job as any).attachment?.patientProfileId || (job as any).patientProfile?.id;

    if (!isAdmin && (!profile || (ownerProfileId && ownerProfileId !== profile.id))) {
      throw new ForbiddenException('Not authorized to update subject identity for this OCR job');
    }

    const rawRecipient = String(params.recipientType || '').trim().toUpperCase();
    const rawPetId = params.petId ? String(params.petId).trim() : '';
    const rawFamilyMemberId = params.familyMemberId ? String(params.familyMemberId).trim() : '';
    if (rawPetId && rawFamilyMemberId) {
      throw new ForbiddenException('Cannot specify both petId and familyMemberId');
    }

    let resolvedRecipientType: 'SELF' | 'FAMILY_MEMBER' | 'PET' =
      rawRecipient === 'PET' || rawPetId
        ? 'PET'
        : rawRecipient === 'FAMILY_MEMBER' || rawFamilyMemberId
          ? 'FAMILY_MEMBER'
          : 'SELF';
    let targetPatientName: string | undefined;
    let resolvedPetId: string | null = null;
    let resolvedFamilyMemberId: string | null = null;

    if (resolvedRecipientType === 'PET') {
      if (!rawPetId) throw new ForbiddenException('petId is required for PET subject');
      const pet = await this.ocrRepository.findPetById?.(rawPetId);
      if (!pet || (!isAdmin && pet.ownerUserId !== params.userId)) {
        throw new ForbiddenException('Pet subject is not authorized for this account');
      }
      resolvedPetId = pet.id;
      targetPatientName = pet.name;
    } else if (resolvedRecipientType === 'FAMILY_MEMBER') {
      if (!rawFamilyMemberId) throw new ForbiddenException('familyMemberId is required for FAMILY_MEMBER subject');
      const member = await this.ocrRepository.findFamilyMemberById?.(rawFamilyMemberId);
      const expectedProfileId = isAdmin ? ownerProfileId : profile?.id;
      if (!member || (expectedProfileId && member.patientProfileId !== expectedProfileId) || member.status !== 'ACTIVE') {
        throw new ForbiddenException('Family member subject is not authorized for this account');
      }
      resolvedFamilyMemberId = member.id;
      targetPatientName = member.fullName;
    } else {
      const effectiveProfile = profile || (ownerProfileId ? await this.ocrRepository.findPatientProfileById(ownerProfileId) : null);
      targetPatientName = effectiveProfile
        ? [effectiveProfile.firstName, effectiveProfile.lastName].filter(Boolean).join(' ').trim() || effectiveProfile.fullName
        : undefined;
    }

    const page = Array.isArray(job.pages) && job.pages.length > 0 ? job.pages[0] : null;
    const prevMeta = page?.processingMetadata
      ? (typeof page.processingMetadata === 'string'
          ? (() => { try { return JSON.parse(page.processingMetadata); } catch { return {}; } })()
          : { ...(page.processingMetadata as any) })
      : {};

    const pField = (job.extractedFields || []).find((f: any) =>
      ['patient_name', 'patientName', 'memberName', 'petName'].includes(f.fieldName),
    );
    const documentSubjectName: string | undefined =
      (typeof prevMeta.documentSubjectName === 'string' && prevMeta.documentSubjectName.trim()) ||
      (typeof pField?.fieldValue === 'string' && pField.fieldValue.trim()) ||
      undefined;

    let isIdentityMismatch = false;
    if (documentSubjectName && targetPatientName) {
      const normDoc = documentSubjectName.toLowerCase().replace(/[^a-z0-9]/g, '');
      const normTarget = targetPatientName.toLowerCase().replace(/[^a-z0-9]/g, '');
      if (normDoc && normTarget && !normTarget.includes(normDoc) && !normDoc.includes(normTarget)) {
        isIdentityMismatch = true;
      }
    }

    const overallConfidence = Number((job as any).overallConfidence || 0);
    const hasQualityConfidence = overallConfidence >= 0.80 && (job.extractedFields || []).length >= 2;
    const hasVerifiedIdentity = Boolean(documentSubjectName && targetPatientName && !isIdentityMismatch);
    const hasNoSuspiciousData = !(job.extractedFields || []).some((f: any) =>
      String(f.fieldValue || '').includes('?'),
    );
    const hasValidAttachment = Boolean(
      job.medicalAttachmentId && job.medicalAttachmentId !== '00000000-0000-0000-0000-000000000000',
    );

    const autoApprovalBlockers: string[] = [];
    if (!hasValidAttachment) autoApprovalBlockers.push('MISSING_VALID_ATTACHMENT');
    if (!hasQualityConfidence) autoApprovalBlockers.push('INSUFFICIENT_OCR_QUALITY');
    if (isIdentityMismatch) autoApprovalBlockers.push('IDENTITY_MISMATCH');
    else if (!hasVerifiedIdentity) autoApprovalBlockers.push('UNVERIFIED_CLINICAL_IDENTITY');
    if (!hasNoSuspiciousData) autoApprovalBlockers.push('SUSPICIOUS_EXTRACTED_DATA');

    const shouldAutoApprove = autoApprovalBlockers.length === 0 && job.status === 'REVIEW_REQUIRED';
    const approvedAtIso = shouldAutoApprove ? new Date().toISOString() : prevMeta.approvedAt || null;
    const approvalReason = shouldAutoApprove
      ? `Automatically approved after ${resolvedRecipientType} subject validation: identity matched ${targetPatientName}.`
      : prevMeta.approvalReason || null;

    if (page && this.ocrRepository.updatePageMetadata) {
      await this.ocrRepository.updatePageMetadata(page.id, {
        ...prevMeta,
        recipientType: resolvedRecipientType,
        petId: resolvedPetId,
        familyMemberId: resolvedFamilyMemberId,
        targetPatientName: targetPatientName || prevMeta.targetPatientName || null,
        documentSubjectName: documentSubjectName || null,
        isIdentityMismatch,
        approvalSource: shouldAutoApprove ? 'AUTO_APPROVAL' : prevMeta.approvalSource || null,
        approvedAt: approvedAtIso,
        approvalReason,
        autoApprovalBlockedReason: autoApprovalBlockers.length > 0 ? autoApprovalBlockers.join(', ') : null,
      });
    }

    if (params.confirmSave && typeof (this.ocrRepository as any).confirmPatientOcrRecordTransaction === 'function') {
      await (this.ocrRepository as any).confirmPatientOcrRecordTransaction(job.id, params.userId, {
        category: params.category,
        subCategory: params.subCategory,
        title: params.title,
        serviceDate: params.serviceDate,
        providerName: params.providerName,
        facilityName: params.facilityName,
        clinicalNotes: params.clinicalNotes,
        familyMemberId: resolvedFamilyMemberId,
        petId: resolvedPetId,
        markApproved: shouldAutoApprove,
        approvalNotes: approvalReason || undefined,
      });
    } else if (shouldAutoApprove) {
      await this.ocrRepository.submitVerificationTransaction(job.id, 'SYSTEM_AUTO_APPROVAL', {
        reviewStatus: 'APPROVED',
        reviewNotes: approvalReason!,
      });
      await this.ocrRepository.createAuditLog({
        ocrJobId: job.id,
        action: 'OCR_AUTO_APPROVED',
        performedBy: 'SYSTEM_AUTO_APPROVAL',
        details: `${approvalReason} (approvedAt=${approvedAtIso})`,
      });
    } else {
      await this.ocrRepository.createAuditLog({
        ocrJobId: job.id,
        action: 'OCR_SUBJECT_REEVALUATED',
        performedBy: params.userId,
        details: `Subject re-evaluated as ${resolvedRecipientType} (${targetPatientName || 'unknown'}), mismatch=${isIdentityMismatch}, blockers=${autoApprovalBlockers.join(',') || 'NONE'}`,
      });
    }

    const refreshed = await this.ocrRepository.findJobById(job.id);
    return this.mapJob(refreshed || job);
  }

  async processFamilySupportingDocument(params: {
    userId: string;
    memberId: string;
    fileBuffer: Buffer;
    filename: string;
    mimeType: string;
    documentCategory: string;
    documentSubtype?: string;
    fields: Array<{ label: string; value: string; confidence?: number }>;
    overallConfidence: number;
    rawText?: string;
    extractionFailed?: boolean;
    engineModel?: string;
  }): Promise<{
    ocrJobId: string;
    medicalAttachmentId: string;
    medicalRecordId: string | null;
    status: 'COMPLETED' | 'REVIEW_REQUIRED';
    autoApproved: boolean;
    blockedReasons: string[];
    approvalReason?: string;
    deduplicated: boolean;
  }> {
    const profile = await this.ocrRepository.findPatientProfileByUserId(params.userId);
    if (!profile) {
      throw new ForbiddenException('Patient profile not found for this account');
    }

    const member = await this.ocrRepository.findFamilyMemberById?.(params.memberId);
    if (!member || member.patientProfileId !== profile.id || member.status !== 'ACTIVE') {
      throw new ForbiddenException('Family member is not authorized for this account');
    }

    const checksum = createHash('sha256').update(params.fileBuffer).digest('hex');
    const prisma = (this.ocrRepository as any).db;

    // Idempotent check: same file checksum already uploaded for this family member
    if (prisma?.medicalAttachment?.findFirst) {
      const existingAtt = await prisma.medicalAttachment.findFirst({
        where: {
          patientProfileId: profile.id,
          familyMemberId: member.id,
          checksum,
          isDeleted: false,
        },
        orderBy: { createdAt: 'desc' },
      });
      if (existingAtt) {
        const existingJob = prisma?.oCRJob?.findFirst
          ? await prisma.oCRJob.findFirst({
              where: { medicalAttachmentId: existingAtt.id, isDeleted: false },
              orderBy: { createdAt: 'desc' },
            })
          : null;
        return {
          ocrJobId: existingJob?.id || '',
          medicalAttachmentId: existingAtt.id,
          medicalRecordId: existingAtt.medicalRecordId || null,
          status: (existingJob?.status === 'COMPLETED' ? 'COMPLETED' : 'REVIEW_REQUIRED'),
          autoApproved: existingJob?.status === 'COMPLETED',
          blockedReasons: [],
          deduplicated: true,
        };
      }
    }

    const job = await this.registerAiOcrJob({
      userId: params.userId,
      targetProfileId: profile.id,
      targetPatientName: member.fullName,
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: member.id,
      documentType: params.documentCategory || 'IDENTITY',
      fields: params.fields || [],
      overallConfidence: params.overallConfidence,
      rawText: params.rawText,
      filename: params.filename,
      fileBuffer: params.fileBuffer,
      mimeType: params.mimeType,
      engineModel: params.engineModel,
    });

    if (prisma?.medicalAttachment?.update && job.medicalAttachmentId) {
      await prisma.medicalAttachment.update({
        where: { id: job.medicalAttachmentId },
        data: { checksum, familyMemberId: member.id },
      });
    }

    const guardianName = [profile.firstName, profile.lastName].filter(Boolean).join(' ').trim() || profile.fullName;
    const match = evaluateFamilySupportingDocumentOcrMatch({
      memberFullName: member.fullName,
      memberNotes: (member as any).notes ?? null,
      guardianFullName: guardianName,
      documentCategory: params.documentCategory,
      documentSubtype: params.documentSubtype,
      fields: params.fields || [],
      overallConfidence: Number(job.overallConfidence || params.overallConfidence || 0),
      extractionFailed: params.extractionFailed,
    });

    let medicalRecordId: string | null = null;
    if (typeof (this.ocrRepository as any).confirmPatientOcrRecordTransaction === 'function') {
      const confirmed = await (this.ocrRepository as any).confirmPatientOcrRecordTransaction(job.id, params.userId, {
        category: 'GENERAL_MEDICAL',
        subCategory: 'Family Supporting Document',
        title: `Family Supporting Document - ${member.fullName}`,
        familyMemberId: member.id,
        markApproved: match.autoApproved,
        approvalNotes: match.approvalReason || `Routed to manual review: ${match.blockedReasons.join(', ')}`,
      });
      medicalRecordId = confirmed?.medicalRecordId || null;
    }

    const page = Array.isArray(job.pages) && job.pages.length > 0 ? job.pages[0] : null;
    const prevMeta = page?.processingMetadata && typeof page.processingMetadata === 'object'
      ? { ...(page.processingMetadata as any) }
      : {};

    if (!match.autoApproved) {
      await this.ocrRepository.updateJobStatus(
        job.id,
        'REVIEW_REQUIRED',
        Number(job.overallConfidence || 0),
        job.confidenceLevel as any,
      );
      if (page && this.ocrRepository.updatePageMetadata) {
        await this.ocrRepository.updatePageMetadata(page.id, {
          ...prevMeta,
          recipientType: 'FAMILY_MEMBER',
          familyMemberId: member.id,
          targetPatientName: member.fullName,
          documentSubjectName: match.extractedName || prevMeta.documentSubjectName || null,
          approvalSource: 'MANUAL_REVIEW_REQUIRED',
          autoApprovalBlockedReason: match.blockedReasons.join(', '),
          documentSubtype: params.documentSubtype || null,
        });
      }
      await this.ocrRepository.createAuditLog({
        ocrJobId: job.id,
        action: 'OCR_ROUTED_TO_MANUAL_REVIEW',
        performedBy: 'SYSTEM_AUTO_EVALUATION',
        details: `Family supporting document for ${member.fullName} (${member.id}) requires manual review: ${match.blockedReasons.join(', ')}`,
      });
    } else {
      if (page && this.ocrRepository.updatePageMetadata) {
        await this.ocrRepository.updatePageMetadata(page.id, {
          ...prevMeta,
          recipientType: 'FAMILY_MEMBER',
          familyMemberId: member.id,
          targetPatientName: member.fullName,
          documentSubjectName: match.extractedName || member.fullName,
          approvalSource: 'AUTO_APPROVAL',
          approvedAt: new Date().toISOString(),
          approvalReason: match.approvalReason,
          autoApprovalBlockedReason: null,
          documentSubtype: params.documentSubtype || null,
        });
      }
      await this.ocrRepository.createAuditLog({
        ocrJobId: job.id,
        action: 'OCR_AUTO_APPROVED',
        performedBy: 'SYSTEM_AUTO_APPROVAL',
        details: match.approvalReason,
      });
    }

    return {
      ocrJobId: job.id,
      medicalAttachmentId: job.medicalAttachmentId,
      medicalRecordId,
      status: match.status,
      autoApproved: match.autoApproved,
      blockedReasons: match.blockedReasons,
      approvalReason: match.approvalReason,
      deduplicated: false,
    };
  }
}
