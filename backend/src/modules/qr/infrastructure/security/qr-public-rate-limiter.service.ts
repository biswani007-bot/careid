import { HttpException, HttpStatus, Inject, Injectable, Optional } from '@nestjs/common';

interface ClientRecord {
  timestamps: number[];
}

export interface QrPublicRateLimitPolicy {
  windowMs: number;
  maxRequests: number;
}

@Injectable()
export class QrPublicRateLimiterService {
  private readonly records: Map<string, ClientRecord> = new Map();
  public readonly maxRecords: number;
  private policy: QrPublicRateLimitPolicy;

  constructor(
    @Optional()
    @Inject('QR_RATE_LIMITER_MAX_RECORDS')
    maxRecords?: number,
    @Optional()
    @Inject('QR_RATE_LIMITER_POLICY')
    policy?: Partial<QrPublicRateLimitPolicy>,
  ) {
    this.maxRecords = maxRecords !== undefined && maxRecords > 0 ? maxRecords : 10000;
    const envMax = parseInt(process.env.QR_PUBLIC_RATE_LIMIT_MAX || '30', 10);
    const envWindow = parseInt(process.env.QR_PUBLIC_RATE_LIMIT_WINDOW_MS || '60000', 10);

    this.policy = {
      windowMs:
        policy?.windowMs && policy.windowMs > 0
          ? policy.windowMs
          : Number.isFinite(envWindow) && envWindow > 0
            ? envWindow
            : 60_000,
      maxRequests:
        policy?.maxRequests && policy.maxRequests > 0
          ? policy.maxRequests
          : Number.isFinite(envMax) && envMax > 0
            ? envMax
            : 30,
    };

    const timer = setInterval(() => this.pruneStaleRecords(), 5 * 60 * 1000);
    if (timer.unref) {
      timer.unref();
    }
  }

  private resolveClientIp(ipAddress?: string): string {
    if (
      !ipAddress ||
      typeof ipAddress !== 'string' ||
      ipAddress.trim() === '' ||
      ipAddress.trim().toLowerCase() === 'unknown'
    ) {
      return 'unknown_client';
    }
    return ipAddress.trim();
  }

  private ensureCapacity(key: string): void {
    if (this.records.has(key)) return;
    if (this.records.size >= this.maxRecords) {
      this.pruneStaleRecords();
      while (this.records.size >= this.maxRecords) {
        const oldestKey = this.records.keys().next().value;
        if (oldestKey !== undefined) {
          this.records.delete(oldestKey);
        } else {
          break;
        }
      }
    }
  }

  checkPublicQrLimit(ipAddress?: string, overrideMax?: number): void {
    const now = Date.now();
    const clientIp = this.resolveClientIp(ipAddress);
    const key = `qr_public:${clientIp}`;
    const maxRequests =
      overrideMax !== undefined && overrideMax > 0 ? overrideMax : this.policy.maxRequests;

    let record = this.records.get(key);
    if (!record) {
      this.ensureCapacity(key);
      record = { timestamps: [] };
      this.records.set(key, record);
    }

    const windowStart = now - this.policy.windowMs;
    record.timestamps = record.timestamps.filter((ts) => ts > windowStart);

    if (record.timestamps.length >= maxRequests) {
      const oldestValid = record.timestamps[0];
      const retryAfter = Math.max(1, Math.ceil((oldestValid + this.policy.windowMs - now) / 1000));
      throw new HttpException(
        {
          statusCode: HttpStatus.TOO_MANY_REQUESTS,
          message: 'Too many QR verification requests. Please try again shortly.',
          error: 'Too Many Requests',
          retryAfter,
        },
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }

    record.timestamps.push(now);
  }

  setPolicy(policy: Partial<QrPublicRateLimitPolicy>): void {
    this.policy = {
      windowMs: policy.windowMs && policy.windowMs > 0 ? policy.windowMs : this.policy.windowMs,
      maxRequests:
        policy.maxRequests && policy.maxRequests > 0 ? policy.maxRequests : this.policy.maxRequests,
    };
  }

  private pruneStaleRecords(): void {
    const cutoff = Date.now() - Math.max(this.policy.windowMs, 15 * 60 * 1000);
    for (const [key, record] of this.records.entries()) {
      record.timestamps = record.timestamps.filter((ts) => ts > cutoff);
      if (record.timestamps.length === 0) {
        this.records.delete(key);
      }
    }
  }

  reset(): void {
    this.records.clear();
  }
}
