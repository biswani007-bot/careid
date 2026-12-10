import * as fs from 'fs';
import * as path from 'path';
import {
  PdfCanvas,
  PdfImageXObject,
  RgbColor,
} from '../../../financing/application/utils/pdf-layout.helper';

export type TreatmentOfferPdfAudience = 'DOCTOR' | 'PATIENT';

export interface TreatmentOfferPdfProcedure {
  procedureCode: string;
  procedureName: string;
  category?: string | null;
  quantity: number;
  unitCost: number;
  totalCost: number;
}

export interface TreatmentOfferPdfAttestation {
  statement: string;
  licenseNumber?: string | null;
  attestedAt: string;
  digitalSignatureHash?: string | null;
}

export interface TreatmentOfferPdfData {
  audience: TreatmentOfferPdfAudience;
  offerId: string;
  offerNumber: string;
  status: string;
  version: number;
  generatedAt: Date | string;
  patientName: string;
  patientIdentifier: string;
  familyMemberName?: string | null;
  doctorName: string;
  doctorSpecialization?: string | null;
  facilityName: string;
  facilityCity?: string | null;
  clinicalIndication: string;
  clinicalNotes?: string | null;
  termsAndConditions?: string | null;
  currency: string;
  grossEstimate: number;
  discountAmount: number;
  discountPercent: number;
  netPayable: number;
  financingEligible: boolean;
  recommendedTenureMonths?: number | null;
  financingPartner?: string | null;
  financingPackageName?: string | null;
  financingApplicationStatus?: string | null;
  createdAt: Date | string;
  dispatchedAt?: Date | string | null;
  validUntil: Date | string;
  patientViewedAt?: Date | string | null;
  patientRespondedAt?: Date | string | null;
  patientResponseNotes?: string | null;
  acceptanceVerificationHash?: string | null;
  procedures: TreatmentOfferPdfProcedure[];
  attestations: TreatmentOfferPdfAttestation[];
}

interface KeyValueRow {
  label: string;
  value: string;
  bold?: boolean;
  highlight?: boolean;
  valueColor?: RgbColor;
}

const COLORS = {
  purple: { r: 0.157, g: 0.0, b: 0.427 }, // #28006D
  turquoise: { r: 0.0, g: 0.412, b: 0.42 }, // #00696B
  brightCyan: { r: 0.337, g: 0.961, b: 0.973 }, // #56F5F8
  darkText: { r: 0.043, g: 0.11, b: 0.188 }, // #0B1C30
  mutedText: { r: 0.392, g: 0.455, b: 0.545 }, // #64748B
  bodyText: { r: 0.2, g: 0.255, b: 0.333 }, // #334155
  lavenderBg: { r: 0.973, g: 0.976, b: 1.0 }, // #F8F9FF
  softPurpleFill: { r: 0.937, g: 0.957, b: 1.0 }, // #EFF4FF
  softTealFill: { r: 0.902, g: 0.988, b: 0.969 }, // #E6FCF7
  altRowBg: { r: 0.973, g: 0.98, b: 0.988 }, // #F8FAFC
  white: { r: 1.0, g: 1.0, b: 1.0 },
  border: { r: 0.804, g: 0.835, b: 0.882 }, // #CDD5E1
  subtleBorder: { r: 0.886, g: 0.91, b: 0.941 }, // #E2E8F0
  disclosureBg: { r: 0.969, g: 0.98, b: 0.988 }, // #F7FAFC
};

export class TreatmentOfferPdfBuilder {
  private static cachedLogo: PdfImageXObject | null | undefined;

  private static getLogoXObject(): PdfImageXObject | null {
    if (this.cachedLogo !== undefined) {
      return this.cachedLogo;
    }

    const candidatePaths = [
      path.resolve(__dirname, '../../assets/careid-logo.png'),
      path.resolve(__dirname, '../../../financing/assets/careid-logo.png'),
      path.resolve(process.cwd(), 'src/modules/treatment-offer/assets/careid-logo.png'),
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
        // Fall through to next candidate path or vector wordmark fallback.
      }
    }

