import { spawnSync } from 'child_process';
import * as path from 'path';

export interface PatientPdfProfile {
  fullName?: string;
  careIdNumber?: string;
  dateOfBirth?: string;
  bloodGroup?: string;
  gender?: string;
  mobileNumber?: string;
  emailAddress?: string;
  residentialAddress?: string;
}

export interface DecodeImageResult {
  ok: boolean;
  decodedUrl: string | null;
  hasQuietZone: boolean;
  contrastRatio: number;
  error: string | null;
}

export interface InspectPdfResult {
  ok: boolean;
  decodedUrl: string | null;
  pageCount: number;
  pageSizePt: { width: number; height: number } | null;
  extractedText: string;
  missingRequiredText: string[];
  sensitiveTextLeaks: string[];
  qrSource: 'raster' | 'vector' | null;
  error: string | null;
}

export interface GenerateQrOptions {
  url: string;
  format?: 'png' | 'svg';
  sizePx?: number;
  quietZoneModules?: number;
  darkColor?: string;
  lightColor?: string;
}

export interface GenerateQrResult {
  ok: boolean;
  format: 'png' | 'svg';
  dataBase64: string;
  error?: string;
}

export interface GenerateA4PdfOptions {
  qrUrl: string;
  patientName: string;
  careIdNumber: string;
  issuedAt: string;
  expiresAt: string;
  mode?: 'vector' | 'raster';
  leakSensitiveText?: string;
}

export interface GenerateA4PdfResult {
  ok: boolean;
  pdfBase64: string;
  error?: string;
}

export interface ParityAssertionOptions {
  expectedUrl: string;
  imageBase64: string;
  imageFormat?: 'png' | 'svg' | 'jpg';
  pdfBase64: string;
  patientProfile: PatientPdfProfile;
  issuedAt?: string;
  expiresAt?: string;
  requiredStrings?: string[];
}

const VERIFIER_SCRIPT_PATH = path.resolve(__dirname, 'qr_pdf_verifier.py');

function invokePythonVerifier<T>(payload: Record<string, unknown>): T {
  const pythonBin = process.env.PYTHON_BIN?.trim() || 'python';
  const result = spawnSync(pythonBin, [VERIFIER_SCRIPT_PATH], {
    input: JSON.stringify(payload),
    encoding: 'utf8',
    maxBuffer: 20 * 1024 * 1024,
  });

  if (result.error) {
    throw new Error(`Failed to spawn Python verifier (${pythonBin}): ${result.error.message}`);
  }

  const stdout = (result.stdout || '').trim();
  if (!stdout) {
    throw new Error(
      `Python verifier produced empty output (exit=${result.status}): ${result.stderr || 'no stderr'}`,
    );
  }

  let parsed: T;
  try {
    parsed = JSON.parse(stdout) as T;
  } catch (err) {
    throw new Error(
      `Python verifier returned invalid JSON (${(err as Error).message}): ${stdout.slice(0, 400)}`,
    );
  }

  return parsed;
}

export function decodeImage(
  imageBase64: string,
  format?: 'png' | 'svg' | 'jpg',
): DecodeImageResult {
  return invokePythonVerifier<DecodeImageResult>({
    action: 'decode-image',
    imageBase64,
    ...(format ? { format } : {}),
  });
}

export function inspectPdf(
  pdfBase64: string,
  options?: {
    patientProfile?: PatientPdfProfile;
    requiredStrings?: string[];
  },
): InspectPdfResult {
  return invokePythonVerifier<InspectPdfResult>({
    action: 'inspect-pdf',
    pdfBase64,
    ...(options?.patientProfile ? { patientProfile: options.patientProfile } : {}),
    ...(options?.requiredStrings ? { requiredStrings: options.requiredStrings } : {}),
  });
}

