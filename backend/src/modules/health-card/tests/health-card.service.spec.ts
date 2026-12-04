import { Test, TestingModule } from '@nestjs/testing';
import { HealthCardService } from '../application/use-cases/health-card.service';
import {
  NotFoundException,
  BadRequestException,
  ForbiddenException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { Logger } from 'nestjs-pino';
import { GoogleWalletService } from '@modules/wallet/google-wallet.service';

const mockProfileId = 'profile-uuid-1';
const mockUserId = 'user-uuid-1';
const mockCardId = 'card-uuid-1';

const mockRepo = {
  findProfileByUserId: jest.fn(),
  createCard: jest.fn(),
  findCardById: jest.fn(),
  findCardByProfileId: jest.fn(),
  findCardByNumber: jest.fn(),
  updateCard: jest.fn(),
  searchCards: jest.fn(),
  createQr: jest.fn(),
  findQrByCardId: jest.fn(),
  updateQrPayload: jest.fn(),
  createHistory: jest.fn(),
  findHistoryByCardId: jest.fn(),
  createAuditLog: jest.fn(),
  recordQrScanLog: jest.fn(),
};

const mockLogger = {
  log: jest.fn(),
  error: jest.fn(),
  warn: jest.fn(),
};

import { QrService } from '@modules/qr/application/use-cases/qr.service';

const mockQrService = {
  generateQr: jest.fn(),
  verifyQrPayload: jest.fn(),
  rotateQr: jest.fn(),
  revokeQr: jest.fn(),
};

const mockGoogleWalletService = {
  createSaveLink: jest.fn(),
};

describe('HealthCardService', () => {
  let service: HealthCardService;

  beforeEach(async () => {
    jest.clearAllMocks();
    const module: TestingModule = await Test.createTestingModule({
      providers: [
        HealthCardService,
        { provide: 'IHealthCardRepository', useValue: mockRepo },
        { provide: QrService, useValue: mockQrService },
        { provide: Logger, useValue: mockLogger },
        { provide: GoogleWalletService, useValue: mockGoogleWalletService },
      ],
    }).compile();
    service = module.get<HealthCardService>(HealthCardService);
  });


  describe('issueCard', () => {
    it('should throw if patient profile is not found', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue(null);
      await expect(service.issueCard(mockUserId, {})).rejects.toThrow(NotFoundException);
    });

    it('should throw if patient already has an active card', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findCardByProfileId.mockResolvedValue({
        id: mockCardId,
        status: 'ACTIVE',
        cardNumber: 'HV360-1234-5678-9012',
      });

      await expect(service.issueCard(mockUserId, {})).rejects.toThrow(BadRequestException);
    });

    it('should issue new card and create QR record', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findCardByProfileId.mockResolvedValue(null);
      const mockCard = {
        id: mockCardId,
        patientProfileId: mockProfileId,
        cardNumber: 'HV360-9999-8888-7777',
        status: 'ISSUED',
        version: 1,
        emergencyFlag: false,
        issuedAt: new Date(),
        expiresAt: new Date(),
        isDeleted: false,
        createdAt: new Date(),
        updatedAt: new Date(),
      };
      mockRepo.createCard.mockResolvedValue(mockCard);
      mockRepo.createQr.mockResolvedValue({});
      mockRepo.createAuditLog.mockResolvedValue({});

      const result = await service.issueCard(mockUserId, {});
      expect(result.id).toBe(mockCardId);
      expect(result.status).toBe('ISSUED');
      expect(mockRepo.createQr).toHaveBeenCalled();
    });
  });

  describe('status transitions (suspend / block / replace / renew)', () => {
    it('should suspend an active card', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findCardById.mockResolvedValue({
        id: mockCardId,
        patientProfileId: mockProfileId,
        status: 'ACTIVE',
        version: 1,
        emergencyFlag: false,
        issuedAt: new Date(),
        expiresAt: new Date(),
        isDeleted: false,
        createdAt: new Date(),
        updatedAt: new Date(),
      });

      mockRepo.updateCard.mockResolvedValue({
        id: mockCardId,
        patientProfileId: mockProfileId,
        cardNumber: 'HV360-1234',
        status: 'SUSPENDED',
        version: 1,
        emergencyFlag: false,
        issuedAt: new Date(),
        expiresAt: new Date(),
        isDeleted: false,
        createdAt: new Date(),
        updatedAt: new Date(),
      });

      const result = await service.suspendCard(mockUserId, mockCardId, { reason: 'Lost temporarily' });
      expect(result.status).toBe('SUSPENDED');
      expect(mockRepo.createHistory).toHaveBeenCalledWith(mockCardId, expect.objectContaining({
        action: 'SUSPENDED',
        newStatus: 'SUSPENDED',
      }));
    });

    it('should replace a card and bump version', async () => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findCardById.mockResolvedValue({
        id: mockCardId,
        patientProfileId: mockProfileId,
        cardNumber: 'HV360-OLD-CARD',
        status: 'ACTIVE',
        version: 1,
        emergencyFlag: false,
        issuedAt: new Date(),
        expiresAt: new Date(),
        isDeleted: false,
        createdAt: new Date(),
        updatedAt: new Date(),
      });

      mockRepo.updateCard.mockResolvedValue({
        id: mockCardId,
        patientProfileId: mockProfileId,
        cardNumber: 'HV360-NEW-CARD',
        status: 'ACTIVE',
        version: 2,
        emergencyFlag: false,
        issuedAt: new Date(),
        expiresAt: new Date(),
        isDeleted: false,
        createdAt: new Date(),
        updatedAt: new Date(),
      });
      mockRepo.createQr.mockResolvedValue({});

      const result = await service.replaceCard(mockUserId, mockCardId, { reason: 'Damaged card' });
      expect(result.version).toBe(2);
      expect(mockRepo.createHistory).toHaveBeenCalledWith(mockCardId, expect.objectContaining({
        action: 'REPLACED',
        newStatus: 'ACTIVE',
      }));
    });
  });

  describe('verifyQr', () => {
    it('should return isValid = false with status INVALID (never EXPIRED) for non-existing card', async () => {
      mockRepo.findCardByNumber.mockResolvedValue(null);
      const result = await service.verifyQr({ qrPayload: 'INVALID' }, 'verifier-1');
      expect(result.isValid).toBe(false);
      expect(result.status).toBe('INVALID');
      expect(mockRepo.recordQrScanLog).not.toHaveBeenCalled();
    });

    it('should return card.status and record accurate card.status in scan log for inactive card', async () => {
      mockRepo.findCardByNumber.mockResolvedValue({
        id: mockCardId,
        cardNumber: 'HV360-BLOCKED-CARD',
        status: 'BLOCKED',
        expiresAt: new Date(Date.now() + 1000000),
      });
      mockRepo.recordQrScanLog.mockResolvedValue({});

      const result = await service.verifyQr({ qrPayload: 'HV360-BLOCKED-CARD' }, 'verifier-1');
      expect(result.isValid).toBe(false);
      expect(result.status).toBe('BLOCKED');
      expect(mockRepo.recordQrScanLog).toHaveBeenCalledWith(mockCardId, 'verifier-1', 'BLOCKED');
    });

    it('should return isValid = true for active valid card without fabricating missing DOB', async () => {
      const mockCard = {
        id: mockCardId,
        cardNumber: 'HV360-VALID-CARD',
        status: 'ACTIVE',
        expiresAt: new Date(Date.now() + 1000000),
        patientProfile: {
          patientNumber: 'PT-100',
          firstName: 'John',
          lastName: 'Doe',
          dateOfBirth: null,
          bloodGroup: 'O+',
        },
      };
      mockRepo.findCardByNumber.mockResolvedValue(mockCard);
      mockRepo.recordQrScanLog.mockResolvedValue({});

      const result = await service.verifyQr({ qrPayload: 'HV360-VALID-CARD' }, 'verifier-1');
      expect(result.isValid).toBe(true);
      expect(result.status).toBe('VERIFIED');
      expect(result.patientDetails?.firstName).toBe('John');
      expect(result.patientDetails?.dateOfBirth).toBe('Not provided');
    });
  });

  describe('Wallet Passes & Monthly Reminders (PRD Compliant)', () => {
    const mockActiveCard = {
      id: mockCardId,
      patientProfileId: mockProfileId,
      cardNumber: 'HV360-WALLET-PASS',
      status: 'ACTIVE',
      version: 1,
      emergencyFlag: false,
      issuedAt: new Date(),
      expiresAt: new Date(Date.now() + 365 * 24 * 60 * 60 * 1000),
      isDeleted: false,
      createdAt: new Date(),
      updatedAt: new Date(),
      qrPayload: 'qr-sample-payload',
    };

    beforeEach(() => {
      mockRepo.findProfileByUserId.mockResolvedValue({ id: mockProfileId });
      mockRepo.findCardByProfileId.mockResolvedValue(mockActiveCard);
      mockRepo.findCardById.mockResolvedValue(mockActiveCard);
    });

    it('should generate an Apple Wallet PKPass payload with base64 data and mimeType', async () => {
      const applePass = await service.getAppleWalletPass(mockUserId);
      expect(applePass.passType).toBe('PKPass');
      expect(applePass.platform).toBe('APPLE_WALLET');
      expect(applePass.mimeType).toBe('application/vnd.apple.pkpass');
      expect(applePass.passPayload).toBeDefined();
      const decoded = JSON.parse(Buffer.from(applePass.passPayload, 'base64').toString('utf8'));
      expect(decoded.passTypeIdentifier).toBe('pass.com.careid.healthcard');
      expect(decoded.description).toBe('CareID Digital Health Card');
    });

    it('should delegate Google Wallet pass generation to GoogleWalletService with real signed saveUrl', async () => {
      mockGoogleWalletService.createSaveLink.mockResolvedValue({
        success: true,
        walletProvider: 'GOOGLE',
        environment: 'TEST',
        saveUrl: 'https://pay.google.com/gp/v/save/eyJhbGciOiJSUzI1NiJ9.signed.sig',
        passObjectId: '3388000000023253229.careid_self_profile-uuid-1',
        classId: '3388000000023253229.careid_health_id_test_v1',
        objectId: '3388000000023253229.careid_self_profile-uuid-1',
        issuerId: '3388000000023253229',
        subjectType: 'SELF',
        walletApiVerified: true,
      });

      const googlePass = await service.getGoogleWalletPass(mockUserId, mockCardId);
      expect(mockGoogleWalletService.createSaveLink).toHaveBeenCalledWith(mockUserId, {
        recipientType: 'SELF',
      });
      expect(googlePass.passType).toBe('GOOGLE_WALLET');
      expect(googlePass.platform).toBe('GOOGLE_WALLET');
      expect(googlePass.cardId).toBe(mockCardId);
      expect(googlePass.saveUrl).toBe('https://pay.google.com/gp/v/save/eyJhbGciOiJSUzI1NiJ9.signed.sig');
      expect(googlePass.classId).toBe('3388000000023253229.careid_health_id_test_v1');
    });

    it('should reject blocked or archived health card from Google Wallet pass generation', async () => {
      mockRepo.findCardById.mockResolvedValue({
        ...mockActiveCard,
        status: 'BLOCKED',
      });
      await expect(service.getGoogleWalletPass(mockUserId, mockCardId)).rejects.toThrow(
        BadRequestException,
      );
      expect(mockGoogleWalletService.createSaveLink).not.toHaveBeenCalled();
    });

    it('should throw ServiceUnavailableException when GoogleWalletService is unconfigured', async () => {
      const unconfiguredService = new HealthCardService(
        mockRepo as any,
        mockQrService as any,
        mockLogger as any,
        undefined,
      );
      await expect(unconfiguredService.getGoogleWalletPass(mockUserId, mockCardId)).rejects.toThrow(
        ServiceUnavailableException,
      );
    });

    it('should trigger a monthly health card review reminder and write to audit log', async () => {
      mockRepo.createAuditLog.mockResolvedValue({});
      const reminder = await service.triggerMonthlyReminder(mockUserId);
      expect(reminder.success).toBe(true);
      expect(reminder.reminderType).toBe('MONTHLY_HEALTH_REVIEW');
      expect(reminder.deepLink).toBe('careid://patient/health-profile');
      expect(mockRepo.createAuditLog).toHaveBeenCalledWith(expect.objectContaining({
        healthCardId: mockCardId,
        action: 'MONTHLY_REVIEW_REMINDER_SENT',
      }));
    });
  });
});
