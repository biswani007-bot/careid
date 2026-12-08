import * as fs from 'fs';
import * as path from 'path';
import { PdfCanvas, PdfImageXObject, RgbColor } from './pdf-layout.helper';

export interface FinancingAgreementSnapshot {
  id: string;
  confirmationReference: string;
  patientName: string;
  acceptedAt: Date | string;
  facilityId: string;
  facilityName: string;
  procedureCode: string;
  procedureName: string;
  procedureCategory: string;
  currency: string;
  standardCharge: number | string;
  facilityAdjustedCharge: number | string;
  offerNumber?: string | null;
  offerDiscountAmount: number | string;
  discountedTreatmentCost: number | string;
  financingProvider: string;
  packageCode: string;
  packageName: string;
  apr: number | string;
  tenureMonths: number;
  processingFee: number | string;
  downPaymentPercent: number | string;
  downPaymentAmount: number | string;
  financedPrincipal: number | string;
  estimatedMonthlyInstallment: number | string;
  totalFinancingInterest: number | string;
  totalRepayment: number | string;
  totalPatientPayable: number | string;
  status: string;
  termsSummary: string;
}

interface TableRow {
  label: string;
  value: string;
  bold?: boolean;
  highlight?: boolean;
  valueColor?: RgbColor;
}

const COLORS = {
  purple: { r: 0.157, g: 0.0, b: 0.427 }, // #28006D
  turquoise: { r: 0.0, g: 0.412, b: 0.42 }, // #00696B
  darkText: { r: 0.043, g: 0.11, b: 0.188 }, // #0B1C30
  mutedText: { r: 0.392, g: 0.455, b: 0.545 }, // #64748B
  bodyText: { r: 0.2, g: 0.255, b: 0.333 }, // #334155
  lavenderBg: { r: 0.973, g: 0.976, b: 1.0 }, // #F8F9FF
  softPurpleFill: { r: 0.937, g: 0.957, b: 1.0 }, // #EFF4FF
  statusPillFill: { r: 0.863, g: 0.914, b: 1.0 }, // #DCE9FF
  altRowBg: { r: 0.973, g: 0.98, b: 0.988 }, // #F8FAFC
  white: { r: 1.0, g: 1.0, b: 1.0 },
  border: { r: 0.804, g: 0.835, b: 0.882 }, // #CDD5E1
  subtleBorder: { r: 0.886, g: 0.91, b: 0.941 }, // #E2E8F0
  disclosureBg: { r: 0.969, g: 0.98, b: 0.988 }, // #F7FAFC
};

export class FinancingPdfBuilder {
  private static cachedLogo: PdfImageXObject | null | undefined;

  private static getLogoXObject(): PdfImageXObject | null {
    if (this.cachedLogo !== undefined) {
      return this.cachedLogo;
    }

    const candidatePaths = [
      path.resolve(__dirname, '../../assets/careid-logo.png'),
      path.resolve(process.cwd(), 'src/modules/financing/assets/careid-logo.png'),
      path.resolve(process.cwd(), 'dist/modules/financing/assets/careid-logo.png'),
    ];

    for (const candidate of candidatePaths) {
      try {
        if (fs.existsSync(candidate)) {
          const png = fs.readFileSync(candidate);
          const decoded = PdfCanvas.decodePngToPdfRgbXObject(png);
          if (decoded) {
            this.cachedLogo = decoded;
            return decoded;
          }
        }
      } catch {
        // Fall through to next path or vector wordmark fallback.
      }
    }

    this.cachedLogo = null;
    return null;
  }

  private static fmtMoney(currency: string, val: number | string): string {
    const num = Number(val || 0);
    return `${(currency || 'USD').toUpperCase()} ${num.toFixed(2)}`;
  }

  private static fmtUtc(dateVal: Date | string): string {
    const d = dateVal instanceof Date ? dateVal : new Date(dateVal);
    if (Number.isNaN(d.getTime())) return String(dateVal);
    return d.toISOString().replace('T', ' ').replace(/\.\d{3}Z$/, ' UTC');
  }

