import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  NotFoundException,
  PayloadTooLargeException,
} from '@nestjs/common';
import { createHash } from 'crypto';
import { DirectReportService } from '../application/use-cases/direct-report.service';
import { DIRECT_REPORT_MAX_BYTES } from '../application/utils/direct-report-validation.util';

function makeValidDicomBuffer(): Buffer {
  const buf = Buffer.alloc(150, 0);
  buf.write('DICM', 128, 'ascii');
  // Group 0x0002, Element 0x0002, Explicit VR 'UI', Length 4
  buf.writeUInt16LE(0x0002, 132);
  buf.writeUInt16LE(0x0002, 134);
  buf.write('UI', 136, 'ascii');
  buf.writeUInt16LE(4, 138);
  return buf;
}

function makePdfBuffer(): Buffer {
  return Buffer.from('%PDF-1.4\n1 0 obj\n<<>>\nendobj\n');
}

describe('DirectReportService', () => {
  let service: DirectReportService;
  let mockDb: any;
  let mockScope: any;
  let mockB2: any;

  const userId = 'user-1';
  const patientProfile = { id: 'patient-1', userId, firstName: 'Jane', lastName: 'Doe' };

  beforeEach(() => {
    mockDb = {
      patientProfile: {
        findUnique: jest.fn().mockResolvedValue(patientProfile),
      },
      directReportUpload: {
        findUnique: jest.fn().mockResolvedValue(null),
        create: jest.fn().mockImplementation(async ({ data }) => ({
          ...data,
          createdAt: new Date('2026-01-01T00:00:00Z'),
        })),
        update: jest.fn().mockImplementation(async ({ where, data }) => ({
          id: where.id,
          patientProfileId: patientProfile.id,
          uploaderUserId: userId,
          recipientType: 'SELF',
          familyMemberId: null,
          reportType: 'IMAGING',
          recordDestination: 'GENERAL_MEDICAL',
          reportTitle: 'Chest X-Ray',
          originalFilename: 'xray.dcm',
          canonicalMimeType: 'application/dicom',
          fileSize: 150,
          sha256: 'abc',
          scanState: 'PENDING',
          createdAt: new Date('2026-01-01T00:00:00Z'),
          ...data,
        })),
      },
      $transaction: jest.fn().mockImplementation(async (fn) => {
        const tx = {
          medicalRecord: {
            create: jest.fn().mockResolvedValue({ id: 'rec-1' }),
          },
          medicalAttachment: {
            create: jest.fn().mockResolvedValue({ id: 'att-1' }),
          },
          attachmentVersion: {
            create: jest.fn().mockResolvedValue({ id: 'ver-1' }),
          },
          directReportUpload: {
            update: jest.fn().mockImplementation(async ({ where, data }) => ({
              id: where.id,
              patientProfileId: patientProfile.id,
              uploaderUserId: userId,
              recipientType: 'SELF',
              familyMemberId: null,
              reportType: 'IMAGING',
              recordDestination: 'GENERAL_MEDICAL',
              reportTitle: 'Chest X-Ray',
              originalFilename: 'xray.dcm',
              canonicalMimeType: 'application/dicom',
              fileSize: 150,
              sha256: 'abc',
              scanState: 'PENDING',
              createdAt: new Date('2026-01-01T00:00:00Z'),
              ...data,
            })),
          },
        };
        return fn(tx);
      }),
    };

    mockScope = {
      resolveSubjectScope: jest.fn().mockResolvedValue({
        recipientType: 'SELF',
        familyMemberId: null,
        clinicalSubjectName: 'Jane Doe',
        clinicalSubjectRelationship: null,
        patientProfileId: patientProfile.id,
      }),
    };

    mockB2 = {
      uploadFile: jest.fn().mockResolvedValue({
        key: 'direct-reports/patient-1/u-1.dcm',
        bucket: 'careid',
        storageUrl: 'https://b2.example/direct-reports/patient-1/u-1.dcm',
      }),
      getObjectStream: jest.fn().mockResolvedValue({
        stream: { pipe: jest.fn() },
        contentType: 'application/dicom',
        contentLength: 150,
      }),
    };

    service = new DirectReportService(mockDb, mockScope, mockB2);
  });

  it('uploads a valid DICOM report and creates MedicalRecord + MedicalAttachment + AttachmentVersion v1', async () => {
    const buf = makeValidDicomBuffer();
    const res = await service.uploadDirectReport(
      userId,
      {
        reportType: 'IMAGING',
        recordDestination: 'GENERAL_MEDICAL',
        recipientType: 'SELF',
        reportTitle: 'Chest X-Ray',
      },
      { originalname: 'xray.dcm', mimetype: 'application/dicom', buffer: buf },
      'idem-1',
    );

    expect(res.uploadState).toBe('READY');
    expect(res.medicalRecordId).toBe('rec-1');
    expect(res.originalAttachmentId).toBe('att-1');
    expect(res.originalVersionId).toBe('ver-1');
    expect(res.originalVersion).toBe(1);
    expect(mockB2.uploadFile).toHaveBeenCalledTimes(1);
    expect(mockDb.$transaction).toHaveBeenCalledTimes(1);
  });

  it('rejects invalid DICOM missing DICM magic header', async () => {
    const badBuf = Buffer.alloc(150, 0);
    await expect(
      service.uploadDirectReport(
        userId,
        { reportType: 'IMAGING', recordDestination: 'GENERAL_MEDICAL' },
        { originalname: 'bad.dcm', mimetype: 'application/dicom', buffer: badBuf },
      ),
    ).rejects.toThrow(BadRequestException);
  });

  it('rejects files exceeding 15 MiB', async () => {
    const oversized = Buffer.alloc(DIRECT_REPORT_MAX_BYTES + 1, 0);
    await expect(
      service.uploadDirectReport(
        userId,
        { reportType: 'LAB_REPORT', recordDestination: 'GENERAL_MEDICAL' },
        { originalname: 'big.pdf', mimetype: 'application/pdf', buffer: oversized },
      ),
    ).rejects.toThrow(PayloadTooLargeException);
  });

  it('returns existing IDs on READY idempotent retry', async () => {
    const buf = makePdfBuffer();
    const sha256 = createHash('sha256').update(buf).digest('hex');
    const fingerprint = createHash('sha256')
      .update(
        JSON.stringify({
          recipientType: 'SELF',
          familyMemberId: null,
          reportType: 'LAB_REPORT',
          recordDestination: 'DENTAL',
          reportTitle: 'lab.pdf',
          canonicalMimeType: 'application/pdf',
          fileSize: buf.length,
          sha256,
        }),
      )
      .digest('hex');

    mockDb.directReportUpload.findUnique.mockResolvedValue({
      id: 'upload-existing',
      patientProfileId: patientProfile.id,
      requestFingerprint: fingerprint,
      uploadState: 'READY',
      scanState: 'PENDING',
      reportType: 'LAB_REPORT',
      recordDestination: 'DENTAL',
      recipientType: 'SELF',
      familyMemberId: null,
      reportTitle: 'lab.pdf',
      originalFilename: 'lab.pdf',
      canonicalMimeType: 'application/pdf',
      fileSize: buf.length,
      sha256,
      medicalRecordId: 'rec-existing',
      originalAttachmentId: 'att-existing',
      originalVersionId: 'ver-existing',
      originalVersion: 1,
      publishedAt: new Date(),
      createdAt: new Date(),
    });

    const res = await service.uploadDirectReport(
      userId,
      { reportType: 'LAB_REPORT', recordDestination: 'DENTAL' },
      { originalname: 'lab.pdf', mimetype: 'application/pdf', buffer: buf },
      'idem-retry',
    );

    expect(res.uploadId).toBe('upload-existing');
    expect(res.medicalRecordId).toBe('rec-existing');
    expect(mockB2.uploadFile).not.toHaveBeenCalled();
  });

  it('throws 409 Conflict when idempotency key is reused with different payload', async () => {
    const buf = makePdfBuffer();
    mockDb.directReportUpload.findUnique.mockResolvedValue({
      id: 'upload-existing',
      requestFingerprint: 'different-fingerprint',
      uploadState: 'READY',
    });

    await expect(
      service.uploadDirectReport(
        userId,
        { reportType: 'LAB_REPORT', recordDestination: 'VISION' },
        { originalname: 'lab.pdf', mimetype: 'application/pdf', buffer: buf },
        'idem-conflict',
      ),
    ).rejects.toThrow(ConflictException);
  });

  it('getOriginalReport enforces ownership and returns stream metadata', async () => {
    mockDb.directReportUpload.findUnique.mockResolvedValue({
      id: 'upload-1',
      patientProfileId: patientProfile.id,
      recipientType: 'SELF',
      familyMemberId: null,
      uploadState: 'READY',
      storageKey: 'direct-reports/patient-1/upload-1.dcm',
      canonicalMimeType: 'application/dicom',
      originalFilename: 'xray.dcm',
      fileSize: 150,
    });

    const res = await service.getOriginalReport(userId, 'upload-1');
    expect(res.isDicom).toBe(true);
    expect(res.contentType).toBe('application/dicom');
    expect(mockB2.getObjectStream).toHaveBeenCalledWith('direct-reports/patient-1/upload-1.dcm');

    mockDb.directReportUpload.findUnique.mockResolvedValueOnce({
      id: 'upload-other',
      patientProfileId: 'other-patient',
    });
    await expect(service.getOriginalReport(userId, 'upload-other')).rejects.toThrow(
      ForbiddenException,
    );

    mockDb.directReportUpload.findUnique.mockResolvedValueOnce(null);
    await expect(service.getOriginalReport(userId, 'missing')).rejects.toThrow(
      NotFoundException,
    );
  });
});
