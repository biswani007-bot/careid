import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { createHash, randomUUID } from 'crypto';
import { DatabaseService } from '@database/database.service';
import { ClinicalSubjectScopeService } from '@common/services/clinical-subject-scope.service';
import { B2StorageService } from '@modules/storage/infrastructure/b2-storage.service';
import {
  CreateDirectReportDto,
  DIRECT_REPORT_DESTINATIONS,
  DIRECT_REPORT_TYPES,
  DirectReportResponseDto,
} from '../../presentation/dto/direct-report.dto';
import { validateDirectReportFile } from '../utils/direct-report-validation.util';

export interface OriginalDirectReportStream {
  stream: any;
  contentType: string;
  fileName: string;
  fileSize: number;
  isDicom: boolean;
}

@Injectable()
export class DirectReportService {
  constructor(
    private readonly db: DatabaseService,
    private readonly clinicalSubjectScope: ClinicalSubjectScopeService,
    private readonly b2Storage: B2StorageService,
  ) {}

  async uploadDirectReport(
    userId: string,
    dto: CreateDirectReportDto,
    file: { originalname?: string; mimetype?: string; size?: number; buffer?: Buffer },
    headerIdempotencyKey?: string,
  ): Promise<DirectReportResponseDto> {
    if (!DIRECT_REPORT_TYPES.includes(dto?.reportType as any)) {
      throw new BadRequestException(
        `Invalid reportType '${dto?.reportType}'. Must be one of: ${DIRECT_REPORT_TYPES.join(', ')}`,
      );
    }
    if (!DIRECT_REPORT_DESTINATIONS.includes(dto?.recordDestination as any)) {
      throw new BadRequestException(
        `Invalid recordDestination '${dto?.recordDestination}'. Must be one of: ${DIRECT_REPORT_DESTINATIONS.join(', ')}`,
      );
    }

    const validatedFile = validateDirectReportFile(file);

    const patientProfile = await this.db.patientProfile.findUnique({
      where: { userId },
    });
    if (!patientProfile) {
      throw new NotFoundException('Patient profile not found');
    }

    const scope = await this.clinicalSubjectScope.resolveSubjectScope(
      patientProfile.id,
      {
        recipientType: dto.recipientType,
        familyMemberId: dto.familyMemberId,
      },
      {
        requireActiveMember: true,
        patient: patientProfile,
      },
    );

    const fileBuffer = file.buffer!;
    const sha256 = createHash('sha256').update(fileBuffer).digest('hex');
    const reportTitle = (dto.reportTitle || '').trim() || validatedFile.sanitizedFilename;
    const idempotencyKey =
      (headerIdempotencyKey || dto.idempotencyKey || '').trim() || sha256;

    const requestFingerprint = createHash('sha256')
      .update(
        JSON.stringify({
          recipientType: scope.recipientType,
          familyMemberId: scope.familyMemberId,
          reportType: dto.reportType,
          recordDestination: dto.recordDestination,
          reportTitle,
          canonicalMimeType: validatedFile.canonicalMimeType,
          fileSize: fileBuffer.length,
          sha256,
        }),
      )
      .digest('hex');

    const existing = await this.db.directReportUpload.findUnique({
      where: {
        patientProfileId_idempotencyKey: {
          patientProfileId: patientProfile.id,
          idempotencyKey,
        },
      },
    });

    if (existing) {
      if (existing.requestFingerprint !== requestFingerprint) {
        throw new ConflictException(
          'Idempotency key already used with a different request payload',
        );
      }
      if (existing.uploadState === 'READY') {
        return this.toResponseDto(existing);
      }
      if (existing.uploadState === 'UPLOADING' || existing.uploadState === 'STORED') {
        throw new ConflictException('Direct report upload is already in progress');
      }
    }

    const uploadId = existing?.id ?? randomUUID();
    const storageKey =
      existing?.storageKey ??
      `direct-reports/${patientProfile.id}/${uploadId}.${validatedFile.extension}`;

    const uploadRecord = existing
      ? await this.db.directReportUpload.update({
          where: { id: existing.id },
          data: {
            uploadState: 'PENDING',
            lastErrorCode: null,
            attemptCount: { increment: 1 },
          },
        })
      : await this.db.directReportUpload.create({
          data: {
            id: uploadId,
            patientProfileId: patientProfile.id,
            uploaderUserId: userId,
            recipientType: scope.recipientType,
            familyMemberId: scope.familyMemberId,
            reportType: dto.reportType,
            recordDestination: dto.recordDestination,
            idempotencyKey,
            requestFingerprint,
            reportTitle,
            originalFilename: validatedFile.sanitizedFilename,
            canonicalMimeType: validatedFile.canonicalMimeType,
            fileSize: fileBuffer.length,
            sha256,
            storageKey,
            sourceType: 'Uploaded by Patient',
            uploadState: 'PENDING',
            scanState: 'PENDING',
            attemptCount: 1,
          },
        });

    await this.db.directReportUpload.update({
      where: { id: uploadRecord.id },
      data: { uploadState: 'UPLOADING' },
    });

    let uploadResult: { key: string; storageUrl: string };
    try {
      uploadResult = await this.b2Storage.uploadFile({
        key: storageKey,
        buffer: fileBuffer,
        contentType: validatedFile.canonicalMimeType,
      });
    } catch (err) {
      await this.db.directReportUpload.update({
        where: { id: uploadRecord.id },
        data: {
          uploadState: 'FAILED',
          lastErrorCode: 'STORAGE_UPLOAD_FAILED',
        },
      });
      throw err;
    }

    await this.db.directReportUpload.update({
      where: { id: uploadRecord.id },
      data: {
        uploadState: 'STORED',
        storedAt: new Date(),
      },
    });

    // Verify sha256 integrity before publishing
    const verifiedSha256 = createHash('sha256').update(fileBuffer).digest('hex');
    if (verifiedSha256 !== uploadRecord.sha256) {
      await this.db.directReportUpload.update({
        where: { id: uploadRecord.id },
        data: {
          uploadState: 'FAILED',
          lastErrorCode: 'SHA256_MISMATCH',
        },
      });
      throw new ConflictException('File integrity verification failed');
    }

    let resolvedRecordDate = new Date();
    if ((dto as any).serviceDate) {
      const rawDate = String((dto as any).serviceDate).trim();
      const isoMatch = /^(\d{4})-(\d{2})-(\d{2})/.exec(rawDate);
      if (isoMatch) {
        resolvedRecordDate = new Date(
          Date.UTC(
            Number(isoMatch[1]),
            Number(isoMatch[2]) - 1,
            Number(isoMatch[3]),
            12,
            0,
            0,
          ),
        );
      } else {
        const parsed = new Date(rawDate);
        if (!Number.isNaN(parsed.getTime())) {
          resolvedRecordDate = new Date(
            Date.UTC(
              parsed.getUTCFullYear(),
              parsed.getUTCMonth(),
              parsed.getUTCDate(),
              12,
              0,
              0,
            ),
          );
        }
      }
    }

    const readyRecord = await this.db.$transaction(async (tx: any) => {
      const medicalRecord = await tx.medicalRecord.create({
        data: {
          patientProfileId: patientProfile.id,
          familyMemberId: scope.familyMemberId,
          category: dto.recordDestination,
          recordType: dto.reportType,
          title: reportTitle,
          status: 'DRAFT',
          verificationStatus: 'UNVERIFIED',
          sourceType: 'Uploaded by Patient',
          recordDate: resolvedRecordDate,
        },
      });

      const attachment = await tx.medicalAttachment.create({
        data: {
          medicalRecordId: medicalRecord.id,
          fileName: validatedFile.sanitizedFilename,
          fileType: validatedFile.canonicalMimeType,
          fileSize: fileBuffer.length,
          storageKey,
          storageUrl: uploadResult.storageUrl,
          uploadedBy: userId,
        },
      });

      const version = await tx.attachmentVersion.create({
        data: {
          attachmentId: attachment.id,
          versionNumber: 1,
          fileName: validatedFile.sanitizedFilename,
          fileType: validatedFile.canonicalMimeType,
          fileSize: fileBuffer.length,
          storageKey,
          storageUrl: uploadResult.storageUrl,
          sha256: verifiedSha256,
          createdById: userId,
        },
      });

      return tx.directReportUpload.update({
        where: { id: uploadRecord.id },
        data: {
          uploadState: 'READY',
          publishedAt: new Date(),
          medicalRecordId: medicalRecord.id,
          originalAttachmentId: attachment.id,
          originalVersionId: version.id,
          originalVersion: 1,
        },
      });
    });

    return this.toResponseDto(readyRecord);
  }

