import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
} from '@nestjs/common';
import { CashDiscountService } from '../application/use-cases/cash-discount.service';
import { CashDiscountPaymentPreferenceDto } from '../presentation/dto/cash-discount.dto';

describe('CashDiscountService', () => {
  const facilityId = 'fac-1';
  const procedureId = 'proc-1';
  const doctorId = 'doc-1';
  const doctorUserId = 'doc-user-1';
  const patientId = 'pat-1';
  const patientUserId = 'pat-user-1';
  const pkgId = 'pkg-1';

  let prisma: any;
  let facilityService: any;
  let notificationService: any;
  let service: CashDiscountService;

  beforeEach(() => {
    prisma = {
      patientProfile: {
        findFirst: jest.fn().mockResolvedValue({
          id: patientId,
          userId: patientUserId,
          fullName: 'Synthetic Patient',
        }),
      },
      doctorProfile: {
        findFirst: jest.fn().mockResolvedValue({
          id: doctorId,
          userId: doctorUserId,
          fullName: 'Dr. Sarah Jenkins',
        }),
      },
      facility: {
        findFirst: jest.fn().mockResolvedValue({
          id: facilityId,
          name: 'Metro General Hospital',
          verificationStatus: 'VERIFIED',
          billingCurrency: 'USD',
          isDeleted: false,
        }),
        findMany: jest.fn().mockResolvedValue([]),
      },
      facilityProcedurePrice: {
        findFirst: jest.fn().mockResolvedValue({
          facilityId,
          procedureId,
          price: 1000,
          currency: 'USD',
          isActive: true,
          procedure: {
            id: procedureId,
            code: 'PROC-1',
            name: 'Cardiac Echo',
            category: 'Cardiology',
            status: 'ACTIVE',
          },
        }),
        findMany: jest.fn().mockResolvedValue([]),
      },
      doctorFacility: {
        findFirst: jest.fn().mockResolvedValue({
          facilityId,
          doctorId,
          isActive: true,
          doctor: {
            id: doctorId,
            userId: doctorUserId,
            fullName: 'Dr. Sarah Jenkins',
            verificationStatus: 'VERIFIED',
            isDeleted: false,
          },
        }),
        findMany: jest.fn().mockResolvedValue([]),
      },
      financingPackage: {
        findFirst: jest.fn().mockResolvedValue({
          id: pkgId,
          code: 'CARE-12',
          name: 'CarePlan 12',
          provider: 'CareFinance',
          apr: 9.5,
          tenureMonths: [6, 12],
          processingFee: 25,
          minDownPaymentPercent: 10,
          facilityId: null,
          isActive: true,
        }),
        findMany: jest.fn().mockResolvedValue([]),
      },
      cashDiscountRequest: {
        findUnique: jest.fn().mockResolvedValue(null),
        findFirst: jest.fn().mockResolvedValue(null),
        findMany: jest.fn().mockResolvedValue([]),
        create: jest.fn().mockImplementation(async ({ data }) => ({
          id: 'cdr-1',
          ...data,
          createdAt: new Date(),
          updatedAt: new Date(),
        })),
        update: jest.fn().mockImplementation(async ({ data }) => ({
          id: 'cdr-1',
          requestNumber: 'CDR-20261208-TEST1',
          patientProfileId: patientId,
          requestedByUserId: patientUserId,
          facilityId,
          procedureId,
          doctorProfileId: doctorId,
          paymentPreference: 'FULL_PAYMENT',
          referencePrice: 1000,
          currency: 'USD',
          ...data,
          createdAt: new Date(),
          updatedAt: new Date(),
        })),
      },
      $transaction: jest.fn(async (cb) => cb(prisma)),
    };

    facilityService = {
      getPricingRules: jest.fn().mockResolvedValue({
        standardDoctorDiscountThresholdPercent: 15,
        supervisorApprovalRequiredThresholdPercent: 15,
        maxDiscountCeilingPercent: 30,
        allowDoctorDiscretion: true,
      }),
    };

    notificationService = {
      createNotification: jest.fn().mockResolvedValue({ id: 'notif-1' }),
    };

    service = new CashDiscountService(
      prisma,
      facilityService,
      notificationService,
    );
  });

  it('creates a FULL_PAYMENT request and notifies the selected doctor without PHI', async () => {
    const res = await service.createRequest(patientUserId, {
      facilityId,
      procedureId,
      doctorProfileId: doctorId,
      paymentPreference: CashDiscountPaymentPreferenceDto.FULL_PAYMENT,
    });

    expect(res.status).toBe('PENDING_DOCTOR_REVIEW');
    expect(res.referencePrice).toBe(1000);
    expect(notificationService.createNotification).toHaveBeenCalledWith(
      patientUserId,
      expect.objectContaining({
        recipientUserId: doctorUserId,
        title: 'New Cash Discount Request',
        metadata: expect.objectContaining({
          cashDiscountRequestId: 'cdr-1',
          nonPhiPushTitle: 'New Cash Discount Request',
        }),
      }),
    );
  });

  it('rejects duplicate active submissions for the same facility, procedure, and doctor', async () => {
    prisma.cashDiscountRequest.findFirst.mockResolvedValue({
      id: 'cdr-existing',
      requestNumber: 'CDR-20261208-EXIST',
    });

    await expect(
      service.createRequest(patientUserId, {
        facilityId,
        procedureId,
        doctorProfileId: doctorId,
        paymentPreference: CashDiscountPaymentPreferenceDto.FULL_PAYMENT,
      }),
    ).rejects.toThrow(ConflictException);
  });

  it('rejects doctor belonging to an unrelated facility', async () => {
    prisma.doctorFacility.findFirst.mockResolvedValue(null);

    await expect(
      service.createRequest(patientUserId, {
        facilityId,
        procedureId,
        doctorProfileId: 'other-doc',
        paymentPreference: CashDiscountPaymentPreferenceDto.FULL_PAYMENT,
      }),
    ).rejects.toThrow(BadRequestException);
  });

  it('rejects procedure unavailable at selected facility', async () => {
    prisma.facilityProcedurePrice.findFirst.mockResolvedValue(null);

    await expect(
      service.createRequest(patientUserId, {
        facilityId,
        procedureId: 'unavailable-proc',
        doctorProfileId: doctorId,
        paymentPreference: CashDiscountPaymentPreferenceDto.FULL_PAYMENT,
      }),
    ).rejects.toThrow(BadRequestException);
  });

  it('approves within policy threshold using decimal-safe arithmetic and notifies patient', async () => {
    prisma.cashDiscountRequest.findUnique.mockResolvedValue({
      id: 'cdr-1',
      requestNumber: 'CDR-20261208-TEST1',
      patientProfileId: patientId,
      requestedByUserId: patientUserId,
      facilityId,
      procedureId,
      doctorProfileId: doctorId,
      referencePrice: 999.99,
      currency: 'USD',
      status: 'PENDING_DOCTOR_REVIEW',
      auditTrail: [],
    });

    const res = await service.doctorApprove(doctorUserId, 'cdr-1', {
      approvedDiscountPercent: 10,
      doctorNotes: 'Approved 10% courtesy discount',
    });

    expect(res.status).toBe('APPROVED');
    expect(res.approvedDiscountAmount).toBe(100);
    expect(res.finalPayableAmount).toBe(899.99);
    expect(notificationService.createNotification).toHaveBeenCalledWith(
      doctorUserId,
      expect.objectContaining({
        recipientUserId: patientUserId,
        title: 'Your Cash Discount Request Was Approved',
      }),
    );
  });

  it('escalates to PENDING_SUPERVISOR_APPROVAL when discount exceeds 15% threshold', async () => {
    prisma.cashDiscountRequest.findUnique.mockResolvedValue({
      id: 'cdr-1',
      requestNumber: 'CDR-20261208-TEST1',
      patientProfileId: patientId,
      requestedByUserId: patientUserId,
      facilityId,
      procedureId,
      doctorProfileId: doctorId,
      referencePrice: 1000,
      currency: 'USD',
      status: 'PENDING_DOCTOR_REVIEW',
      auditTrail: [],
    });

    const res = await service.doctorApprove(doctorUserId, 'cdr-1', {
      approvedDiscountPercent: 20,
    });

    expect(res.status).toBe('PENDING_SUPERVISOR_APPROVAL');
  });

  it('rejects discount exceeding 30% facility ceiling', async () => {
    prisma.cashDiscountRequest.findUnique.mockResolvedValue({
      id: 'cdr-1',
      requestNumber: 'CDR-20261208-TEST1',
      patientProfileId: patientId,
      requestedByUserId: patientUserId,
      facilityId,
      procedureId,
      doctorProfileId: doctorId,
      referencePrice: 1000,
      currency: 'USD',
      status: 'PENDING_DOCTOR_REVIEW',
      auditTrail: [],
    });

    await expect(
      service.doctorApprove(doctorUserId, 'cdr-1', {
        approvedDiscountPercent: 35,
      }),
    ).rejects.toThrow(BadRequestException);
  });

  it('blocks unauthorized doctor from reviewing another doctor request', async () => {
    prisma.cashDiscountRequest.findUnique.mockResolvedValue({
      id: 'cdr-1',
      doctorProfileId: 'different-doc',
      status: 'PENDING_DOCTOR_REVIEW',
    });

    await expect(
      service.doctorApprove(doctorUserId, 'cdr-1', {
        approvedDiscountPercent: 10,
      }),
    ).rejects.toThrow(ForbiddenException);
  });

  it('blocks cross-patient access on getRequestById', async () => {
    prisma.patientProfile.findFirst.mockResolvedValue({ id: 'other-pat' });
    prisma.doctorProfile.findFirst.mockResolvedValue(null);
    prisma.cashDiscountRequest.findFirst.mockResolvedValue({
      id: 'cdr-1',
      patientProfileId: patientId,
      doctorProfileId: doctorId,
      facilityId,
    });

    await expect(
      service.getRequestById('other-user', ['PATIENT'], 'cdr-1'),
    ).rejects.toThrow(ForbiddenException);
  });

  it('supports doctor counter-offer and patient final-term acceptance', async () => {
    prisma.cashDiscountRequest.findUnique.mockResolvedValue({
      id: 'cdr-1',
      requestNumber: 'CDR-20261208-TEST1',
      patientProfileId: patientId,
      requestedByUserId: patientUserId,
      facilityId,
      procedureId,
      doctorProfileId: doctorId,
      referencePrice: 1000,
      currency: 'USD',
      status: 'PENDING_DOCTOR_REVIEW',
      auditTrail: [],
    });

    const counter = await service.doctorCounterOffer(doctorUserId, 'cdr-1', {
      counterOfferDiscountPercent: 12,
      counterOfferNotes: 'Offering 12% discount',
    });
    expect(counter.status).toBe('COUNTER_OFFERED');
    expect(counter.counterOfferFinalAmount).toBe(880);

    prisma.cashDiscountRequest.findUnique.mockResolvedValue({
      id: 'cdr-1',
      requestNumber: 'CDR-20261208-TEST1',
      patientProfileId: patientId,
      requestedByUserId: patientUserId,
      facilityId,
      procedureId,
      doctorProfileId: doctorId,
      referencePrice: 1000,
      currency: 'USD',
      status: 'COUNTER_OFFERED',
      counterOfferDiscountPercent: 12,
      counterOfferDiscountAmount: 120,
      counterOfferFinalAmount: 880,
      auditTrail: [],
    });

    const accepted = await service.acceptFinalTerms(patientUserId, 'cdr-1');
    expect(accepted.status).toBe('APPROVED');
    expect(accepted.finalPayableAmount).toBe(880);
    expect(accepted.patientAcceptedAt).toBeTruthy();
  });

  it('generates authoritative PDF for owning patient and blocks cross-patient or unapproved access', async () => {
    const baseReq = {
      id: 'cdr-pdf-1',
      requestNumber: 'CDR-20261208-0MBCHB',
      patientProfileId: patientId,
      facilityId,
      procedureId,
      doctorProfileId: doctorId,
      paymentPreference: 'FULL_PAYMENT',
      referencePrice: 1000,
      currency: 'USD',
      approvedDiscountPercent: 5,
      approvedDiscountAmount: 50,
      finalPayableAmount: 950,
      status: 'APPROVED',
      doctorReviewedAt: new Date('2026-12-08T00:00:00Z'),
      patientAcceptedAt: null,
      createdAt: new Date('2026-12-08T00:00:00Z'),
      updatedAt: new Date('2026-12-08T00:00:00Z'),
      auditTrail: [],
      patient: { id: patientId, fullName: 'PhaseThreeA Synthetic54928981', patientNumber: 'PT-001' },
      facility: { id: facilityId, name: 'Metro General Hospital' },
      procedure: { id: procedureId, name: 'test', code: '9852' },
      doctor: { id: doctorId, userId: doctorUserId, fullName: 'Dr. Sarah Jenkins, MD', primarySpecialization: 'Cardiology' },
    };

    prisma.cashDiscountRequest.findFirst.mockResolvedValue(baseReq);
    const pdfPending = await service.getRequestApprovalPdf(patientUserId, 'cdr-pdf-1');
    const textPending = pdfPending.buffer.toString('latin1');
    expect(textPending.startsWith('%PDF-1.4')).toBe(true);
    expect(textPending).toContain('CDR-20261208-0MBCHB');
    expect(textPending).toContain('Pending Your Acceptance');
    expect(textPending).toContain('(Payment Status)');
    expect(textPending).toContain('(Pending)');
    expect(textPending).toContain('USD 950.00');

    // Cross-patient access must throw ForbiddenException
    prisma.patientProfile.findFirst.mockResolvedValueOnce({ id: 'other-patient', userId: 'other-user' });
    await expect(service.getRequestApprovalPdf('other-user', 'cdr-pdf-1')).rejects.toThrow(ForbiddenException);

    // Non-approved status must throw BadRequestException
    prisma.cashDiscountRequest.findFirst.mockResolvedValueOnce({ ...baseReq, status: 'PENDING_DOCTOR_REVIEW' });
    await expect(service.getRequestApprovalPdf(patientUserId, 'cdr-pdf-1')).rejects.toThrow(BadRequestException);
  });
});