    this.cachedLogo = null;
    return null;
  }

  private static fmtMoney(currency: string, val: number): string {
    return `${(currency || 'USD').toUpperCase()} ${Number(val || 0).toFixed(2)}`;
  }

  private static fmtUtc(dateVal?: Date | string | null): string {
    if (!dateVal) return 'Not recorded';
    const d = dateVal instanceof Date ? dateVal : new Date(dateVal);
    if (Number.isNaN(d.getTime())) return String(dateVal);
    return d.toISOString().replace('T', ' ').replace(/\.\d{3}Z$/, ' UTC');
  }

  public static build(data: TreatmentOfferPdfData): Buffer {
    const pageW = PdfCanvas.A4_WIDTH;
    const pageH = PdfCanvas.A4_HEIGHT;
    const marginX = 36;
    const contentW = pageW - marginX * 2;
    const footerBottomMargin = 54;
    const logo = this.getLogoXObject();

    const pages: PdfCanvas[] = [];
    let canvas = new PdfCanvas();
    let y = pageH;

    const startPage = (isFirstPage: boolean) => {
      canvas = new PdfCanvas();
      pages.push(canvas);
      canvas.fillRect(0, 0, pageW, pageH, COLORS.white);

      if (isFirstPage) {
        const headerH = 88;
        canvas.fillRect(0, pageH - headerH, pageW, headerH, COLORS.lavenderBg);
        canvas.fillRect(0, pageH - headerH - 3, pageW, 3, COLORS.turquoise);

        if (logo) {
          const logoH = 26;
          const logoW = (logo.width / logo.height) * logoH;
          canvas.drawImage(marginX, pageH - 40, logoW, logoH, 'Im1');
        } else {
          canvas.fillRect(marginX, pageH - 42, 24, 24, COLORS.purple);
          canvas.drawText('ID', marginX + 5, pageH - 34, 11, COLORS.brightCyan, true);
          canvas.drawText('CareID', marginX + 30, pageH - 34, 17, COLORS.purple, true);
        }

        const docTitle =
          data.audience === 'DOCTOR'
            ? 'TREATMENT OFFER DOCUMENT (CLINICIAN COPY)'
            : 'ACCEPTED TREATMENT OFFER DOCUMENT (PATIENT COPY)';
        canvas.drawText(docTitle, marginX, pageH - 60, 11.5, COLORS.purple, true);
        canvas.drawText(
          `Offer Reference: ${data.offerNumber}  |  Version ${data.version}`,
          marginX,
          pageH - 74,
          8.5,
          COLORS.mutedText,
          false,
        );

        const pillText = data.status;
        const pillW = Math.max(108, PdfCanvas.estimateTextWidth(pillText, 8, true) + 22);
        const pillX = pageW - marginX - pillW;
        canvas.fillRect(pillX, pageH - 38, pillW, 19, COLORS.softTealFill);
        canvas.strokeRect(pillX, pageH - 38, pillW, 19, COLORS.turquoise, 0.7);
        canvas.drawText(pillText, pillX + 11, pageH - 31.5, 8, COLORS.turquoise, true);

        canvas.drawRightAlignedText(
          `Generated: ${this.fmtUtc(data.generatedAt)}`,
          pageW - marginX,
          pageH - 74,
          7.8,
          COLORS.mutedText,
          false,
        );

        y = pageH - headerH - 18;
      } else {
        const contHeaderH = 44;
        canvas.fillRect(0, pageH - contHeaderH, pageW, contHeaderH, COLORS.lavenderBg);
        canvas.fillRect(0, pageH - contHeaderH - 2, pageW, 2, COLORS.purple);
        canvas.drawText(
          `CareID Treatment Offer  |  ${data.offerNumber}`,
          marginX,
          pageH - 27,
          9.5,
          COLORS.purple,
          true,
        );
        canvas.drawRightAlignedText(
          `Status: ${data.status}`,
          pageW - marginX,
          pageH - 27,
          8.5,
          COLORS.turquoise,
          true,
        );
        y = pageH - contHeaderH - 18;
      }
    };

    const ensureSpace = (neededHeight: number) => {
      if (y - neededHeight < footerBottomMargin) {
        startPage(false);
      }
    };

    const drawSectionHeading = (title: string, accent: RgbColor, rightMeta?: string) => {
      ensureSpace(26);
      canvas.fillRect(marginX, y - 13, 3, 12, accent);
      canvas.drawText(title, marginX + 8, y - 10, 9.5, COLORS.purple, true);
      if (rightMeta) {
        canvas.drawRightAlignedText(
          rightMeta,
          marginX + contentW,
          y - 10,
          8,
          COLORS.mutedText,
          false,
        );
      }
      y -= 17;
    };

    const drawKvTable = (rows: KeyValueRow[]) => {
      const rowH = 18.5;
      const labelW = contentW * 0.43;
      const valueW = contentW - labelW - 16;

      for (let idx = 0; idx < rows.length; idx++) {
        ensureSpace(rowH + 4);
        const row = rows[idx];
        const rowBottom = y - rowH;
        const fill = row.highlight
          ? COLORS.softPurpleFill
          : idx % 2 === 1
            ? COLORS.altRowBg
            : COLORS.white;

        canvas.fillRect(marginX, rowBottom, contentW, rowH, fill);
        canvas.strokeRect(
          marginX,
          rowBottom,
          contentW,
          rowH,
          row.highlight ? COLORS.purple : COLORS.subtleBorder,
          row.highlight ? 0.75 : 0.4,
        );

        const labelText = PdfCanvas.truncateToWidth(row.label, labelW, 8.3, Boolean(row.bold));
        const valText = PdfCanvas.truncateToWidth(row.value, valueW, 8.3, Boolean(row.bold));
        canvas.drawText(
          labelText,
          marginX + 8,
          rowBottom + 6,
          8.3,
          row.bold ? COLORS.purple : COLORS.bodyText,
          Boolean(row.bold),
        );
        canvas.drawRightAlignedText(
          valText,
          marginX + contentW - 8,
          rowBottom + 6,
          8.3,
          row.valueColor || (row.bold ? COLORS.darkText : COLORS.bodyText),
          Boolean(row.bold),
        );
        y = rowBottom;
      }
      y -= 12;
    };

    const drawTextBox = (title: string, text: string, accent: RgbColor, bg: RgbColor) => {
      const clean = (text || '').trim();
      if (!clean) return;
      const lines = PdfCanvas.wrapText(clean, contentW - 20, 8.3, false);
      if (lines.length === 0) return;

      drawSectionHeading(title, accent);
      const lineH = 11.5;
      const boxH = 14 + lines.length * lineH;
      ensureSpace(boxH + 8);

      const boxBottom = y - boxH;
      canvas.fillRect(marginX, boxBottom, contentW, boxH, bg);
      canvas.strokeRect(marginX, boxBottom, contentW, boxH, COLORS.border, 0.55);

      let lineY = y - 14;
      for (const line of lines) {
        canvas.drawText(line, marginX + 10, lineY, 8.3, COLORS.bodyText, false);
        lineY -= lineH;
      }
      y = boxBottom - 12;
    };

    startPage(true);

    // 1. Patient & Provider Summary
    drawSectionHeading('1. PATIENT, CLINICIAN & ISSUING FACILITY', COLORS.purple);
    const partyRows: KeyValueRow[] = [
      { label: 'Patient Full Name', value: data.patientName, bold: true },
      { label: 'Patient Reference / ID', value: data.patientIdentifier },
    ];
    if (data.familyMemberName) {
      partyRows.push({ label: 'Family Member Subject', value: data.familyMemberName });
    }
    partyRows.push(
      {
        label: 'Issuing Clinician',
        value: data.doctorSpecialization
          ? `${data.doctorName} (${data.doctorSpecialization})`
          : data.doctorName,
        bold: true,
      },
      {
        label: 'Issuing Facility',
        value: data.facilityCity
          ? `${data.facilityName}, ${data.facilityCity}`
          : data.facilityName,
      },
      {
        label: 'Authoritative Offer Status',
        value: data.status,
        bold: true,
        valueColor: COLORS.turquoise,
      },
    );
    drawKvTable(partyRows);

    // 2. Proposed Procedures (CPT)
    drawSectionHeading(
      '2. PROPOSED CLINICAL PROCEDURES (CPT)',
      COLORS.turquoise,
      `${data.procedures.length} line item(s)`,
    );
    const headerRowH = 18;
    ensureSpace(headerRowH + 22);
    const colCodeW = 72;
    const colNameW = contentW - colCodeW - 44 - 84 - 92;
    const colQtyX = marginX + colCodeW + colNameW;
    const colUnitX = colQtyX + 44;
    const colTotalX = marginX + contentW;

    canvas.fillRect(marginX, y - headerRowH, contentW, headerRowH, COLORS.purple);
    canvas.drawText('CPT Code', marginX + 8, y - 12, 8, COLORS.white, true);
    canvas.drawText('Procedure Description', marginX + colCodeW + 4, y - 12, 8, COLORS.white, true);
    canvas.drawRightAlignedText('Qty', colQtyX + 32, y - 12, 8, COLORS.white, true);
    canvas.drawRightAlignedText('Unit Cost', colUnitX + 76, y - 12, 8, COLORS.white, true);
    canvas.drawRightAlignedText('Line Total', colTotalX - 8, y - 12, 8, COLORS.white, true);
    y -= headerRowH;

    if (data.procedures.length === 0) {
      ensureSpace(20);
      canvas.fillRect(marginX, y - 18, contentW, 18, COLORS.altRowBg);
      canvas.strokeRect(marginX, y - 18, contentW, 18, COLORS.subtleBorder, 0.4);
      canvas.drawText('No individual procedure line items recorded.', marginX + 8, y - 12, 8.2, COLORS.mutedText, false);
      y -= 18;
    } else {
      for (let i = 0; i < data.procedures.length; i++) {
        const proc = data.procedures[i];
        const rowH = 19;
        ensureSpace(rowH + 4);
        const rowBottom = y - rowH;
        const fill = i % 2 === 1 ? COLORS.altRowBg : COLORS.white;
        canvas.fillRect(marginX, rowBottom, contentW, rowH, fill);
        canvas.strokeRect(marginX, rowBottom, contentW, rowH, COLORS.subtleBorder, 0.4);

        const codeTxt = PdfCanvas.truncateToWidth(proc.procedureCode || 'N/A', colCodeW - 10, 8.1, true);
        const nameTxt = PdfCanvas.truncateToWidth(proc.procedureName || 'Procedure', colNameW - 8, 8.1, false);
        canvas.drawText(codeTxt, marginX + 8, rowBottom + 6, 8.1, COLORS.purple, true);
        canvas.drawText(nameTxt, marginX + colCodeW + 4, rowBottom + 6, 8.1, COLORS.darkText, false);
        canvas.drawRightAlignedText(String(proc.quantity ?? 1), colQtyX + 32, rowBottom + 6, 8.1, COLORS.bodyText, false);
        canvas.drawRightAlignedText(this.fmtMoney(data.currency, proc.unitCost), colUnitX + 76, rowBottom + 6, 8.1, COLORS.bodyText, false);
        canvas.drawRightAlignedText(this.fmtMoney(data.currency, proc.totalCost), colTotalX - 8, rowBottom + 6, 8.1, COLORS.darkText, true);
        y = rowBottom;
      }
    }
    y -= 12;

    // 3. Clinical Necessity & Remarks
    drawTextBox('3. CLINICAL NECESSITY & INDICATION', data.clinicalIndication, COLORS.purple, COLORS.lavenderBg);
    if (data.clinicalNotes) {
      drawTextBox('CLINICAL REMARKS', data.clinicalNotes, COLORS.turquoise, COLORS.altRowBg);
    }

    // 4. Financial Summary & Financing Option
    drawSectionHeading('4. FINANCIAL SUMMARY & PAYMENT / FINANCING TERMS', COLORS.purple);
    const finRows: KeyValueRow[] = [
      { label: 'Gross Treatment Estimate', value: this.fmtMoney(data.currency, data.grossEstimate) },
      {
        label: `Approved Discount (${data.discountPercent.toFixed(1)}%)`,
        value: `- ${this.fmtMoney(data.currency, data.discountAmount)}`,
        valueColor: COLORS.turquoise,
      },
      {
        label: 'Final Net Payable Amount',
        value: this.fmtMoney(data.currency, data.netPayable),
        bold: true,
        highlight: true,
        valueColor: COLORS.purple,
      },
      {
        label: 'Financing / Payment Option',
        value: data.financingEligible
          ? data.recommendedTenureMonths
            ? `Financing Eligible (Recommended ${data.recommendedTenureMonths} months)`
            : 'Financing Eligible'
          : 'Direct / Self-Pay',
      },
    ];
    if (data.financingPartner || data.financingPackageName) {
      finRows.push({
        label: 'Financing Partner / Package',
        value: [data.financingPartner, data.financingPackageName].filter(Boolean).join(' - '),
      });
    }
    if (data.financingApplicationStatus) {
      finRows.push({
        label: 'Financing Application Status',
        value: data.financingApplicationStatus,
        bold: true,
        valueColor: COLORS.turquoise,
      });
    }
    drawKvTable(finRows);

    // 5. Lifecycle Timestamps
    drawSectionHeading('5. AUTHORITATIVE LIFECYCLE TIMESTAMPS', COLORS.turquoise);
    drawKvTable([
      { label: 'Offer Created', value: this.fmtUtc(data.createdAt) },
      { label: 'Dispatched to Patient', value: this.fmtUtc(data.dispatchedAt) },
      { label: 'Offer Expiration (Valid Until)', value: this.fmtUtc(data.validUntil) },
      { label: 'Patient Viewed', value: this.fmtUtc(data.patientViewedAt) },
      {
        label: 'Patient Acceptance Timestamp',
        value: this.fmtUtc(data.patientRespondedAt),
        bold: true,
        valueColor: COLORS.turquoise,
      },
    ]);

    // 6. Patient Acceptance Acknowledgment & Clinical Attestation
    drawSectionHeading('6. ACCEPTANCE ACKNOWLEDGMENT & CLINICAL ATTESTATION', COLORS.purple);
    const ackRows: KeyValueRow[] = [
      {
        label: 'Patient Acceptance Recorded',
        value: `Ratified on ${this.fmtUtc(data.patientRespondedAt)}`,
        bold: true,
      },
    ];
    if (data.patientResponseNotes) {
      ackRows.push({ label: 'Patient Acceptance Notes', value: data.patientResponseNotes });
    }
    if (data.acceptanceVerificationHash) {
      ackRows.push({
        label: 'Acceptance Verification Hash (SHA-256)',
        value: data.acceptanceVerificationHash,
      });
    }
    if (data.attestations.length > 0) {
      const latest = data.attestations[0];
      ackRows.push({
        label: 'Clinician Attestation Recorded',
        value: `${this.fmtUtc(latest.attestedAt)}${latest.licenseNumber ? ` (Lic: ${latest.licenseNumber})` : ''}`,
        bold: true,
      });
      if (latest.statement) {
        ackRows.push({ label: 'Attestation Statement', value: latest.statement });
      }
      if (latest.digitalSignatureHash) {
        ackRows.push({ label: 'Attestation Signature Hash', value: latest.digitalSignatureHash });
      }
    } else {
      ackRows.push({
        label: 'Clinician Attestation',
        value: 'No separate attestation record attached',
      });
    }
    drawKvTable(ackRows);

    if (data.termsAndConditions) {
      drawTextBox('FACILITY TERMS & CONDITIONS', data.termsAndConditions, COLORS.mutedText, COLORS.altRowBg);
    }

    // 7. Mandatory Legal & Clinical Disclosure
    const disclosure =
      'IMPORTANT DISCLOSURE: Acceptance of this treatment offer acknowledges the proposed clinical plan and cost estimate only. ' +
      'Offer acceptance does not constitute financing approval, insurance authorization, payment confirmation, or clinical treatment consent.';
    drawTextBox('REGULATORY & CLINICAL DISCLOSURE', disclosure, COLORS.purple, COLORS.disclosureBg);

    // Draw consistent footer and page numbers on every page
    const totalPages = pages.length;
    for (let i = 0; i < totalPages; i++) {
      const pCanvas = pages[i];
      pCanvas.drawLine(marginX, 38, pageW - marginX, 38, COLORS.border, 0.55);
      pCanvas.drawText(
        `CareID Authoritative Record  |  ${data.offerNumber}  |  Generated ${this.fmtUtc(data.generatedAt)}`,
        marginX,
        24,
        7.5,
        COLORS.mutedText,
        false,
      );
      pCanvas.drawRightAlignedText(
        `Page ${i + 1} of ${totalPages}`,
        pageW - marginX,
        24,
        7.5,
        COLORS.purple,
        true,
      );
    }

    return PdfCanvas.buildMultiPagePdf(
      pages.map((p) => p.toStreamString()),
      logo,
    );
  }
}
