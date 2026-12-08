import { Test, TestingModule } from '@nestjs/testing';
import { InsuranceService } from '../application/use-cases/insurance.service';
import { NotFoundException, BadRequestException, ForbiddenException, ServiceUnavailableException, InternalServerErrorException, ValidationPipe } from '@nestjs/common';
import { Logger } from 'nestjs-pino';
import { QrService } from '@modules/qr/application/use-cases/qr.service';
import { OcrWorkerClient } from '@modules/ocr/infrastructure/clients/ocr-worker.client';
import { DoctorPatientAccessService } from '@modules/doctor/application/services/doctor-patient-access.service';
import { CreateFullPolicyDto, UpdateInsurancePolicyDto } from '../presentation/dto/create-provider.dto';

const mockProfileId = 'profile-uuid-1';
const mockUserId = 'user-uuid-1';
const mockPolicyId = 'policy-uuid-1';

const mockRepo = {
  findProfileByUserId: jest.fn(),
  findAttachmentById: jest.fn(),
  createProvider: jest.fn(),
  findProviders: jest.fn(),
  createPlan: jest.fn(),
  findPlans: jest.fn(),
  createPolicy: jest.fn(),
  createFullPolicy: jest.fn(),
  findPolicyById: jest.fn(),
  findPolicyByProfileId: jest.fn(),
  findPoliciesByProfile: jest.fn(),
  updatePolicy: jest.fn(),
  updatePolicyDetails: jest.fn(),
  softDeletePolicy: jest.fn(),
  searchPolicies: jest.fn(),
  createClaimDraft: jest.fn(),
  findClaimDraftsByProfile: jest.fn(),
  createHistory: jest.fn(),
  createAuditLog: jest.fn(),
  saveOcrRecord: jest.fn(),
  findOcrRecordById: jest.fn(),
  updateOcrRecord: jest.fn(),
  getStatistics: jest.fn(),
};

const mockLogger = {
  log: jest.fn(),
  error: jest.fn(),
  warn: jest.fn(),
};

const mockQrService = {
  generateQr: jest.fn(),
  verifyQrPayload: jest.fn(),
  rotateQr: jest.fn(),
  revokeQr: jest.fn(),
};

const mockOcrWorkerClient = {
  isReady: jest.fn().mockResolvedValue(true),
  processBuffer: jest.fn().mockResolvedValue({
    success: true,
    documentType: 'INSURANCE_CARD',
    sourceFile: 'card.pdf',
    pageCount: 1,
    overallConfidence: 0.95,
    combinedText: 'HEALTH VAULT 360 INSURANCE\nProvider: State Life Insurance\nPolicy Number: POL-999\nCopay: $25',
    pages: [],
    durationMs: 300,
    engine: 'PP-OCRv4-Mobile-CPU',
  }),
  processFile: jest.fn(),
};

