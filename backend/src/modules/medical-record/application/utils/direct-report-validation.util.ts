import { BadRequestException, PayloadTooLargeException } from '@nestjs/common';
import * as path from 'path';

export const DIRECT_REPORT_MAX_BYTES = 15 * 1024 * 1024; // 15 MiB (15728640 bytes)

export interface ValidatedDirectReportFile {
  canonicalMimeType: string;
  extension: string;
  sanitizedFilename: string;
}

const ALLOWED_EXTENSIONS = new Set(['.dcm', '.pdf', '.jpg', '.jpeg', '.png', '.webp']);

/**
 * Bounded structural validation for DICOM Part 10 files.
 * Checks 128-byte preamble + 'DICM' magic + bounded first tag group/length
 * without logging or extracting any sensitive DICOM metadata.
 */
export function validateBoundedDicomBuffer(buffer: Buffer): void {
  if (buffer.length < 140) {
    throw new BadRequestException('Invalid DICOM file: file is too small');
  }

  const magic = buffer.subarray(128, 132).toString('ascii');
  if (magic !== 'DICM') {
    throw new BadRequestException('Invalid DICOM file: missing DICM header');
  }

  const group = buffer.readUInt16LE(132);
  const element = buffer.readUInt16LE(134);
  if (group !== 0x0002 || element > 0x0100) {
    throw new BadRequestException('Invalid DICOM file: invalid file meta information tag');
  }

  // Check explicit VR (2 uppercase ASCII letters) vs implicit VR length bounds
  const vr0 = buffer[136];
  const vr1 = buffer[137];
  const isExplicitVr = vr0 >= 0x41 && vr0 <= 0x5a && vr1 >= 0x41 && vr1 <= 0x5a;

  if (isExplicitVr) {
    const vr = buffer.subarray(136, 138).toString('ascii');
    const longVrs = new Set(['OB', 'OD', 'OF', 'OL', 'OW', 'SQ', 'UC', 'UN', 'UR', 'UT']);
    if (longVrs.has(vr)) {
      if (buffer.length < 144) {
        throw new BadRequestException('Invalid DICOM file: truncated meta tag');
      }
      const len = buffer.readUInt32LE(140);
      if (len > buffer.length - 144) {
        throw new BadRequestException('Invalid DICOM file: tag length exceeds file size');
      }
    } else {
      const len = buffer.readUInt16LE(138);
      if (len > buffer.length - 140) {
        throw new BadRequestException('Invalid DICOM file: tag length exceeds file size');
      }
    }
  } else {
    const len = buffer.readUInt32LE(136);
    if (len === 0 || len > buffer.length - 140) {
      throw new BadRequestException('Invalid DICOM file: invalid implicit tag length');
    }
  }
}

export function validateDirectReportFile(file: {
  originalname?: string;
  mimetype?: string;
  size?: number;
  buffer?: Buffer;
}): ValidatedDirectReportFile {
  if (!file || !Buffer.isBuffer(file.buffer)) {
    throw new BadRequestException('File is required');
  }

  const size = file.buffer.length;
  if (size <= 0) {
    throw new BadRequestException('Uploaded file is empty');
  }
  if (size > DIRECT_REPORT_MAX_BYTES) {
    throw new PayloadTooLargeException(
      `File exceeds maximum allowed size of ${DIRECT_REPORT_MAX_BYTES} bytes (15 MiB)`,
    );
  }

  const rawName = (file.originalname || 'report').trim();
  const baseName = path.basename(rawName).replace(/[^\w.\-() ]+/g, '_') || 'report';
  const ext = path.extname(baseName).toLowerCase();

  if (ext && !ALLOWED_EXTENSIONS.has(ext)) {
    throw new BadRequestException(
      `Unsupported file extension '${ext}'. Allowed: .dcm, .pdf, .jpg, .jpeg, .png, .webp`,
    );
  }

  const buf = file.buffer;

  // 1. DICOM (.dcm)
  if (ext === '.dcm' || file.mimetype === 'application/dicom') {
    validateBoundedDicomBuffer(buf);
    return {
      canonicalMimeType: 'application/dicom',
      extension: 'dcm',
      sanitizedFilename: baseName.endsWith('.dcm') ? baseName : `${baseName}.dcm`,
    };
  }

  // 2. PDF (.pdf)
  if (buf.length >= 5 && buf.subarray(0, 5).toString('ascii') === '%PDF-') {
    return {
      canonicalMimeType: 'application/pdf',
      extension: 'pdf',
      sanitizedFilename: baseName.endsWith('.pdf') ? baseName : `${baseName}.pdf`,
    };
  }

  // 3. JPEG (.jpg / .jpeg)
  if (buf.length >= 3 && buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff) {
    return {
      canonicalMimeType: 'image/jpeg',
      extension: ext === '.jpeg' ? 'jpeg' : 'jpg',
      sanitizedFilename: baseName,
    };
  }

  // 4. PNG (.png)
  if (
    buf.length >= 8 &&
    buf[0] === 0x89 &&
    buf[1] === 0x50 &&
    buf[2] === 0x4e &&
    buf[3] === 0x47 &&
    buf[4] === 0x0d &&
    buf[5] === 0x0a &&
    buf[6] === 0x1a &&
    buf[7] === 0x0a
  ) {
    return {
      canonicalMimeType: 'image/png',
      extension: 'png',
      sanitizedFilename: baseName,
    };
  }

  // 5. WEBP (.webp)
  if (
    buf.length >= 12 &&
    buf.subarray(0, 4).toString('ascii') === 'RIFF' &&
    buf.subarray(8, 12).toString('ascii') === 'WEBP'
  ) {
    return {
      canonicalMimeType: 'image/webp',
      extension: 'webp',
      sanitizedFilename: baseName,
    };
  }

  throw new BadRequestException(
    'Unsupported or invalid file content. Allowed formats: .dcm, .pdf, .jpg, .jpeg, .png, .webp',
  );
}
