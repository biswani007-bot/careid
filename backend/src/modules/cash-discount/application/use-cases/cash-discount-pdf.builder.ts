/**
 * Styled CareID Cash Discount Approval PDF 1.4 Builder
 * Zero-dependency vector & typography PDF generator.
 */

export interface CashDiscountPdfData {
  requestNumber: string;
  verificationId: string;
  generatedAt: string;
  status: string;
  termsAcceptanceStatus: string;
  patientName: string;
  patientNumber: string;
  doctorName: string;
  doctorSpecialty?: string | null;
  facilityName: string;
  procedureName: string;
  procedureCode?: string | null;
  originalPriceFormatted: string;
  discountPercentFormatted: string;
  discountAmountFormatted: string;
  finalPayableFormatted: string;
  approvalDate: string;
  paymentPreference: string;
  paymentStatus: string;
}

function esc(raw: string): string {
  return String(raw || '')
    .replace(/[^\x20-\x7E]/g, ' ')
    .replace(/\\/g, '\\\\')
    .replace(/\(/g, '\\(')
    .replace(/\)/g, '\\)');
}

function txt(
  x: number,
  y: number,
  text: string,
  size: number,
  bold = false,
  rgb: [number, number, number] = [0.043, 0.11, 0.188],
): string {
  const font = bold ? '/F2' : '/F1';
  return `BT\n${rgb[0]} ${rgb[1]} ${rgb[2]} rg\n${font} ${size} Tf\n${x.toFixed(2)} ${y.toFixed(2)} Td\n(${esc(text)}) Tj\nET\n`;
}

function rightTxt(
  rightX: number,
  y: number,
  text: string,
  size: number,
  bold = false,
  rgb: [number, number, number] = [0.043, 0.11, 0.188],
): string {
  const approxWidth = text.length * size * (bold ? 0.56 : 0.51);
  return txt(Math.max(50, rightX - approxWidth), y, text, size, bold, rgb);
}

function fillRect(
  x: number,
  y: number,
  w: number,
  h: number,
  rgb: [number, number, number],
): string {
  return `${rgb[0]} ${rgb[1]} ${rgb[2]} rg\n${x.toFixed(2)} ${y.toFixed(2)} ${w.toFixed(2)} ${h.toFixed(2)} re f\n`;
}

function strokeRect(
  x: number,
  y: number,
  w: number,
  h: number,
  rgb: [number, number, number],
  lineWidth = 0.8,
): string {
  return `${lineWidth} w\n${rgb[0]} ${rgb[1]} ${rgb[2]} RG\n${x.toFixed(2)} ${y.toFixed(2)} ${w.toFixed(2)} ${h.toFixed(2)} re S\n`;
}

