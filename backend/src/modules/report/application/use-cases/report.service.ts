import {
  Injectable,
  NotFoundException,
  BadRequestException,
  ForbiddenException,
  InternalServerErrorException,
  UnauthorizedException,
  Inject,
  Optional,
} from '@nestjs/common';
import * as crypto from 'crypto';
import { IReportRepository } from '../../domain/repositories/report.repository.interface';
import { UploadReportDto, UpdateReportDto, ReplaceReportFileDto, VerifyReportDto } from '../../presentation/dto/upload-report.dto';
import {
  FullReportResponseDto,
  DownloadTokenResponseDto,
  PreviewMetadataResponseDto,
  ReportVersionResponseDto,
} from '../../presentation/dto/report-detail-response.dto';
import { Logger } from 'nestjs-pino';
import { validateFileSecurity } from '@common/utils/file-security.util';
import { B2StorageService } from '@modules/storage/infrastructure/b2-storage.service';

const ALLOWED_REPORT_MIME_TYPES = [
  'application/pdf',
  'image/jpeg',
  'image/png',
  'image/webp',
  'image/tiff',
  'application/dicom',
];

import { QrService } from '@modules/qr/application/use-cases/qr.service';
import { QrEntityType } from '@modules/qr/presentation/dto/generate-qr.dto';
import { ClinicalPdfBuilder } from '@common/utils/clinical-pdf.builder';
import { ClinicalSubjectScopeService } from '@common/services/clinical-subject-scope.service';
import { DoctorPatientAccessService } from '@modules/doctor/application/services/doctor-patient-access.service';

@Injectable()
export class ReportService {
  constructor(
    @Inject('IReportRepository')
    private readonly repository: IReportRepository,
    private readonly qrService: QrService,
    private readonly logger: Logger,
    @Optional()
    private readonly b2StorageService?: B2StorageService,
    @Optional()
    private readonly scopeService?: ClinicalSubjectScopeService,
    @Optional()
    private readonly doctorAccessService?: DoctorPatientAccessService,
  ) {}


