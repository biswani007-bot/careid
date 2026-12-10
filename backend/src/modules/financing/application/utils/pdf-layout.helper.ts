import * as zlib from 'zlib';

export interface RgbColor {
  r: number;
  g: number;
  b: number;
}

export interface PdfImageXObject {
  width: number;
  height: number;
  deflatedRgb: Buffer;
}

/**
 * Lightweight, zero-dependency PDF 1.4 canvas and PNG-to-XObject helper
 * for A4 CareID receipts and confirmation passes.
 */
export class PdfCanvas {
  public static readonly A4_WIDTH = 595.28;
  public static readonly A4_HEIGHT = 841.89;

  private ops: string[] = [];

  public static escapeText(text: string): string {
    return (text || '')
      .replace(/[^\x20-\x7E]/g, ' ')
      .replace(/\\/g, '\\\\')
      .replace(/\(/g, '\\(')
      .replace(/\)/g, '\\)');
  }

  /**
   * Approximate width in points for Helvetica / Helvetica-Bold at fontSize.
   */
  public static estimateTextWidth(text: string, fontSize: number, bold = false): number {
    let units = 0;
    for (let i = 0; i < text.length; i++) {
      const ch = text[i];
      if (ch === 'i' || ch === 'l' || ch === 'I' || ch === '.' || ch === ',' || ch === ':' || ch === ' ') {
        units += 0.28;
      } else if (ch === 'm' || ch === 'w' || ch === 'M' || ch === 'W') {
        units += 0.82;
      } else if (ch >= 'A' && ch <= 'Z') {
        units += 0.66;
      } else if (ch >= '0' && ch <= '9') {
        units += 0.56;
      } else {
        units += 0.52;
      }
    }
    return units * fontSize * (bold ? 1.05 : 1.0);
  }

