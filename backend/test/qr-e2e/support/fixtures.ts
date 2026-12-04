import * as zlib from 'zlib';
import { assertSafeSyntheticPhone } from './env-guard';

export type ShareableFieldKey =
  | 'fullName'
  | 'careIdNumber'
  | 'dateOfBirth'
  | 'bloodGroup'
  | 'gender'
  | 'profilePhoto'
  | 'mobileNumber'
  | 'emailAddress'
  | 'residentialAddress';

export type QrSharedFieldsMap = Record<ShareableFieldKey, boolean>;

export const ALL_SHAREABLE_FIELD_KEYS: readonly ShareableFieldKey[] = [
  'fullName',
  'careIdNumber',
  'dateOfBirth',
  'bloodGroup',
  'gender',
  'profilePhoto',
  'mobileNumber',
  'emailAddress',
  'residentialAddress',
] as const;

export const DEFAULT_SHARED_FIELDS: QrSharedFieldsMap = {
  fullName: true,
  careIdNumber: true,
  dateOfBirth: false,
  bloodGroup: false,
  gender: false,
  profilePhoto: false,
  mobileNumber: false,
  emailAddress: false,
  residentialAddress: false,
};

export const ALL_ENABLED_SHARED_FIELDS: QrSharedFieldsMap = {
  fullName: true,
  careIdNumber: true,
  dateOfBirth: true,
  bloodGroup: true,
  gender: true,
  profilePhoto: true,
  mobileNumber: true,
  emailAddress: true,
  residentialAddress: true,
};

export const ALL_DISABLED_SHARED_FIELDS: QrSharedFieldsMap = {
  fullName: false,
  careIdNumber: false,
  dateOfBirth: false,
  bloodGroup: false,
  gender: false,
  profilePhoto: false,
  mobileNumber: false,
  emailAddress: false,
  residentialAddress: false,
};

export const EXPECTED_PRIVACY_NOTICE =
  'Anyone with this QR code or its link can view the information you enable until you disable sharing or the QR expires.';

export const EXPECTED_PUBLIC_STATE_MESSAGES = {
  LOCAL_BLOCKED: 'QR Scanning Blocked — Patient details are available only in the live environment.',
  EXPIRED: 'This CareID QR code has expired.',
  REVOKED: 'This CareID QR code is no longer available.',
  DISABLED: 'Patient QR sharing is currently disabled.',
  INVALID: 'Invalid CareID QR code.',
  UNAVAILABLE: 'Unable to load CareID information. Please try again.',
} as const;

export interface SyntheticPatientSpec {
  phone: string;
  firstName: string;
  lastName: string;
  fullName: string;
  dateOfBirth: string;
  gender: 'MALE' | 'FEMALE' | 'OTHER' | 'PREFER_NOT_TO_SAY';
  bloodGroup: string;
  email: string;
  currentAddress: {
    line1: string;
    line2?: string;
    city: string;
    state: string;
    district?: string;
    postalCode: string;
    country: string;
  };
  formattedAddress: string;
}

let phoneCounter = 100;

export function nextSyntheticPhone(): string {
  phoneCounter = (phoneCounter + 1) % 900;
  const suffix = String(9100 + (phoneCounter % 899)).padStart(4, '0');
  const phone = `+1650555${suffix}`;
  assertSafeSyntheticPhone(phone);
  return phone;
}

export function buildSyntheticPatientA(tag = 'alpha'): SyntheticPatientSpec {
  const phone = nextSyntheticPhone();
  const suffix = phone.slice(-4);
  const firstName = `Asha${suffix}`;
  const lastName = 'SynthPatientA';
  const line1 = `101 Care Lane Apt ${suffix}`;
  const city = 'Testville';
  const state = 'TestState';
  return {
    phone,
    firstName,
    lastName,
    fullName: `${firstName} ${lastName}`,
    dateOfBirth: '1991-04-18',
    gender: 'FEMALE',
    bloodGroup: 'O+',
    email: `patient.a.${tag}.${suffix}@careid.invalid`,
    currentAddress: {
      line1,
      line2: 'Suite 4B',
      city,
      state,
      district: 'TestDistrict',
      postalCode: '94001',
      country: 'TestLand',
    },
    formattedAddress: `${line1}, ${city}, ${state}`,
  };
}

