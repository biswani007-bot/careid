import { Injectable } from '@nestjs/common';
import { createCipheriv, createDecipheriv, createHash, randomBytes } from 'node:crypto';

/**
 * Authenticated AES-256-GCM encryption service for OpenDental API credentials.
 * Plaintext keys are never logged, cached, or returned by any API endpoint.
 */
@Injectable()
export class OpenDentalCryptoService {
  private readonly algorithm = 'aes-256-gcm';

  private deriveKey(): Buffer {
    const dedicated = (process.env.OPENDENTAL_ENCRYPTION_KEY || '').trim();
    if (/^[0-9a-fA-F]{64}$/.test(dedicated)) {
      return Buffer.from(dedicated, 'hex');
    }

    const financingKey = (process.env.FINANCING_ENCRYPTION_KEY || '').trim();
    if (/^[0-9a-fA-F]{64}$/.test(financingKey)) {
      return createHash('sha256').update(`opendental:${financingKey}`).digest();
    }

    const jwtSecret = (process.env.JWT_SECRET || '').trim();
    if (jwtSecret.length >= 16) {
      return createHash('sha256').update(`opendental:${jwtSecret}`).digest();
    }

    throw new Error(
      'Server encryption key is not configured. Set OPENDENTAL_ENCRYPTION_KEY (64-hex AES-256 key).',
    );
  }

  encrypt(plaintext: string): string {
    const value = String(plaintext || '').trim();
    if (!value) {
      throw new Error('Cannot encrypt an empty credential value');
    }
    const key = this.deriveKey();
    const iv = randomBytes(12);
    const cipher = createCipheriv(this.algorithm, key, iv);
    const encrypted = Buffer.concat([cipher.update(value, 'utf8'), cipher.final()]);
    const authTag = cipher.getAuthTag();
    return `${iv.toString('hex')}:${authTag.toString('hex')}:${encrypted.toString('hex')}`;
  }

  decrypt(payload: string): string {
    const parts = String(payload || '').split(':');
    if (parts.length !== 3) {
      throw new Error('Invalid encrypted credential format');
    }
    const [ivHex, tagHex, dataHex] = parts;
    const key = this.deriveKey();
    const decipher = createDecipheriv(this.algorithm, key, Buffer.from(ivHex, 'hex'));
    decipher.setAuthTag(Buffer.from(tagHex, 'hex'));
    const decrypted = Buffer.concat([
      decipher.update(Buffer.from(dataHex, 'hex')),
      decipher.final(),
    ]);
    return decrypted.toString('utf8');
  }

  last4(secret: string): string {
    const s = String(secret || '').trim();
    if (s.length <= 4) return s.length > 0 ? '••••' : '';
    return s.slice(-4);
  }

  mask(last4: string): string {
    if (!last4) return '';
    return `••••••••••••${last4}`;
  }
}
