import { BadRequestException, ForbiddenException } from '@nestjs/common';
import { FinancingService } from '../application/use-cases/financing.service';
import { calculateFinancingBreakdown } from '../application/utils/financing-calculator.util';

describe('Dynamic Treatment Financing Flow', () => {
  const createMockDb = () => {
    const agreements: any[] = [];
    const db: any = {
      procedureCatalogue: {
        findMany: jest.fn().mockResolvedValue([
          {
            id: 'proc-1',
            code: 'CPT-99213',
            name: 'Cardiac Consultation',
            category: 'Cardiology',
            description: 'Specialist evaluation',
            standardCharge: 500,
            currency: 'USD',
            status: 'ACTIVE',
          },
        ]),
        findUnique: jest.fn().mockResolvedValue({
          id: 'proc-1',
          code: 'CPT-99213',
          name: 'Cardiac Consultation',
          category: 'Cardiology',
          description: 'Specialist evaluation',
          standardCharge: 500,
          currency: 'USD',
          status: 'ACTIVE',
        }),
      },
      facility: {
        findMany: jest.fn().mockResolvedValue([
          {
            id: 'fac-1',
            name: 'Metro General Hospital',
            facilityCode: 'FAC-METRO-001',
            facilityType: 'HOSPITAL',
            city: 'Austin',
            state: 'TX',
            billingCurrency: 'USD',
            verificationStatus: 'VERIFIED',
          },
        ]),
        findFirst: jest.fn().mockResolvedValue({
          id: 'fac-1',
          name: 'Metro General Hospital',
          facilityCode: 'FAC-METRO-001',
          isDeleted: false,
          verificationStatus: 'VERIFIED',
        }),
      },
      facilityProcedurePrice: {
        findMany: jest.fn().mockResolvedValue([
          {
            id: 'fpp-1',
            procedureId: 'proc-1',
            facilityId: 'fac-1',
            price: 600,
            currency: 'USD',
            effectiveFrom: new Date('2026-01-01T00:00:00Z'),
            effectiveTo: null,
            isActive: true,
          },
        ]),
        findFirst: jest.fn().mockResolvedValue({
          id: 'fpp-1',
          procedureId: 'proc-1',
          facilityId: 'fac-1',
          price: 600,
          currency: 'USD',
          isActive: true,
        }),
      },
      financingPackage: {
        findMany: jest.fn().mockResolvedValue([
          {
            id: 'pkg-1',
            code: 'PKG-ZERO',
            name: 'Zero Cost 6M',
            provider: 'CareCredit',
            apr: 0,
            minDownPaymentPercent: 10,
            maxLoanMultiplier: 1.5,
            minCreditScore: 600,
            tenureMonths: [6, 12],
            processingFee: 25,
            facilityId: null,
            isActive: true,
          },
        ]),
        findFirst: jest.fn().mockResolvedValue({
          id: 'pkg-1',
          code: 'PKG-ZERO',
          name: 'Zero Cost 6M',
          provider: 'CareCredit',
          apr: 0,
          minDownPaymentPercent: 10,
          tenureMonths: [6, 12],
          processingFee: 25,
          facilityId: null,
          isActive: true,
        }),
      },
      treatmentOffer: {
        findMany: jest.fn().mockResolvedValue([]),
        findUnique: jest.fn().mockResolvedValue({
          id: 'offer-1',
          offerNumber: 'OFF-100',
          facilityId: 'fac-1',
          discountAmount: 100,
          currency: 'USD',
          validUntil: new Date('2027-01-01T00:00:00Z'),
          patient: { userId: 'user-1' },
        }),
      },
      patientProfile: {
        findFirst: jest.fn().mockResolvedValue({
          id: 'pat-1',
          firstName: 'Alex',
          lastName: 'Rivera',
          user: { email: 'alex@example.com' },
        }),
      },
      financingAgreement: {
        findUnique: jest.fn(({ where }: any) => {
          if (where.idempotencyKey) {
            return Promise.resolve(agreements.find((a) => a.idempotencyKey === where.idempotencyKey) || null);
          }
          if (where.id) {
            return Promise.resolve(agreements.find((a) => a.id === where.id) || null);
          }
          return Promise.resolve(null);
        }),
        findMany: jest.fn(({ where }: any) =>
          Promise.resolve(agreements.filter((a) => a.userId === where.userId)),
        ),
        create: jest.fn(({ data }: any) => {
          const row = { id: `agr-${agreements.length + 1}`, ...data };
          agreements.push(row);
          return Promise.resolve(row);
        }),
      },
      $transaction: jest.fn(async (cb: any) => cb(db)),
    };
    return { db, agreements };
  };

  it('computes decimal-safe 0% APR and >0% APR breakdowns deterministically', () => {
    const zeroApr = calculateFinancingBreakdown({
      standardCharge: 500,
      facilityAdjustedCharge: 600,
      offerDiscountAmount: 100,
      downPaymentPercent: 10,
      processingFee: 25,
      apr: 0,
      tenureMonths: 6,
      currency: 'USD',
    });
    expect(zeroApr.discountedTreatmentCost).toBe(500);
    expect(zeroApr.downPaymentAmount).toBe(50);
    expect(zeroApr.financedPrincipal).toBe(450);
    expect(zeroApr.estimatedMonthlyInstallment).toBe(75);
    expect(zeroApr.totalFinancingInterest).toBe(0);
    expect(zeroApr.totalRepayment).toBe(450);
    expect(zeroApr.totalPatientPayable).toBe(525);

    const interestApr = calculateFinancingBreakdown({
      standardCharge: 1000,
      facilityAdjustedCharge: 1000,
      offerDiscountAmount: 0,
      downPaymentPercent: 20,
      processingFee: 50,
      apr: 12,
      tenureMonths: 12,
      currency: 'USD',
    });
    expect(interestApr.financedPrincipal).toBe(800);
    expect(interestApr.estimatedMonthlyInstallment).toBe(71.08);
    expect(interestApr.totalRepayment).toBe(852.96);
    expect(interestApr.totalFinancingInterest).toBe(52.96);
    expect(interestApr.totalPatientPayable).toBe(1102.96);
  });

  it('loads active catalogue, applies facility override + offer discount, and rejects inactive packages', async () => {
    const { db } = createMockDb();
    const repoMock: any = {};
    const service = new FinancingService(repoMock, undefined, db);

    const catalogue = await service.getFinancingCatalogue('user-1');
    expect(catalogue.procedures).toHaveLength(1);
    expect(catalogue.facilities).toHaveLength(1);
    expect(catalogue.facilityPrices[0].price).toBe(600);
    expect(catalogue.packages).toHaveLength(1);

    const calc = await service.calculatePlan('user-1', {
      procedureCode: 'CPT-99213',
      facilityId: 'fac-1',
      packageId: 'pkg-1',
      tenureMonths: 6,
      offerId: 'offer-1',
    });
    expect(calc.termsType).toBe('ESTIMATED');
    expect(calc.breakdown.standardCharge).toBe(500);
    expect(calc.breakdown.facilityAdjustedCharge).toBe(600);
    expect(calc.breakdown.offerDiscountAmount).toBe(100);
    expect(calc.breakdown.totalPatientPayable).toBe(525);

    db.financingPackage.findFirst.mockResolvedValueOnce({ id: 'pkg-off', isActive: false });
    await expect(
      service.calculatePlan('user-1', {
        procedureCode: 'CPT-99213',
        facilityId: 'fac-1',
        packageId: 'pkg-off',
        tenureMonths: 6,
      }),
    ).rejects.toThrow(BadRequestException);
  });

  it('enforces confirmation, idempotency, ownership, and generates valid PDF confirmation pass', async () => {
    const { db, agreements } = createMockDb();
    const service = new FinancingService({} as any, undefined, db);

    await expect(
      service.acceptFinancingAgreement('user-1', {
        procedureCode: 'CPT-99213',
        facilityId: 'fac-1',
        packageId: 'pkg-1',
        tenureMonths: 6,
        idempotencyKey: 'idem-1',
        patientConfirmed: false,
      }),
    ).rejects.toThrow(BadRequestException);

    const first = await service.acceptFinancingAgreement('user-1', {
      procedureCode: 'CPT-99213',
      facilityId: 'fac-1',
      packageId: 'pkg-1',
      tenureMonths: 6,
      offerId: 'offer-1',
      idempotencyKey: 'idem-1',
      patientConfirmed: true,
    });
    const second = await service.acceptFinancingAgreement('user-1', {
      procedureCode: 'CPT-99213',
      facilityId: 'fac-1',
      packageId: 'pkg-1',
      tenureMonths: 6,
      offerId: 'offer-1',
      idempotencyKey: 'idem-1',
      patientConfirmed: true,
    });

    expect(agreements).toHaveLength(1);
    expect(first.confirmationReference).toMatch(/^FIN-\d{8}-[A-F0-9]{6}$/);
    expect(second.id).toBe(first.id);
    expect(first.status).toBe('ACCEPTED_PENDING_REVIEW');

    await expect(service.getPatientAgreementById('other-user', first.id)).rejects.toThrow(ForbiddenException);
    await expect(service.generateConfirmationPdf('other-user', first.id)).rejects.toThrow(ForbiddenException);

    const pdfResult = await service.generateConfirmationPdf('user-1', first.id);
    const pdfText = pdfResult.buffer.toString('latin1');
    expect(pdfText.startsWith('%PDF-1.4')).toBe(true);
    expect(pdfText).toContain(first.confirmationReference);
    expect(pdfText).toContain('CPT-99213');
    expect(pdfText).toContain('does not constitute lender credit approval');
  });
});