  async getOriginalReport(
    userId: string,
    uploadId: string,
  ): Promise<OriginalDirectReportStream> {
    const upload = await this.db.directReportUpload.findUnique({
      where: { id: uploadId },
    });
    if (!upload) {
      throw new NotFoundException('Direct report upload not found');
    }

    const patientProfile = await this.db.patientProfile.findUnique({
      where: { userId },
    });
    if (!patientProfile || upload.patientProfileId !== patientProfile.id) {
      throw new ForbiddenException('Access denied to this direct report');
    }

    await this.clinicalSubjectScope.resolveSubjectScope(
      patientProfile.id,
      {
        recipientType: upload.recipientType,
        familyMemberId: upload.familyMemberId,
      },
      { patient: patientProfile },
    );

    if (upload.uploadState !== 'READY') {
      throw new NotFoundException('Direct report file is not ready');
    }

    const { stream } = await this.b2Storage.getObjectStream(upload.storageKey);

    return {
      stream,
      contentType: upload.canonicalMimeType,
      fileName: upload.originalFilename,
      fileSize: upload.fileSize,
      isDicom: upload.canonicalMimeType === 'application/dicom',
    };
  }

  private toResponseDto(record: any): DirectReportResponseDto {
    return {
      uploadId: record.id,
      uploadState: record.uploadState,
      scanState: record.scanState,
      reportType: record.reportType,
      recordDestination: record.recordDestination,
      recipientType: record.recipientType,
      familyMemberId: record.familyMemberId ?? null,
      reportTitle: record.reportTitle,
      originalFilename: record.originalFilename,
      canonicalMimeType: record.canonicalMimeType,
      fileSize: record.fileSize,
      sha256: record.sha256,
      medicalRecordId: record.medicalRecordId ?? null,
      originalAttachmentId: record.originalAttachmentId ?? null,
      originalVersionId: record.originalVersionId ?? null,
      originalVersion: record.originalVersion ?? null,
      publishedAt: record.publishedAt ?? null,
      createdAt: record.createdAt,
    };
  }
}
