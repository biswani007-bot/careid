/**
 * Clinical PDF Builder
 * Health Vault 360 / CareID Enterprise Backend
 *
 * Lightweight, zero-dependency, standard PDF 1.4 binary document generator.
 * Produces compliant PDF documents for prescriptions and unified medical records.
 */

import * as fs from 'fs';
import * as path from 'path';
import {
  PdfCanvas,
  type PdfImageXObject,
  type RgbColor,
} from '../../modules/financing/application/utils/pdf-layout.helper';

export interface PdfTextLine {
  text: string;
  bold?: boolean;
  size?: number;
  indent?: number;
}

export class ClinicalPdfBuilder {
  /**
   * Formats structured JSON or plain-text clinical notes into safe readable PDF lines,
   * omitting technical schema/OCR metadata.
   */
  public static formatClinicalNotesText(raw?: string | null): string | null {
    if (!raw || typeof raw !== 'string') return null;
    const trimmed = raw.trim();
    if (!trimmed) return null;
    if (!trimmed.startsWith('{')) {
      return trimmed.replace(/\[OCR-VERIFIED:[^\]]+\]/g, '').replace(/\s+/g, ' ').trim();
    }
    try {
      const obj = JSON.parse(trimmed);
      if (!obj || typeof obj !== 'object' || Array.isArray(obj)) return trimmed;
      const skip = new Set(['schemaVersion', 'source', 'verifiedByClinician', 'ocrJobId', 'attachmentId']);
      const parts: string[] = [];
      for (const [k, v] of Object.entries(obj)) {
        if (skip.has(k) || v === null || v === undefined) continue;
        if (k === 'additionalFields' && Array.isArray(v)) {
          const list = v
            .filter((x: any) => x?.label && x?.value)
            .slice(0, 6)
            .map((x: any) => `${x.label}: ${x.value}`)
            .join('; ');
          if (list) parts.push(list);
        } else if (k === 'extractedFields' && typeof v === 'object') {
          continue;
        } else if (typeof v === 'string' && v.trim()) {
          parts.push(`${k}: ${v.trim()}`);
        }
      }
      return parts.join(' | ') || null;
    } catch {
      return trimmed;
    }
  }

  /**
   * Word-wraps a single line of text to fit within the printable page width.
   */
  private static wrapText(text: string, maxChars: number): string[] {
    const clean = String(text || '').replace(/\r?\n/g, ' ').trim();
    if (!clean) return [];
    if (clean.length <= maxChars) return [clean];
    const words = clean.split(/\s+/);
    const lines: string[] = [];
    let current = '';
    for (const word of words) {
      if (!current) {
        if (word.length > maxChars) {
          for (let i = 0; i < word.length; i += maxChars) {
            lines.push(word.slice(i, i + maxChars));
          }
        } else {
          current = word;
        }
      } else if (current.length + 1 + word.length <= maxChars) {
        current += ` ${word}`;
      } else {
        lines.push(current);
        if (word.length > maxChars) {
          for (let i = 0; i < word.length; i += maxChars) {
            const chunk = word.slice(i, i + maxChars);
            if (chunk.length === maxChars) lines.push(chunk);
            else current = chunk;
          }
          if (word.length % maxChars === 0) current = '';
        } else {
          current = word;
        }
      }
    }
    if (current) lines.push(current);
    return lines;
  }

  /**
   * Generates a valid multi-page standard PDF 1.4 binary buffer from structured sections.
   */
  public static buildPdf(
    title: string,
    sections: { heading?: string; lines: PdfTextLine[] }[],
    options?: { subtitle?: string; footerPrefix?: string },
  ): Buffer {
    const pageStreams: string[] = [];
    let contentStream = 'BT\n';
    let y = 785;

    const startPage = (isContinuation: boolean) => {
      contentStream = 'BT\n';
      y = 785;
      contentStream += `/F2 ${isContinuation ? 12 : 15} Tf\n`;
      contentStream += `50 ${y} Td\n`;
      contentStream += `(${this.escapePdfText(isContinuation ? `${title} (Continued)` : title)}) Tj\n`;
      contentStream += `-50 -${y} Td\n`;
      y -= isContinuation ? 18 : 24;

      const subtitleText =
        options?.subtitle ||
        `CareID Health Network - Generated: ${new Date().toUTCString()} - Confidential Medical Record`;
      contentStream += '/F1 8 Tf\n';
      contentStream += `50 ${y} Td\n`;
      contentStream += `(${this.escapePdfText(subtitleText)}) Tj\n`;
      contentStream += `-50 -${y} Td\n`;
      y -= 20;
    };

    const finishPage = (pageNum: number) => {
      const footerPrefix =
        options?.footerPrefix ||
        'CareID Digital Clinical System - Confidential Medical Record';
      contentStream += '/F1 8 Tf\n';
      contentStream += '50 38 Td\n';
      contentStream += `(${this.escapePdfText(`${footerPrefix} - Page ${pageNum}`)}) Tj\n`;
      contentStream += '-50 -38 Td\n';
      contentStream += 'ET\n';
      pageStreams.push(contentStream);
    };

    startPage(false);

    for (const section of sections) {
      if (!section) continue;
      if (y < 90) {
        finishPage(pageStreams.length + 1);
        startPage(true);
      }

      if (section.heading) {
        y -= 5;
        contentStream += '/F2 11 Tf\n';
        contentStream += `50 ${y} Td\n`;
        contentStream += `(${this.escapePdfText(section.heading)}) Tj\n`;
        contentStream += `-50 -${y} Td\n`;
        y -= 15;
      }

      for (const line of section.lines || []) {
        const fontName = line.bold ? '/F2' : '/F1';
        const fontSize = line.size || 9;
        const indent = line.indent || 0;
        const xPos = 50 + indent;
        const maxChars = Math.max(42, Math.floor((495 - indent) / (fontSize * 0.53)));
        const wrapped = this.wrapText(line.text, maxChars);

        for (const chunk of wrapped) {
          if (y < 62) {
            finishPage(pageStreams.length + 1);
            startPage(true);
          }
          contentStream += `${fontName} ${fontSize} Tf\n`;
          contentStream += `${xPos} ${y} Td\n`;
          contentStream += `(${this.escapePdfText(chunk)}) Tj\n`;
          contentStream += `-${xPos} -${y} Td\n`;
          y -= fontSize + 5;
        }
      }
      y -= 7;
    }

    finishPage(pageStreams.length + 1);

    // Object layout:
    // 1: Catalog, 2: Pages, 3: Font F1, 4: Font F2
    // For each page i (0..N-1): PageObj = 5 + i*2, ContentObj = 6 + i*2
    const pageObjIds = pageStreams.map((_, i) => 5 + i * 2);
    const body: string[] = [
      '1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n',
      `2 0 obj\n<< /Type /Pages /Kids [${pageObjIds.map((id) => `${id} 0 R`).join(' ')}] /Count ${pageStreams.length} >>\nendobj\n`,
      '3 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n',
      '4 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>\nendobj\n',
    ];

    pageStreams.forEach((streamText, i) => {
      const pageObjId = 5 + i * 2;
      const contentObjId = 6 + i * 2;
      const streamLength = Buffer.byteLength(streamText, 'latin1');
      body.push(
        `${pageObjId} 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595.28 841.89] /Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> /Contents ${contentObjId} 0 R >>\nendobj\n`,
      );
      body.push(
        `${contentObjId} 0 obj\n<< /Length ${streamLength} >>\nstream\n${streamText}endstream\nendobj\n`,
      );
    });

    let pdf = '%PDF-1.4\n';
    const offsets: number[] = [0];
    let currentOffset = Buffer.byteLength(pdf, 'latin1');

    for (const obj of body) {
      offsets.push(currentOffset);
      currentOffset += Buffer.byteLength(obj, 'latin1');
      pdf += obj;
    }

    const startxref = currentOffset;
    let xref = `xref\n0 ${body.length + 1}\n0000000000 65535 f \n`;
    for (let i = 1; i <= body.length; i++) {
      xref += `${String(offsets[i]).padStart(10, '0')} 00000 n \n`;
    }
    pdf += xref;
    pdf += `trailer\n<< /Size ${body.length + 1} /Root 1 0 R >>\nstartxref\n${startxref}\n%%EOF\n`;

    return Buffer.from(pdf, 'latin1');
  }

  private static cachedCareIdLogo: PdfImageXObject | null | undefined;

  private static getCareIdLogo(): PdfImageXObject | null {
    if (this.cachedCareIdLogo !== undefined) {
      return this.cachedCareIdLogo;
    }
    const candidates = [
      path.resolve(__dirname, '../../modules/financing/assets/careid-logo.png'),
      path.resolve(process.cwd(), 'src/modules/financing/assets/careid-logo.png'),
      path.resolve(process.cwd(), 'dist/modules/financing/assets/careid-logo.png'),
      path.resolve(process.cwd(), 'dist/src/modules/financing/assets/careid-logo.png'),
    ];
    for (const candidate of candidates) {
      try {
        if (fs.existsSync(candidate)) {
          const decoded = PdfCanvas.decodePngToPdfRgbXObject(fs.readFileSync(candidate));
          if (decoded) {
            this.cachedCareIdLogo = decoded;
            return decoded;
          }
        }
      } catch {
        // Continue to next candidate
      }
    }
    this.cachedCareIdLogo = null;
    return null;
  }

  private static buildMultiPageCanvasPdf(
    pageStreams: string[],
    logo: PdfImageXObject | null,
  ): Buffer {
    const objects: Array<{ id: number; body: string | Buffer }> = [];
    let nextId = 1;
    const alloc = () => nextId++;

    const catalogId = alloc();
    const pagesId = alloc();
    const fontRegularId = alloc();
    const fontBoldId = alloc();
    const imageId = logo ? alloc() : null;

    const pageIds: number[] = [];
    const contentIds: number[] = [];
    for (let i = 0; i < pageStreams.length; i++) {
      pageIds.push(alloc());
      contentIds.push(alloc());
    }

    objects.push({
      id: catalogId,
      body: `${catalogId} 0 obj\n<< /Type /Catalog /Pages ${pagesId} 0 R >>\nendobj\n`,
    });
    objects.push({
      id: pagesId,
      body: `${pagesId} 0 obj\n<< /Type /Pages /Kids [${pageIds.map((id) => `${id} 0 R`).join(' ')}] /Count ${pageIds.length} >>\nendobj\n`,
    });
    objects.push({
      id: fontRegularId,
      body: `${fontRegularId} 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n`,
    });
    objects.push({
      id: fontBoldId,
      body: `${fontBoldId} 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>\nendobj\n`,
    });

    if (logo && imageId !== null) {
      const head = Buffer.from(
        `${imageId} 0 obj\n<< /Type /XObject /Subtype /Image /Width ${logo.width} /Height ${logo.height} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode /Length ${logo.deflatedRgb.length} >>\nstream\n`,
        'latin1',
      );
      const tail = Buffer.from('\nendstream\nendobj\n', 'latin1');
      objects.push({ id: imageId, body: Buffer.concat([head, logo.deflatedRgb, tail]) });
    }

    const xObjPart = imageId !== null ? ` /XObject << /Im1 ${imageId} 0 R >>` : '';
    for (let i = 0; i < pageStreams.length; i++) {
      const pId = pageIds[i];
      const cId = contentIds[i];
      const streamBuf = Buffer.from(pageStreams[i], 'latin1');
      objects.push({
        id: pId,
        body: `${pId} 0 obj\n<< /Type /Page /Parent ${pagesId} 0 R /MediaBox [0 0 ${PdfCanvas.A4_WIDTH.toFixed(2)} ${PdfCanvas.A4_HEIGHT.toFixed(2)}] /Resources << /Font << /F1 ${fontRegularId} 0 R /F2 ${fontBoldId} 0 R >>${xObjPart} >> /Contents ${cId} 0 R >>\nendobj\n`,
      });
      objects.push({
        id: cId,
        body: `${cId} 0 obj\n<< /Length ${streamBuf.length} >>\nstream\n${pageStreams[i]}endstream\nendobj\n`,
      });
    }

    objects.sort((a, b) => a.id - b.id);
    const chunks: Buffer[] = [Buffer.from('%PDF-1.4\n', 'latin1')];
    const offsets: number[] = [0];
    let pos = chunks[0].length;
    for (const obj of objects) {
      offsets[obj.id] = pos;
      const buf = typeof obj.body === 'string' ? Buffer.from(obj.body, 'latin1') : obj.body;
      chunks.push(buf);
      pos += buf.length;
    }
    const xrefStart = pos;
    let xref = `xref\n0 ${objects.length + 1}\n0000000000 65535 f \n`;
    for (let id = 1; id <= objects.length; id++) {
      xref += `${String(offsets[id] || 0).padStart(10, '0')} 00000 n \n`;
    }
    xref += `trailer\n<< /Size ${objects.length + 1} /Root ${catalogId} 0 R >>\nstartxref\n${xrefStart}\n%%EOF\n`;
    chunks.push(Buffer.from(xref, 'latin1'));
    return Buffer.concat(chunks);
  }

  /**
   * Builds a clean, hospital-grade A4 digital prescription PDF using CareID branding.
   * Presentation-only: does not add QR codes, verification links, or synthetic data.
   */
  public static generatePrescriptionPdf(data: {
    prescriptionId: string;
    rxNumber: string;
    issuedAt: string;
    title?: string | null;
    diagnosis?: string | null;
    diagnosisCode?: string | null;
    patient: {
      id?: string | null;
      patientNumber?: string | null;
      fullName?: string | null;
      phone?: string | null;
      email?: string | null;
      gender?: string | null;
      dateOfBirth?: string | null;
    };
    prescriber: {
      fullName?: string | null;
      specialization?: string | null;
      licenseNumber?: string | null;
      providerIdentifier?: string | null;
      verifiedBy?: string | null;
    };
    facilityName?: string | null;
    medications: Array<{
      name: string;
      strength?: string;
      form?: string;
      route?: string;
      dosage?: string;
      frequency?: string;
      duration?: string;
      instructions?: string;
    }>;
    instructions?: string | null;
    refillCount: number;
    maxRefills?: number | null;
    status: string;
    disclaimer?: string;
  }): Buffer {
    const W = PdfCanvas.A4_WIDTH; // 595.28
    const H = PdfCanvas.A4_HEIGHT; // 841.89
    const M = 38; // balanced print margin
    const CW = W - M * 2; // 519.28 content width

    // Premium CareID Clinical Palette (Deep Purple + Clinical Teal)
    const DEEP_PURPLE: RgbColor = { r: 0.157, g: 0.0, b: 0.427 }; // #28006D
    const PURPLE: RgbColor = { r: 0.357, g: 0.078, b: 0.722 }; // #5B14B8
    const TEAL: RgbColor = { r: 0.0, g: 0.416, b: 0.376 }; // #006A60
    const TEAL_LIGHT: RgbColor = { r: 0.051, g: 0.58, b: 0.533 }; // #0D9488
    const TEAL_BG: RgbColor = { r: 0.922, g: 0.976, b: 0.969 }; // #EBF9F7
    const LAVENDER_BG: RgbColor = { r: 0.965, g: 0.949, b: 0.992 }; // #F6F2FD
    const LAVENDER_MID: RgbColor = { r: 0.925, g: 0.894, b: 0.98 }; // #ECE4FA
    const ALT_ROW: RgbColor = { r: 0.984, g: 0.978, b: 0.996 }; // #FBF9FE
    const WHITE: RgbColor = { r: 1, g: 1, b: 1 };
    const TEXT: RgbColor = { r: 0.102, g: 0.114, b: 0.149 }; // #1A1D26
    const MUTED: RgbColor = { r: 0.38, g: 0.357, b: 0.435 }; // #615B6F
    const LABEL: RgbColor = { r: 0.47, g: 0.443, b: 0.525 }; // #787186
    const BORDER: RgbColor = { r: 0.855, g: 0.82, b: 0.91 }; // #DAD1E8
    const DIVIDER: RgbColor = { r: 0.91, g: 0.886, b: 0.945 }; // #E8E2F1
    const AMBER_BG: RgbColor = { r: 1, g: 0.976, b: 0.902 }; // #FFF9E6
    const AMBER_TEXT: RgbColor = { r: 0.573, g: 0.251, b: 0.055 }; // #92400E

    const logo = this.getCareIdLogo();
    const pages: PdfCanvas[] = [];
    let c = new PdfCanvas();
    let y = H - M;

    const drawGradientBar = (x: number, barY: number, width: number, height: number, steps = 28) => {
      const sw = width / steps;
      for (let i = 0; i < steps; i++) {
        const t = i / (steps - 1);
        const col: RgbColor = {
          r: DEEP_PURPLE.r + (TEAL_LIGHT.r - DEEP_PURPLE.r) * t,
          g: DEEP_PURPLE.g + (TEAL_LIGHT.g - DEEP_PURPLE.g) * t,
          b: DEEP_PURPLE.b + (TEAL_LIGHT.b - DEEP_PURPLE.b) * t,
        };
        c.fillRect(x + i * sw, barY, sw + 0.5, height, col);
      }
    };

    const formatIssuedDate = (raw?: string | null): string => {
      if (!raw) return 'Not recorded';
      const d = new Date(raw);
      if (Number.isNaN(d.getTime())) return String(raw).slice(0, 10);
      return d.toISOString().slice(0, 10);
    };

    const formatDobAge = (raw?: string | null): string => {
      if (!raw) return 'Not recorded';
      const d = new Date(raw);
      if (Number.isNaN(d.getTime())) return String(raw).slice(0, 10);
      const dobStr = d.toISOString().slice(0, 10);
      const ref = data.issuedAt ? new Date(data.issuedAt) : new Date();
      let age = ref.getUTCFullYear() - d.getUTCFullYear();
      const mDiff = ref.getUTCMonth() - d.getUTCMonth();
      if (mDiff < 0 || (mDiff === 0 && ref.getUTCDate() < d.getUTCDate())) {
        age--;
      }
      return age >= 0 && age < 130 ? `${dobStr}  (${age} yrs)` : dobStr;
    };

    const issuedDateStr = formatIssuedDate(data.issuedAt);
    const statusUpper = String(data.status || 'ACTIVE').toUpperCase();
    const isPositiveStatus = ['ACTIVE', 'VERIFIED', 'COMPLETED', 'DISPENSED', 'COLLECTED'].includes(statusUpper);

    const drawHeader = (isContinuation: boolean) => {
      // Top purple-to-teal gradient ribbon
      drawGradientBar(0, H - 10, W, 10);

      // Soft lavender header wash
      const headerTop = H - 10;
      const headerH = isContinuation ? 56 : 82;
      const headerBottom = headerTop - headerH;
      c.fillRect(0, headerBottom, W, headerH, LAVENDER_BG);

      // Prominent CareID logo + title
      if (logo) {
        const logoH = isContinuation ? 26 : 38;
        const logoW = Math.min(145, logoH * (logo.width / logo.height));
        const logoY = headerBottom + (headerH - logoH) / 2;
        c.drawImage(M, logoY, logoW, logoH, 'Im1');
        // Subtle vertical divider between logo and title
        const divX = M + logoW + 12;
        c.drawLine(divX, headerBottom + 14, divX, headerTop - 14, BORDER, 0.8);
        c.drawText(
          'CAREID CLINICAL PRESCRIPTION',
          divX + 12,
          headerBottom + (isContinuation ? 29 : 44),
          isContinuation ? 10.5 : 12.5,
          DEEP_PURPLE,
          true,
        );
        if (!isContinuation) {
          c.drawText(
            data.facilityName ? data.facilityName.trim() : 'Electronic Medical Prescription',
            divX + 12,
            headerBottom + 29,
            8.5,
            TEAL,
            true,
          );
          c.drawText(
            'Hospital-Grade Digital Clinical Order',
            divX + 12,
            headerBottom + 16,
            7.5,
            MUTED,
            false,
          );
        } else {
          c.drawText('Continuation Sheet', divX + 12, headerBottom + 17, 7.8, MUTED, false);
        }
      } else {
        c.drawText(
          'CAREID CLINICAL PRESCRIPTION',
          M,
          headerBottom + (isContinuation ? 29 : 44),
          isContinuation ? 11.5 : 14,
          DEEP_PURPLE,
          true,
        );
        if (!isContinuation) {
          c.drawText(
            data.facilityName ? data.facilityName.trim() : 'Electronic Medical Prescription',
            M,
            headerBottom + 28,
            8.5,
            TEAL,
            true,
          );
        }
      }

      // Right-aligned RX Number, Issued Date, and Status pill
      c.drawRightAlignedText(
        data.rxNumber || 'RX',
        W - M,
        headerBottom + (isContinuation ? 31 : 51),
        isContinuation ? 11.5 : 14.5,
        PURPLE,
        true,
      );
      c.drawRightAlignedText(
        `Issued: ${issuedDateStr}`,
        W - M,
        headerBottom + (isContinuation ? 17 : 36),
        8.5,
        TEXT,
        false,
      );
      if (!isContinuation) {
        const pillText = statusUpper;
        const pillW = Math.max(62, PdfCanvas.estimateTextWidth(pillText, 7.6, true) + 18);
        const pillX = W - M - pillW;
        const pillY = headerBottom + 15;
        c.strokeRect(
          pillX,
          pillY,
          pillW,
          15,
          isPositiveStatus ? TEAL : AMBER_TEXT,
          0.7,
          isPositiveStatus ? TEAL_BG : AMBER_BG,
        );
        c.drawText(
          pillText,
          pillX + (pillW - PdfCanvas.estimateTextWidth(pillText, 7.6, true)) / 2,
          pillY + 4.8,
          7.6,
          isPositiveStatus ? TEAL : AMBER_TEXT,
          true,
        );
      }

      // Crisp bottom accent rule on header
      drawGradientBar(0, headerBottom - 2, W, 2, 20);
      y = headerBottom - 20;
    };

    const drawFooter = (canvas: PdfCanvas, pageNum: number, totalPages: number) => {
      // Minimal bottom purple-to-teal accent line
      const steps = 20;
      const sw = CW / steps;
      for (let i = 0; i < steps; i++) {
        const t = i / (steps - 1);
        const col: RgbColor = {
          r: PURPLE.r + (TEAL_LIGHT.r - PURPLE.r) * t,
          g: PURPLE.g + (TEAL_LIGHT.g - PURPLE.g) * t,
          b: PURPLE.b + (TEAL_LIGHT.b - PURPLE.b) * t,
        };
        canvas.fillRect(M + i * sw, 46, sw + 0.4, 1.2, col);
      }
      canvas.drawText('CareID', M, 31, 8.2, DEEP_PURPLE, true);
      canvas.drawText(
        `  |  ${data.rxNumber || ''}  |  Issued: ${issuedDateStr}  |  Confidential Medical Record`,
        M + PdfCanvas.estimateTextWidth('CareID', 8.2, true),
        31,
        7.5,
        MUTED,
        false,
      );
      canvas.drawRightAlignedText(`Page ${pageNum} of ${totalPages}`, W - M, 31, 7.8, DEEP_PURPLE, true);
      canvas.fillRect(0, 0, W, 8, DEEP_PURPLE);
    };

    const newPage = (isContinuation: boolean) => {
      c = new PdfCanvas();
      pages.push(c);
      drawHeader(isContinuation);
    };

    // Table geometry (519.28 total width)
    const cols = [
      { key: 'num', label: '#', width: 24 },
      { key: 'medicine', label: 'MEDICINE / STRENGTH / FORM', width: 142 },
      { key: 'route', label: 'ROUTE', width: 45 },
      { key: 'dosage', label: 'DOSAGE', width: 52 },
      { key: 'frequency', label: 'FREQUENCY', width: 76 },
      { key: 'duration', label: 'DURATION', width: 52 },
      { key: 'instructions', label: 'INSTRUCTIONS', width: CW - 391 }, // 128.28
    ];

    const drawMedTableHeader = () => {
      const th = 26;
      c.fillRect(M, y - th, CW, th, PURPLE);
      let cx = M;
      for (let i = 0; i < cols.length; i++) {
        const col = cols[i];
        c.drawText(col.label, cx + 6, y - 16.5, 6.8, WHITE, true);
        if (i > 0) {
          c.drawLine(cx, y - th + 4, cx, y - 4, { r: 0.52, g: 0.28, b: 0.84 }, 0.45);
        }
        cx += col.width;
      }
      y -= th;
    };

    const drawLabelValue = (
      x: number,
      rowY: number,
      label: string,
      value: string,
      maxTotalW: number,
    ) => {
      c.drawText(label, x, rowY, 7.3, LABEL, true);
      const labelW = PdfCanvas.estimateTextWidth(`${label}  `, 7.3, true);
      c.drawText(
        PdfCanvas.truncateToWidth(value, Math.max(40, maxTotalW - labelW), 8.2, false),
        x + labelW,
        rowY,
        8.2,
        TEXT,
        false,
      );
    };

    // Start Page 1
    newPage(false);

    // 1. Prescription Reference Bar
    const refH = 28;
    c.strokeRect(M, y - refH, CW, refH, BORDER, 0.7, WHITE);
    c.fillRect(M, y - refH, 3.5, refH, TEAL);
    drawLabelValue(M + 11, y - 17, 'PRESCRIPTION ID:', data.prescriptionId, CW - 160);
    c.drawRightAlignedText(`Issue Date: ${issuedDateStr}`, W - M - 11, y - 17, 8.2, DEEP_PURPLE, true);
    y -= refH + 16;

    // 2. Two-Column Patient & Prescribing Physician Cards
    const gap = 14;
    const cardW = (CW - gap) / 2;
    const cardH = 104;
    const cardHeaderH = 22;

    // Left Card: Patient Information
    c.strokeRect(M, y - cardH, cardW, cardH, BORDER, 0.8, WHITE);
    c.fillRect(M, y - cardHeaderH, cardW, cardHeaderH, LAVENDER_MID);
    c.fillRect(M, y - cardHeaderH, 3.5, cardHeaderH, PURPLE);
    c.drawText('PATIENT INFORMATION', M + 11, y - 14.5, 7.6, DEEP_PURPLE, true);

    c.drawText(
      PdfCanvas.truncateToWidth(data.patient.fullName || 'Not recorded', cardW - 22, 11.5, true),
      M + 11,
      y - 40,
      11.5,
      TEXT,
      true,
    );
    c.drawLine(M + 11, y - 47, M + cardW - 11, y - 47, DIVIDER, 0.6);
    const patIdDisplay = data.patient.patientNumber || data.patient.id || 'Not recorded';
    drawLabelValue(M + 11, y - 61, 'PATIENT ID:', patIdDisplay, cardW - 22);
    drawLabelValue(M + 11, y - 76, 'DOB / AGE:', formatDobAge(data.patient.dateOfBirth), cardW - 22);
    drawLabelValue(M + 11, y - 91, 'GENDER:', data.patient.gender || 'Not recorded', cardW - 22);

    // Right Card: Prescribing Physician
    const rxCardX = M + cardW + gap;
    c.strokeRect(rxCardX, y - cardH, cardW, cardH, BORDER, 0.8, WHITE);
    c.fillRect(rxCardX, y - cardHeaderH, cardW, cardHeaderH, TEAL_BG);
    c.fillRect(rxCardX, y - cardHeaderH, 3.5, cardHeaderH, TEAL);
    c.drawText('PRESCRIBING PHYSICIAN', rxCardX + 11, y - 14.5, 7.6, TEAL, true);

    c.drawText(
      PdfCanvas.truncateToWidth(data.prescriber.fullName || 'Not recorded', cardW - 22, 11.5, true),
      rxCardX + 11,
      y - 40,
      11.5,
      TEXT,
      true,
    );
    c.drawLine(rxCardX + 11, y - 47, rxCardX + cardW - 11, y - 47, DIVIDER, 0.6);
    drawLabelValue(rxCardX + 11, y - 61, 'SPECIALIZATION:', data.prescriber.specialization || 'Not recorded', cardW - 22);
    drawLabelValue(rxCardX + 11, y - 76, 'REG / LICENSE:', data.prescriber.licenseNumber || 'Not recorded', cardW - 22);
    drawLabelValue(rxCardX + 11, y - 91, 'PROVIDER ID:', data.prescriber.providerIdentifier || 'Not recorded', cardW - 22);

    y -= cardH + 16;

    // 3. Facility Row (ONLY rendered when actually stored on the prescription)
    if (data.facilityName && data.facilityName.trim()) {
      const fh = 26;
      c.strokeRect(M, y - fh, CW, fh, BORDER, 0.7, TEAL_BG);
      c.fillRect(M, y - fh, 3.5, fh, TEAL);
      c.drawText('FACILITY', M + 11, y - 16, 7.5, TEAL, true);
      c.drawText(
        PdfCanvas.truncateToWidth(data.facilityName.trim(), CW - 86, 9, true),
        M + 64,
        y - 16,
        9,
        TEXT,
        true,
      );
      y -= fh + 14;
    }

    // 4. Diagnosis & Order Summary Card
    const hasTitle = Boolean(data.title && data.title.trim());
    const hasDiag = Boolean(data.diagnosis && data.diagnosis.trim());
    const hasDiagCode = Boolean(data.diagnosisCode && data.diagnosisCode.trim());
    if (hasTitle || hasDiag || hasDiagCode) {
      const diagItems: Array<{ label: string; value: string }> = [];
      if (hasTitle) diagItems.push({ label: 'PRESCRIPTION TITLE:', value: data.title!.trim() });
      if (hasDiag || hasDiagCode) {
        const diagVal = [
          hasDiag ? data.diagnosis!.trim() : '',
          hasDiagCode ? `(${data.diagnosisCode!.trim()})` : '',
        ]
          .filter(Boolean)
          .join(' ');
        diagItems.push({ label: 'DIAGNOSIS:', value: diagVal });
      }
      const wrappedRows = diagItems.map((it) => ({
        label: it.label,
        lines: PdfCanvas.wrapText(it.value, CW - 125, 8.8, false),
      }));
      const contentH = wrappedRows.reduce((acc, r) => acc + Math.max(1, r.lines.length) * 13 + 3, 0);
      const dh = 26 + contentH + 6;
      c.strokeRect(M, y - dh, CW, dh, BORDER, 0.8, LAVENDER_BG);
      c.fillRect(M, y - dh, 4, dh, PURPLE);
      c.drawText('DIAGNOSIS & ORDER SUMMARY', M + 12, y - 15.5, 7.6, PURPLE, true);
      let dy = y - 31;
      for (const row of wrappedRows) {
        c.drawText(row.label, M + 12, dy, 7.4, LABEL, true);
        let ly = dy;
        for (const l of row.lines) {
          c.drawText(l, M + 114, ly, 8.8, TEXT, true);
          ly -= 12.5;
        }
        dy = ly - 3;
      }
      y -= dh + 20;
    }

    // 5. Rx Prescribed Medications Table
    c.drawText('Rx', M, y - 2, 14, PURPLE, true);
    c.drawText('PRESCRIBED MEDICATIONS', M + 22, y - 2, 10, DEEP_PURPLE, true);
    const meds = Array.isArray(data.medications) ? data.medications : [];
    const medCountLabel = `${meds.length} ${meds.length === 1 ? 'Medication' : 'Medications'}`;
    c.drawRightAlignedText(medCountLabel, W - M, y - 2, 8, TEAL, true);
    y -= 10;
    drawMedTableHeader();

    if (meds.length === 0) {
      c.strokeRect(M, y - 34, CW, 34, BORDER, 0.7, WHITE);
      c.drawText('No medications recorded.', M + 12, y - 20, 8.8, MUTED, false);
      y -= 34;
    } else {
      meds.forEach((med, idx) => {
        const medSub = [
          med.strength ? `Strength: ${med.strength}` : '',
          med.form ? `Form: ${med.form}` : '',
        ]
          .filter(Boolean)
          .join('  |  ');

        const nameLines = PdfCanvas.wrapText(med.name || 'Unnamed Medication', cols[1].width - 12, 8.8, true);
        const subLines = medSub ? PdfCanvas.wrapText(medSub, cols[1].width - 12, 7.4, false) : [];
        const routeLines = PdfCanvas.wrapText(med.route || '-', cols[2].width - 10, 8);
        const dosageLines = PdfCanvas.wrapText(med.dosage || '-', cols[3].width - 10, 8, true);
        const freqLines = PdfCanvas.wrapText(med.frequency || '-', cols[4].width - 10, 7.9);
        const durLines = PdfCanvas.wrapText(med.duration || '-', cols[5].width - 10, 8);
        const instLines = PdfCanvas.wrapText(med.instructions || '-', cols[6].width - 12, 7.7);

        const col1Height = nameLines.length * 11 + (subLines.length > 0 ? subLines.length * 9.5 + 2 : 0);
        const maxOtherLines = Math.max(
          routeLines.length,
          dosageLines.length,
          freqLines.length,
          durLines.length,
          instLines.length,
          1,
        );
        const rowH = Math.max(38, Math.max(col1Height, maxOtherLines * 10.5) + 18);

        if (y - rowH < 78) {
          newPage(true);
          drawMedTableHeader();
        }

        const bg = idx % 2 === 1 ? ALT_ROW : WHITE;
        c.fillRect(M, y - rowH, CW, rowH, bg);
        c.strokeRect(M, y - rowH, CW, rowH, BORDER, 0.55);

        // Subtle vertical column dividers
        let vx = M;
        for (let i = 1; i < cols.length; i++) {
          vx += cols[i - 1].width;
          c.drawLine(vx, y - rowH, vx, y, DIVIDER, 0.45);
        }

        let cx = M;
        // #
        c.drawText(String(idx + 1), cx + 8, y - 16.5, 8.2, PURPLE, true);
        cx += cols[0].width;

        // Medicine / Strength / Form
        let my = y - 16;
        for (const nl of nameLines) {
          c.drawText(nl, cx + 6, my, 8.8, DEEP_PURPLE, true);
          my -= 11;
        }
        if (subLines.length > 0) {
          my -= 1.5;
          for (const sl of subLines) {
            c.drawText(sl, cx + 6, my, 7.4, MUTED, false);
            my -= 9.5;
          }
        }
        cx += cols[1].width;

        // Route
        let ry = y - 16;
        for (const l of routeLines) {
          c.drawText(l, cx + 5, ry, 8, TEAL, true);
          ry -= 10.5;
        }
        cx += cols[2].width;

        // Dosage
        let doy = y - 16;
        for (const l of dosageLines) {
          c.drawText(l, cx + 5, doy, 8, TEXT, true);
          doy -= 10.5;
        }
        cx += cols[3].width;

        // Frequency
        let fy = y - 16;
        for (const l of freqLines) {
          c.drawText(l, cx + 5, fy, 7.9, TEXT, false);
          fy -= 10.5;
        }
        cx += cols[4].width;

        // Duration
        let duy = y - 16;
        for (const l of durLines) {
          c.drawText(l, cx + 5, duy, 8, TEXT, false);
          duy -= 10.5;
        }
        cx += cols[5].width;

        // Instructions
        let iy = y - 16;
        for (const l of instLines) {
          c.drawText(l, cx + 6, iy, 7.7, MUTED, false);
          iy -= 10.2;
        }

        y -= rowH;
      });
    }

    y -= 20;

    // 6. Notes & Refill Information Card (subtle teal-tinted card)
    const noteLines = data.instructions && data.instructions.trim()
      ? PdfCanvas.wrapText(data.instructions.trim(), CW - 24, 8.4)
      : [];
    const refillText = `Authorized Refills: ${data.refillCount} completed${
      data.maxRefills !== null && data.maxRefills !== undefined ? ` of ${data.maxRefills}` : ' (no cap specified)'
    }`;
    const infoBoxH = 38 + (noteLines.length > 0 ? noteLines.length * 11.8 + 12 : 0);
    if (y - infoBoxH < 72) {
      newPage(true);
    }
    c.strokeRect(M, y - infoBoxH, CW, infoBoxH, BORDER, 0.75, TEAL_BG);
    c.fillRect(M, y - infoBoxH, 3.5, infoBoxH, TEAL);
    c.drawText('NOTES & REFILL INFORMATION', M + 12, y - 15, 7.6, TEAL, true);
    let ny = y - 28;
    if (noteLines.length > 0) {
      for (const nl of noteLines) {
        c.drawText(nl, M + 12, ny, 8.4, TEXT, false);
        ny -= 11.8;
      }
      ny -= 4;
    }
    c.drawText(refillText, M + 12, ny, 8, MUTED, false);
    y -= infoBoxH + 22;

    // 7. Prescriber Sign-Off Line (cleanly balances single-page prescriptions without inventing data)
    const sigBlockH = 44;
    if (y - sigBlockH < 66) {
      newPage(true);
    }
    const sigY = Math.max(96, Math.min(y - 8, 170));
    const sigW = 190;
    const sigX = W - M - sigW;
    c.drawLine(sigX, sigY, W - M, sigY, BORDER, 0.8);
    c.drawRightAlignedText(
      PdfCanvas.truncateToWidth(data.prescriber.fullName || 'Prescribing Physician', sigW, 9, true),
      W - M,
      sigY - 13,
      9,
      DEEP_PURPLE,
      true,
    );
    const sigSub = [
      data.prescriber.specialization || '',
      data.prescriber.licenseNumber ? `Reg: ${data.prescriber.licenseNumber}` : '',
    ]
      .filter(Boolean)
      .join('  |  ');
    if (sigSub) {
      c.drawRightAlignedText(
        PdfCanvas.truncateToWidth(sigSub, sigW, 7.5, false),
        W - M,
        sigY - 25,
        7.5,
        MUTED,
        false,
      );
    }
    c.drawText('End of Clinical Prescription', M, sigY - 13, 7.8, LABEL, false);

    // Draw consistent footers with total page count
    for (let i = 0; i < pages.length; i++) {
      drawFooter(pages[i], i + 1, pages.length);
    }

    return this.buildMultiPageCanvasPdf(
      pages.map((p) => p.toStreamString()),
      logo,
    );
  }

  /**
   * Resolves authoritative patient/clinical subject demographics without leaking uploader identity
   * onto family member or pet records.
   */
  private static resolvePatientDemographics(
    p: any,
    subject?: { recipientType?: string; clinicalSubjectName?: string; clinicalSubjectRelationship?: string | null },
  ) {
    if (subject?.recipientType === 'FAMILY_MEMBER' || subject?.recipientType === 'PET') {
      return {
        fullName: subject.clinicalSubjectName || 'Family Member',
        patientNumber: subject.recipientType === 'PET' ? 'Pet Record' : 'Family Dependent',
        dob: 'Not recorded',
        gender: subject.clinicalSubjectRelationship || 'Not recorded',
        phone: 'Not recorded',
        email: 'Not recorded',
        emergencyContact: 'Not recorded',
      };
    }

    const fullName =
      [p?.firstName, p?.lastName].filter(Boolean).join(' ').trim() ||
      [p?.user?.firstName, p?.user?.lastName].filter(Boolean).join(' ').trim() ||
      p?.fullName ||
      'Not recorded';
    const rawDob = p?.dateOfBirth || p?.user?.dateOfBirth;
    const dob = rawDob ? String(rawDob).substring(0, 10) : 'Not recorded';
    const gender = p?.gender || p?.user?.gender || 'Not recorded';
    const phone = p?.user?.phone || p?.phone || 'Not recorded';
    const email = p?.user?.email || p?.email || 'Not recorded';
    const patientNumber = p?.patientNumber || 'Not recorded';
    const emergencyContact = p?.emergencyContactName
      ? `${p.emergencyContactName}${p?.emergencyContactPhone ? ` (${p.emergencyContactPhone})` : ''}`
      : 'Not recorded';

    return { fullName, patientNumber, dob, gender, phone, email, emergencyContact };
  }

  /**
   * Builds a single Consultation Report or Medical Record PDF.
   */
  public static generateSingleRecordPdf(data: {
    record: any;
    patient: any;
    subject?: { recipientType?: string; clinicalSubjectName?: string; clinicalSubjectRelationship?: string | null };
  }): Buffer {
    const rec = data.record || {};
    const demo = this.resolvePatientDemographics(data.patient, data.subject);
    const enc = Array.isArray(rec.encounters) && rec.encounters.length > 0 ? rec.encounters[0] : null;
    const isConsultation =
      rec.category === 'Consultation' ||
      ['CONSULTATION', 'TELECONSULTATION', 'CLINICAL_VISIT', 'OUTPATIENT'].includes(
        String(enc?.encounterType || '').toUpperCase(),
      ) ||
      String(rec.title || '').toLowerCase().includes('consultation');

    const isVerified = Boolean(rec.isVerified);
    const verificationLabel = isVerified
      ? 'Clinician Verified'
      : rec.sourceType && String(rec.sourceType).toLowerCase().includes('ocr')
        ? 'OCR Reviewed (Patient Upload)'
        : 'Patient Uploaded';
    const docRef = rec.id ? `REC-${String(rec.id).substring(0, 8).toUpperCase()}` : 'CAREID-DOC';
    const recordDate = enc?.encounterDate || rec.createdAt || new Date().toISOString();

    const doctorName =
      enc?.doctorName || rec.doctorName || (isVerified ? 'Attending CareID Clinician' : 'Not recorded (Patient Upload)');
    const facilityName = enc?.facilityName || rec.facilityName || 'Not recorded';
    const encounterType = enc?.encounterType || rec.category || 'Clinical Record';

    const sections: { heading?: string; lines: PdfTextLine[] }[] = [
      {
        heading: isConsultation ? 'CONSULTATION REPORT SUMMARY' : 'CLINICAL RECORD SUMMARY',
        lines: [
          { text: `Title: ${rec.title || 'Clinical Record'} | Document Ref: ${docRef}`, bold: true, size: 10 },
          { text: `Date: ${String(recordDate).substring(0, 10)} | Status: ${rec.status || 'FINAL'} | Verification: ${verificationLabel}`, size: 9 },
        ],
      },
      {
        heading: 'PATIENT INFORMATION',
        lines: [
          { text: `Full Name: ${demo.fullName}`, bold: true, size: 10 },
          { text: `Patient Number / Care ID: ${demo.patientNumber} | DOB: ${demo.dob} | Gender: ${demo.gender}`, size: 9 },
          { text: `Contact: Phone: ${demo.phone} | Email: ${demo.email}`, size: 9 },
        ],
      },
      {
        heading: 'CLINICIAN & ENCOUNTER DETAILS',
        lines: [
          { text: `Attending Clinician: ${doctorName}`, bold: true, size: 9 },
          { text: `Facility / Clinic: ${facilityName} | Encounter Type: ${encounterType}`, size: 9 },
          { text: `Source: ${rec.sourceType || (isVerified ? 'Clinician Authored' : 'Uploaded by Patient')}`, size: 8 },
        ],
      },
      {
        heading: 'CHIEF COMPLAINT / REASON FOR VISIT',
        lines: [{ text: rec.chiefComplaint || 'Not recorded', size: 9, indent: 5 }],
      },
    ];

    if (Array.isArray(rec.vitalSigns) && rec.vitalSigns.length > 0) {
      sections.push({
        heading: 'VITAL SIGNS',
        lines: rec.vitalSigns.map((v: any) => ({
          text: `- ${v.type || v.name || 'Vital'}: ${v.value ?? 'Not recorded'}${v.unit ? ` ${v.unit}` : ''}${v.recordedAt ? ` (${String(v.recordedAt).substring(0, 10)})` : ''}`,
          size: 9,
          indent: 5,
        })),
      });
    }

    const formattedNotes = this.formatClinicalNotesText(rec.clinicalNotes);
    sections.push({
      heading: 'CLINICAL EXAMINATION & OBSERVATIONS',
      lines: [{ text: formattedNotes || 'Not recorded', size: 9, indent: 5 }],
    });

    if (Array.isArray(rec.diagnoses) && rec.diagnoses.length > 0) {
      sections.push({
        heading: 'DIAGNOSES',
        lines: rec.diagnoses.map((d: any, idx: number) => ({
          text: `${idx + 1}. ${d.description || d.name || d.code || 'Diagnosis'}${d.code ? ` [${d.code}]` : ''}${d.status ? ` (${d.status})` : ''}`,
          size: 9,
          indent: 5,
        })),
      });
    }

    if (Array.isArray(rec.procedures) && rec.procedures.length > 0) {
      sections.push({
        heading: 'PROCEDURES PERFORMED',
        lines: rec.procedures.map((proc: any, idx: number) => ({
          text: `${idx + 1}. ${proc.name || 'Procedure'}${proc.code ? ` [${proc.code}]` : ''}${proc.notes ? ` - ${proc.notes}` : ''}`,
          size: 9,
          indent: 5,
        })),
      });
    }

    sections.push({
      heading: 'TREATMENT PLAN & FOLLOW-UP',
      lines: [
        { text: `Treatment Plan: ${rec.treatmentPlan || 'Not recorded'}`, size: 9, indent: 5 },
        { text: `Follow-Up Instructions: ${rec.followUpInstructions || 'Not recorded'}`, size: 9, indent: 5 },
      ],
    });

    if (Array.isArray(rec.addenda) && rec.addenda.length > 0) {
      sections.push({
        heading: 'CLINICAL ADDENDA',
        lines: rec.addenda.map((a: any) => ({
          text: `- ${a.authorName || 'Clinician'} (${String(a.createdAt || '').substring(0, 10)}): ${a.addendumNotes || ''}`,
          size: 8,
          indent: 5,
        })),
      });
    }

    sections.push({
      heading: 'VERIFICATION & PROVENANCE',
      lines: [
        {
          text: isVerified
            ? `Digitally authenticated CareID clinical record (${docRef}).`
            : `Patient-uploaded health document (${docRef}). Not clinician-authored or clinician-signed.`,
          size: 8,
        },
      ],
    });

    return this.buildPdf(
      isConsultation ? 'CAREID CLINICAL CONSULTATION REPORT' : 'CAREID CLINICAL MEDICAL RECORD',
      sections,
    );
  }

  /**
   * Builds a Unified Clinical Medical Record PDF for a patient.
   */
  public static generateUnifiedClinicalRecordPdf(data: {
    patient: any;
    doctor: any;
    prescriptions: any[];
    medicalRecords: any[];
    timeline: any[];
    admissions: any[];
    subject?: { recipientType?: string; clinicalSubjectName?: string; clinicalSubjectRelationship?: string | null };
  }): Buffer {
    const demo = this.resolvePatientDemographics(data.patient, data.subject);

    const sections = [
      {
        heading: 'PATIENT DEMOGRAPHICS & PROFILE',
        lines: [
          { text: `Full Name: ${demo.fullName}`, bold: true, size: 10 },
          { text: `Patient Number: ${demo.patientNumber} | DOB: ${demo.dob} | Gender: ${demo.gender}`, size: 9 },
          { text: `Contact: Phone: ${demo.phone} | Email: ${demo.email}`, size: 9 },
          { text: `Emergency Contact: ${demo.emergencyContact}`, size: 8 },
        ],
      },
      {
        heading: 'ATTENDING CLINICIAN & FACILITY CONTEXT',
        lines: [
          { text: `Exporting Clinician: ${data.doctor?.fullName || 'Authorized Medical Officer'}`, bold: true, size: 10 },
          { text: `Specialization: ${data.doctor?.primarySpecialization || 'Clinical Medicine'}`, size: 9 },
          { text: `Clinical Access Authorization: Confirmed Active Healthcare Professional`, size: 8 },
        ],
      },
      {
        heading: `ACTIVE & HISTORICAL PRESCRIPTIONS (${(data.prescriptions || []).length})`,
        lines: (data.prescriptions || []).slice(0, 5).flatMap((rx, idx) => [
          { text: `${idx + 1}. Rx: ${rx.title || 'Prescription'} [Status: ${rx.status}]`, bold: true, size: 9, indent: 5 },
          { text: `   Prescribed: ${rx.reportDate ? String(rx.reportDate).substring(0, 10) : 'Not recorded'} by ${rx.prescribedBy || rx.doctorName || 'Physician'}`, size: 8, indent: 5 },
          ...(rx.medications && rx.medications.length > 0
            ? rx.medications.map((m: any) => ({ text: `   - ${m.name} (${m.dosage || 'dose'} - ${m.frequency || 'freq'})`, size: 8, indent: 10 }))
            : []),
        ]),
      },
      {
        heading: `CLINICAL ENCOUNTERS & MEDICAL RECORDS (${(data.medicalRecords || []).length})`,
        lines: (data.medicalRecords || []).slice(0, 10).flatMap((rec, idx) => {
          const formattedNotes = ClinicalPdfBuilder.formatClinicalNotesText(rec.clinicalNotes);
          const vLabel = rec.isVerified ? 'Clinician Verified' : 'Patient Uploaded';
          return [
            { text: `${idx + 1}. ${rec.title || 'Clinical Record'} [Date: ${rec.encounterDate ? String(rec.encounterDate).substring(0, 10) : 'Not recorded'} | ${vLabel}]`, bold: true, size: 9, indent: 5 },
            { text: `   Chief Complaint: ${rec.chiefComplaint || 'Not recorded'}`, size: 8, indent: 5 },
            ...(formattedNotes ? [{ text: `   Notes: ${formattedNotes.substring(0, 220)}`, size: 8, indent: 10 }] : []),
          ];
        }),
      },
      {
        heading: `HOSPITAL ADMISSIONS & EPISODES (${(data.admissions || []).length})`,
        lines: (data.admissions || []).length > 0
          ? (data.admissions || []).slice(0, 3).map((adm: any) => ({
              text: `- Admission: ${adm.encounterDate ? String(adm.encounterDate).substring(0, 10) : 'Not recorded'} - Facility: ${adm.facilityName || 'Main Hospital'} [Reason: ${adm.chiefComplaint || 'Clinical evaluation'}]`,
              size: 8,
              indent: 5,
            }))
          : [{ text: 'No prior inpatient hospital admissions documented.', size: 8, indent: 5 }],
      },
    ];

    return this.buildPdf('CAREID UNIFIED PATIENT CLINICAL RECORD', sections);
  }

  /**
   * Builds a Clinical Referral Registry Export PDF.
   */
  public static generateReferralRegistryPdf(data: {
    referrals: any[];
    exportedBy?: string;
    userRole?: string;
  }): Buffer {
    const refs = data.referrals || [];
    const sections = [
      {
        heading: 'REFERRAL REGISTRY SUMMARY & CONTEXT',
        lines: [
          { text: `Total Referrals Exported: ${refs.length}`, bold: true, size: 10 },
          { text: `Exported By: ${data.exportedBy || 'Authorized Healthcare Provider'} [Role: ${data.userRole || 'CLINICIAN'}]`, size: 9 },
          { text: 'Confidentiality: Contains Protected Health Information (PHI) under HIPAA / ISO 27799', size: 8 },
        ],
      },
      {
        heading: `CLINICAL REFERRALS (${refs.length})`,
        lines: refs.length > 0
          ? refs.slice(0, 10).flatMap((r, idx) => [
              {
                text: `${idx + 1}. [${r.status || 'PENDING'}] Ref #${r.referralNumber || (r.id ? r.id.slice(0, 8) : 'REF')} - Priority: ${r.priority || 'ROUTINE'}`,
                bold: true,
                size: 9,
                indent: 5,
              },
              {
                text: `   Patient: ${r.patientName || r.patient?.fullName || r.patientId || 'Patient'} | Reason: ${r.reasonForReferral || r.clinicalSummary || 'Clinical consultation'}`,
                size: 8,
                indent: 10,
              },
              {
                text: `   From: Dr. ${r.referringDoctorName || r.referringDoctorId || 'Referring MD'} (${r.referringFacilityName || 'Source Facility'})`,
                size: 8,
                indent: 10,
              },
              {
                text: `   To: Dr. ${r.receivingDoctorName || r.receivingDoctorId || 'Receiving MD'} (${r.receivingFacilityName || 'Specialist Facility'})`,
                size: 8,
                indent: 10,
              },
            ])
          : [{ text: 'No referrals match the export criteria.', size: 9, indent: 5 }],
      },
    ];

    return this.buildPdf('CAREID CLINICAL REFERRAL REGISTRY', sections);
  }

  /**
   * Builds a single Clinical Referral Dossier PDF.
   */
  public static generateSingleReferralPdf(r: any): Buffer {
    const patientName = r.patient?.fullName || r.patientName || r.patientId || 'Patient';
    const patientNumber = r.patient?.patientNumber || r.patientNumber || 'N/A';
    const refNum = r.referralNumber || (r.id ? r.id.slice(0, 8).toUpperCase() : 'REF');
    const referringDoc = r.referringDoctor?.fullName || r.referringDoctorName || r.referringDoctorId || 'Referring Clinician';
    const receivingDoc = r.receivingDoctor?.fullName || r.receivingDoctorName || r.receivingDoctorId || 'Specialist Clinician';
    const referringFac = r.referringFacility?.name || r.referringFacilityName || 'Source Facility';
    const receivingFac = r.receivingFacility?.name || r.receivingFacilityName || 'Specialist Center';

    const sections = [
      {
        heading: `CLINICAL REFERRAL DOSSIER: #${refNum}`,
        lines: [
          { text: `Referral ID: ${r.id} | Status: ${r.status || 'PENDING'} | Priority: ${r.priority || 'ROUTINE'}`, bold: true, size: 10 },
          { text: `Created Date: ${r.createdAt ? new Date(r.createdAt).toUTCString() : new Date().toUTCString()}`, size: 9 },
          { text: `Clinical Access Scope: ${r.accessScope || 'REFERRAL_ONLY'}`, size: 8 },
        ],
      },
      {
        heading: 'PATIENT INFORMATION',
        lines: [
          { text: `Full Name: ${patientName}`, bold: true, size: 10 },
          { text: `Patient ID / MRN: ${patientNumber} | Gender: ${r.patient?.gender || 'N/A'} | DOB: ${r.patient?.dateOfBirth ? String(r.patient.dateOfBirth).substring(0, 10) : 'N/A'}`, size: 9 },
          { text: `Contact Phone: ${r.patient?.phone || 'N/A'} | Email: ${r.patient?.email || 'N/A'}`, size: 8 },
        ],
      },
      {
        heading: 'REFERRING PROVIDER & FACILITY',
        lines: [
          { text: `Referring Clinician: Dr. ${referringDoc}`, bold: true, size: 9 },
          { text: `Originating Facility: ${referringFac}`, size: 9 },
        ],
      },
      {
        heading: 'RECEIVING SPECIALIST & FACILITY',
        lines: [
          { text: `Consultant Specialist: Dr. ${receivingDoc}`, bold: true, size: 9 },
          { text: `Receiving Facility: ${receivingFac}`, size: 9 },
        ],
      },
      {
        heading: 'CLINICAL INDICATION & SUMMARY',
        lines: [
          { text: `Reason for Referral: ${r.reasonForReferral || 'Specialist Evaluation & Consultation'}`, bold: true, size: 9 },
          ...(r.clinicalSummary ? [{ text: `Clinical Summary: ${r.clinicalSummary}`, size: 8 }] : []),
          ...(r.notes && Array.isArray(r.notes) && r.notes.length > 0
            ? r.notes.map((n: any) => ({ text: `• [${n.authorName || 'Clinician Note'}]: ${n.content || n.noteText || ''}`, size: 8, indent: 5 }))
            : []),
        ],
      },
      {
        heading: 'ATTACHED CLINICAL DOCUMENTS',
        lines: Array.isArray(r.attachments) && r.attachments.length > 0
          ? r.attachments.map((att: any, idx: number) => ({
              text: `${idx + 1}. ${att.originalName || att.fileName || att.attachmentId || 'Document'} (${att.mimeType || 'application/pdf'}${att.fileSize ? ` - ${Math.round(att.fileSize / 1024)} KB` : ''}) - Attached: ${att.createdAt ? String(att.createdAt).substring(0, 10) : 'N/A'}`,
              size: 8,
              indent: 5,
            }))
          : [{ text: 'No clinical documents attached to this referral.', size: 8, indent: 5 }],
      },
      {
        heading: 'ACTIVITY TIMELINE & AUDIT TRAIL',
        lines: [
          ...(Array.isArray(r.statusHistory) && r.statusHistory.length > 0
            ? r.statusHistory.map((h: any) => ({
                text: `• [${h.createdAt ? String(h.createdAt).substring(0, 16).replace('T', ' ') : 'N/A'}] Status: ${h.toStatus}${h.reason ? ` - ${h.reason}` : ''}`,
                size: 8,
                indent: 5,
              }))
            : [{
                text: `• [${r.createdAt ? String(r.createdAt).substring(0, 16).replace('T', ' ') : 'N/A'}] Referral Created & Submitted by Dr. ${referringDoc}`,
                size: 8,
                indent: 5,
              }]),
          { text: 'Confidentiality Notice: Protected Health Information (PHI). Transmission strictly governed by CareID clinical protocols.', size: 8 },
        ],
      },
    ];

    return this.buildPdf('CAREID CLINICAL REFERRAL DOSSIER', sections);
  }

  /**
   * Builds a Diagnostic Medical Reports Summary PDF.
   */
  public static generateDiagnosticReportsPdf(data: {
    reports: any[];
    exportedBy?: string;
    userRole?: string;
    title?: string;
  }): Buffer {
    const list = data.reports || [];
    const sections = [
      {
        heading: 'DIAGNOSTIC REPORT REGISTRY CONTEXT',
        lines: [
          { text: `Total Diagnostic Records: ${list.length}`, bold: true, size: 10 },
          { text: `Exported By: ${data.exportedBy || 'Authorized Healthcare Clinician'} [Role: ${data.userRole || 'CLINICIAN'}]`, size: 9 },
          { text: `Export Date: ${new Date().toUTCString()} • CareID Digital Diagnostics`, size: 8 },
        ],
      },
      {
        heading: `DIAGNOSTIC REPORTS (${list.length})`,
        lines: list.length > 0
          ? list.slice(0, 12).flatMap((rep, idx) => [
              {
                text: `${idx + 1}. [${rep.status || 'FINAL'}] ${rep.title || 'Diagnostic Report'} - Category: ${rep.category || 'CLINICAL'}`,
                bold: true,
                size: 9,
                indent: 5,
              },
              {
                text: `   Date: ${rep.reportDate ? String(rep.reportDate).substring(0, 10) : 'N/A'} | Doctor: ${rep.doctorName || rep.prescribedBy || 'Attending Clinician'} | Facility: ${rep.facilityName || 'CareID Diagnostic Center'}`,
                size: 8,
                indent: 10,
              },
              ...(rep.description ? [{ text: `   Summary: ${rep.description.substring(0, 100)}`, size: 8, indent: 10 }] : []),
            ])
          : [{ text: 'No diagnostic reports found.', size: 9, indent: 5 }],
      },
    ];

    return this.buildPdf(data.title || 'CAREID DIAGNOSTIC REPORTS REGISTRY', sections);
  }

  private static escapePdfText(text: string): string {
    return text
      .replace(/\\/g, '\\\\')
      .replace(/\(/g, '\\(')
      .replace(/\)/g, '\\)')
      .replace(/[^\x20-\x7E]/g, ' '); // Keep standard printable ASCII
  }
}