export function buildStyledCashDiscountApprovalPdf(data: CashDiscountPdfData): Buffer {
  const pageW = 595.28;
  const pageH = 841.89;
  const margin = 44;
  const contentW = pageW - margin * 2;

  const purple: [number, number, number] = [0.157, 0.0, 0.427]; // #28006D
  const cyan: [number, number, number] = [0.0, 0.412, 0.42]; // #00696B
  const brightCyan: [number, number, number] = [0.337, 0.961, 0.973]; // #56F5F8
  const softBlue: [number, number, number] = [0.937, 0.957, 1.0]; // #EFF4FF
  const softTeal: [number, number, number] = [0.902, 1.0, 0.98]; // #E6FFFA
  const borderGray: [number, number, number] = [0.85, 0.87, 0.92];
  const muted: [number, number, number] = [0.36, 0.34, 0.42];
  const white: [number, number, number] = [1, 1, 1];

  let s = '';

  // Clean white page base
  s += fillRect(0, 0, pageW, pageH, white);

  // Top Header Banner (Purple #28006D + Cyan accent strip)
  s += fillRect(0, pageH - 110, pageW, 110, purple);
  s += fillRect(0, pageH - 114, pageW, 4, brightCyan);

  // CareID Logo Mark & Wordmark in Header
  s += fillRect(margin, pageH - 66, 34, 34, brightCyan);
  s += txt(margin + 9, pageH - 55, 'ID', 14, true, purple);
  s += txt(margin + 46, pageH - 47, 'CareID', 20, true, white);
  s += txt(margin + 46, pageH - 63, 'Cash Discount Approval', 12, false, brightCyan);

  // Header Right: Request Reference & Generation Date
  s += rightTxt(pageW - margin, pageH - 47, data.requestNumber, 13, true, white);
  s += rightTxt(
    pageW - margin,
    pageH - 63,
    `Generated: ${data.generatedAt.split('T')[0]}`,
    9,
    false,
    [0.85, 0.88, 0.98],
  );

  // Section 1: Approval Status Banner
  let y = pageH - 134;
  s += fillRect(margin, y - 54, contentW, 54, softTeal);
  s += strokeRect(margin, y - 54, contentW, 54, [0.7, 0.92, 0.89], 0.9);
  s += fillRect(margin + 14, y - 34, 84, 22, cyan);
  s += txt(margin + 27, y - 27, data.status, 10, true, white);
  s += txt(margin + 112, y - 23, 'Doctor Discount Approval Issued', 11, true, cyan);
  s += txt(
    margin + 112,
    y - 40,
    `Final Terms Status: ${data.termsAcceptanceStatus}`,
    9.5,
    false,
    [0.12, 0.25, 0.28],
  );

  // Section 2: Patient & Provider Details Card
  y -= 74;
  s += fillRect(margin, y - 132, contentW, 132, white);
  s += strokeRect(margin, y - 132, contentW, 132, borderGray, 0.9);
  s += fillRect(margin, y - 28, contentW, 28, softBlue);
  s += txt(margin + 14, y - 18, 'Patient & Provider Details', 11, true, purple);

  const detailRows: [string, string][] = [
    ['Patient Name', `${data.patientName} (${data.patientNumber})`],
    [
      'Attending Doctor',
      `${data.doctorName}${data.doctorSpecialty ? ` • ${data.doctorSpecialty}` : ''}`,
    ],
    ['Facility', data.facilityName],
    [
      'Treatment / Procedure',
      `${data.procedureName}${data.procedureCode ? ` (${data.procedureCode})` : ''}`,
    ],
  ];
  let rowY = y - 48;
  for (const [label, value] of detailRows) {
    s += txt(margin + 14, rowY, label, 9.5, false, muted);
    s += rightTxt(pageW - margin - 14, rowY, value, 9.5, true);
    rowY -= 21;
  }

  // Section 3: Financial Summary Table
  y -= 152;
  s += fillRect(margin, y - 152, contentW, 152, white);
  s += strokeRect(margin, y - 152, contentW, 152, borderGray, 0.9);
  s += fillRect(margin, y - 28, contentW, 28, softBlue);
  s += txt(margin + 14, y - 18, 'Financial Summary', 11, true, purple);
  s += rightTxt(pageW - margin - 14, y - 18, 'Amount', 10, true, purple);

  // Table row 1
  s += txt(margin + 14, y - 50, 'Original Reference Price', 10, false);
  s += rightTxt(pageW - margin - 14, y - 50, data.originalPriceFormatted, 10, true);
  s += strokeRect(margin + 14, y - 62, contentW - 28, 0.4, borderGray, 0.5);

  // Table row 2
  s += txt(
    margin + 14,
    y - 80,
    `Approved Discount (${data.discountPercentFormatted})`,
    10,
    false,
    cyan,
  );
  s += rightTxt(
    pageW - margin - 14,
    y - 80,
    `- ${data.discountAmountFormatted}`,
    10,
    true,
    cyan,
  );

  // Highlighted Final Payable Row
  s += fillRect(margin + 10, y - 138, contentW - 20, 42, softBlue);
  s += strokeRect(margin + 10, y - 138, contentW - 20, 42, [0.76, 0.83, 0.98], 0.9);
  s += txt(margin + 22, y - 122, 'Final Payable Amount', 12, true, purple);
  s += rightTxt(pageW - margin - 22, y - 122, data.finalPayableFormatted, 14, true, cyan);

  // Section 4: Approval & Payment Information
  y -= 172;
  s += fillRect(margin, y - 138, contentW, 138, white);
  s += strokeRect(margin, y - 138, contentW, 138, borderGray, 0.9);
  s += fillRect(margin, y - 28, contentW, 28, softBlue);
  s += txt(margin + 14, y - 18, 'Approval & Payment Information', 11, true, purple);

  const infoRows: [string, string][] = [
    ['Approval Date', data.approvalDate],
    ['Final Terms Acceptance', data.termsAcceptanceStatus],
    ['Payment Preference', data.paymentPreference],
    ['Payment Status', data.paymentStatus],
  ];
  let infoY = y - 48;
  for (const [label, value] of infoRows) {
    s += txt(margin + 14, infoY, label, 9.5, false, muted);
    s += rightTxt(
      pageW - margin - 14,
      infoY,
      value,
      9.5,
      true,
      label === 'Payment Status' ? purple : [0.043, 0.11, 0.188],
    );
    infoY -= 21;
  }

  // Disclaimer Box
  y -= 154;
  s += fillRect(margin, y - 40, contentW, 40, [0.98, 0.97, 1.0]);
  s += strokeRect(margin, y - 40, contentW, 40, borderGray, 0.7);
  s += txt(
    margin + 12,
    y - 16,
    'Important Notice: Doctor approval is not payment confirmation, financing approval,',
    8.5,
    true,
    muted,
  );
  s += txt(
    margin + 12,
    y - 29,
    'clinical clearance, or appointment confirmation. Payment and scheduling remain separate.',
    8.5,
    false,
    muted,
  );

  // Verification Footer
  s += strokeRect(margin, 64, contentW, 0.5, borderGray, 0.6);
  s += txt(
    margin,
    48,
    `Document Ref: ${data.requestNumber}   |   Verification ID: ${data.verificationId}`,
    8.5,
    true,
    purple,
  );
  s += txt(
    margin,
    34,
    `Generated: ${data.generatedAt}   |   Confidential Patient Financial Document - For authorized recipient use only.`,
    8,
    false,
    muted,
  );

  const streamBuffer = Buffer.from(s, 'latin1');
  const body: string[] = [
    '1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n',
    '2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n',
    `3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${pageW} ${pageH}] /Resources << /Font << /F1 4 0 R /F2 5 0 R >> >> /Contents 6 0 R >>\nendobj\n`,
    '4 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n',
    '5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>\nendobj\n',
    `6 0 obj\n<< /Length ${streamBuffer.length} >>\nstream\n${s}endstream\nendobj\n`,
  ];

  let pdf = '%PDF-1.4\n';
  const offsets: number[] = [0];
  let offset = Buffer.byteLength(pdf, 'latin1');
  for (const obj of body) {
    offsets.push(offset);
    offset += Buffer.byteLength(obj, 'latin1');
    pdf += obj;
  }

  const startxref = offset;
  let xref = `xref\n0 ${body.length + 1}\n0000000000 65535 f \n`;
  for (let i = 1; i <= body.length; i++) {
    xref += `${String(offsets[i]).padStart(10, '0')} 00000 n \n`;
  }
  const trailer = `trailer\n<< /Size ${body.length + 1} /Root 1 0 R >>\nstartxref\n${startxref}\n%%EOF\n`;
  return Buffer.from(pdf + xref + trailer, 'latin1');
}