export function buildSyntheticPatientB(tag = 'beta'): SyntheticPatientSpec {
  const phone = nextSyntheticPhone();
  const suffix = phone.slice(-4);
  const firstName = `Vikram${suffix}`;
  const lastName = 'SynthPatientB';
  const line1 = `202 Shield Ave ${suffix}`;
  const city = 'MockCity';
  const state = 'MockState';
  return {
    phone,
    firstName,
    lastName,
    fullName: `${firstName} ${lastName}`,
    dateOfBirth: '1987-11-09',
    gender: 'MALE',
    bloodGroup: 'B-',
    email: `patient.b.${tag}.${suffix}@careid.invalid`,
    currentAddress: {
      line1,
      city,
      state,
      postalCode: '94002',
      country: 'TestLand',
    },
    formattedAddress: `${line1}, ${city}, ${state}`,
  };
}

// Standard CRC32 table for valid PNG chunk generation
const CRC_TABLE = (() => {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) {
      c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    }
    table[n] = c >>> 0;
  }
  return table;
})();

function crc32(buf: Buffer): number {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) {
    c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  }
  return (c ^ 0xffffffff) >>> 0;
}

function pngChunk(type: string, data: Buffer): Buffer {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const typeBuf = Buffer.from(type, 'ascii');
  const crcBuf = Buffer.alloc(4);
  crcBuf.writeUInt32BE(crc32(Buffer.concat([typeBuf, data])), 0);
  return Buffer.concat([len, typeBuf, data, crcBuf]);
}

/**
 * Generates a genuine, non-empty RGBA/RGB PNG binary with valid signature, IHDR, IDAT, and IEND.
 */
export function buildTestPngBuffer(
  width = 32,
  height = 32,
  rgb: [number, number, number] = [24, 118, 210],
): Buffer {
  const signature = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 2; // RGB color type
  ihdr[10] = 0;
  ihdr[11] = 0;
  ihdr[12] = 0;

  const stride = 1 + width * 3;
  const raw = Buffer.alloc(stride * height);
  for (let y = 0; y < height; y++) {
    const rowStart = y * stride;
    raw[rowStart] = 0; // filter type None
    for (let x = 0; x < width; x++) {
      const px = rowStart + 1 + x * 3;
      raw[px] = rgb[0];
      raw[px + 1] = rgb[1];
      raw[px + 2] = rgb[2];
    }
  }
  const compressed = zlib.deflateSync(raw);

  return Buffer.concat([
    signature,
    pngChunk('IHDR', ihdr),
    pngChunk('IDAT', compressed),
    pngChunk('IEND', Buffer.alloc(0)),
  ]);
}

export function buildSpoofedPngBuffer(): Buffer {
  // Starts with PNG signature but contains executable/text garbage instead of valid IHDR/IDAT
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    Buffer.from('MZ_NOT_A_REAL_PNG_PAYLOAD_<script>alert(1)</script>', 'utf8'),
  ]);
}

export function sanitizeCareIdForFilename(careIdNumber: string): string {
  const cleaned = String(careIdNumber || '')
    .replace(/\.\./g, '')
    .replace(/[^A-Za-z0-9_-]+/g, '_')
    .replace(/^_+|_+$/g, '');
  return cleaned || 'UNKNOWN';
}

export function buildExpectedPdfFilename(careIdNumber: string, date = new Date()): string {
  const yyyy = date.getUTCFullYear();
  const mm = String(date.getUTCMonth() + 1).padStart(2, '0');
  const dd = String(date.getUTCDate()).padStart(2, '0');
  const safeCareId = sanitizeCareIdForFilename(careIdNumber);
  return `CareID_QR_${safeCareId}_${yyyy}${mm}${dd}.pdf`;
}
