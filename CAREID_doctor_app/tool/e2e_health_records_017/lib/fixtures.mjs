import crypto from 'node:crypto';
import zlib from 'node:zlib';

const CRC_TABLE = (() => {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) {
      c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
    }
    table[n] = c >>> 0;
  }
  return table;
})();

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) {
    c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  }
  return (c ^ 0xffffffff) >>> 0;
}

function pngChunk(type, data) {
  const typeBuf = Buffer.from(type, 'ascii');
  const lenBuf = Buffer.alloc(4);
  lenBuf.writeUInt32BE(data.length, 0);
  const crcBuf = Buffer.alloc(4);
  crcBuf.writeUInt32BE(crc32(Buffer.concat([typeBuf, data])), 0);
  return Buffer.concat([lenBuf, typeBuf, data, crcBuf]);
}

export function sha256Hex(bufOrUint8Array) {
  return crypto.createHash('sha256').update(bufOrUint8Array).digest('hex');
}

/**
 * Generates a minimal, structurally valid single-page ASCII PDF (%PDF-1.4)
 * with exact byte-offset xref table and %%EOF marker.
 * Passes backend `validateDocumentBuffer` and PDF rasterizers.
 */
export function createMinimalPdfBytes(tag = 'CAREID-E2E-PARITY') {
  const safeTag = String(tag).replace(/[^a-zA-Z0-9._-]/g, '_');
  const streamBody = `BT /F1 12 Tf 72 720 Td (CAREID ${safeTag}) Tj ET\n`;

  const objects = [
    '1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n',
    '2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n',
    '3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>\nendobj\n',
    `4 0 obj\n<< /Length ${Buffer.byteLength(streamBody, 'ascii')} >>\nstream\n${streamBody}endstream\nendobj\n`,
    '5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n',
  ];

  const header = '%PDF-1.4\n';
  let body = header;
  const offsets = [0];
  for (const obj of objects) {
    offsets.push(Buffer.byteLength(body, 'ascii'));
    body += obj;
  }

  const xrefOffset = Buffer.byteLength(body, 'ascii');
  const xrefLines = [
    `xref\n0 ${objects.length + 1}\n`,
    '0000000000 65535 f \n',
    ...offsets.slice(1).map((off) => `${String(off).padStart(10, '0')} 00000 n \n`),
  ];

  const trailer = [
    `trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\n`,
    `startxref\n${xrefOffset}\n`,
    '%%EOF\n',
  ].join('');

  return Buffer.from(body + xrefLines.join('') + trailer, 'ascii');
}

/**
 * Generates a valid 1x1 RGB PNG image with genuine zlib IDAT and CRC32 chunks.
 * Includes an optional tEXt tag chunk so every run can produce a unique hash.
 */
export function createMinimalPngBytes(tag = 'CAREID-E2E-PNG') {
  const signature = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(1, 0); // width = 1
  ihdr.writeUInt32BE(1, 4); // height = 1
  ihdr[8] = 8; // bit depth = 8
  ihdr[9] = 2; // color type = RGB
  ihdr[10] = 0; // compression
  ihdr[11] = 0; // filter
  ihdr[12] = 0; // interlace

  // 1 scanline: filter byte 0 + RGB(28, 125, 190)
  const rawScanline = Buffer.from([0x00, 0x1c, 0x7d, 0xbe]);
  const compressed = zlib.deflateSync(rawScanline);
  const safeTag = String(tag).replace(/[^a-zA-Z0-9._-]/g, '_');
  const textData = Buffer.from(`Comment\0${safeTag}`, 'ascii');

  return Buffer.concat([
    signature,
    pngChunk('IHDR', ihdr),
    pngChunk('tEXt', textData),
    pngChunk('IDAT', compressed),
    pngChunk('IEND', Buffer.alloc(0)),
  ]);
}

/**
 * Generates a minimal valid 1x1 baseline JPEG image (FF D8 FF E0 ... FF D9).
 * Includes an optional COM marker embedding the run tag.
 */
export function createMinimalJpegBytes(tag = 'CAREID-E2E-JPG') {
  const safeTag = String(tag).replace(/[^a-zA-Z0-9._-]/g, '_');
  const commentBytes = Buffer.from(safeTag, 'ascii');
  const comLen = Buffer.alloc(2);
  comLen.writeUInt16BE(commentBytes.length + 2, 0);
  const comMarker = Buffer.concat([Buffer.from([0xff, 0xfe]), comLen, commentBytes]);

  const soi = Buffer.from([0xff, 0xd8]);
  const app0 = Buffer.from([
    0xff, 0xe0, 0x00, 0x10,
    0x4a, 0x46, 0x49, 0x46, 0x00,
    0x01, 0x01, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00,
  ]);
  const dqt = Buffer.from([
    0xff, 0xdb, 0x00, 0x43, 0x00,
    ...Array(64).fill(0x01),
  ]);
  const sof0 = Buffer.from([
    0xff, 0xc0, 0x00, 0x0b, 0x08,
    0x00, 0x01, 0x00, 0x01, // 1x1
    0x01, 0x01, 0x11, 0x00,
  ]);
  const dht = Buffer.from([
    0xff, 0xc4, 0x00, 0x1f, 0x00,
    0x00, 0x01, 0x05, 0x01, 0x01, 0x01, 0x01, 0x01,
    0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07,
    0x08, 0x09, 0x0a, 0x0b,
  ]);
  const sos = Buffer.from([
    0xff, 0xda, 0x00, 0x08, 0x01, 0x01, 0x00, 0x00, 0x3f, 0x00,
    0x7f, // minimal entropy-coded byte
  ]);
  const eoi = Buffer.from([0xff, 0xd9]);

  return Buffer.concat([soi, app0, comMarker, dqt, sof0, dht, sos, eoi]);
}

export function createCorruptedBytes() {
  return Buffer.from('CORRUPT_NON_DOCUMENT_BYTES_0123456789', 'ascii');
}