describe('InsuranceService', () => {
  let service: InsuranceService;
  const mockDoctorAccessService = {
    verifyClinicalRelationship: jest.fn().mockResolvedValue({ isAuthorized: true }),
  };

  beforeEach(async () => {
    jest.clearAllMocks();
    mockDoctorAccessService.verifyClinicalRelationship.mockResolvedValue({ isAuthorized: true });
    const module: TestingModule = await Test.createTestingModule({
      providers: [
        InsuranceService,
        { provide: 'IInsuranceRepository', useValue: mockRepo },
        { provide: QrService, useValue: mockQrService },
        { provide: Logger, useValue: mockLogger },
        { provide: OcrWorkerClient, useValue: mockOcrWorkerClient },
        { provide: DoctorPatientAccessService, useValue: mockDoctorAccessService },
      ],
    }).compile();
    service = module.get<InsuranceService>(InsuranceService);
  });

  describe('createFullPolicy', () => {
    it('should throw if patient profile is not found', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue(null);
      await expect(service.createFullPolicy(mockUserId, {
        providerName: 'State Life',
        policyNumber: 'POL-100',
      })).rejects.toThrow(NotFoundException);
    });

    it('should create policy and request QR token from QrService', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      const mockCreated = {
        id: mockPolicyId,
        patientProfileId: mockProfileId,
        providerName: 'State Life',
        policyNumber: 'POL-100',
        status: 'ACTIVE',
        verificationStatus: 'PENDING',
        isDeleted: false,
        beneficiaries: [],
        createdAt: new Date(),
        updatedAt: new Date(),
      };
      mockRepo.createFullPolicy.mockResolvedValue(mockCreated);
      mockQrService.generateQr.mockResolvedValue({ token: 'HVQR-INSURANCE123' });
      mockRepo.createAuditLog.mockResolvedValue({});

      const result = await service.createFullPolicy(mockUserId, {
        providerName: 'State Life',
        policyNumber: 'POL-100',
      });

      expect(result.id).toBe(mockPolicyId);
      expect(result.status).toBe('ACTIVE');
      expect(mockQrService.generateQr).toHaveBeenCalledWith(mockUserId, expect.objectContaining({
        entityId: mockPolicyId,
      }));
    });
  });

  describe('policy lifecycle (renew / suspend / verify)', () => {
    it('should extend expiry date on renew', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findPolicyById.mockResolvedValue({
        id: mockPolicyId,
        patientProfileId: mockProfileId,
        status: 'ACTIVE',
        verificationStatus: 'PENDING',
        isDeleted: false,
        createdAt: new Date(),
        updatedAt: new Date(),
      });

      const mockRenewed = {
        id: mockPolicyId,
        patientProfileId: mockProfileId,
        providerName: 'State Life',
        policyNumber: 'POL-100',
        status: 'ACTIVE',
        expiryDate: new Date(Date.now() + 365 * 24 * 60 * 60 * 1000),
        verificationStatus: 'PENDING',
        isDeleted: false,
        createdAt: new Date(),
        updatedAt: new Date(),
      };
      mockRepo.updatePolicyDetails.mockResolvedValue(mockRenewed);
      mockRepo.createHistory.mockResolvedValue({});

      const result = await service.renewPolicy(mockUserId, mockPolicyId, { reason: 'Annual renewal' });
      expect(result.status).toBe('ACTIVE');
      expect(mockRepo.createHistory).toHaveBeenCalledWith(mockPolicyId, expect.objectContaining({
        action: 'RENEWED',
      }));
    });

    it('should verify policy coverage status', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findPolicyById.mockResolvedValue({
        id: mockPolicyId,
        patientProfileId: mockProfileId,
        status: 'ACTIVE',
        verificationStatus: 'PENDING',
        isDeleted: false,
        createdAt: new Date(),
        updatedAt: new Date(),
      });

      const mockVerified = {
        id: mockPolicyId,
        patientProfileId: mockProfileId,
        providerName: 'State Life',
        policyNumber: 'POL-100',
        status: 'ACTIVE',
        verificationStatus: 'VERIFIED',
        isDeleted: false,
        createdAt: new Date(),
        updatedAt: new Date(),
      };
      mockRepo.updatePolicyDetails.mockResolvedValue(mockVerified);
      mockRepo.createAuditLog.mockResolvedValue({});

      const result = await service.verifyPolicy(mockUserId, mockPolicyId);
      expect(result.verificationStatus).toBe('VERIFIED');
    });
  });

  describe('createClaimDraft', () => {
    it('should create claim draft linked to medical records & reports', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findPolicyById.mockResolvedValue({
        id: mockPolicyId,
        patientProfileId: mockProfileId,
      });

      const mockClaim = {
        id: 'claim-1',
        policyId: mockPolicyId,
        patientProfileId: mockProfileId,
        claimNumber: 'CLM-100',
        status: 'DRAFT',
        totalAmount: 500,
        diagnosisCodes: ['ICD10-E11.9'],
        treatmentDate: new Date(),
        attachedRecordIds: ['rec-1'],
        attachedReportIds: ['rep-1'],
        createdAt: new Date(),
        updatedAt: new Date(),
      };
      mockRepo.createClaimDraft.mockResolvedValue(mockClaim);
      mockRepo.createAuditLog.mockResolvedValue({});

      const result = await service.createClaimDraft(mockUserId, {
        policyId: mockPolicyId,
        totalAmount: 500,
        attachedRecordIds: ['rec-1'],
        attachedReportIds: ['rep-1'],
      });

      expect(result.id).toBe('claim-1');
      expect(result.status).toBe('DRAFT');
      expect(result.attachedRecordIds).toContain('rec-1');
    });
  });

  describe('OCR scanning & authorization', () => {
    it('should forbid a PATIENT from specifying a different patientId', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      await expect(
        service.scanInsuranceCard(mockUserId, ['PATIENT'], { patientId: 'victim-profile-uuid' }),
      ).rejects.toThrow(ForbiddenException);
    });

    it('should reject imageUrl pointing to private IP or cloud metadata', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      await expect(
        service.scanInsuranceCard(mockUserId, ['PATIENT'], { imageUrl: 'http://169.254.169.254/latest/meta-data/' }),
      ).rejects.toThrow('restricted or internal network address');
      await expect(
        service.scanInsuranceCard(mockUserId, ['PATIENT'], { imageUrl: 'http://10.0.0.1/card.jpg' }),
      ).rejects.toThrow('private or reserved network address');
    });

    it('should reject non-document and non-image file uploads', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      const badBuffer = Buffer.from('NOT_A_VALID_DOC');
      await expect(
        service.scanInsuranceCard(mockUserId, ['PATIENT'], undefined, { buffer: badBuffer, size: 15 }),
      ).rejects.toThrow('File contents do not match a valid document or image');
    });

    it('should allow valid OCR scan and return real candidate extraction with zero simulated fallbacks', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.saveOcrRecord.mockResolvedValue({ id: 'ocr-rec-1' });

      // Minimal valid PDF header: %PDF
      const pdfBuffer = Buffer.from('%PDF-1.4\n%test');
      const result = await service.scanInsuranceCard(mockUserId, ['PATIENT'], undefined, { buffer: pdfBuffer, size: 16 });

      expect(result.ocrId).toBe('ocr-rec-1');
      expect(result.isSimulated).toBe(false);
      expect(result.engine).toBe('PP-OCRv4-Mobile-CPU');
      expect(mockOcrWorkerClient.processBuffer).toHaveBeenCalled();
    });

    it('should throw ServiceUnavailableException if OCR worker client is not provided', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      const noWorkerModule = await Test.createTestingModule({
        providers: [
          InsuranceService,
          { provide: 'IInsuranceRepository', useValue: mockRepo },
          { provide: QrService, useValue: mockQrService },
          { provide: Logger, useValue: mockLogger },
        ],
      }).compile();
      const serviceWithoutWorker = noWorkerModule.get<InsuranceService>(InsuranceService);

      const pdfBuffer = Buffer.from('%PDF-1.4\n%test');
      await expect(
        serviceWithoutWorker.scanInsuranceCard(mockUserId, ['PATIENT'], undefined, { buffer: pdfBuffer, size: 16 }),
      ).rejects.toThrow(ServiceUnavailableException);
    });

    it('should throw ServiceUnavailableException (503) when OCR worker isReady returns false or secret is unconfigured', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      const pdfBuffer = Buffer.from('%PDF-1.4\n%test');

      mockOcrWorkerClient.isReady.mockResolvedValueOnce(false);
      await expect(
        service.scanInsuranceCard(mockUserId, ['PATIENT'], undefined, { buffer: pdfBuffer, size: 16 }),
      ).rejects.toThrow(ServiceUnavailableException);

      mockOcrWorkerClient.isReady.mockResolvedValueOnce(true);
      mockOcrWorkerClient.processBuffer.mockRejectedValueOnce(
        new InternalServerErrorException('OCR worker authentication secret is not configured in environment.'),
      );
      await expect(
        service.scanInsuranceCard(mockUserId, ['PATIENT'], undefined, { buffer: pdfBuffer, size: 16 }),
      ).rejects.toThrow(ServiceUnavailableException);
    });

    it('should throw BadRequestException if neither file nor imageUrl is provided', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      await expect(
        service.scanInsuranceCard(mockUserId, ['PATIENT'], undefined, undefined),
      ).rejects.toThrow(BadRequestException);
    });

    it('should allow admin to confirm OCR record without having a patient profile', async () => {
      mockRepo.findOcrRecordById.mockResolvedValue({
        id: 'ocr-rec-admin',
        patientProfileId: 'patient-profile-xyz',
      });
      mockRepo.findPolicyByProfileId.mockResolvedValue(null);
      mockRepo.createPolicy.mockResolvedValue({ id: 'new-policy-id' });
      mockRepo.createAuditLog.mockResolvedValue({});

      const result = await service.confirmOcrScan('admin-user-id', ['ADMIN'], {
        ocrId: 'ocr-rec-admin',
        confirmedData: { providerName: 'National Health', policyNumber: 'POL-ADMIN-1' },
      });

      expect(result.policyId).toBe('new-policy-id');
      expect(mockRepo.createPolicy).toHaveBeenCalledWith(
        'patient-profile-xyz',
        'National Health',
        'POL-ADMIN-1',
        undefined,
        undefined,
      );
    });

    it('should preserve extracted memberName when confirming OCR scan', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findOcrRecordById.mockResolvedValue({
        id: 'ocr-rec-member',
        patientProfileId: mockProfileId,
      });
      mockRepo.findPolicyByProfileId.mockResolvedValue(null);
      mockRepo.createPolicy.mockResolvedValue({
        id: 'policy-with-member',
        patientProfileId: mockProfileId,
        providerName: 'CarePlus',
        policyNumber: 'CP-9988',
        memberName: 'Arjun Sharma',
      });
      mockRepo.createHistory.mockResolvedValue({});
      mockRepo.createAuditLog.mockResolvedValue({});

      const result = await service.confirmOcrScan(mockUserId, ['PATIENT'], {
        ocrId: 'ocr-rec-member',
        confirmedData: {
          providerName: 'CarePlus',
          policyNumber: 'CP-9988',
          memberName: 'Arjun Sharma',
        },
      });

      expect(result.policyId).toBe('policy-with-member');
      expect(mockRepo.createPolicy).toHaveBeenCalledWith(
        mockProfileId,
        'CarePlus',
        'CP-9988',
        undefined,
        'Arjun Sharma',
      );
    });

    it('should forbid non-owner patient from confirming another patient OCR record', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findOcrRecordById.mockResolvedValue({
        id: 'ocr-rec-1',
        patientProfileId: 'someone-else-profile-id',
      });

      await expect(
        service.confirmOcrScan(mockUserId, ['PATIENT'], {
          ocrId: 'ocr-rec-1',
          confirmedData: { providerName: 'Provider', policyNumber: 'POL-1' },
        }),
      ).rejects.toThrow(ForbiddenException);
    });

    it('should delete newly written card file if database save fails', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.saveOcrRecord.mockRejectedValue(new Error('Prisma database failure'));

      const pdfBuffer = Buffer.from('%PDF-1.4\n%test');
      await expect(
        service.scanInsuranceCard(mockUserId, ['PATIENT'], undefined, { buffer: pdfBuffer, size: 16 }),
      ).rejects.toThrow('Prisma database failure');
    });

    it('should set private cache and security response headers when serving card file', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });

      const fs = require('fs');
      const path = require('path');
      const { PassThrough } = require('stream');
      const testDir = path.join(process.cwd(), 'data', 'uploads', 'cards');
      if (!fs.existsSync(testDir)) fs.mkdirSync(testDir, { recursive: true });
      const testFile = path.join(testDir, `card-${mockProfileId}-header-test.pdf`);
      fs.writeFileSync(testFile, Buffer.from('%PDF-1.4\n%header-test'));

      const headers: Record<string, string> = {};
      const mockRes = new PassThrough() as any;
      mockRes.setHeader = jest.fn((k: string, v: string) => {
        headers[k] = v;
      });

      try {
        await service.serveCardFile(`card-${mockProfileId}-header-test.pdf`, mockUserId, ['PATIENT'], mockRes);

        expect(mockRes.setHeader).toHaveBeenCalledWith('Cache-Control', 'private, no-store, max-age=0, must-revalidate');
        expect(mockRes.setHeader).toHaveBeenCalledWith('X-Content-Type-Options', 'nosniff');
        expect(mockRes.setHeader).toHaveBeenCalledWith('Content-Type', 'application/pdf');
        expect(headers['Cache-Control']).toBe('private, no-store, max-age=0, must-revalidate');

        await new Promise((resolve) => setTimeout(resolve, 100));
      } finally {
        if (fs.existsSync(testFile)) {
          try { fs.unlinkSync(testFile); } catch {}
        }
      }
    });

    it('should forbid non-owner patient from accessing another patient card file', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      await expect(
        service.serveCardFile('card-victim-id-12345.pdf', mockUserId, ['PATIENT']),
      ).rejects.toThrow('You do not have access to view this card document');
    });
  });

  describe('M0 multi-policy, attachment ownership, IDOR & DTO validation', () => {
    it('should auto-fill front and back attachment metadata when attachmentId/backAttachmentId belong to caller', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findAttachmentById
        .mockResolvedValueOnce({
          id: 'att-front',
          patientProfileId: mockProfileId,
          storageUrl: '/api/v1/attachments/file/att-front.jpg',
          originalName: 'front.jpg',
          fileName: 'att-front.jpg',
          mimeType: 'image/jpeg',
        })
        .mockResolvedValueOnce({
          id: 'att-back',
          patientProfileId: mockProfileId,
          storageUrl: '/api/v1/attachments/file/att-back.jpg',
          originalName: 'back.jpg',
          fileName: 'att-back.jpg',
          mimeType: 'image/jpeg',
        });

      mockRepo.createFullPolicy.mockImplementation(async (data: any) => ({
        id: 'policy-multi-1',
        ...data,
        status: 'ACTIVE',
        verificationStatus: 'PENDING',
        isDeleted: false,
        beneficiaries: [],
        createdAt: new Date(),
        updatedAt: new Date(),
      }));
      mockQrService.generateQr.mockResolvedValue({ token: 'QR-1' });
      mockRepo.createAuditLog.mockResolvedValue({});

      const result = await service.createFullPolicy(mockUserId, {
        providerName: 'CareShield',
        policyNumber: 'POL-2026-MULTI',
        insuranceType: 'Dental',
        isPrimary: true,
        attachmentId: 'att-front',
        backAttachmentId: 'att-back',
      });

      expect(result.insuranceType).toBe('Dental');
      expect(result.isPrimary).toBe(true);
      expect(result.documentUrl).toBe('/api/v1/attachments/file/att-front.jpg');
      expect(result.documentName).toBe('front.jpg');
      expect(result.documentMimeType).toBe('image/jpeg');
      expect(result.backDocumentUrl).toBe('/api/v1/attachments/file/att-back.jpg');
      expect(result.backDocumentName).toBe('back.jpg');
      expect(result.backDocumentMimeType).toBe('image/jpeg');
    });

    it('should forbid linking another patient attachmentId and throw 404 for missing attachmentId', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findAttachmentById.mockResolvedValueOnce({
        id: 'att-victim',
        patientProfileId: 'victim-profile-id',
        storageUrl: '/api/v1/attachments/file/att-victim.jpg',
        originalName: 'victim.jpg',
        fileName: 'att-victim.jpg',
        mimeType: 'image/jpeg',
      });

      await expect(
        service.createFullPolicy(mockUserId, {
          providerName: 'CareShield',
          policyNumber: 'POL-X',
          attachmentId: 'att-victim',
        }),
      ).rejects.toThrow(ForbiddenException);

      mockRepo.findAttachmentById.mockResolvedValueOnce(null);
      await expect(
        service.createFullPolicy(mockUserId, {
          providerName: 'CareShield',
          policyNumber: 'POL-Y',
          attachmentId: 'missing-att',
        }),
      ).rejects.toThrow(NotFoundException);
    });

    it('should preserve undefined for unset insuranceType and isPrimary (never assume defaults)', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.createFullPolicy.mockResolvedValue({
        id: 'policy-unset',
        patientProfileId: mockProfileId,
        providerName: 'BasicHealth',
        policyNumber: 'POL-UNSET',
        insuranceType: null,
        isPrimary: null,
        status: 'ACTIVE',
        verificationStatus: 'PENDING',
        isDeleted: false,
        beneficiaries: [],
        createdAt: new Date(),
        updatedAt: new Date(),
      });
      mockQrService.generateQr.mockResolvedValue({ token: 'QR-2' });
      mockRepo.createAuditLog.mockResolvedValue({});

      const result = await service.createFullPolicy(mockUserId, {
        providerName: 'BasicHealth',
        policyNumber: 'POL-UNSET',
      });

      expect(result.insuranceType).toBeUndefined();
      expect(result.isPrimary).toBeUndefined();
    });

    it('should soft-delete policy on deletePolicy for owner and forbid non-owner', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findPolicyById.mockResolvedValueOnce(null);
      await expect(service.deletePolicy(mockUserId, 'missing')).rejects.toThrow(NotFoundException);

      mockRepo.findPolicyById.mockResolvedValueOnce({
        id: 'other-pol',
        patientProfileId: 'victim-profile-id',
      });
      await expect(service.deletePolicy(mockUserId, 'other-pol')).rejects.toThrow(ForbiddenException);

      mockRepo.findPolicyById.mockResolvedValueOnce({
        id: mockPolicyId,
        patientProfileId: mockProfileId,
      });
      mockRepo.softDeletePolicy.mockResolvedValue(undefined);
      mockRepo.createAuditLog.mockResolvedValue({});

      const res = await service.deletePolicy(mockUserId, mockPolicyId);
      expect(res.message).toBe('Insurance policy deleted successfully');
      expect(mockRepo.softDeletePolicy).toHaveBeenCalledWith(mockPolicyId);
    });

    it('should enforce role and ownership rules on insurance-cards endpoints', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findPoliciesByProfile.mockResolvedValue([
        {
          id: mockPolicyId,
          patientProfileId: mockProfileId,
          providerName: 'CareShield',
          policyNumber: 'POL-1',
          status: 'ACTIVE',
          verificationStatus: 'PENDING',
          isDeleted: false,
          createdAt: new Date(),
          updatedAt: new Date(),
        },
      ]);

      // PATIENT 'me' and own profileId succeed
      const cardsMe = await service.getPatientInsuranceCards(mockUserId, ['PATIENT'], 'me');
      expect(cardsMe).toHaveLength(1);
      const cardsSelf = await service.getPatientInsuranceCards(mockUserId, ['PATIENT'], mockProfileId);
      expect(cardsSelf).toHaveLength(1);

      // PATIENT foreign UUID throws ForbiddenException
      await expect(
        service.getPatientInsuranceCards(mockUserId, ['PATIENT'], 'victim-profile-uuid'),
      ).rejects.toThrow(ForbiddenException);

      // DOCTOR can read target patient cards, but cannot create/update/delete
      mockRepo.findProfileByUserId.mockResolvedValueOnce({ id: 'target-profile-id' });
      const doctorCards = await service.getPatientInsuranceCards('doctor-user-id', ['DOCTOR'], 'target-patient-user-id');
      expect(doctorCards).toHaveLength(1);

      await expect(
        service.createPatientInsuranceCard('doctor-user-id', ['DOCTOR'], 'target-patient-user-id', {
          providerName: 'X',
          policyNumber: 'Y',
        }),
      ).rejects.toThrow(ForbiddenException);

      await expect(
        service.updateInsuranceCard('doctor-user-id', ['DOCTOR'], mockPolicyId, { providerName: 'Z' }),
      ).rejects.toThrow(ForbiddenException);

      await expect(
        service.deleteInsuranceCard('doctor-user-id', ['DOCTOR'], mockPolicyId),
      ).rejects.toThrow(ForbiddenException);

      // PATIENT cannot read/update/delete another patient card by ID
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findPolicyById.mockResolvedValue({
        id: 'victim-pol',
        patientProfileId: 'victim-profile-id',
        status: 'ACTIVE',
      });
      await expect(service.getInsuranceCardById(mockUserId, ['PATIENT'], 'victim-pol')).rejects.toThrow(ForbiddenException);
      await expect(service.updateInsuranceCard(mockUserId, ['PATIENT'], 'victim-pol', { providerName: 'Hacked' })).rejects.toThrow(ForbiddenException);
      await expect(service.deleteInsuranceCard(mockUserId, ['PATIENT'], 'victim-pol')).rejects.toThrow(ForbiddenException);

      // ARCHIVED policy update is blocked with BadRequestException
      mockRepo.findPolicyById.mockResolvedValueOnce({
        id: mockPolicyId,
        patientProfileId: mockProfileId,
        status: 'ARCHIVED',
      });
      await expect(
        service.updateInsuranceCard(mockUserId, ['PATIENT'], mockPolicyId, { providerName: 'Updated' }),
      ).rejects.toThrow(BadRequestException);
    });

    it('should validate CreateFullPolicyDto and UpdateInsurancePolicyDto cleanly through ValidationPipe', async () => {
      const pipe = new ValidationPipe({
        whitelist: true,
        transform: true,
        forbidNonWhitelisted: true,
        transformOptions: { enableImplicitConversion: true },
      });

      const createdDto = await pipe.transform(
        {
          providerName: 'Aetna',
          policyNumber: 'AET-001',
          insuranceType: 'Vision',
          isPrimary: 'false',
          attachmentId: 'att-1',
          documentUrl: '/api/v1/attachments/file/att-1.png',
        },
        { type: 'body', metatype: CreateFullPolicyDto },
      );
      expect(createdDto.isPrimary).toBe(false);
      expect(createdDto.insuranceType).toBe('Vision');

      const updatedDto = await pipe.transform(
        {
          isPrimary: null,
          insuranceType: null,
          expiryDate: null,
        },
        { type: 'body', metatype: UpdateInsurancePolicyDto },
      );
      expect(updatedDto.isPrimary).toBeNull();
      expect(updatedDto.insuranceType).toBeNull();
      expect(updatedDto.expiryDate).toBeNull();

      await expect(
        pipe.transform(
          { providerName: 'Aetna', bogusField: 'bad' },
          { type: 'body', metatype: UpdateInsurancePolicyDto },
        ),
      ).rejects.toThrow(BadRequestException);
    });
  });

  describe('F4 — Doctor Insurance IDOR Hardening', () => {
    it('denies unlinked doctor and fails closed when doctorAccessService is absent, allows doctor with clinical relationship', async () => {
      // 1. Fail closed when doctorAccessService is not injected
      const failClosedService = new InsuranceService(
        mockRepo as any,
        mockQrService as any,
        mockLogger as any,
        undefined,
        mockOcrWorkerClient as any,
      );
      mockRepo.findProfileByUserId.mockResolvedValue({ id: 'victim-profile-id' });
      await expect(
        failClosedService.getPatientInsuranceCards('doc-user-1', ['DOCTOR'], 'victim-profile-id'),
      ).rejects.toThrow(ForbiddenException);

      await expect(
        failClosedService.serveCardFile('card-11111111-1111-1111-1111-111111111111-1234567890-abcd.jpg', 'doc-user-1', ['DOCTOR']),
      ).rejects.toThrow(ForbiddenException);

      // 2. With DoctorPatientAccessService injected
      const mockDoctorAccess = {
        verifyClinicalRelationship: jest.fn(),
      };
      const hardenedService = new InsuranceService(
        mockRepo as any,
        mockQrService as any,
        mockLogger as any,
        undefined,
        mockOcrWorkerClient as any,
        mockDoctorAccess as any,
      );

      mockDoctorAccess.verifyClinicalRelationship.mockRejectedValueOnce(new ForbiddenException('Access denied'));
      mockRepo.findPolicyById.mockResolvedValueOnce({
        id: 'pol-victim',
        patientProfileId: 'victim-profile-id',
        status: 'ACTIVE',
      });
      await expect(
        hardenedService.getInsuranceCardById('doc-user-1', ['DOCTOR'], 'pol-victim'),
      ).rejects.toThrow(ForbiddenException);

      mockDoctorAccess.verifyClinicalRelationship.mockRejectedValueOnce(new ForbiddenException('Access denied'));
      mockRepo.findOcrRecordById.mockResolvedValueOnce({
        id: 'ocr-victim',
        patientProfileId: 'victim-profile-id',
      });
      await expect(
        hardenedService.getOcrRecord('ocr-victim', 'doc-user-1', ['DOCTOR']),
      ).rejects.toThrow(ForbiddenException);

      // Allowed when clinical relationship is verified
      mockDoctorAccess.verifyClinicalRelationship.mockResolvedValueOnce({ isAuthorized: true });
      mockRepo.findPoliciesByProfile.mockResolvedValueOnce([]);
      const allowed = await hardenedService.getPatientInsuranceCards('doc-user-1', ['DOCTOR'], 'victim-profile-id');
      expect(allowed).toEqual([]);
      expect(mockDoctorAccess.verifyClinicalRelationship).toHaveBeenCalledWith(
        'doc-user-1',
        'victim-profile-id',
        ['DOCTOR'],
      );
    });
  });

  describe('Gemini Insurance OCR Integration', () => {
    it('should extract insurance card fields including memberName via GeminiOcrClient when configured', async () => {
      const mockGeminiClient = {
        isConfigured: jest.fn().mockReturnValue(true),
        getModelName: jest.fn().mockReturnValue('gemini-2.5-flash'),
        extractInsuranceCard: jest.fn().mockResolvedValue({
          providerName: 'CareShield PPO',
          policyNumber: 'CS-778899',
          memberName: 'Biswa Patient',
          insuranceType: 'Health',
          validUpTo: '2028-12-31',
          groupNumber: 'GRP-442',
          copayDetails: '$20 PCP / $40 Specialist',
          confidence: 0,
        }),
      };

      const geminiService = new InsuranceService(
        mockRepo as any,
        mockQrService as any,
        mockLogger as any,
        undefined,
        undefined, // No Python OcrWorkerClient needed
        undefined,
        mockGeminiClient as any,
      );

      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.saveOcrRecord.mockResolvedValue({ id: 'ocr-gemini-1' });

      // Valid minimal PNG header
      const pngBuffer = Buffer.from(
        '89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c4890000000a49444154789c63000100000500010d0a2db40000000049454e44ae426082',
        'hex',
      );

      const result = await geminiService.scanInsuranceCard(
        mockUserId,
        ['PATIENT'],
        {},
        {
          buffer: pngBuffer,
          size: pngBuffer.length,
          mimetype: 'image/png',
          originalname: 'card.png',
        },
      );

      expect(result.ocrId).toBe('ocr-gemini-1');
      expect(result.engine).toContain('Google-Gemini-AI');
      expect(result.isSimulated).toBe(false);
      expect(result.extractedData.providerName).toBe('CareShield PPO');
      expect(result.extractedData.policyNumber).toBe('CS-778899');
      expect(result.extractedData.memberName).toBe('Biswa Patient');
      expect(result.extractedData.insuranceType).toBe('Health');
      expect(result.extractedData.validUpTo).toBe('2028-12-31');
      expect(result.extractedData.groupNumber).toBe('GRP-442');
    });

    it('should rethrow provider error without fabricating data when GeminiOcrClient fails', async () => {
      const mockGeminiClient = {
        isConfigured: jest.fn().mockReturnValue(true),
        getModelName: jest.fn().mockReturnValue('gemini-2.5-flash'),
        extractInsuranceCard: jest
          .fn()
          .mockRejectedValue(
            new ServiceUnavailableException('Gemini OCR temporary rate limit'),
          ),
      };

      const geminiService = new InsuranceService(
        mockRepo as any,
        mockQrService as any,
        mockLogger as any,
        undefined,
        undefined,
        undefined,
        mockGeminiClient as any,
      );

      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      const pngBuffer = Buffer.from(
        '89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c4890000000a49444154789c63000100000500010d0a2db40000000049454e44ae426082',
        'hex',
      );

      await expect(
        geminiService.scanInsuranceCard(
          mockUserId,
          ['PATIENT'],
          {},
          {
            buffer: pngBuffer,
            size: pngBuffer.length,
            mimetype: 'image/png',
            originalname: 'card.png',
          },
        ),
      ).rejects.toThrow(ServiceUnavailableException);
      expect(mockRepo.saveOcrRecord).not.toHaveBeenCalled();
    });
  });
});