  private static drawSectionHeading(
    canvas: PdfCanvas,
    x: number,
    yTop: number,
    width: number,
    title: string,
    accent: RgbColor,
    rightMeta?: string,
  ): number {
    canvas.fillRect(x, yTop - 13, 3, 12, accent);
    canvas.drawText(title, x + 8, yTop - 10, 9.5, COLORS.purple, true);
    if (rightMeta) {
      canvas.drawRightAlignedText(rightMeta, x + width, yTop - 10, 8, COLORS.mutedText, false);
    }
    return yTop - 17;
  }

  private static drawKeyValueTable(
    canvas: PdfCanvas,
    x: number,
    yTop: number,
    width: number,
    rows: TableRow[],
  ): number {
    const rowH = 19;
    const highlightH = 24;
    const totalHeight = rows.reduce((sum, r) => sum + (r.highlight ? highlightH : rowH), 0);
    const labelColW = width * 0.44;
    const valueColMaxW = width - labelColW - 24;

    let cursorY = yTop;
    for (let i = 0; i < rows.length; i++) {
      const row = rows[i];
      const h = row.highlight ? highlightH : rowH;
      const rowBottom = cursorY - h;

      const bg = row.highlight
        ? COLORS.softPurpleFill
        : i % 2 === 1
          ? COLORS.altRowBg
          : COLORS.white;
      canvas.fillRect(x, rowBottom, width, h, bg);

      if (i > 0) {
        canvas.drawLine(
          x,
          cursorY,
          x + width,
          cursorY,
          row.highlight ? COLORS.purple : COLORS.subtleBorder,
          row.highlight ? 0.9 : 0.5,
        );
      }

      const textY = rowBottom + (h - (row.highlight ? 10 : 8.5)) / 2 + 1.5;
      const fontSize = row.highlight ? 10 : 8.5;
      const labelText = PdfCanvas.truncateToWidth(row.label, labelColW - 14, fontSize, !!row.bold || !!row.highlight);
      const valText = PdfCanvas.truncateToWidth(row.value, valueColMaxW, fontSize, !!row.bold || !!row.highlight);

      canvas.drawText(
        labelText,
        x + 10,
        textY,
        fontSize,
        row.highlight ? COLORS.purple : COLORS.bodyText,
        !!row.bold || !!row.highlight,
      );
      canvas.drawRightAlignedText(
        valText,
        x + width - 10,
        textY,
        fontSize,
        row.valueColor ?? (row.highlight ? COLORS.purple : COLORS.darkText),
        !!row.bold || !!row.highlight,
      );

      cursorY = rowBottom;
    }

    // Outer table border
    canvas.strokeRect(x, yTop - totalHeight, width, totalHeight, COLORS.border, 0.75);
    return yTop - totalHeight;
  }