  public static truncateToWidth(text: string, maxWidth: number, fontSize: number, bold = false): string {
    const clean = (text || '').replace(/\s+/g, ' ').trim();
    if (this.estimateTextWidth(clean, fontSize, bold) <= maxWidth) {
      return clean;
    }
    let lo = 0;
    let hi = clean.length;
    while (lo < hi) {
      const mid = Math.ceil((lo + hi) / 2);
      const candidate = `${clean.slice(0, mid)}...`;
      if (this.estimateTextWidth(candidate, fontSize, bold) <= maxWidth) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo > 0 ? `${clean.slice(0, lo).trimEnd()}...` : '...';
  }

  public static wrapText(text: string, maxWidth: number, fontSize: number, bold = false): string[] {
    const words = (text || '').replace(/\s+/g, ' ').trim().split(' ').filter(Boolean);
    if (words.length === 0) return [];
    const lines: string[] = [];
    let current = words[0];
    for (let i = 1; i < words.length; i++) {
      const next = `${current} ${words[i]}`;
      if (this.estimateTextWidth(next, fontSize, bold) <= maxWidth) {
        current = next;
      } else {
        lines.push(current);
        current = words[i];
      }
    }
    lines.push(current);
    return lines;
  }

  public fillRect(x: number, y: number, w: number, h: number, fill: RgbColor): void {
    this.ops.push(
      `q ${fill.r.toFixed(3)} ${fill.g.toFixed(3)} ${fill.b.toFixed(3)} rg ` +
        `${x.toFixed(2)} ${y.toFixed(2)} ${w.toFixed(2)} ${h.toFixed(2)} re f Q`,
    );
  }

  public strokeRect(
    x: number,
    y: number,
    w: number,
    h: number,
    stroke: RgbColor,
    lineWidth = 0.75,
    fill?: RgbColor,
  ): void {
    const fillPart = fill
      ? `${fill.r.toFixed(3)} ${fill.g.toFixed(3)} ${fill.b.toFixed(3)} rg `
      : '';
    const op = fill ? 'B' : 'S';
    this.ops.push(
      `q ${lineWidth.toFixed(2)} w ` +
        `${stroke.r.toFixed(3)} ${stroke.g.toFixed(3)} ${stroke.b.toFixed(3)} RG ` +
        `${fillPart}${x.toFixed(2)} ${y.toFixed(2)} ${w.toFixed(2)} ${h.toFixed(2)} re ${op} Q`,
    );
  }

  public drawLine(
    x1: number,
    y1: number,
    x2: number,
    y2: number,
    stroke: RgbColor,
    lineWidth = 0.6,
  ): void {
    this.ops.push(
      `q ${lineWidth.toFixed(2)} w ` +
        `${stroke.r.toFixed(3)} ${stroke.g.toFixed(3)} ${stroke.b.toFixed(3)} RG ` +
        `${x1.toFixed(2)} ${y1.toFixed(2)} m ${x2.toFixed(2)} ${y2.toFixed(2)} l S Q`,
    );
  }

  public drawText(
    text: string,
    x: number,
    y: number,
    fontSize: number,
    color: RgbColor,
    bold = false,
  ): void {
    const font = bold ? '/F2' : '/F1';
    const escaped = PdfCanvas.escapeText(text);
    this.ops.push(
      `BT ${font} ${fontSize.toFixed(1)} Tf ` +
        `${color.r.toFixed(3)} ${color.g.toFixed(3)} ${color.b.toFixed(3)} rg ` +
        `1 0 0 1 ${x.toFixed(2)} ${y.toFixed(2)} Tm (${escaped}) Tj ET`,
    );
  }

  public drawRightAlignedText(
    text: string,
    rightX: number,
    y: number,
    fontSize: number,
    color: RgbColor,
    bold = false,
  ): void {
    const width = PdfCanvas.estimateTextWidth(text, fontSize, bold);
    this.drawText(text, rightX - width, y, fontSize, color, bold);
  }

  public drawImage(x: number, y: number, w: number, h: number, name = 'Im1'): void {
    this.ops.push(
      `q ${w.toFixed(2)} 0 0 ${h.toFixed(2)} ${x.toFixed(2)} ${y.toFixed(2)} cm /${name} Do Q`,
    );
  }

  public toStreamString(): string {
    return `${this.ops.join('\n')}\n`;
  }

  /**
   * Decodes an 8-bit RGB/RGBA PNG into a white-composited RGB FlateDecode XObject.
   */
  public static decodePngToPdfRgbXObject(png: Buffer): PdfImageXObject | null {
    const PNG_SIG = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
    if (png.length < 33 || !png.subarray(0, 8).equals(PNG_SIG)) {
      return null;
    }

    let offset = 8;
    let width = 0;
    let height = 0;
    let bitDepth = 0;
    let colorType = 0;
    const idatChunks: Buffer[] = [];

    while (offset + 8 <= png.length) {
      const length = png.readUInt32BE(offset);
      const type = png.toString('ascii', offset + 4, offset + 8);
      const dataStart = offset + 8;
      const dataEnd = dataStart + length;
      if (dataEnd + 4 > png.length) break;

      if (type === 'IHDR' && length >= 13) {
        width = png.readUInt32BE(dataStart);
        height = png.readUInt32BE(dataStart + 4);
        bitDepth = png[dataStart + 8];
        colorType = png[dataStart + 9];
      } else if (type === 'IDAT') {
        idatChunks.push(png.subarray(dataStart, dataEnd));
      } else if (type === 'IEND') {
        break;
      }
      offset = dataEnd + 4;
    }

    if (width <= 0 || height <= 0 || bitDepth !== 8 || (colorType !== 2 && colorType !== 6)) {
      return null;
    }

    const bpp = colorType === 6 ? 4 : 3;
    const stride = width * bpp;
    const raw = zlib.inflateSync(Buffer.concat(idatChunks));
    const recon = Buffer.alloc(height * stride);

    const paeth = (a: number, b: number, c: number): number => {
      const p = a + b - c;
      const pa = Math.abs(p - a);
      const pb = Math.abs(p - b);
      const pc = Math.abs(p - c);
      if (pa <= pb && pa <= pc) return a;
      if (pb <= pc) return b;
      return c;
    };

    for (let y = 0; y < height; y++) {
      const rowIn = y * (stride + 1);
      const filterType = raw[rowIn];
      const rowOut = y * stride;
      const prevRowOut = (y - 1) * stride;

      for (let x = 0; x < stride; x++) {
        const val = raw[rowIn + 1 + x];
        const left = x >= bpp ? recon[rowOut + x - bpp] : 0;
        const up = y > 0 ? recon[prevRowOut + x] : 0;
        const upLeft = y > 0 && x >= bpp ? recon[prevRowOut + x - bpp] : 0;

        let out = val;
        if (filterType === 1) out = (val + left) & 0xff;
        else if (filterType === 2) out = (val + up) & 0xff;
        else if (filterType === 3) out = (val + ((left + up) >> 1)) & 0xff;
        else if (filterType === 4) out = (val + paeth(left, up, upLeft)) & 0xff;
        recon[rowOut + x] = out;
      }
    }

    const rgb = Buffer.alloc(width * height * 3);
    for (let i = 0, j = 0; i < width * height; i++) {
      const src = i * bpp;
      const r = recon[src];
      const g = recon[src + 1];
      const b = recon[src + 2];
      if (bpp === 4) {
        const a = recon[src + 3] / 255;
        rgb[j++] = Math.round(r * a + 255 * (1 - a));
        rgb[j++] = Math.round(g * a + 255 * (1 - a));
        rgb[j++] = Math.round(b * a + 255 * (1 - a));
      } else {
        rgb[j++] = r;
        rgb[j++] = g;
        rgb[j++] = b;
      }
    }

    return {
      width,
      height,
      deflatedRgb: zlib.deflateSync(rgb, { level: 6 }),
    };
  }

  /**
   * Assembles a single-page A4 PDF 1.4 document with optional /Im1 RGB XObject.
   */
  public static buildSinglePageA4Pdf(
    contentStream: string,
    image?: PdfImageXObject | null,
  ): Buffer {
    const contentBuf = Buffer.from(contentStream, 'latin1');
    const xObjResource = image ? ' /XObject << /Im1 7 0 R >>' : '';

    const chunks: Buffer[] = [];
    const header = Buffer.from('%PDF-1.4\n%\xE2\xE3\xCF\xD3\n', 'latin1');
    chunks.push(header);

    const offsets: number[] = [0];
    let currentOffset = header.length;

    const pushObj = (objBuf: Buffer) => {
      offsets.push(currentOffset);
      chunks.push(objBuf);
      currentOffset += objBuf.length;
    };

    pushObj(Buffer.from('1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n', 'latin1'));
    pushObj(Buffer.from('2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n', 'latin1'));
    pushObj(
      Buffer.from(
        `3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${this.A4_WIDTH} ${this.A4_HEIGHT}] ` +
          `/Resources << /Font << /F1 4 0 R /F2 5 0 R >>${xObjResource} >> /Contents 6 0 R >>\nendobj\n`,
        'latin1',
      ),
    );
    pushObj(
      Buffer.from('4 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n', 'latin1'),
    );
    pushObj(
      Buffer.from('5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>\nendobj\n', 'latin1'),
    );
    pushObj(
      Buffer.concat([
        Buffer.from(`6 0 obj\n<< /Length ${contentBuf.length} >>\nstream\n`, 'latin1'),
        contentBuf,
        Buffer.from('\nendstream\nendobj\n', 'latin1'),
      ]),
    );

    if (image) {
      pushObj(
        Buffer.concat([
          Buffer.from(
            `7 0 obj\n<< /Type /XObject /Subtype /Image /Width ${image.width} /Height ${image.height} ` +
              `/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode /Length ${image.deflatedRgb.length} >>\nstream\n`,
            'latin1',
          ),
          image.deflatedRgb,
          Buffer.from('\nendstream\nendobj\n', 'latin1'),
        ]),
      );
    }

    const totalObjs = offsets.length;
    const startxref = currentOffset;
    let xref = `xref\n0 ${totalObjs}\n0000000000 65535 f \n`;
    for (let i = 1; i < totalObjs; i++) {
      xref += `${String(offsets[i]).padStart(10, '0')} 00000 n \n`;
    }
    xref += `trailer\n<< /Size ${totalObjs} /Root 1 0 R >>\nstartxref\n${startxref}\n%%EOF\n`;
    chunks.push(Buffer.from(xref, 'latin1'));

    return Buffer.concat(chunks);
  }

  public static buildMultiPagePdf(
    contentStreams: string[],
    image?: PdfImageXObject | null,
  ): Buffer {
    const streams = contentStreams.length > 0 ? contentStreams : [''];
    const chunks: Buffer[] = [];
    const header = Buffer.from('%PDF-1.4\n%\xE2\xE3\xCF\xD3\n', 'latin1');
    chunks.push(header);

    const offsets: number[] = [0];
    let currentOffset = header.length;

    const pushObj = (objBuf: Buffer) => {
      offsets.push(currentOffset);
      chunks.push(objBuf);
      currentOffset += objBuf.length;
    };

    const imageObjNum = image ? 5 : null;
    const xObjResource = imageObjNum ? ` /XObject << /Im1 ${imageObjNum} 0 R >>` : '';
    const firstPageObjNum = imageObjNum ? 6 : 5;
    const pageObjNums = streams.map((_, idx) => firstPageObjNum + idx * 2);

    pushObj(Buffer.from('1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n', 'latin1'));
    pushObj(
      Buffer.from(
        `2 0 obj\n<< /Type /Pages /Kids [${pageObjNums.map((n) => `${n} 0 R`).join(' ')}] /Count ${streams.length} >>\nendobj\n`,
        'latin1',
      ),
    );
    pushObj(
      Buffer.from('3 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n', 'latin1'),
    );
    pushObj(
      Buffer.from('4 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>\nendobj\n', 'latin1'),
    );

    if (image && imageObjNum) {
      pushObj(
        Buffer.concat([
          Buffer.from(
            `${imageObjNum} 0 obj\n<< /Type /XObject /Subtype /Image /Width ${image.width} /Height ${image.height} ` +
              `/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode /Length ${image.deflatedRgb.length} >>\nstream\n`,
            'latin1',
          ),
          image.deflatedRgb,
          Buffer.from('\nendstream\nendobj\n', 'latin1'),
        ]),
      );
    }

    for (let i = 0; i < streams.length; i++) {
      const pageObjNum = firstPageObjNum + i * 2;
      const contentObjNum = pageObjNum + 1;
      const contentBuf = Buffer.from(streams[i], 'latin1');

      pushObj(
        Buffer.from(
          `${pageObjNum} 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${this.A4_WIDTH} ${this.A4_HEIGHT}] ` +
            `/Resources << /Font << /F1 3 0 R /F2 4 0 R >>${xObjResource} >> /Contents ${contentObjNum} 0 R >>\nendobj\n`,
          'latin1',
        ),
      );
      pushObj(
        Buffer.concat([
          Buffer.from(`${contentObjNum} 0 obj\n<< /Length ${contentBuf.length} >>\nstream\n`, 'latin1'),
          contentBuf,
          Buffer.from('\nendstream\nendobj\n', 'latin1'),
        ]),
      );
    }

    const totalObjs = offsets.length;
    const startxref = currentOffset;
    let xref = `xref\n0 ${totalObjs}\n0000000000 65535 f \n`;
    for (let i = 1; i < totalObjs; i++) {
      xref += `${String(offsets[i]).padStart(10, '0')} 00000 n \n`;
    }
    xref += `trailer\n<< /Size ${totalObjs} /Root 1 0 R >>\nstartxref\n${startxref}\n%%EOF\n`;
    chunks.push(Buffer.from(xref, 'latin1'));

    return Buffer.concat(chunks);
  }
}
