import { BadRequestException } from '@nestjs/common';

export interface FinancingCalculationInput {
  standardCharge: number | string;
  facilityAdjustedCharge: number | string;
  offerDiscountAmount?: number | string;
  downPaymentPercent: number | string;
  processingFee: number | string;
  apr: number | string;
  tenureMonths: number;
  currency: string;
}

export interface FinancingCalculationResult {
  currency: string;
  standardCharge: number;
  facilityAdjustedCharge: number;
  offerDiscountAmount: number;
  discountedTreatmentCost: number;
  downPaymentPercent: number;
  downPaymentAmount: number;
  financedPrincipal: number;
  processingFee: number;
  apr: number;
  tenureMonths: number;
  estimatedMonthlyInstallment: number;
  totalFinancingInterest: number;
  totalRepayment: number;
  totalPatientPayable: number;
}

/**
 * Converts a decimal currency/percentage value to integer cents (2 decimal places)
 * using string parsing when possible to avoid binary floating-point drift.
 */
export function toCents(value: number | string | null | undefined): number {
  if (value === null || value === undefined || value === '') return 0;
  if (typeof value === 'number') {
    if (!Number.isFinite(value)) {
      throw new BadRequestException('Invalid numeric monetary value');
    }
    return Math.round(value * 100);
  }
  const trimmed = String(value).trim();
  const match = trimmed.match(/^(-?)(\d+)(?:\.(\d+))?$/);
  if (!match) {
    const parsed = Number(trimmed);
    if (!Number.isFinite(parsed)) {
      throw new BadRequestException(`Invalid monetary value: ${trimmed}`);
    }
    return Math.round(parsed * 100);
  }
  const sign = match[1] === '-' ? -1 : 1;
  const whole = parseInt(match[2], 10);
  const fracRaw = (match[3] || '').padEnd(3, '0');
  const twoDigits = parseInt(fracRaw.slice(0, 2), 10);
  const thirdDigit = parseInt(fracRaw[2], 10);
  const roundedTwoDigits = thirdDigit >= 5 ? twoDigits + 1 : twoDigits;
  return sign * (whole * 100 + roundedTwoDigits);
}

export function centsToAmount(cents: number): number {
  return Number((cents / 100).toFixed(2));
}

export function calculateFinancingBreakdown(
  input: FinancingCalculationInput,
): FinancingCalculationResult {
  const tenureMonths = Math.trunc(Number(input.tenureMonths));
  if (!Number.isFinite(tenureMonths) || tenureMonths < 1) {
    throw new BadRequestException('Repayment tenure must be at least 1 month');
  }

  const apr = Number(input.apr);
  if (!Number.isFinite(apr) || apr < 0) {
    throw new BadRequestException('APR must be zero or positive');
  }

  const standardChargeCents = Math.max(0, toCents(input.standardCharge));
  const facilityAdjustedChargeCents = Math.max(0, toCents(input.facilityAdjustedCharge));
  const rawDiscountCents = Math.max(0, toCents(input.offerDiscountAmount ?? 0));
  const offerDiscountCents = Math.min(facilityAdjustedChargeCents, rawDiscountCents);
  const discountedTreatmentCostCents = facilityAdjustedChargeCents - offerDiscountCents;

  const downPaymentPercentBps = Math.max(0, Math.min(10000, toCents(input.downPaymentPercent)));
  const downPaymentAmountCents = Math.round(
    (discountedTreatmentCostCents * downPaymentPercentBps) / 10000,
  );
  const financedPrincipalCents = Math.max(0, discountedTreatmentCostCents - downPaymentAmountCents);
  const processingFeeCents = Math.max(0, toCents(input.processingFee));

  let estimatedMonthlyInstallmentCents = 0;
  let totalRepaymentCents = 0;
  let totalFinancingInterestCents = 0;

  if (financedPrincipalCents > 0) {
    if (apr === 0) {
      estimatedMonthlyInstallmentCents = Math.round(financedPrincipalCents / tenureMonths);
      totalRepaymentCents = financedPrincipalCents;
      totalFinancingInterestCents = 0;
    } else {
      const monthlyRate = apr / 12 / 100;
      const factor = Math.pow(1 + monthlyRate, tenureMonths);
      estimatedMonthlyInstallmentCents = Math.round(
        (financedPrincipalCents * monthlyRate * factor) / (factor - 1),
      );
      totalRepaymentCents = estimatedMonthlyInstallmentCents * tenureMonths;
      totalFinancingInterestCents = Math.max(0, totalRepaymentCents - financedPrincipalCents);
    }
  }

  const totalPatientPayableCents =
    downPaymentAmountCents + processingFeeCents + totalRepaymentCents;

  return {
    currency: (input.currency || 'USD').toUpperCase(),
    standardCharge: centsToAmount(standardChargeCents),
    facilityAdjustedCharge: centsToAmount(facilityAdjustedChargeCents),
    offerDiscountAmount: centsToAmount(offerDiscountCents),
    discountedTreatmentCost: centsToAmount(discountedTreatmentCostCents),
    downPaymentPercent: centsToAmount(downPaymentPercentBps),
    downPaymentAmount: centsToAmount(downPaymentAmountCents),
    financedPrincipal: centsToAmount(financedPrincipalCents),
    processingFee: centsToAmount(processingFeeCents),
    apr: Number(apr.toFixed(2)),
    tenureMonths,
    estimatedMonthlyInstallment: centsToAmount(estimatedMonthlyInstallmentCents),
    totalFinancingInterest: centsToAmount(totalFinancingInterestCents),
    totalRepayment: centsToAmount(totalRepaymentCents),
    totalPatientPayable: centsToAmount(totalPatientPayableCents),
  };
}