  public static buildConfirmationPdf(agreement: FinancingAgreementSnapshot): Buffer {
    const canvas = new PdfCanvas();
    const left = 36;
    const right = PdfCanvas.A4_WIDTH - 36;
    const contentW = right - left; // 523.28 pt
    const cur = (agreement.currency || 'USD').toUpperCase();
    const acceptedUtc = this.fmtUtc(agreement.acceptedAt);
    const generatedUtc = this.fmtUtc(new Date());

    // 1. Top CareID Brand Accent Strip (Purple + Turquoise)
    canvas.fillRect(0, PdfCanvas.A4_HEIGHT - 7, PdfCanvas.A4_WIDTH * 0.7, 7, COLORS.purple);
    canvas.fillRect(
      PdfCanvas.A4_WIDTH * 0.7,
      PdfCanvas.A4_HEIGHT - 7,
      PdfCanvas.A4_WIDTH * 0.3,
      7,
      COLORS.turquoise,
    );

    // 2. Branded Header
    const logo = this.getLogoXObject();
    if (logo) {
      const logoH = 26;
      const logoW = logoH * (logo.width / logo.height);
      canvas.drawImage(left, 793, logoW, logoH);
    } else {
      canvas.drawText('CareID', left, 798, 20, COLORS.purple, true);
    }
    canvas.drawText(
      'Healthcare Financing Confirmation Receipt',
      left,
      777,
      8.5,
      COLORS.mutedText,
      false,
    );

    canvas.drawRightAlignedText(
      'Treatment Financing Confirmation Pass',
      right,
      805,
      12.5,
      COLORS.purple,
      true,
    );
    canvas.drawRightAlignedText(
      `Ref: ${agreement.confirmationReference}`,
      right,
      790,
      9.5,
      COLORS.turquoise,
      true,
    );
    canvas.drawRightAlignedText(
      `Generated: ${generatedUtc}`,
      right,
      777,
      8,
      COLORS.mutedText,
      false,
    );

    canvas.drawLine(left, 766, right, 766, COLORS.subtleBorder, 1.0);

    // 3. Patient & Confirmation Details Card
    const cardTop = 754;
    const cardH = 60;
    const cardBottom = cardTop - cardH;
    canvas.strokeRect(left, cardBottom, contentW, cardH, COLORS.border, 0.75, COLORS.lavenderBg);
    canvas.fillRect(left, cardBottom, 3.5, cardH, COLORS.purple);

    canvas.drawText('PATIENT NAME', left + 14, cardTop - 16, 7.5, COLORS.mutedText, true);
    canvas.drawText(
      PdfCanvas.truncateToWidth(agreement.patientName || 'CareID Patient', 250, 10.5, true),
      left + 14,
      cardTop - 29,
      10.5,
      COLORS.darkText,
      true,
    );
    canvas.drawText(
      `Accepted Timestamp (UTC): ${acceptedUtc}`,
      left + 14,
      cardTop - 48,
      8,
      COLORS.bodyText,
      false,
    );

    const statusText = (agreement.status || 'ACCEPTED_PENDING_REVIEW').toUpperCase();
    const pillW = Math.max(150, PdfCanvas.estimateTextWidth(statusText, 8, true) + 18);
    const pillX = right - 12 - pillW;
    canvas.drawText('CONFIRMATION STATUS', pillX, cardTop - 16, 7.5, COLORS.mutedText, true);
    canvas.strokeRect(pillX, cardTop - 35, pillW, 15, COLORS.purple, 0.6, COLORS.statusPillFill);
    canvas.drawText(statusText, pillX + 9, cardTop - 30.5, 8, COLORS.purple, true);
    canvas.drawRightAlignedText(
      `Agreement ID: ${PdfCanvas.truncateToWidth(agreement.id, 170, 8, false)}`,
      right - 12,
      cardTop - 48,
      8,
      COLORS.mutedText,
      false,
    );

    // 4. Facility & Procedure Table
    let cursorY = cardBottom - 16;
    cursorY = this.drawSectionHeading(
      canvas,
      left,
      cursorY,
      contentW,
      'FACILITY & PROCEDURE DETAILS',
      COLORS.purple,
      `Billing Currency: ${cur}`,
    );
    cursorY = this.drawKeyValueTable(canvas, left, cursorY, contentW, [
      {
        label: 'Hospital / Facility',
        value: `${agreement.facilityName} (${agreement.facilityId})`,
        bold: true,
      },
      { label: 'Procedure', value: agreement.procedureName, bold: true },
      { label: 'CPT / Procedure Code', value: agreement.procedureCode },
      { label: 'Clinical Category', value: agreement.procedureCategory },
      {
        label: 'Standard Procedure Charge',
        value: this.fmtMoney(cur, agreement.standardCharge),
      },
      {
        label: 'Facility-Adjusted Charge',
        value: this.fmtMoney(cur, agreement.facilityAdjustedCharge),
      },
      {
        label: `Applicable Offer Discount${agreement.offerNumber ? ` (${agreement.offerNumber})` : ''}`,
        value: `-${this.fmtMoney(cur, agreement.offerDiscountAmount)}`,
        valueColor: COLORS.turquoise,
      },
      {
        label: 'Final Treatment Cost',
        value: this.fmtMoney(cur, agreement.discountedTreatmentCost),
        bold: true,
        valueColor: COLORS.purple,
      },
    ]);

    // 5. Financing Plan Table
    cursorY -= 16;
    cursorY = this.drawSectionHeading(
      canvas,
      left,
      cursorY,
      contentW,
      'FINANCING PLAN',
      COLORS.turquoise,
    );
    cursorY = this.drawKeyValueTable(canvas, left, cursorY, contentW, [
      { label: 'Financing Provider', value: agreement.financingProvider, bold: true },
      {
        label: 'Financing Package',
        value: `${agreement.packageName} (${agreement.packageCode})`,
        bold: true,
      },
      { label: 'Annual Percentage Rate (APR)', value: `${Number(agreement.apr).toFixed(2)}%` },
      {
        label: `Down Payment (${Number(agreement.downPaymentPercent).toFixed(2)}%)`,
        value: this.fmtMoney(cur, agreement.downPaymentAmount),
      },
      { label: 'Processing Fee', value: this.fmtMoney(cur, agreement.processingFee) },
      { label: 'Repayment Tenure', value: `${agreement.tenureMonths} months`, bold: true },
    ]);

    // 6. Repayment Summary Table
    cursorY -= 16;
    cursorY = this.drawSectionHeading(
      canvas,
      left,
      cursorY,
      contentW,
      'REPAYMENT SUMMARY',
      COLORS.purple,
    );
    cursorY = this.drawKeyValueTable(canvas, left, cursorY, contentW, [
      { label: 'Financed Principal', value: this.fmtMoney(cur, agreement.financedPrincipal) },
      {
        label: 'Estimated Monthly Installment',
        value: `${this.fmtMoney(cur, agreement.estimatedMonthlyInstallment)} / mo`,
        bold: true,
      },
      {
        label: 'Total Financing Interest',
        value: this.fmtMoney(cur, agreement.totalFinancingInterest),
      },
      { label: 'Total Repayment', value: this.fmtMoney(cur, agreement.totalRepayment) },
      {
        label: `Total Patient Payable (${cur})`,
        value: this.fmtMoney(cur, agreement.totalPatientPayable),
        highlight: true,
      },
    ]);

    // 7. Disclosures Box
    const discTop = cursorY - 14;
    const summaryLines = PdfCanvas.wrapText(
      `Terms Summary: ${agreement.termsSummary || 'Standard estimated financing terms'}`,
      contentW - 24,
      7.5,
      false,
    ).slice(0, 2);
    const discH = 56 + summaryLines.length * 10;
    const discBottom = discTop - discH;

    canvas.strokeRect(left, discBottom, contentW, discH, COLORS.border, 0.6, COLORS.disclosureBg);
    canvas.fillRect(left, discBottom, 3, discH, COLORS.turquoise);
    canvas.drawText('IMPORTANT DISCLOSURES', left + 12, discTop - 13, 8, COLORS.purple, true);
    canvas.drawText(
      '1. This pass records your patient acceptance of estimated financing terms only.',
      left + 12,
      discTop - 25,
      7.8,
      COLORS.bodyText,
      false,
    );
    canvas.drawText(
      '2. It does not constitute lender credit approval, insurance approval, or proof of payment.',
      left + 12,
      discTop - 36,
      7.8,
      COLORS.bodyText,
      false,
    );
    canvas.drawText(
      '3. Final underwriting, credit approval, and provider settlement remain subject to review.',
      left + 12,
      discTop - 47,
      7.8,
      COLORS.bodyText,
      false,
    );
    for (let i = 0; i < summaryLines.length; i++) {
      canvas.drawText(
        summaryLines[i],
        left + 12,
        discTop - 58 - i * 10,
        7.5,
        COLORS.mutedText,
        false,
      );
    }

    // 8. Footer
    canvas.drawLine(left, 46, right, 46, COLORS.subtleBorder, 0.75);
    canvas.drawText(
      'CareID Healthcare Financing Network  |  Patient Confirmation Pass',
      left,
      33,
      8,
      COLORS.mutedText,
      false,
    );
    canvas.drawRightAlignedText(
      `Ref: ${agreement.confirmationReference}   |   Page 1 of 1`,
      right,
      33,
      8,
      COLORS.bodyText,
      true,
    );

    return PdfCanvas.buildSinglePageA4Pdf(canvas.toStreamString(), logo);
  }
}
