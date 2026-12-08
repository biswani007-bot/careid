import { Test, TestingModule } from '@nestjs/testing';
import { NotFoundException, ForbiddenException, BadRequestException, ConflictException } from '@nestjs/common';
import { DatabaseService } from '@database/database.service';
import { FinancingService } from '../application/use-cases/financing.service';
import { IFinancingRepository } from '../domain/repositories/financing.repository.interface';
import { FinancingApplication, FinancingOption } from '../domain/entities/financing.entity';

describe('FinancingService', () => {
  let service: FinancingService;
  let mockRepo: jest.Mocked<IFinancingRepository>;
  let mockDb: any;

  const mockOption: FinancingOption = {
    id: 'opt-zerocost-care',
    partnerName: 'CareCredit Health',
    name: 'Zero-Cost Medical EMI',
    description: 'Interest-free medical financing',
    minAmount: 5000,
    maxAmount: 200000,
    tenureMonths: [3, 6, 9, 12],
    interestRate: 0,
    processingFee: 0,
    features: ['Zero Interest'],
  };

  const mockApplication: FinancingApplication = {
    id: 'fin-1',
    applicationNumber: 'FIN-2026-00001',
    userId: 'user-1',
    userEmail: 'user1@example.com',
    userName: 'John Doe',
    optionId: 'opt-zerocost-care',
    partnerName: 'CareCredit Health',
    treatmentName: 'Dental Crown',
    requestedAmount: 30000,
    tenureMonths: 6,
    monthlyEstimatedEmi: 5000,
    status: 'PENDING',
    adminNotes: null,
    createdAt: new Date(),
    updatedAt: new Date(),
  };

  beforeEach(async () => {
    mockRepo = {
      getAvailableOptions: jest.fn().mockResolvedValue([mockOption]),
      getOptionById: jest.fn().mockImplementation(async (id) => (id === mockOption.id ? mockOption : null)),
      createApplication: jest.fn().mockResolvedValue(mockApplication),
      findApplications: jest.fn().mockResolvedValue({
        data: [mockApplication],
        total: 1,
        page: 1,
        limit: 20,
      }),
      findApplicationById: jest.fn().mockResolvedValue(mockApplication),
      updateApplicationStatus: jest.fn().mockImplementation(async (id, status, notes) => ({
        ...mockApplication,
        status,
        adminNotes: notes || null,
      })),
    };

    mockDb = {
      treatmentOffer: {
        findUnique: jest.fn(),
      },
      patientProfile: {
        findUnique: jest.fn(),
      },
      financingApplication: {
        findFirst: jest.fn(),
      },
    };

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        FinancingService,
        {
          provide: 'IFinancingRepository',
          useValue: mockRepo,
        },
        {
          provide: DatabaseService,
          useValue: mockDb,
        },
      ],
    }).compile();

    service = module.get<FinancingService>(FinancingService);
  });

  it('should list financing options', async () => {
    const list = await service.getOptions();
    expect(list.length).toBe(1);
    expect(list[0].id).toBe('opt-zerocost-care');
  });

  it('should calculate zero-interest EMI correctly when applying', async () => {
    const res = await service.apply('user-1', 'user1@example.com', 'John Doe', {
      optionId: 'opt-zerocost-care',
      requestedAmount: 30000,
      tenureMonths: 6,
      treatmentName: 'Dental Crown',
    });

    expect(res).toBeDefined();
    expect(res.id).toBe('fin-1');
    expect(mockRepo.createApplication).toHaveBeenCalledWith(
      expect.objectContaining({
        requestedAmount: 30000,
        tenureMonths: 6,
        monthlyEstimatedEmi: 5000,
      }),
    );
  });

  it('should reject application if requested amount exceeds option limits', async () => {
    await expect(
      service.apply('user-1', 'user1@example.com', 'John Doe', {
        optionId: 'opt-zerocost-care',
        requestedAmount: 500000, // max is 200000
        tenureMonths: 6,
      }),
    ).rejects.toThrow(BadRequestException);
  });

  it('should reject application if tenure is invalid for option', async () => {
    await expect(
      service.apply('user-1', 'user1@example.com', 'John Doe', {
        optionId: 'opt-zerocost-care',
        requestedAmount: 20000,
        tenureMonths: 24, // valid: 3, 6, 9, 12
      }),
    ).rejects.toThrow(BadRequestException);
  });

  it('should list applications for user scoped', async () => {
    const res = await service.getApplications('user-1', ['PATIENT'], {});
    expect(res.data.length).toBe(1);
    expect(mockRepo.findApplications).toHaveBeenCalledWith(expect.objectContaining({ userId: 'user-1' }));
  });

  it('should list all applications for admin', async () => {
    const res = await service.getApplications('admin-1', ['ADMIN'], {});
    expect(res.data.length).toBe(1);
    expect(mockRepo.findApplications).toHaveBeenCalledWith(expect.objectContaining({ userId: undefined }));
  });

  it('should get application by ID for owner', async () => {
    const res = await service.getApplicationById('fin-1', 'user-1', ['PATIENT']);
    expect(res.id).toBe('fin-1');
  });

  it('should throw ForbiddenException if another user accesses application', async () => {
    await expect(service.getApplicationById('fin-1', 'user-other', ['PATIENT'])).rejects.toThrow(ForbiddenException);
  });

  it('should update status when admin', async () => {
    const res = await service.updateStatus('fin-1', ['ADMIN'], {
      status: 'APPROVED',
      notes: 'Credit verified',
    });
    expect(res.status).toBe('APPROVED');
  });

  it('should reject status update if non-admin attempts it', async () => {
    await expect(
      service.updateStatus('fin-1', ['PATIENT'], { status: 'APPROVED' }),
    ).rejects.toThrow(ForbiddenException);
  });

  it('should reject status update with invalid status string', async () => {
    await expect(
      service.updateStatus('fin-1', ['ADMIN'], { status: 'INVALID_STATUS' }),
    ).rejects.toThrow(BadRequestException);
  });

  it('should reject transition from a terminal status like DISBURSED', async () => {
    mockRepo.findApplicationById.mockResolvedValueOnce({
      ...mockApplication,
      status: 'DISBURSED',
    });
    await expect(
      service.updateStatus('fin-1', ['ADMIN'], { status: 'PENDING' }),
    ).rejects.toThrow('Cannot change status of an application in terminal');
  });

  it('should pass reviewer userId and primary role to repository updateApplicationStatus', async () => {
    await service.updateStatus(
      'fin-1',
      ['STAFF'],
      { status: 'UNDER_REVIEW', notes: 'Checking documents' },
      'staff-user-42',
    );
    expect(mockRepo.updateApplicationStatus).toHaveBeenCalledWith(
      'fin-1',
      'UNDER_REVIEW',
      'Checking documents',
      'staff-user-42',
      'STAFF',
    );
  });

  describe('apply with treatmentOfferId', () => {
    const offerId = '11111111-1111-4111-8111-111111111111';
    const finOfferId = '22222222-2222-4222-8222-222222222222';

    const validOffer = {
      id: offerId,
      offerNumber: 'TO-2026-0091',
      patientProfileId: 'pat-1',
      facilityId: 'fac-99',
      status: 'RATIFIED_ACCEPTED',
      financingEligible: true,
      netPayable: 910,
      procedures: [{ procedureName: 'Diagnostic MRI' }],
    };

    it('should throw NotFoundException when treatmentOfferId does not exist', async () => {
      mockDb.treatmentOffer.findUnique.mockResolvedValueOnce(null);

      await expect(
        service.apply('user-1', 'user1@example.com', 'John Doe', {
          optionId: 'opt-zerocost-care',
          treatmentOfferId: offerId,
          requestedAmount: 910,
          tenureMonths: 6,
        }),
      ).rejects.toThrow(NotFoundException);
    });

    it('should enforce ownership on treatmentOfferId', async () => {
      mockDb.treatmentOffer.findUnique.mockResolvedValueOnce(validOffer);
      mockDb.patientProfile.findUnique.mockResolvedValueOnce({ id: 'pat-other' });

      await expect(
        service.apply('user-1', 'user1@example.com', 'John Doe', {
          optionId: 'opt-zerocost-care',
          treatmentOfferId: offerId,
          requestedAmount: 910,
          tenureMonths: 6,
        }),
      ).rejects.toThrow(ForbiddenException);
    });

    it('should reject treatment offer that is not RATIFIED_ACCEPTED or ACCEPTED', async () => {
      mockDb.treatmentOffer.findUnique.mockResolvedValueOnce({
        ...validOffer,
        status: 'DISPATCHED',
      });
      mockDb.patientProfile.findUnique.mockResolvedValueOnce({ id: 'pat-1' });

      await expect(
        service.apply('user-1', 'user1@example.com', 'John Doe', {
          optionId: 'opt-zerocost-care',
          treatmentOfferId: offerId,
          requestedAmount: 910,
          tenureMonths: 6,
        }),
      ).rejects.toThrow(BadRequestException);
    });

    it('should reject treatment offer that is not financingEligible', async () => {
      mockDb.treatmentOffer.findUnique.mockResolvedValueOnce({
        ...validOffer,
        financingEligible: false,
      });
      mockDb.patientProfile.findUnique.mockResolvedValueOnce({ id: 'pat-1' });

      await expect(
        service.apply('user-1', 'user1@example.com', 'John Doe', {
          optionId: 'opt-zerocost-care',
          treatmentOfferId: offerId,
          requestedAmount: 910,
          tenureMonths: 6,
        }),
      ).rejects.toThrow(BadRequestException);
    });

    it('should throw ConflictException when an active or approved application already exists for treatmentOfferId', async () => {
      mockDb.treatmentOffer.findUnique.mockResolvedValueOnce(validOffer);
      mockDb.patientProfile.findUnique.mockResolvedValueOnce({ id: 'pat-1' });
      mockDb.financingApplication.findFirst.mockResolvedValueOnce({ id: 'existing-app', status: 'PENDING' });

      await expect(
        service.apply('user-1', 'user1@example.com', 'John Doe', {
          optionId: 'opt-zerocost-care',
          treatmentOfferId: offerId,
          requestedAmount: 910,
          tenureMonths: 6,
        }),
      ).rejects.toThrow(ConflictException);
    });

    it('should allow accepted treatment offer under option minAmount (e.g. $910) and default facilityId & treatmentName', async () => {
      mockDb.treatmentOffer.findUnique.mockResolvedValueOnce(validOffer);
      mockDb.patientProfile.findUnique.mockResolvedValueOnce({ id: 'pat-1' });
      mockDb.financingApplication.findFirst.mockResolvedValueOnce(null);

      await service.apply('user-1', 'user1@example.com', 'John Doe', {
        optionId: 'opt-zerocost-care',
        treatmentOfferId: offerId,
        financingOfferId: finOfferId,
        requestedAmount: 910,
        tenureMonths: 6,
      });

      expect(mockRepo.createApplication).toHaveBeenCalledWith(
        expect.objectContaining({
          treatmentOfferId: offerId,
          financingOfferId: finOfferId,
          facilityId: 'fac-99',
          treatmentName: 'Diagnostic MRI',
          requestedAmount: 910,
        }),
      );
    });
  });
});

