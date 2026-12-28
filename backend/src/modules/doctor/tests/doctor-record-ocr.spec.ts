import { ForbiddenException } from '@nestjs/common';
import { MedicalRecordService } from '../../medical-record/application/use-cases/medical-record.service';
import { DoctorService } from '../application/use-cases/doctor.service';

describe('Doctor & MedicalRecord OCR Retrieval + Authorization', () => {
  it('MedicalRecordService.getRecordById returns OCR text & per-attachment metadata for authorized DOCTOR', async () => {
    const record = {
      id: 'rec-1',
      patientProfileId: 'pat-1',
      familyMemberId: null,
      petId: null,
      title: 'CBC Report',
      status: 'FINAL',
      isDeleted: false,
      isVerified: false,
      createdAt: new Date('2026-12-20T10:00:00.000Z'),
      updatedAt: new Date('2026-12-20T10:00:00.000Z'),
      encounters: [],
      diagnoses: [],
      vitalSigns: [],
      procedures: [],
      addenda: [],
      attachments: [
        {
          id: 'att-1',
          medicalRecordId: 'rec-1',
          patientProfileId: 'pat-1',
          fileName: 'p1.pdf',
          originalName: 'cbc_page1.pdf',
          fileSize: 1024,
          mimeType: 'application/pdf',
          category: 'LAB_REPORT',
          storageKey: 'k1',
          storageUrl: '/api/v1/attachments/file/p1.pdf',
          version: 1,
          isDeleted: false,
          virusScanStatus: 'CLEAN',
          createdAt: new Date('2026-12-20T10:00:00.000Z'),
          updatedAt: new Date('2026-12-20T10:00:00.000Z'),
        },
        {
          id: 'att-2',
          medicalRecordId: 'rec-1',
          patientProfileId: 'pat-1',
          fileName: 'p2.pdf',
          originalName: 'cbc_page2.pdf',
          fileSize: 2048,
          mimeType: 'application/pdf',
          category: 'LAB_REPORT',
          storageKey: 'k2',
          storageUrl: '/api/v1/attachments/file/p2.pdf',
          version: 1,
          isDeleted: false,
          virusScanStatus: 'CLEAN',
          createdAt: new Date('2026-12-20T10:00:00.000Z'),
          updatedAt: new Date('2026-12-20T10:00:00.000Z'),
        },
      ],
    };

    const ocrMap = new Map<string, any>([
      [
        'att-1',
        {
          ocrJobId: 'job-1',
          ocrStatus: 'COMPLETED',
          ocrText: 'Hemoglobin: 13.5 g/dL',
          ocrConfidence: 0.96,
          ocrDocumentType: 'LAB_REPORT',
          extractedFields: [
            {
              id: 'f-1',
              fieldName: 'hemoglobin',
              fieldValue: '13.5 g/dL',
              confidence: 0.96,
              validationStatus: 'VALIDATED',
              requiresReview: false,
            },
          ],
        },
      ],
      [
        'att-2',
        {
          ocrJobId: 'job-2',
          ocrStatus: 'FAILED',
          ocrText: null,
          ocrConfidence: null,
          ocrDocumentType: 'LAB_REPORT',
          extractedFields: [],
        },
      ],
    ]);

    const repo: any = {
      findRecordById: jest.fn().mockResolvedValue(record),
      findOcrMetadataForAttachmentIds: jest.fn().mockResolvedValue(ocrMap),
      verifyDoctorAccessToPatient: jest.fn().mockResolvedValue(true),
    };

    const doctorAccessService: any = {
      verifyAccess: jest.fn().mockResolvedValue(true),
    };

    const svc = new MedicalRecordService(repo, {} as any, undefined, undefined, doctorAccessService);
    const result = await svc.getRecordById('doc-user-1', 'rec-1', ['DOCTOR']);

    expect(doctorAccessService.verifyAccess).toHaveBeenCalledWith(
      'doc-user-1',
      'pat-1',
      ['DOCTOR'],
      expect.objectContaining({ recordId: 'rec-1' }),
    );
    expect(result.ocrJobId).toBe('job-1');
    expect(result.ocrStatus).toBe('COMPLETED');
    expect(result.ocrText).toBe('Hemoglobin: 13.5 g/dL');
    expect(result.ocrConfidence).toBe(0.96);
    expect(result.ocrExtractedFields).toHaveLength(1);
    expect(result.attachments?.[0]).toMatchObject({
      id: 'att-1',
      ocrJobId: 'job-1',
      ocrStatus: 'COMPLETED',
      ocrText: 'Hemoglobin: 13.5 g/dL',
    });
    expect(result.attachments?.[1]).toMatchObject({
      id: 'att-2',
      ocrJobId: 'job-2',
      ocrStatus: 'FAILED',
    });
    expect(result.attachments?.[1].ocrText).toBeUndefined();
  });

  it('MedicalRecordService.getRecordById blocks unauthorized DOCTOR before attaching OCR', async () => {
    const repo: any = {
      findRecordById: jest.fn().mockResolvedValue({
        id: 'rec-unauth',
        patientProfileId: 'pat-other',
        familyMemberId: null,
        petId: null,
        title: 'Secret Note',
        status: 'FINAL',
        isDeleted: false,
        attachments: [{ id: 'att-secret' }],
      }),
      findOcrMetadataForAttachmentIds: jest.fn(),
    };
    const doctorAccessService: any = {
      verifyAccess: jest.fn().mockRejectedValue(new ForbiddenException('Access denied')),
    };

    const svc = new MedicalRecordService(repo, {} as any, undefined, undefined, doctorAccessService);
    await expect(svc.getRecordById('doc-bad', 'rec-unauth', ['DOCTOR'])).rejects.toThrow(
      ForbiddenException,
    );
    expect(repo.findOcrMetadataForAttachmentIds).not.toHaveBeenCalled();
  });

  it('DoctorService.attachOcrMetadataToRecords attaches OCR text & fields to each attachment', async () => {
    const db = {
      oCRJob: {
        findMany: jest.fn().mockResolvedValue([
          {
            id: 'job-a',
            medicalAttachmentId: 'att-a',
            status: 'COMPLETED',
            overallConfidence: 0.91,
            documentType: 'PRESCRIPTION',
            pages: [
              { pageNumber: 1, rawText: 'Page 1 text' },
              { pageNumber: 2, rawText: 'Page 2 text' },
            ],
            extractedFields: [
              {
                id: 'ef-1',
                fieldName: 'medication',
                fieldValue: 'Amoxicillin 500mg',
                confidence: 0.95,
                validationStatus: 'VALIDATED',
                requiresReview: false,
              },
            ],
          },
          {
            id: 'job-b',
            medicalAttachmentId: 'att-b',
            status: 'PROCESSING',
            overallConfidence: null,
            documentType: 'LAB_REPORT',
            pages: [],
            extractedFields: [],
          },
        ]),
      },
    };
    const svc = new DoctorService({ db } as any, {} as any, {} as any);
    const records: any[] = [
      {
        id: 'rec-multi',
        patientProfileId: 'pat-1',
        title: 'Multi-att record',
        status: 'FINAL',
        createdAt: new Date(),
        updatedAt: new Date(),
        attachments: [
          { id: 'att-a', patientProfileId: 'pat-1', fileName: 'a.pdf', originalName: 'a.pdf', mimeType: 'application/pdf', category: 'PRESCRIPTION', createdAt: new Date(), updatedAt: new Date() },
          { id: 'att-b', patientProfileId: 'pat-1', fileName: 'b.pdf', originalName: 'b.pdf', mimeType: 'application/pdf', category: 'LAB_REPORT', createdAt: new Date(), updatedAt: new Date() },
        ],
      },
    ];

    await (svc as any).attachOcrMetadataToRecords(records, db);
    const mapped = (svc as any).mapMedicalRecord(records[0]);

    expect(mapped.ocrJobId).toBe('job-a');
    expect(mapped.ocrStatus).toBe('COMPLETED');
    expect(mapped.ocrText).toBe('Page 1 text\n\nPage 2 text');
    expect(mapped.ocrConfidence).toBe(0.91);
    expect(mapped.ocrExtractedFields).toHaveLength(1);
    expect(mapped.attachments[0].ocrJobId).toBe('job-a');
    expect(mapped.attachments[0].ocrText).toBe('Page 1 text\n\nPage 2 text');
    expect(mapped.attachments[1].ocrJobId).toBe('job-b');
    expect(mapped.attachments[1].ocrStatus).toBe('PROCESSING');
    expect(mapped.attachments[1].ocrText).toBeUndefined();
  });
});