export function generateQr(options: GenerateQrOptions): GenerateQrResult {
  const res = invokePythonVerifier<GenerateQrResult>({
    action: 'generate-qr',
    url: options.url,
    ...(options.format ? { format: options.format } : {}),
    ...(options.sizePx !== undefined ? { sizePx: options.sizePx } : {}),
    ...(options.quietZoneModules !== undefined
      ? { quietZoneModules: options.quietZoneModules }
      : {}),
    ...(options.darkColor ? { darkColor: options.darkColor } : {}),
    ...(options.lightColor ? { lightColor: options.lightColor } : {}),
  });
  if (!res.ok) {
    throw new Error(`generateQr failed: ${res.error || 'unknown error'}`);
  }
  return res;
}

export function generateA4Pdf(options: GenerateA4PdfOptions): GenerateA4PdfResult {
  const res = invokePythonVerifier<GenerateA4PdfResult>({
    action: 'generate-a4-pdf',
    qrUrl: options.qrUrl,
    patientName: options.patientName,
    careIdNumber: options.careIdNumber,
    issuedAt: options.issuedAt,
    expiresAt: options.expiresAt,
    ...(options.mode ? { mode: options.mode } : {}),
    ...(options.leakSensitiveText ? { leakSensitiveText: options.leakSensitiveText } : {}),
  });
  if (!res.ok) {
    throw new Error(`generateA4Pdf failed: ${res.error || 'unknown error'}`);
  }
  return res;
}

export function assertQrAndPdfParity(options: ParityAssertionOptions): {
  imageResult: DecodeImageResult;
  pdfResult: InspectPdfResult;
} {
  const imageResult = decodeImage(options.imageBase64, options.imageFormat);
  if (!imageResult.ok || imageResult.decodedUrl !== options.expectedUrl) {
    throw new Error(
      `QR image parity failed: expected='${options.expectedUrl}', decoded='${imageResult.decodedUrl}', error='${imageResult.error}'`,
    );
  }
  if (!imageResult.hasQuietZone) {
    throw new Error('QR image parity failed: missing required >=4-module quiet zone');
  }
  if (imageResult.contrastRatio < 4.5) {
    throw new Error(`QR image parity failed: low contrastRatio=${imageResult.contrastRatio}`);
  }

  const requiredStrings = options.requiredStrings ?? [
    'CareID',
    'Secure Health Identity',
    ...(options.patientProfile.fullName ? [options.patientProfile.fullName] : []),
    ...(options.patientProfile.careIdNumber ? [options.patientProfile.careIdNumber] : []),
    ...(options.issuedAt ? [options.issuedAt] : []),
    ...(options.expiresAt ? [options.expiresAt] : []),
    'Scan Instructions:',
    'Anyone with this QR code or its link can view the information you enable until you disable sharing or the QR expires.',
  ];

  const pdfResult = inspectPdf(options.pdfBase64, {
    patientProfile: options.patientProfile,
    requiredStrings,
  });

  if (!pdfResult.ok) {
    throw new Error(`PDF inspection failed: ${pdfResult.error}`);
  }
  if (pdfResult.pageCount !== 1 || !pdfResult.pageSizePt) {
    throw new Error(`PDF must be exactly 1 A4 page (got pageCount=${pdfResult.pageCount})`);
  }
  if (
    Math.abs(pdfResult.pageSizePt.width - 595.28) > 5.0 ||
    Math.abs(pdfResult.pageSizePt.height - 841.89) > 5.0
  ) {
    throw new Error(
      `PDF page dimensions are not A4: ${pdfResult.pageSizePt.width}x${pdfResult.pageSizePt.height} pt`,
    );
  }
  if (pdfResult.decodedUrl !== options.expectedUrl || pdfResult.decodedUrl !== imageResult.decodedUrl) {
    throw new Error(
      `App QR / PDF QR parity mismatch: image='${imageResult.decodedUrl}', pdf='${pdfResult.decodedUrl}', expected='${options.expectedUrl}'`,
    );
  }
  if (pdfResult.missingRequiredText.length > 0) {
    throw new Error(`PDF missing required strings: ${pdfResult.missingRequiredText.join(', ')}`);
  }
  if (pdfResult.sensitiveTextLeaks.length > 0) {
    throw new Error(`PDF leaked sensitive PII: ${pdfResult.sensitiveTextLeaks.join(', ')}`);
  }

  return { imageResult, pdfResult };
}