  private async resolveProfile(userId: string): Promise<string> {
    const profile = await this.repository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found. Please complete registration first.');
    }
    return profile.id;
  }

  private async resolveSubject(
    patientProfileId: string,
    input?: { recipientType?: string | null; familyMemberId?: string | null },
    requireActiveMember = true,
  ): Promise<{
    recipientType: 'SELF' | 'FAMILY_MEMBER';
    familyMemberId: string | null;
    clinicalSubjectName: string;
    clinicalSubjectRelationship: string | null;
  }> {
    if (this.scopeService) {
      const resolved = await this.scopeService.resolveSubjectScope(
        patientProfileId,
        { recipientType: input?.recipientType, familyMemberId: input?.familyMemberId },
        { requireActiveMember },
      );
      return {
        recipientType: resolved.recipientType,
        familyMemberId: resolved.familyMemberId,
        clinicalSubjectName: resolved.clinicalSubjectName,
        clinicalSubjectRelationship: resolved.clinicalSubjectRelationship,
      };
    }

    const rt = input?.recipientType ? String(input.recipientType).trim().toUpperCase() : undefined;
    const fm =
      input?.familyMemberId !== undefined && input?.familyMemberId !== null
        ? String(input.familyMemberId).trim()
        : undefined;
    if (rt && rt !== 'SELF' && rt !== 'FAMILY_MEMBER') {
      throw new BadRequestException(`Invalid recipientType '${input?.recipientType}'. Must be SELF or FAMILY_MEMBER.`);
    }
    const isSelfSentinel = !fm || fm.toUpperCase() === 'SELF' || fm.toLowerCase() === 'null';
    if (rt === 'FAMILY_MEMBER' && isSelfSentinel) {
      throw new BadRequestException('familyMemberId is required when recipientType is FAMILY_MEMBER');
    }
    if (rt === 'SELF' && !isSelfSentinel) {
      throw new BadRequestException('familyMemberId must not be provided when recipientType is SELF');
    }
    return {
      recipientType: isSelfSentinel ? 'SELF' : 'FAMILY_MEMBER',
      familyMemberId: isSelfSentinel ? null : fm!,
      clinicalSubjectName: isSelfSentinel ? 'Self (Account Holder)' : 'Family Member',
      clinicalSubjectRelationship: null,
    };
  }

  private mapReport(r: any): FullReportResponseDto {
    const familyMemberId = r.familyMemberId ?? null;
    const recipientType: 'SELF' | 'FAMILY_MEMBER' = familyMemberId ? 'FAMILY_MEMBER' : 'SELF';
    const isVerified =
      r.isVerified !== undefined && r.isVerified !== null
        ? Boolean(r.isVerified)
        : r.verificationStatus === 'VERIFIED';
    const sourceType =
      r.sourceType || (isVerified ? 'Verified Clinical Report' : 'Uploaded by Patient');
    const ownership = this.scopeService
      ? this.scopeService.computeAmbiguousOwnership({
          familyMemberId,
          sourceType: r.sourceType,
          title: r.title,
          category: r.category,
        })
      : {
          isAmbiguousOwnership: familyMemberId === null,
          ownershipStatus: familyMemberId ? 'ATTRIBUTED' : 'LEGACY_UNSCOPED',
        };

    return {
      id: r.id,
      patientProfileId: r.patientProfileId,
      familyMemberId,
      recipientType,
      clinicalSubjectName: familyMemberId
        ? r.familyMember?.fullName || 'Family Member'
        : 'Self (Account Holder)',
      clinicalSubjectRelationship: familyMemberId ? r.familyMember?.relationship || null : null,
      sourceType,
      isVerified,
      isAmbiguousOwnership: ownership.isAmbiguousOwnership,
      ownershipStatus: ownership.ownershipStatus,
      title: r.title,
      description: r.description || undefined,
      category: r.category,
      status: r.status,
      reportDate: r.reportDate ? new Date(r.reportDate).toISOString().split('T')[0] : undefined,
      prescribedBy: r.prescribedBy || undefined,
      providerName: r.providerName || undefined,
      facilityName: r.facilityName || undefined,
      doctorName: r.doctorName || undefined,
      pageCount: r.pageCount || 1,
      language: r.language || 'en',
      tags: r.tags || [],
      notes: r.notes || undefined,
      verificationStatus: r.verificationStatus,
      verifiedBy: r.verifiedBy || undefined,
      verifiedAt: r.verifiedAt?.toISOString() || undefined,
      currentVersion: r.currentVersion || 1,
      isDeleted: r.isDeleted,
      attachments: r.attachments?.map((a: any) => ({
        id: a.id,
        fileName: a.fileName,
        originalName: a.originalName || undefined,
        fileSize: a.fileSize,
        mimeType: a.mimeType,
        storageKey: a.storageKey || undefined,
        storageUrl: a.storageUrl,
        checksum: a.checksum || undefined,
        createdAt: a.createdAt.toISOString(),
      })) || [],
      versions: r.versions?.map((v: any) => this.mapVersion(v)),
      createdAt: r.createdAt.toISOString(),
      updatedAt: r.updatedAt.toISOString(),
    };
  }

  private mapVersion(v: any): ReportVersionResponseDto {
    return {
      id: v.id,
      medicalReportId: v.medicalReportId,
      version: v.version,
      fileName: v.fileName,
      storageKey: v.storageKey || undefined,
      storageUrl: v.storageUrl,
      fileSize: v.fileSize,
      mimeType: v.mimeType,
      createdById: v.createdById || undefined,
      createdAt: v.createdAt.toISOString(),
    };
  }

  // ─── Core Report Lifecycle ────────────────────────────────────────────────

  async uploadReport(userId: string, dto: UploadReportDto, roles: string[] = []): Promise<FullReportResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const resolvedSubject = await this.resolveSubject(
      profileId,
      { recipientType: dto.recipientType, familyMemberId: dto.familyMemberId },
      true,
    );
    if (dto.appointmentId && this.scopeService) {
      await this.scopeService.validateAppointmentSubjectConsistency(
        profileId,
        resolvedSubject.familyMemberId,
        dto.appointmentId,
      );
    }

    validateFileSecurity({
      fileName: dto.fileName,
      mimeType: dto.mimeType,
      fileSize: dto.fileSize,
      storageKey: dto.storageKey,
      storageUrl: dto.storageUrl,
      allowedMimeTypes: ALLOWED_REPORT_MIME_TYPES,
    });

    const report = await this.repository.createReport({
      patientProfileId: profileId,
      familyMemberId: resolvedSubject.familyMemberId,
      sourceType: 'Uploaded by Patient',
      isVerified: false,
      title: dto.title,
      description: dto.description,
      category: dto.category || 'LAB',
      status: 'UPLOADED',
      reportDate: dto.reportDate,
      prescribedBy: dto.prescribedBy,
      providerName: dto.providerName,
      facilityName: dto.facilityName,
      doctorName: dto.doctorName,
      pageCount: dto.pageCount || 1,
      language: dto.language || 'en',
      tags: dto.tags || [],
      notes: dto.notes,
      fileName: dto.fileName,
      originalName: dto.fileName,
      fileSize: dto.fileSize,
      mimeType: dto.mimeType,
      storageKey: dto.storageKey,
      storageUrl: dto.storageUrl,
      checksum: dto.checksum,
      createdById: userId,
    });

    await this.repository.createAuditLog({
      medicalReportId: report.id,
      action: 'UPLOADED',
      performedBy: userId,
      details: `Uploaded report: ${report.title} (${dto.fileName})`,
    });

    this.logger.log({ msg: 'Report uploaded successfully', reportId: report.id, userId });
    return this.mapReport(report);
  }

  async getReportsList(
    userId: string,
    category?: string,
    subject?: { familyMemberId?: string; recipientType?: string },
  ): Promise<FullReportResponseDto[]> {
    const profileId = await this.resolveProfile(userId);
    const resolvedSubject = await this.resolveSubject(
      profileId,
      { recipientType: subject?.recipientType, familyMemberId: subject?.familyMemberId },
      true,
    );
    const reports = await this.repository.findReportsByProfile(
      profileId,
      category,
      resolvedSubject.familyMemberId,
    );
    return reports.map((r) => this.mapReport(r));
  }

  async getReportDetails(userId: string, reportId: string): Promise<FullReportResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const report = await this.repository.findReportById(reportId);

    if (!report) throw new NotFoundException('Medical report not found');
    if (report.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    return this.mapReport(report);
  }

  async updateReport(userId: string, reportId: string, dto: UpdateReportDto): Promise<FullReportResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const report = await this.repository.findReportById(reportId);

    if (!report) throw new NotFoundException('Medical report not found');
    if (report.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    if (report.status === 'ARCHIVED') {
      throw new BadRequestException('Archived reports are read-only. Restore the report before updating.');
    }

    const updated = await this.repository.updateReport(reportId, dto);

    await this.repository.createAuditLog({
      medicalReportId: reportId,
      action: 'UPDATED',
      performedBy: userId,
      details: 'Updated report metadata',
    });

    return this.mapReport(updated);
  }

  async softDeleteReport(userId: string, reportId: string): Promise<{ message: string }> {
    const profileId = await this.resolveProfile(userId);
    const report = await this.repository.findReportById(reportId);

    if (!report) throw new NotFoundException('Medical report not found');
    if (report.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    await this.repository.softDeleteReport(reportId);

    await this.repository.createAuditLog({
      medicalReportId: reportId,
      action: 'SOFT_DELETED',
      performedBy: userId,
    });

    return { message: 'Report soft-deleted successfully' };
  }

  async archiveReport(userId: string, reportId: string): Promise<FullReportResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const report = await this.repository.findReportById(reportId);

    if (!report) throw new NotFoundException('Medical report not found');
    if (report.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    if (report.status === 'ARCHIVED') throw new BadRequestException('Report is already archived');

    const updated = await this.repository.updateReport(reportId, { status: 'ARCHIVED' });

    await this.repository.createAuditLog({
      medicalReportId: reportId,
      action: 'ARCHIVED',
      performedBy: userId,
    });

    return this.mapReport(updated);
  }

  async restoreReport(userId: string, reportId: string): Promise<FullReportResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const report = await this.repository.findReportById(reportId, true);

    if (!report) throw new NotFoundException('Medical report not found');
    if (report.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    if (!report.isDeleted && report.status !== 'ARCHIVED') {
      throw new BadRequestException('Report is not deleted or archived');
    }

    const restored = await this.repository.restoreReport(reportId);

    await this.repository.createAuditLog({
      medicalReportId: reportId,
      action: 'RESTORED',
      performedBy: userId,
    });

    return this.mapReport(restored);
  }

  // ─── PDF Replacement & Versioning ────────────────────────────────────────

  async replaceReportFile(userId: string, reportId: string, dto: ReplaceReportFileDto): Promise<FullReportResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const report = await this.repository.findReportById(reportId);

    if (!report) throw new NotFoundException('Medical report not found');
    if (report.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    if (report.status === 'ARCHIVED') {
      throw new BadRequestException('Archived reports cannot be replaced. Restore the report first.');
    }

    validateFileSecurity({
      fileName: dto.fileName,
      mimeType: dto.mimeType,
      fileSize: dto.fileSize,
      storageKey: dto.storageKey,
      storageUrl: dto.storageUrl,
      allowedMimeTypes: ALLOWED_REPORT_MIME_TYPES,
    });

    const newVersionNumber = report.currentVersion + 1;

    // Create attachment entry
    await this.repository.createAttachment(reportId, {
      fileName: dto.fileName,
      originalName: dto.fileName,
      fileSize: dto.fileSize,
      mimeType: dto.mimeType,
      storageKey: dto.storageKey,
      storageUrl: dto.storageUrl,
    });

    // Create immutable version entry
    await this.repository.createReportVersion({
      medicalReportId: reportId,
      version: newVersionNumber,
      fileName: dto.fileName,
      storageKey: dto.storageKey,
      storageUrl: dto.storageUrl,
      fileSize: dto.fileSize,
      mimeType: dto.mimeType,
      createdById: userId,
    });

    const updated = await this.repository.updateReport(reportId, {
      currentVersion: newVersionNumber,
    });

    await this.repository.createAuditLog({
      medicalReportId: reportId,
      action: 'REPLACED',
      performedBy: userId,
      details: `Replaced report PDF with version ${newVersionNumber} (${dto.fileName})`,
    });

    return this.mapReport(updated);
  }

  async getReportVersions(userId: string, reportId: string): Promise<ReportVersionResponseDto[]> {
    const profileId = await this.resolveProfile(userId);
    const report = await this.repository.findReportById(reportId, true);

    if (!report) throw new NotFoundException('Medical report not found');
    if (report.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    const versions = await this.repository.findReportVersions(reportId);
    return versions.map((v) => this.mapVersion(v));
  }

  // ─── Verification ─────────────────────────────────────────────────────────

  async verifyReport(
    userId: string,
    reportId: string,
    dto: VerifyReportDto,
    roles?: string[],
  ): Promise<FullReportResponseDto> {
    const upperRoles = (roles || []).map((r: any) =>
      String(typeof r === 'string' ? r : r?.name).toUpperCase(),
    );
    const hasExplicitRoles = upperRoles.length > 0;
    const isClinicianOrAdmin = upperRoles.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN', 'STAFF'].includes(r),
    );
    if (hasExplicitRoles && !isClinicianOrAdmin) {
      throw new ForbiddenException(
        'Patients cannot self-verify diagnostic reports. Verification requires a licensed clinician or administrator.',
      );
    }

    const report = await this.repository.findReportById(reportId);
    if (!report) throw new NotFoundException('Medical report not found');

    if (hasExplicitRoles && isClinicianOrAdmin) {
      const isAdmin = upperRoles.some((r) => ['ADMIN', 'SUPER_ADMIN'].includes(r));
      if (!isAdmin && this.scopeService) {
        await this.scopeService.verifySubjectConsentForClinician(
          userId,
          report.patientProfileId,
          upperRoles,
          (report as any).familyMemberId ?? null,
        );
      }
    } else {
      const profileId = await this.resolveProfile(userId);
      if (report.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    }

    const updated = await this.repository.updateReport(reportId, {
      status: 'VERIFIED',
      verificationStatus: 'VERIFIED',
      isVerified: true,
      sourceType: (report as any).sourceType || 'Verified Clinical Report',
      verifiedBy: userId,
      verifiedAt: new Date(),
      notes: dto.notes ? `${report.notes || ''}\n[Verification Note]: ${dto.notes}`.trim() : report.notes,
    });

    await this.repository.createAuditLog({
      medicalReportId: reportId,
      action: 'VERIFIED',
      performedBy: userId,
      details: `Report marked as VERIFIED: ${dto.notes || 'No notes'}`,
    });

    return this.mapReport(updated);
  }

  // ─── Search & Categories & Timeline ──────────────────────────────────────

  async searchReports(
    userId: string,
    query: string,
    subject?: { familyMemberId?: string; recipientType?: string },
  ): Promise<FullReportResponseDto[]> {
    const profileId = await this.resolveProfile(userId);
    if (!query || query.trim().length === 0) {
      return this.getReportsList(userId, undefined, subject);
    }
    const resolvedSubject = await this.resolveSubject(
      profileId,
      { recipientType: subject?.recipientType, familyMemberId: subject?.familyMemberId },
      true,
    );
    const reports = await this.repository.searchReports(
      profileId,
      query.trim(),
      resolvedSubject.familyMemberId,
    );
    return reports.map((r) => this.mapReport(r));
  }

  async getCategories(
    userId: string,
    subject?: { familyMemberId?: string; recipientType?: string },
  ): Promise<{ categories: Record<string, number> }> {
    const profileId = await this.resolveProfile(userId);
    const resolvedSubject = await this.resolveSubject(
      profileId,
      { recipientType: subject?.recipientType, familyMemberId: subject?.familyMemberId },
      true,
    );
    const counts = await this.repository.getCategoriesCount(profileId, resolvedSubject.familyMemberId);
    return { categories: counts };
  }

  async getTimeline(
    userId: string,
    subject?: { familyMemberId?: string; recipientType?: string },
  ): Promise<any[]> {
    const profileId = await this.resolveProfile(userId);
    const resolvedSubject = await this.resolveSubject(
      profileId,
      { recipientType: subject?.recipientType, familyMemberId: subject?.familyMemberId },
      true,
    );
    return this.repository.getTimeline(profileId, resolvedSubject.familyMemberId);
  }

  // ─── Secure Download & Preview Metadata ───────────────────────────────────

  private generateDownloadToken(reportId: string, userId: string): { token: string; expiresAt: string } {
    const secret = this.getSigningSecret();
    const expiresAtMs = Date.now() + 15 * 60 * 1000; // 15 min expiry
    const randomNonce = crypto.randomBytes(16).toString('hex');
    const signature = crypto.createHmac('sha256', secret)
      .update(`${reportId}:${userId}:${expiresAtMs}:${randomNonce}`)
      .digest('hex');
    const token = `dl_${expiresAtMs}_${randomNonce}_${signature.slice(0, 32)}`;
    const expiresAt = new Date(expiresAtMs).toISOString();
    return { token, expiresAt };
  }

  async getDownloadToken(userId: string, reportId: string): Promise<DownloadTokenResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const report = await this.repository.findReportById(reportId);

    if (!report) throw new NotFoundException('Medical report not found');
    if (report.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    const attachment = report.attachments?.[0];
    if (!attachment) {
      throw new NotFoundException('Medical report attachment not found');
    }
    if (!attachment.storageUrl && !attachment.storageKey) {
      throw new BadRequestException('Attachment storage URL is not available');
    }
    if (!attachment.virusScanStatus || attachment.virusScanStatus !== 'CLEAN') {
      throw new BadRequestException('Attachment virus scan is pending or failed; download unavailable');
    }

    // 1. If Backblaze B2 is configured, generate genuine AWS S3-compatible pre-signed URL
    if (this.b2StorageService && this.b2StorageService.isConfigured()) {
      const presigned = await this.b2StorageService.generatePresignedDownloadUrl({
        storageKey: attachment.storageKey,
        storageUrl: attachment.storageUrl,
        fileName: attachment.fileName,
      });

      const { token } = this.generateDownloadToken(report.id, userId);
      return {
        downloadUrl: presigned.downloadUrl,
        token,
        expiresAt: presigned.expiresAt.toISOString(),
      };
    }

    // 2. Fail-closed: If B2 storage configuration is specified in environment but invalid, fail closed
    if (process.env.B2_BUCKET_NAME || process.env.B2_KEY_ID || process.env.B2_APPLICATION_KEY) {
      if (this.b2StorageService) {
        await this.b2StorageService.generatePresignedDownloadUrl({
          storageKey: attachment.storageKey,
          storageUrl: attachment.storageUrl,
          fileName: attachment.fileName,
        });
      } else {
        throw new InternalServerErrorException(
          'Backblaze B2 storage credentials are not configured; secure presigned download is unavailable',
        );
      }
    }

    // 3. Fallback to timed HMAC signed token for local development / non-B2 environments
    const { token, expiresAt } = this.generateDownloadToken(report.id, userId);
    const separator = (attachment.storageUrl || '').includes('?') ? '&' : '?';
    return {
      downloadUrl: `${attachment.storageUrl}${separator}token=${token}`,
      token,
      expiresAt,
    };
  }

  private getSigningSecret(): string {
    const secret = process.env.REPORT_DOWNLOAD_SECRET || process.env.JWT_SECRET;
    const knownDefaultSecrets = [
      'hvapi_default_secret_key',
      'secret',
      'secret123',
      'changeme',
      'default_secret',
      'your_jwt_secret_key_here',
      'your-jwt-secret',
    ];

    if (!secret || typeof secret !== 'string' || secret.trim() === '') {
      throw new InternalServerErrorException('Download token signing secret is not configured');
    }

    const trimmed = secret.trim();
    if (knownDefaultSecrets.includes(trimmed.toLowerCase())) {
      throw new InternalServerErrorException('Download token signing secret is using an insecure default key');
    }

    const isProdOrStaging = process.env.NODE_ENV === 'production' || process.env.NODE_ENV === 'staging';
    const minLength = isProdOrStaging ? 32 : 16;
    if (trimmed.length < minLength) {
      throw new InternalServerErrorException(
        `Download token signing secret must be at least ${minLength} characters in ${process.env.NODE_ENV || 'current'} environment`,
      );
    }

    return trimmed;
  }

  verifyDownloadToken(token: string, reportId: string, userId: string): boolean {
    if (!token || typeof token !== 'string' || !token.startsWith('dl_')) return false;
    // Guard against oversized tokens
    if (token.length > 256) return false;

    const parts = token.split('_');
    if (parts.length !== 4) return false;
    const [, expiresAtStr, nonce, sig] = parts;
    if (!expiresAtStr || !nonce || !sig) return false;

    // Nonce must be 32 hex chars, signature slice must be 32 hex chars
    if (!/^[a-f0-9]{32}$/i.test(nonce) || !/^[a-f0-9]{32}$/i.test(sig)) return false;

    const expiresAtMs = Number(expiresAtStr);
    if (!Number.isSafeInteger(expiresAtMs) || expiresAtMs <= Date.now()) return false;

    let secret: string;
    try {
      secret = this.getSigningSecret();
    } catch {
      return false; // Fail-closed when signing secret is missing, weak, or invalid
    }

    const expectedSig = crypto.createHmac('sha256', secret)
      .update(`${reportId}:${userId}:${expiresAtMs}:${nonce}`)
      .digest('hex')
      .slice(0, 32);

    try {
      const sigBuf = Buffer.from(sig, 'hex');
      const expectedBuf = Buffer.from(expectedSig, 'hex');
      if (sigBuf.length !== expectedBuf.length) return false;
      return crypto.timingSafeEqual(sigBuf, expectedBuf);
    } catch {
      return false;
    }
  }

  async verifyAndExecuteDownload(
    reportId: string,
    token: string,
    callerUserId?: string,
  ): Promise<{ fileName: string; mimeType: string; storageUrl: string; fileSize?: number }> {
    if (!token || typeof token !== 'string' || !token.startsWith('dl_')) {
      throw new UnauthorizedException('Download token is required and must be valid');
    }

    const report = await this.repository.findReportById(reportId);
    if (!report) {
      throw new NotFoundException('Medical report not found');
    }

    const attachment = report.attachments?.[0];
    if (!attachment) {
      throw new NotFoundException('Medical report attachment not found');
    }
    if (!attachment.storageUrl && !attachment.storageKey) {
      throw new BadRequestException('Attachment storage URL is not available');
    }

    // 1. Enforce virus scan status: PENDING, INFECTED, or missing/undefined are strictly rejected
    if (!attachment.virusScanStatus || attachment.virusScanStatus !== 'CLEAN') {
      throw new BadRequestException(
        `Attachment virus scan is ${attachment.virusScanStatus ? attachment.virusScanStatus.toLowerCase() : 'incomplete'}; download unavailable`,
      );
    }

    // 2. Caller profile authorization check if callerUserId is provided
    if (callerUserId) {
      const callerProfileId = await this.resolveProfile(callerUserId);
      if (report.patientProfileId !== callerProfileId) {
        throw new ForbiddenException('Access denied');
      }
    }

    // 3. Resolve owner's userId to verify the signed token
    let ownerUserId = callerUserId;
    if (!ownerUserId) {
      if ((report as any).patientProfile?.userId) {
        ownerUserId = (report as any).patientProfile.userId;
      } else if (this.repository.findProfileById) {
        const profile = await this.repository.findProfileById(report.patientProfileId);
        ownerUserId = profile?.userId;
      }
    }

    if (!ownerUserId) {
      throw new ForbiddenException('Access denied');
    }

    // 4. Validate the cryptographic token
    const isTokenValid = this.verifyDownloadToken(token, reportId, ownerUserId);
    if (!isTokenValid) {
      const parts = token.split('_');
      if (parts.length === 4) {
        const expiresAtMs = Number(parts[1]);
        if (Number.isSafeInteger(expiresAtMs) && expiresAtMs <= Date.now()) {
          throw new UnauthorizedException('Download token has expired');
        }
      }
      throw new UnauthorizedException('Invalid or tampered download token');
    }

    // 5. Generate genuine S3 pre-signed URL if Backblaze B2 is configured, or fail-closed if B2 is invalid
    let finalStorageUrl = attachment.storageUrl || '';
    if (this.b2StorageService && this.b2StorageService.isConfigured()) {
      const presigned = await this.b2StorageService.generatePresignedDownloadUrl({
        storageKey: attachment.storageKey,
        storageUrl: attachment.storageUrl,
        fileName: attachment.fileName,
      });
      finalStorageUrl = presigned.downloadUrl;
    } else if (process.env.B2_BUCKET_NAME || process.env.B2_KEY_ID || process.env.B2_APPLICATION_KEY) {
      if (this.b2StorageService) {
        await this.b2StorageService.generatePresignedDownloadUrl({
          storageKey: attachment.storageKey,
          storageUrl: attachment.storageUrl,
          fileName: attachment.fileName,
        });
      } else {
        throw new InternalServerErrorException(
          'Backblaze B2 storage credentials are not configured; secure presigned download is unavailable',
        );
      }
    }

    // 6. Non-blocking audit log
    try {
      await this.repository.createAuditLog({
        medicalReportId: report.id,
        action: 'DOWNLOAD',
        performedBy: callerUserId || ownerUserId,
        details: JSON.stringify({ fileName: attachment.fileName, downloadedAt: new Date().toISOString() }),
      });
    } catch {
      // Non-blocking audit failure
    }

    return {
      fileName: attachment.fileName || 'report.pdf',
      mimeType: attachment.mimeType || 'application/pdf',
      fileSize: attachment.fileSize,
      storageUrl: finalStorageUrl,
    };
  }

  async getPreviewMetadata(userId: string, reportId: string): Promise<PreviewMetadataResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const report = await this.repository.findReportById(reportId);

    if (!report) throw new NotFoundException('Medical report not found');
    if (report.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    const attachment = report.attachments?.[0];
    if (!attachment) {
      throw new NotFoundException('Medical report attachment not found');
    }
    if (!attachment.storageUrl && !attachment.storageKey) {
      throw new BadRequestException('Attachment storage URL is not available');
    }
    if (!attachment.virusScanStatus || attachment.virusScanStatus !== 'CLEAN') {
      throw new BadRequestException('Attachment virus scan is pending or failed; preview unavailable');
    }

    let signedStorageUrl: string;
    if (this.b2StorageService && this.b2StorageService.isConfigured()) {
      const presigned = await this.b2StorageService.generatePresignedDownloadUrl({
        storageKey: attachment.storageKey,
        storageUrl: attachment.storageUrl,
        fileName: attachment.fileName,
      });
      signedStorageUrl = presigned.downloadUrl;
    } else {
      const { token } = this.generateDownloadToken(report.id, userId);
      const separator = (attachment.storageUrl || '').includes('?') ? '&' : '?';
      signedStorageUrl = `${attachment.storageUrl}${separator}token=${token}`;
    }

    return {
      id: report.id,
      title: report.title,
      fileName: attachment.fileName || 'report.pdf',
      fileSize: attachment.fileSize || 524288,
      mimeType: attachment.mimeType || 'application/pdf',
      pageCount: report.pageCount || 1,
      language: report.language || 'en',
      storageUrl: signedStorageUrl,
      isPdf: (attachment.mimeType || 'application/pdf').toLowerCase() === 'application/pdf',
      verificationStatus: report.verificationStatus,
    };
  }

  async exportReports(
    caller: { userId: string; roles: string[] },
    format: 'PDF' | 'CSV' = 'PDF',
    category?: string,
    subject?: { familyMemberId?: string; recipientType?: string },
    patientId?: string,
  ): Promise<{ buffer?: Buffer; csv?: string }> {
    const upperRoles = (caller.roles || []).map((r) => r.toUpperCase());
    if (upperRoles.some((r) => ['VETERINARIAN', 'DOCTOR_VET', 'VET'].includes(r))) {
      throw new ForbiddenException('Veterinary clinicians cannot access human diagnostic report exports');
    }
    const isDoctorOrAdmin = upperRoles.some((r) =>
      ['DOCTOR', 'STAFF', 'FACILITY_ADMIN', 'ADMIN', 'SUPER_ADMIN'].includes(r),
    );

    let rawReports: any[] = [];
    if (isDoctorOrAdmin) {
      if (patientId && patientId.trim()) {
        const cleanPatientId = patientId.trim();
        let resolvedProfileId = cleanPatientId;
        if (this.doctorAccessService) {
          const access = await this.doctorAccessService.verifyAccess(
            caller.userId,
            cleanPatientId,
            caller.roles,
            { familyMemberId: subject?.familyMemberId || null },
          );
          if (access?.patient?.id) {
            resolvedProfileId = access.patient.id;
          }
        }
        const resolvedFmId =
          subject?.recipientType?.toUpperCase() === 'FAMILY_MEMBER' && subject?.familyMemberId
            ? subject.familyMemberId
            : subject?.familyMemberId || null;
        rawReports = await this.repository.findReportsByProfile(
          resolvedProfileId,
          category,
          resolvedFmId,
        );
      } else if (typeof this.repository.findAllReports === 'function') {
        rawReports = await this.repository.findAllReports(category, 100);
      } else {
        rawReports = [];
      }
    } else {
      const profileId = await this.resolveProfile(caller.userId);
      const resolvedSubject = await this.resolveSubject(
        profileId,
        { recipientType: subject?.recipientType, familyMemberId: subject?.familyMemberId },
        true,
      );
      rawReports = await this.repository.findReportsByProfile(
        profileId,
        category,
        resolvedSubject.familyMemberId,
      );
    }

    const reports = rawReports.map((r) => this.mapReport(r));

    if (format === 'PDF') {
      const buffer = ClinicalPdfBuilder.generateDiagnosticReportsPdf({
        reports,
        exportedBy: caller.userId,
        userRole: caller.roles?.[0] || 'CLINICIAN',
      });
      return { buffer };
    }

    // CSV (RFC 4180 quoting + formula-injection neutralization)
    const escapeCsvCell = (value: unknown): string => {
      const str = value === null || value === undefined ? '' : String(value);
      const safe = /^[=+\-@\t\r]/.test(str) ? `'${str}` : str;
      return `"${safe.replace(/"/g, '""')}"`;
    };
    const headers = ['ID', 'Title', 'Category', 'Status', 'Report Date', 'Doctor', 'Facility', 'Verified By'];
    const rows = reports.map((r) => [
      escapeCsvCell(r.id),
      escapeCsvCell(r.title || ''),
      escapeCsvCell(r.category || ''),
      escapeCsvCell(r.status || ''),
      escapeCsvCell(r.reportDate || ''),
      escapeCsvCell(r.doctorName || r.prescribedBy || ''),
      escapeCsvCell(r.facilityName || ''),
      escapeCsvCell(r.verifiedBy || ''),
    ]);
    const csv = [headers.join(','), ...rows.map((row) => row.join(','))].join('\n');
    return { csv };
  }
}
